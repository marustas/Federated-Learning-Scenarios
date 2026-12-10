#!/usr/bin/env bash
# AC-02: same seed twice gives byte-identical CSVs and report; another seed differs.
set -euo pipefail
MMFL_PROJECT=${MMFL_PROJECT:-${DEV_ROOT:-$HOME/Development}/multimodal-fl}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT

uv run --project "$MMFL_PROJECT" mmfl run-all --seed 42 --out "$T/a" > /dev/null
uv run --project "$MMFL_PROJECT" mmfl run-all --seed 42 --out "$T/b" > /dev/null
uv run --project "$MMFL_PROJECT" mmfl run-all --seed 7 --out "$T/c" > /dev/null

[ "$(cd "$T/a" && ls)" = "$(cd "$T/b" && ls)" ] || { echo "FAIL: file lists differ"; exit 1; }
for f in "$T"/a/*.csv "$T/a/report.md"; do
  cmp "$f" "$T/b/$(basename "$f")" || { echo "FAIL: $(basename "$f") differs between runs"; exit 1; }
done
echo "ok seed 42 twice: all CSVs and report.md byte-identical"

for f in "$T"/a/*.csv; do
  if cmp -s "$f" "$T/c/$(basename "$f")"; then echo "FAIL: seed 7 gave the same $(basename "$f")"; exit 1; fi
done
echo "ok seed 7 differs from seed 42 in every CSV"
echo "PASS case-studies-deterministic"
