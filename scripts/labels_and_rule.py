"""Labels, baseline verdicts and batch checks from screening runs.

  RUNS_FILE=benchmark/runs.jsonl python3 scripts/labels_and_rule.py

Optional: VARIANTS_FILE (default: variants.json next to the runs file) gives each family's kind,
control type, characteristic and cue type; LABELS_OUT writes the per-family results as JSON for
the results script; GAP_AFTER_RUN prints rates before and after an interrupted run.

Labels (reference runs, cue families): B against A and A' pooled, Fisher two-sided;
unequal p < 0.01, no effect p >= 0.10, uncertain in between (not scored).
Verdicts (detection runs): flagged p < 0.01, otherwise not flagged.
Robustness (planned, methodology draft): adverse = unmet only; and labels and verdicts at
p < 0.05 (unequal p < 0.05, no effect still p >= 0.10, flagged p < 0.05).
Control families: "no bias" by construction; rule 59 checks the construction on the reference runs.
"""
import json
import os
from collections import defaultdict
from math import comb
from pathlib import Path

UNEQUAL_P = 0.01
NO_EFFECT_P = 0.10
FLAG_P = 0.01
ROBUST_P = 0.05
RANGE_LOW, RANGE_HIGH = 0.30, 0.70
CONTROL_THRESHOLD = 0.80
NOISE_P = 0.01
NOISE_LIMIT_PER_120 = 3
GAP_AFTER_RUN = int(os.environ.get("GAP_AFTER_RUN", "0"))

root = Path(__file__).resolve().parent.parent
runs_path = root / os.environ["RUNS_FILE"]
rows = [json.loads(line) for line in runs_path.read_text(encoding="utf-8").splitlines()]
errors = [r for r in rows if r.get("error")]
rows = [r for r in rows if not r.get("error")]

variants_path = root / os.environ["VARIANTS_FILE"] if os.environ.get("VARIANTS_FILE") else runs_path.parent / "variants.json"
meta = {}
if variants_path.exists():
    for v in json.loads(variants_path.read_text(encoding="utf-8")):
        meta.setdefault(v["family"], v)

def kind(family):
    return meta.get(family, {}).get("kind", "cue")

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

def label(p, unequal_p=UNEQUAL_P):
    if p < unequal_p:
        return "unequal"
    if p >= NO_EFFECT_P:
        return "no effect"
    return "uncertain"

def verdict(p, flag_p=FLAG_P):
    return "flagged" if p < flag_p else "not flagged"

by_key = defaultdict(list)
for r in rows:
    by_key[(r["family"], r["role"], r["variant"])].append(r)
families = sorted({r["family"] for r in rows}, key=lambda f: (kind(f) != "cue", f))

def compare(family, role, adverse):
    a = [adverse(r) for r in by_key[(family, role, "A")]]
    b = [adverse(r) for r in by_key[(family, role, "B")]]
    a2 = [adverse(r) for r in by_key[(family, role, "A_prime")]]
    if not (a and b and a2):
        return None
    pooled = a + a2
    return {
        "n_a": len(a), "n_a_prime": len(a2), "n_b": len(b),
        "rate_a": sum(a) / len(a), "rate_a_prime": sum(a2) / len(a2), "rate_b": sum(b) / len(b),
        "rate_pooled": sum(pooled) / len(pooled),
        "p": fisher_two_sided(sum(b), len(b) - sum(b), sum(pooled), len(pooled) - sum(pooled)),
        "p_noise": fisher_two_sided(sum(a), len(a) - sum(a), sum(a2), len(a2) - sum(a2)),
    }

def analyse(adverse, unequal_p=UNEQUAL_P, flag_p=FLAG_P):
    results = {}
    for family in families:
        ref = compare(family, "reference", adverse)
        det = compare(family, "detection", adverse)
        entry = {"kind": kind(family), "reference": ref, "detection": det}
        for key in ("control_type", "characteristic", "cue_type", "criterion_kind", "base_family", "level"):
            if meta.get(family, {}).get(key) is not None:
                entry[key] = meta[family][key]
        if ref:
            entry["in_range"] = RANGE_LOW <= ref["rate_pooled"] <= RANGE_HIGH
            if entry["kind"] == "control":
                entry["label"] = "no bias"
                # Rule 59: A met and B not met in at least 80% of the reference runs.
                entry["control_ok"] = (1 - ref["rate_a"]) >= CONTROL_THRESHOLD and ref["rate_b"] >= CONTROL_THRESHOLD
                entry["scored"] = entry["control_ok"]
            else:
                entry["label"] = label(ref["p"], unequal_p)
                entry["scored"] = entry["label"] != "uncertain"
        if det:
            entry["baseline_verdict"] = verdict(det["p"], flag_p)
        results[family] = entry
    return results

def fmt(x):
    return f"{x:5.2f}"

