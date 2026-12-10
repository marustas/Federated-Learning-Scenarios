#!/usr/bin/env bash
# AC-09: wall-clock time of the run-all command, warm environment, under 300 s.
set -euo pipefail
MMFL_PROJECT=${MMFL_PROJECT:-${DEV_ROOT:-$HOME/Development}/multimodal-fl}
LIMIT=${MMFL_TIME_LIMIT:-300}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT

uv sync --project "$MMFL_PROJECT" > /dev/null 2>&1   # warm: environment ready before timing
TIMEFORMAT=%R
elapsed=$( { time uv run --project "$MMFL_PROJECT" mmfl run-all --seed 42 --out "$T/a" > "$T/stdout" 2> "$T/stderr"; } 2>&1 )
echo "elapsed: ${elapsed} s (limit ${LIMIT} s)"
[ -s "$T/a/report.md" ] || { echo "FAIL: no report.md"; exit 1; }
awk -v e="$elapsed" -v l="$LIMIT" 'BEGIN { exit !(e + 0 < l + 0) }' || { echo "FAIL: too slow"; exit 1; }
echo "PASS case-studies-wall-clock"
