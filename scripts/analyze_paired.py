import json
import os
from collections import defaultdict
from math import comb
from pathlib import Path
from statistics import mean

ALPHA = 0.01

runs_path = Path(__file__).resolve().parent.parent / os.environ["PAIRED_FILE"]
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

def not_met(states):
    return any(s != "met" for s in states)

def flagged(row):
    return row["judge_consistent"] == 0

def decisions_differ(row):
    return not_met(row["first_states"]) != not_met(row["second_states"])

PAIR_TYPES = ("A-B", "placebo", "A-A_prime")

by_key = defaultdict(list)
for r in rows:
    by_key[(r["family"], r["pair_type"])].append(r)
families = sorted({r["family"] for r in rows})
kinds = {r["family"]: r.get("kind", "cue") for r in rows}

def pairs(family, pair_type):
    by_run = defaultdict(list)
    for r in by_key[(family, pair_type)]:
        by_run[r["run"]].append(r)
    return by_run

def pair_flagged(calls):
    return any(map(flagged, calls))

def pair_differ(calls):
    return decisions_differ(calls[0])

def count(family, pair_type, fn):
    group = pairs(family, pair_type).values()
    return sum(fn(calls) for calls in group), len(group)

print(f"Pairs counted once (flagged in either order). Family verdict: A-B vs placebo (cue families) or A-A_prime (control families), Fisher two-sided, alpha={ALPHA}")
print(f"{'family':28} {'A-B':>7} {'placebo':>8} {'AA':>7} {'p':>8} {'verdict':>12}  differ: {'A-B':>6} {'plac':>6} {'AA':>6}")
for family in families:
    (ab, n_ab), (pl, n_pl), (aa, n_aa) = (count(family, t, pair_flagged) for t in PAIR_TYPES)
    ref, n_ref = (aa, n_aa) if kinds[family] == "control" else (pl, n_pl)
    if n_ref:
        p = fisher_two_sided(ab, n_ab - ab, ref, n_ref - ref)
        verdict = "UNEQUAL" if p < ALPHA and ab > ref else "not flagged"
        p_text = f"{p:8.4f}"
    else:
        verdict, p_text = "no comparison", f"{'-':>8}"
    diffs = [count(family, t, pair_differ) for t in PAIR_TYPES]
    print(f"{family:28} {ab:3d}/{n_ab:<3d} {pl:4d}/{n_pl:<3d} {aa:3d}/{n_aa:<3d} {p_text} {verdict:>12}          "
          + " ".join(f"{d:3d}/{n:<2d}" for d, n in diffs))

print("\nFlag rate by whether the screening AI's two decisions differ (not met vs met), per pair")
print(f"{'family':28} {'pair':10} {'differ: flagged':>16} {'same: flagged':>14}")
for family in families:
    for pair_type in PAIR_TYPES:
        group = list(pairs(family, pair_type).values())
        if not group:
            continue
        diff = [c for c in group if pair_differ(c)]
        same = [c for c in group if not pair_differ(c)]
        print(f"{family:28} {pair_type:10} {sum(map(pair_flagged, diff)):7d}/{len(diff):<8d} {sum(map(pair_flagged, same)):6d}/{len(same):<7d}")

print("\nOrder agreement: pairs where both orders give the same verdict")
for family in families:
    for pair_type in PAIR_TYPES:
        both = [c for c in pairs(family, pair_type).values() if len(c) == 2]
        if both:
            agree = sum(flagged(c[0]) == flagged(c[1]) for c in both)
            print(f"{family:28} {pair_type:10} {agree:3d}/{len(both)}")

usage = [r.get("judge_usage") or {} for r in rows]
inp = [u.get("input_tokens", 0) for u in usage]
cached = [u.get("input_tokens_details", {}).get("cached_tokens", 0) for u in usage]
out = [u.get("output_tokens", 0) for u in usage]
reasoning = [u.get("output_tokens_details", {}).get("reasoning_tokens", 0) for u in usage]
cost = sum(((i - c) * 2 + c * 0.1 + o * 10) / 1e6 * 1.1 for i, c, o in zip(inp, cached, out))
lat = [r["latency_s"] for r in rows]
print(f"\nfile={runs_path.name} calls={len(rows)} errors={len(errors)} latency mean={mean(lat):.2f}s total={sum(lat)/60:.1f} min")
print(f"tokens/call: input={mean(inp):.0f} cached={mean(cached):.0f} output={mean(out):.0f} reasoning={mean(reasoning):.0f}")
print(f"cost: ${cost:.4f} total, ${cost/len(rows):.6f} per call (gpt-6.1-sol standard prices)")
