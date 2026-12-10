#!/usr/bin/env bash
# AC-11 (T-31): the missing-modalities learning curve rises over the 30 rounds, checked from the CSV.
# Mean acc_both over seeds 42..46, per strategy: round 30 >= round 1 + 0.20 and >= round 10 + 0.02.
set -euo pipefail
MMFL_PROJECT=${MMFL_PROJECT:-${DEV_ROOT:-$HOME/Development}/multimodal-fl}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT

uv run --project "$MMFL_PROJECT" mmfl run-all --seed 42 --out "$T/a" > /dev/null

uv run --project "$MMFL_PROJECT" python - "$T/a/missing_modalities.csv" <<'PY'
import csv, sys
from statistics import fmean

rows = list(csv.DictReader(open(sys.argv[1])))
seeds = sorted({int(r["seed"]) for r in rows})
assert seeds == [42, 43, 44, 45, 46], f"seeds {seeds}"

def mean_at(strategy, rnd):
    vals = [float(r["acc_both"]) for r in rows if r["strategy"] == strategy and int(r["round"]) == rnd]
    assert len(vals) == len(seeds), f"{strategy} round {rnd}: {len(vals)} values for {len(seeds)} seeds"
    return fmean(vals)

for strategy in ("fedavg", "modality_aware"):
    r1, r10, r30 = (mean_at(strategy, r) for r in (1, 10, 30))
    print(f"{strategy}: mean acc_both round 1 {r1:.3f}, round 10 {r10:.3f}, round 30 {r30:.3f}")
    assert r30 >= r1 + 0.20, f"{strategy}: round 30 ({r30:.3f}) is not 0.20 above round 1 ({r1:.3f})"
    assert r30 >= r10 + 0.02, f"{strategy}: round 30 ({r30:.3f}) is not 0.02 above round 10 ({r10:.3f})"
    print(f"ok {strategy}: curve rises (round 30 >= round 1 + 0.20 and >= round 10 + 0.02)")
PY
echo "PASS case-studies-learning-curve"
