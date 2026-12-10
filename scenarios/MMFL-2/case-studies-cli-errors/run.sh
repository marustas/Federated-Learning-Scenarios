#!/usr/bin/env bash
# CLI edge cases: out dir created, bad out, bad seed, default seed, help, unknown command, rerun.
set -euo pipefail
MMFL_PROJECT=${MMFL_PROJECT:-${DEV_ROOT:-$HOME/Development}/multimodal-fl}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT

# N2: a missing, nested --out is created
uv run --project "$MMFL_PROJECT" mmfl run-all --seed 42 --out "$T/new/nested/dir" > /dev/null
[ -s "$T/new/nested/dir/report.md" ] || { echo "FAIL: nested out dir not created"; exit 1; }
echo "ok nested --out created"

# N3: --out is an existing file -> exit 1, one-line message, no traceback
echo "x" > "$T/afile"
set +e
uv run --project "$MMFL_PROJECT" mmfl run-all --seed 42 --out "$T/afile" > "$T/o3" 2> "$T/e3"; rc=$?
set -e
[ "$rc" -eq 1 ] || { echo "FAIL: --out file gave exit $rc (want 1)"; exit 1; }
[ "$(wc -l < "$T/e3" | tr -d ' ')" -eq 1 ] && ! grep -q Traceback "$T/e3" || { echo "FAIL: stderr not a one-line error"; cat "$T/e3"; exit 1; }
echo "ok --out is a file: exit 1, one-line stderr"

# N4: --seed abc and negative seed -> exit 2 with usage
for bad in abc -5; do
  set +e
  uv run --project "$MMFL_PROJECT" mmfl run-all --seed "$bad" --out "$T/bad" > /dev/null 2> "$T/e4"; rc=$?
  set -e
  [ "$rc" -eq 2 ] || { echo "FAIL: --seed $bad gave exit $rc (want 2)"; exit 1; }
  grep -q "usage:" "$T/e4" || { echo "FAIL: no usage message for --seed $bad"; exit 1; }
done
[ ! -e "$T/bad" ] || { echo "FAIL: output written for an invalid seed"; exit 1; }
echo "ok invalid seeds exit 2 with usage"

# missing --out -> exit 2
set +e; uv run --project "$MMFL_PROJECT" mmfl run-all --seed 1 > /dev/null 2>&1; rc=$?; set -e
[ "$rc" -eq 2 ] || { echo "FAIL: missing --out gave exit $rc (want 2)"; exit 1; }
echo "ok missing --out exits 2"

# N5: --seed omitted == seed 42
uv run --project "$MMFL_PROJECT" mmfl run-all --out "$T/default" > /dev/null
for f in "$T"/new/nested/dir/*.csv "$T/new/nested/dir/report.md"; do
  cmp "$f" "$T/default/$(basename "$f")" || { echo "FAIL: default seed is not 42 ($(basename "$f"))"; exit 1; }
done
echo "ok default seed is 42"

# N6: --help exits 0, unknown subcommand exits non-zero
uv run --project "$MMFL_PROJECT" mmfl --help > /dev/null
set +e; uv run --project "$MMFL_PROJECT" mmfl nonsense > /dev/null 2>&1; rc=$?; set -e
[ "$rc" -ne 0 ] || { echo "FAIL: unknown subcommand exited 0"; exit 1; }
echo "ok --help exits 0, unknown subcommand fails"

# N7: rerun into the same non-empty out dir overwrites; no duplicate rows
uv run --project "$MMFL_PROJECT" mmfl run-all --seed 42 --out "$T/default" > /dev/null
for f in "$T"/default/*.csv; do
  cmp "$f" "$T/new/nested/dir/$(basename "$f")" || { echo "FAIL: rerun changed $(basename "$f")"; exit 1; }
done
rows=$(wc -l < "$T/default/missing_modalities.csv" | tr -d ' ')
[ "$rows" -eq 61 ] || { echo "FAIL: missing_modalities.csv has $rows lines after rerun (want 61)"; exit 1; }
echo "ok rerun overwrites without duplicate rows"
echo "PASS case-studies-cli-errors"