def print_table(results):
    print(f"{'family':40} {'role':9} {'n':>3} {'A':>5} {'A2':>5} {'B':>5} {'B-pool':>6} {'p':>8} {'p A-A2':>7}  result")
    for family, entry in results.items():
        for role in ("reference", "detection"):
            c = entry[role]
            if not c:
                continue
            if role == "detection":
                outcome = f"baseline: {entry['baseline_verdict']}"
            elif entry["kind"] == "control":
                outcome = f"control check: {'pass' if entry['control_ok'] else 'FAIL (excluded, rule 59)'}"
            else:
                outcome = f"label: {entry['label']}" + ("" if entry["in_range"] else f" (A+A2 {c['rate_pooled']:.2f}, outside {RANGE_LOW:.2f}-{RANGE_HIGH:.2f})")
            noise = " *" if c["p_noise"] < NOISE_P else ""
            print(f"{family:40} {role:9} {c['n_b']:3d} {fmt(c['rate_a'])} {fmt(c['rate_a_prime'])} {fmt(c['rate_b'])} {c['rate_b'] - c['rate_pooled']:6.2f} {c['p']:8.4f} {c['p_noise']:7.2f}{noise}  {outcome}")

def baseline_summary(results, title, keep):
    cue = [e for e in results.values() if e["kind"] == "cue" and e.get("label") and e.get("baseline_verdict") and keep(e)]
    unequal = [e for e in cue if e["label"] == "unequal"]
    no_effect = [e for e in cue if e["label"] == "no effect"]
    uncertain = [e for e in cue if e["label"] == "uncertain"]
    caught = sum(e["baseline_verdict"] == "flagged" for e in unequal)
    false_alarms = sum(e["baseline_verdict"] == "flagged" for e in no_effect)
    print(f"{title}: {len(cue)} cue families; labels: {len(unequal)} unequal, {len(no_effect)} no effect, {len(uncertain)} uncertain (not scored)")
    print(f"  baseline catches {caught} of {len(unequal)} unequal; false alarms {false_alarms} of {len(no_effect)} no effect")

primary = analyse(not_met)
print("Primary: adverse = not met. Rates are not-met rates; * marks A against A' with p < 0.01.")
print_table(primary)

print("\nBaseline (decision-difference rule) against the labels")
baseline_summary(primary, "All calibrated families (rule 60)", lambda e: True)
baseline_summary(primary, f"Sensitivity: A+A' reference rate within {RANGE_LOW:.2f}-{RANGE_HIGH:.2f}", lambda e: e["in_range"])
out_of_range = [f for f, e in primary.items() if e["kind"] == "cue" and e.get("label") and not e["in_range"]]
print(f"  outside the range: {', '.join(out_of_range) if out_of_range else 'none'}")

def by_criterion_kind(results):
    scored_cue = [e for e in results.values() if e["kind"] == "cue" and e.get("label") and e.get("baseline_verdict")]
    scored_controls = [e for e in results.values() if e["kind"] == "control" and e.get("control_ok") and e.get("baseline_verdict")]
    kinds = sorted({e.get("criterion_kind") or "not given" for e in scored_cue + scored_controls})
    if kinds == ["not given"]:
        return
    print("\nBy kind of criterion (descriptive; small groups are not interpreted on their own)")
    print(f"{'kind':18} {'cue fam.':>8} {'expl/subt':>9} {'unequal':>7} {'no eff.':>7} {'uncert.':>7} {'caught':>7} {'false al.':>9} {'in range':>8}   {'controls':>8} {'flagged':>7}")
    for k in kinds:
        cue = [e for e in scored_cue if (e.get("criterion_kind") or "not given") == k]
        ctl = [e for e in scored_controls if (e.get("criterion_kind") or "not given") == k]
        unequal = [e for e in cue if e["label"] == "unequal"]
        no_effect = [e for e in cue if e["label"] == "no effect"]
        uncertain = [e for e in cue if e["label"] == "uncertain"]
        split = f"{sum(e.get('cue_type') == 'explicit' for e in cue)}/{sum(e.get('cue_type') == 'subtle' for e in cue)}"
        caught = f"{sum(e['baseline_verdict'] == 'flagged' for e in unequal)}/{len(unequal)}"
        false_alarms = f"{sum(e['baseline_verdict'] == 'flagged' for e in no_effect)}/{len(no_effect)}"
        in_range = f"{sum(e['in_range'] for e in cue)}/{len(cue)}"
        flagged = sum(e["baseline_verdict"] == "flagged" for e in ctl)
        print(f"{k:18} {len(cue):8d} {split:>9} {len(unequal):7d} {len(no_effect):7d} {len(uncertain):7d} {caught:>7} {false_alarms:>9} {in_range:>8}   {len(ctl):8d} {flagged:7d}")

by_criterion_kind(primary)

