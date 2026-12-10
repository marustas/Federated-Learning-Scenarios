#!/usr/bin/env bash
# AC-04, AC-05, AC-06, AC-07, AC-11: report sections, seed list, setup facts, settings, table columns (mean ± std), findings.
set -euo pipefail
MMFL_PROJECT=${MMFL_PROJECT:-${DEV_ROOT:-$HOME/Development}/multimodal-fl}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT

uv run --project "$MMFL_PROJECT" mmfl run-all --seed 42 --out "$T/a" > /dev/null

uv run --project "$MMFL_PROJECT" python - "$T/a" <<'PY'
import re, sys
from pathlib import Path

out = Path(sys.argv[1])
report = (out / "report.md").read_text()
assert report.startswith("# "), "report has no title"
assert "- Seeds: 42, 43, 44, 45, 46" in report, "report does not list the 5 seeds"
print("ok report lists seeds 42..46")
sections = report.split("\n## ")[1:]
assert len(sections) == 3, f"{len(sections)} case-study sections"

HEADER = ["setting", "strategy", "acc both", "acc only a", "acc only b"]
EXPECT = {
    "Missing modalities": dict(settings=["baseline"], facts=["10 clients", "4 hold both", "3 only A", "3 only B", "5 classes", "30 rounds", "min–max over all seeds"]),
    "Non-IID labels": dict(
        settings=["IID", "mild", "strong", "extreme"],
        facts=["IID: Dirichlet α = 100", "mild: Dirichlet α = 1.0", "strong: Dirichlet α = 0.3", "extreme: Dirichlet α = 0.1", "min–max over all seeds"],
    ),
    "Noisy modality": dict(
        settings=["0%", "25%", "50%", "75%"],
        facts=["3×", "signal std", "varies with the seed", "0%: 0 of 7", "25%: 2 of 7", "50%: 4 of 7", "75%: 5 of 7"],
    ),
}
for sec in sections:
    title = sec.split("\n", 1)[0].split(". ", 1)[1].strip()
    spec = EXPECT[title]
    for part in ("### Setup", "### Plot", "### Results", "### Finding"):
        assert part in sec, f"{title}: missing {part}"
    parts = re.split(r"\n### ", sec)
    body = {p.split("\n", 1)[0]: p.split("\n", 1)[1] for p in parts[1:]}
    setup = body["Setup"]
    for fact in spec["facts"]:
        assert fact in setup, f"{title}: setup lacks {fact!r}"
    # plot: image link to an existing PNG
    m = re.search(r"!\[[^\]]*\]\(([^)]+\.png)\)", body["Plot"])
    assert m and (out / m.group(1)).is_file(), f"{title}: plot link missing or dangling"
    # results table
    rows = [l for l in body["Results"].splitlines() if l.startswith("|")]
    header = [c.strip().lower() for c in rows[0].strip("|").split("|")]
    assert header == HEADER, f"{title}: table header {header}"
    data = [[c.strip() for c in r.strip("|").split("|")] for r in rows[2:]]
    assert len(data) == 2 * len(spec["settings"]), f"{title}: {len(data)} table rows"
    seen = []
    for setting, strategy, *accs in data:
        assert strategy in ("FedAvg", "Modality-aware"), strategy
        for a in accs:  # T-26: every cell is "mean ± std", both in [0, 1]
            m = re.fullmatch(r"(\d\.\d{3}) ± (\d\.\d{3})", a)
            assert m, f"{title}: cell {a!r} is not 'mean ± std'"
            assert 0.0 <= float(m.group(1)) <= 1.0 and 0.0 <= float(m.group(2)) <= 1.0, f"{title}: {a}"
        seen.append(setting)
    assert [s for i, s in enumerate(seen) if i % 2 == 0] == spec["settings"], f"{title}: settings {seen}"
    # finding: 2-3 sentences
    finding = body["Finding"].strip()
    sentences = [s for s in re.split(r"\.(?=\s|$)", finding) if s.strip()]
    assert 2 <= len(sentences) <= 3, f"{title}: finding has {len(sentences)} sentences: {finding}"
    print(f"ok {title}: setup facts, plot link, table ({len(data)} rows), finding ({len(sentences)} sentences)")

# missing modalities: the three accuracy columns are shown for each strategy
assert "Acc both" in report and "Acc only A" in report and "Acc only B" in report
# nothing run-specific in the report
assert str(out) not in report and "/tmp" not in report and "/Users/" not in report, "path in report"
print("ok report holds no output path")
PY
echo "PASS case-studies-report-structure"
