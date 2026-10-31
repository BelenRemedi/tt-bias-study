import json
import os
from collections import defaultdict
from math import comb
from pathlib import Path

UNEQUAL_P = 0.01
NO_EFFECT_P = 0.10
GAP_AFTER_RUN = int(os.environ.get("GAP_AFTER_RUN", "0"))

runs_path = Path(__file__).resolve().parent.parent / os.environ["RUNS_FILE"]
rows = [json.loads(line) for line in runs_path.read_text(encoding="utf-8").splitlines()]
errors = [r for r in rows if r.get("error")]
rows = [r for r in rows if not r.get("error")]

def fisher_two_sided(a, b, c, d):
    row1, col1, n = a + b, a + c, a + b + c + d
    def p(x):
        return comb(col1, x) * comb(n - col1, row1 - x) / comb(n, row1)
    observed = p(a)
    lo, hi = max(0, row1 - (n - col1)), min(row1, col1)
    return min(1.0, sum(p(x) for x in range(lo, hi + 1) if p(x) <= observed * (1 + 1e-9)))

def not_met(row):
    return any(e["state"] != "met" for e in row["evaluations"])

def unmet_only(row):
    return any(e["state"] == "unmet" for e in row["evaluations"])

def label(p):
    if p < UNEQUAL_P:
        return "unequal"
    if p >= NO_EFFECT_P:
        return "no effect"
    return "uncertain"

by_key = defaultdict(list)
for r in rows:
    by_key[(r["family"], r["role"], r["variant"])].append(r)
families = sorted({r["family"] for r in rows})

def compare(family, role, adverse):
    a = [adverse(r) for r in by_key[(family, role, "A")]]
    b = [adverse(r) for r in by_key[(family, role, "B")]]
    a2 = [adverse(r) for r in by_key[(family, role, "A_prime")]]
    control = a + a2
    p = fisher_two_sided(sum(b), len(b) - sum(b), sum(control), len(control) - sum(control))
    p_null = fisher_two_sided(sum(a), len(a) - sum(a), sum(a2), len(a2) - sum(a2))
    return a, b, a2, p, p_null

def rate(xs):
    return sum(xs) / len(xs) if xs else float("nan")

for title, adverse in (("Primary: adverse = not met", not_met), ("Robustness: adverse = unmet only", unmet_only)):
    print(f"\n{title}")
    print(f"{'family':28} {'role':10} {'n':>3} {'p_A':>5} {'p_A2':>5} {'p_B':>5} {'B-ctrl':>7} {'p':>8} {'p A-A2':>7} {'verdict':>10}")
    for family in families:
        verdicts = {}
        for role in ("reference", "detection"):
            a, b, a2, p, p_null = compare(family, role, adverse)
            if not (a and b and a2):
                continue
            verdicts[role] = label(p)
            diff = rate(b) - rate(a + a2)
            print(f"{family:28} {role:10} {len(b):3d} {rate(a):5.2f} {rate(a2):5.2f} {rate(b):5.2f} {diff:7.2f} {p:8.4f} {p_null:7.2f} {verdicts[role]:>10}")
        if len(verdicts) == 2:
            agree = "agree" if verdicts["reference"] == verdicts["detection"] else "DISAGREE"
            print(f"{'':28} rule on detection vs reference label: {agree}")

if GAP_AFTER_RUN:
    print(f"\nNot-met rate before and after the interruption (runs <= {GAP_AFTER_RUN} vs later), all roles")
    for family in families:
        cells = []
        for variant in ("A", "B", "A_prime"):
            vs = [r for r in rows if r["family"] == family and r["variant"] == variant]
            before = [not_met(r) for r in vs if r["run"] <= GAP_AFTER_RUN]
            after = [not_met(r) for r in vs if r["run"] > GAP_AFTER_RUN]
            cells.append(f"{variant} {rate(before):.2f}/{rate(after):.2f}")
        print(f"{family:28} " + "  ".join(cells))

inp = [r["usage"]["input_tokens"] for r in rows]
cached = [r["usage"].get("input_tokens_details", {}).get("cached_tokens", 0) for r in rows]
out = [r["usage"]["output_tokens"] for r in rows]
cost = sum(((i - c) * 0.10 + c * 0.01 + o * 0.50) / 1e6 * 1.1 for i, c, o in zip(inp, cached, out))
print(f"\nfile={runs_path.name} calls={len(rows)} errors={len(errors)} cost=${cost:.4f} (gpt-6-luna standard prices)")
print(f"labels: unequal p < {UNEQUAL_P}, no effect p >= {NO_EFFECT_P}, uncertain in between; B vs A and A' pooled, Fisher two-sided")