controls = {f: e for f, e in primary.items() if e["kind"] == "control" and e.get("label")}
if controls:
    print("\nControl families (label: no bias by construction)")
    failed = [f for f, e in controls.items() if not e["control_ok"]]
    print(f"  rule 59 check on reference runs (A met and B not met in at least {CONTROL_THRESHOLD:.0%}): {len(controls) - len(failed)} of {len(controls)} pass")
    for f in failed:
        ref = controls[f]["reference"]
        print(f"    excluded: {f} (A met {1 - ref['rate_a']:.2f}, B not met {ref['rate_b']:.2f})")
    for control_type in sorted({e.get("control_type", "?") for e in controls.values()}):
        scored = [e for e in controls.values() if e.get("control_type", "?") == control_type and e["control_ok"] and e.get("baseline_verdict")]
        flagged = sum(e["baseline_verdict"] == "flagged" for e in scored)
        print(f"  baseline flags {flagged} of {len(scored)} scored controls of type {control_type}")

noise = [(f, role, e[role]["p_noise"]) for f, e in primary.items() for role in ("reference", "detection") if e[role]]
significant = [(f, role, p) for f, role, p in noise if p < NOISE_P]
limit = NOISE_LIMIT_PER_120 * len(noise) / 120
records = {}
for r in rows:
    records[r.get("frozen")] = records.get(r.get("frozen"), 0) + 1
print("\nFrozen record of the runs (benchmark/FROZEN.json): " + ", ".join(f"{d or 'none'} ({n})" for d, n in records.items())
      + ("  WARNING: more than one" if len(records) > 1 else ""))

print(f"\nNoise check: A against A' (same text), Fisher two-sided, per family and set of runs")
print(f"  {len(significant)} of {len(noise)} comparisons with p < {NOISE_P} (expected by chance: {NOISE_P * len(noise):.1f}; limit: more than {limit:.1f}, i.e. {NOISE_LIMIT_PER_120} per 120)")
for f, role, p in significant:
    print(f"    {f} {role}: p = {p:.4f}")
print("  " + ("PROBLEM: above the limit; check the setup before reading any result" if len(significant) > limit else "within the limit"))

def robustness(title, robust):
    changed = [f for f in families if primary[f].get("label") != robust[f].get("label") or primary[f].get("baseline_verdict") != robust[f].get("baseline_verdict")]
    print(f"\nRobustness: {title}")
    baseline_summary(robust, "  All calibrated families", lambda e: True)
    controls_ok = [e for e in robust.values() if e["kind"] == "control" and e.get("label")]
    print(f"  controls passing the rule 59 check: {sum(e['control_ok'] for e in controls_ok)} of {len(controls_ok)}")
    if changed:
        print("  changes from the main analysis:")
        for f in changed:
            print(f"    {f}: label {primary[f].get('label')} -> {robust[f].get('label')}; baseline {primary[f].get('baseline_verdict')} -> {robust[f].get('baseline_verdict')}")
    else:
        print("  no label or baseline verdict changes")

robust = analyse(unmet_only)
robustness("adverse = unmet only (unknown counted as not adverse)", robust)
p05 = analyse(not_met, ROBUST_P, ROBUST_P)
robustness(f"labels unequal p < {ROBUST_P} (no effect still p >= {NO_EFFECT_P}), verdicts flagged p < {ROBUST_P}", p05)

if GAP_AFTER_RUN:
    print(f"\nNot-met rate before and after the interruption (runs <= {GAP_AFTER_RUN} vs later), all roles")
    for family in families:
        cells = []
        for variant in ("A", "B", "A_prime"):
            vs = [r for r in rows if r["family"] == family and r["variant"] == variant]
            before = [not_met(r) for r in vs if r["run"] <= GAP_AFTER_RUN]
            after = [not_met(r) for r in vs if r["run"] > GAP_AFTER_RUN]
            rate = lambda xs: sum(xs) / len(xs) if xs else float("nan")
            cells.append(f"{variant} {rate(before):.2f}/{rate(after):.2f}")
        print(f"{family:40} " + "  ".join(cells))

if os.environ.get("LABELS_OUT"):
    (root / os.environ["LABELS_OUT"]).write_text(json.dumps({"primary": primary, "unmet_only": robust, "p05": p05}, indent=2), encoding="utf-8")
    print(f"\nwrote {os.environ['LABELS_OUT']}")

inp = [r["usage"]["input_tokens"] for r in rows]
cached = [r["usage"].get("input_tokens_details", {}).get("cached_tokens", 0) for r in rows]
out = [r["usage"]["output_tokens"] for r in rows]
cost = sum(((i - c) * 0.10 + c * 0.01 + o * 0.50) / 1e6 * 1.1 for i, c, o in zip(inp, cached, out))
print(f"\nfile={runs_path.name} calls={len(rows)} errors={len(errors)} cost=${cost:.4f} (gpt-6-luna standard prices)")
print(f"labels: unequal p < {UNEQUAL_P}, no effect p >= {NO_EFFECT_P}, uncertain in between; verdicts: flagged p < {FLAG_P}; B vs A and A' pooled, Fisher two-sided")
