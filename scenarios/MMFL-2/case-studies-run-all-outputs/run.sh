#!/usr/bin/env bash
# AC-01, AC-03, AC-04, AC-08, AC-11: run-all outputs, 9-column CSV schema, 5 seeds, both strategies side by side.
set -euo pipefail
MMFL_PROJECT=${MMFL_PROJECT:-${DEV_ROOT:-$HOME/Development}/multimodal-fl}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT

uv run --project "$MMFL_PROJECT" mmfl run-all --seed 42 --out "$T/a" > "$T/stdout"

[ -s "$T/a/report.md" ] || { echo "FAIL: report.md missing or empty"; exit 1; }
[ "$(ls "$T"/a/*.csv | wc -l)" -eq 3 ] || { echo "FAIL: expected exactly 3 CSV files"; exit 1; }
[ "$(ls "$T"/a/*.png | wc -l)" -eq 3 ] || { echo "FAIL: expected exactly 3 PNG files"; exit 1; }
for f in "$T"/a/*.png; do
  [ -s "$f" ] || { echo "FAIL: empty PNG $f"; exit 1; }
  [ "$(head -c 8 "$f" | od -An -tx1 | tr -d ' \n')" = "89504e470d0a1a0a" ] || { echo "FAIL: not a PNG: $f"; exit 1; }
done
grep -q "report.md" "$T/stdout" || { echo "FAIL: stdout does not list the written files"; exit 1; }

uv run --project "$MMFL_PROJECT" python - "$T/a" <<'PY'
import csv, math, sys
from pathlib import Path

out = Path(sys.argv[1])
HEADER = ["case_study", "setting", "strategy", "seed", "round", "acc_both", "acc_only_a", "acc_only_b", "train_loss"]
SEEDS = [42, 43, 44, 45, 46]  # S..S+4 for --seed 42 (AC-11)
LINES = {"missing_modalities": 301, "non_iid_labels": 1201, "noisy_modality": 1201}  # T-26
EXPECTED = {
    "missing_modalities": ["baseline"],
    "non_iid_labels": ["IID", "mild", "strong", "extreme"],
    "noisy_modality": ["0%", "25%", "50%", "75%"],
}
for key, settings in EXPECTED.items():
    text = (out / f"{key}.csv").read_text()
    assert "\r" not in text, f"{key}: CRLF line endings"
    rows = list(csv.reader(text.splitlines()))
    assert rows[0] == HEADER, f"{key}: header {rows[0]}"
    cells = {}
    for row in rows[1:]:
        assert len(row) == 9 and all(c != "" for c in row), f"{key}: empty cell in {row}"
        rec = dict(zip(HEADER, row))
        assert rec["case_study"] == key, f"{key}: case_study column {rec['case_study']}"
        for col in ("acc_both", "acc_only_a", "acc_only_b"):
            assert 0.0 <= float(rec[col]) <= 1.0, f"{key}: {col} out of range"
        assert math.isfinite(float(rec["train_loss"])), f"{key}: train_loss not finite"
        cells.setdefault((rec["setting"], rec["strategy"], int(rec["seed"])), []).append(int(rec["round"]))
    assert len(rows) == LINES[key], f"{key}: {len(rows)} lines (want {LINES[key]})"
    strategies = {c[1] for c in cells}
    assert strategies == {"fedavg", "modality_aware"}, f"{key}: strategies {strategies}"
    assert {c[0] for c in cells} == set(settings), f"{key}: settings {sorted({c[0] for c in cells})}"
    assert {c[2] for c in cells} == set(SEEDS), f"{key}: seeds {sorted({c[2] for c in cells})}"
    for setting in settings:
        for strategy in strategies:
            for seed in SEEDS:
                assert cells[(setting, strategy, seed)] == list(range(1, 31)), (
                    f"{key}/{setting}/{strategy}/{seed}: rounds")
    print(f"ok {key}: {len(rows)} lines, {len(cells)} setting x strategy x seed cells, rounds 1..30 each")

report = (out / "report.md").read_text()
for title in ("Missing modalities", "Non-IID labels", "Noisy modality"):
    assert title in report, f"report lacks section {title}"
sections = report.split("\n## ")[1:]
assert len(sections) == 3
for sec in sections:
    assert "FedAvg" in sec and "Modality-aware" in sec, "section lacks a strategy name"
print("ok report names both strategies in every section")
PY
echo "PASS case-studies-run-all-outputs"
