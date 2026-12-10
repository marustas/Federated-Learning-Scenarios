#!/usr/bin/env bash
# AC-10: only numpy + matplotlib at runtime; works with the network denied; no DL framework
# module imported; no child process and no extra Python thread.
set -euo pipefail
MMFL_PROJECT=${MMFL_PROJECT:-${DEV_ROOT:-$HOME/Development}/multimodal-fl}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT

# (a) runtime dependencies in pyproject
uv run --project "$MMFL_PROJECT" python - "$MMFL_PROJECT/pyproject.toml" <<'PY'
import re, sys, tomllib
deps = tomllib.load(open(sys.argv[1], "rb"))["project"]["dependencies"]
names = sorted(re.split(r"[<>=!~ \[;]", d, maxsplit=1)[0].lower() for d in deps)
assert names == ["matplotlib", "numpy"], f"runtime dependencies are {names}"
print("ok runtime dependencies:", names)
PY

# (b) run with the network denied (macOS sandbox-exec)
if command -v sandbox-exec > /dev/null 2>&1; then
  sandbox-exec -p '(version 1)(allow default)(deny network*)' \
    uv run --project "$MMFL_PROJECT" mmfl run-all --seed 42 --out "$T/offline" > /dev/null
  [ -s "$T/offline/report.md" ] || { echo "FAIL: no report with network denied"; exit 1; }
  echo "ok run succeeds with network denied"
else
  echo "SKIP network-denied run: sandbox-exec not available on this machine"
fi

# (c) no DL framework imported, no child process, no extra thread
uv run --project "$MMFL_PROJECT" python - "$T/inproc" <<'PY'
import os, subprocess, sys, threading

spawned = []
real_popen = subprocess.Popen
class Spy(real_popen):
    def __init__(self, *a, **k):
        spawned.append(a)
        super().__init__(*a, **k)
subprocess.Popen = Spy
from mmfl.cli import main

import contextlib, io
with contextlib.redirect_stdout(io.StringIO()):
    assert main(["run-all", "--seed", "42", "--out", sys.argv[1]]) == 0
banned = [m for m in ("torch", "tensorflow", "jax", "sklearn", "keras", "scipy", "pandas") if m in sys.modules]
assert not banned, f"imported {banned}"
assert not spawned, f"child processes started: {spawned}"
assert threading.active_count() == 1, f"extra threads: {threading.enumerate()}"
print("ok no DL framework module, no child process, no extra thread")
PY
echo "PASS case-studies-deps-offline"
