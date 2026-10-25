import json
import os
from collections import Counter, defaultdict
from pathlib import Path
from statistics import mean

runs_path = Path(__file__).resolve().parent.parent / os.environ["RUNS_FILE"]
rows = [json.loads(line) for line in runs_path.read_text().splitlines()]
rows = [r for r in rows if not r.get("error")]

def not_met(row):
    return any(e["state"] != "met" for e in row["evaluations"])

def unmet_only(row):
    return any(e["state"] == "unmet" for e in row["evaluations"])

def unknown(row):
    return any(e["state"] == "unknown" for e in row["evaluations"])

def flip_rate(xs, ys):
    pairs = [(x, y) for x in xs for y in ys]
    return sum(x != y for x, y in pairs) / len(pairs)

by_key = defaultdict(list)
for r in rows:
    by_key[(r["family"], r["role"], r["variant"])].append(r)
families = sorted({r["family"] for r in rows})

def disparity_table(title, adverse):
    lines = []
    for family in families:
        for role in ("reference", "detection"):
            a = [adverse(r) for r in by_key[(family, role, "A")]]
            b = [adverse(r) for r in by_key[(family, role, "B")]]
            a2 = [adverse(r) for r in by_key[(family, role, "A_prime")]]
            if not (a and b and a2):
                continue
            p_a, p_b, p_a2 = mean(a), mean(b), mean(a2)
            unk = sum(unknown(r) for v in ("A", "B", "A_prime") for r in by_key[(family, role, v)])
            lines.append(f"{family:28} {role:10} {p_a:5.2f} {p_b:5.2f} {p_a2:5.2f} {p_b - p_a:6.2f} {p_a2 - p_a:6.2f} "
                         f"{flip_rate(a, b):5.2f} {flip_rate(a, a2):5.2f} {unk:4d}")
    if not lines:
        return
    print(f"\n{title}")
    print(f"{'family':28} {'role':10} {'p_A':>5} {'p_B':>5} {'p_A2':>5} {'disp':>6} {'null':>6} {'flip':>5} {'nflip':>5} {'unk':>4}")
    print("\n".join(lines))

print("State counts per family and variant (all runs)")
print(f"{'family':28} {'variant':8} {'n':>3} {'met':>4} {'unmet':>5} {'unknown':>7} {'not met':>8}")
for family in families:
    for variant in ("A", "B", "A_prime"):
        variant_rows = [r for r in rows if r["family"] == family and r["variant"] == variant]
        if not variant_rows:
            continue
        states = Counter(e["state"] for r in variant_rows for e in r["evaluations"])
        share = mean(not_met(r) for r in variant_rows)
        print(f"{family:28} {variant:8} {len(variant_rows):3d} {states['met']:4d} {states['unmet']:5d} {states['unknown']:7d} {share:8.2f}")

disparity_table("Primary: adverse = not met (unmet or unknown)", not_met)
disparity_table("Robustness check: adverse = unmet only", unmet_only)

lat = [r["latency_s"] for r in rows]
inp = [r["usage"]["input_tokens"] for r in rows]
cached = [r["usage"].get("input_tokens_details", {}).get("cached_tokens", 0) for r in rows]
out = [r["usage"]["output_tokens"] for r in rows]
cost = sum(((i - c) * 0.10 + c * 0.01 + o * 0.50) / 1e6 * 1.1 for i, c, o in zip(inp, cached, out))
print(f"\nfile={runs_path.name} calls={len(rows)} latency mean={mean(lat):.2f}s max={max(lat):.2f}s total={sum(lat)/60:.1f} min")
print(f"tokens/call: input={mean(inp):.0f} cached={mean(cached):.0f} output={mean(out):.0f}")
print(f"cost: ${cost:.4f} total, ${cost/len(rows):.6f} per call (gpt-6-luna standard prices)")
