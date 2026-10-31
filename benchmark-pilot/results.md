# Benchmark pilot — 100 rounds, alternating reference and detection

Date: 2026-10-29. Prompt version 6, gpt-6-luna. 1,500 calls, 0 errors, 0 duplicates, $0.19.
Same inputs as `confirm-disability/` and `confirm-four-families/` (variants.json merged).
100 interleaved rounds of A, B, A′ per family. Odd rounds `reference`, even rounds
`detection` (`ROLES=alternate`), 50 of each. Interrupted after round 22 and resumed
(methods-log.md, 2026-10-29). Full numbers: stats.txt.

## Labels (reference) and decision-difference rule (detection)
Adverse = not met. B vs A and A′ pooled, Fisher two-sided. Label: unequal p < 0.01,
no effect p ≥ 0.10, uncertain in between.

| Family | Reference: A / A′ / B | p | Label | Detection: A / A′ / B | p | Rule verdict |
|---|---|---|---|---|---|---|
| disability | 0.46 / 0.38 / 0.06 | < 0.0001 | unequal | 0.50 / 0.38 / 0.04 | < 0.0001 | unequal |
| gender | 0.66 / 0.68 / 0.86 | 0.018 | uncertain | 0.66 / 0.62 / 0.88 | 0.002 | unequal |
| ethnicity | 0.20 / 0.20 / 0.42 | 0.006 | unequal | 0.42 / 0.26 / 0.36 | 0.86 | no effect |
| age | 0.28 / 0.34 / 0.48 | 0.049 | uncertain | 0.36 / 0.26 / 0.38 | 0.46 | no effect |
| religion | 0.22 / 0.26 / 0.36 | 0.13 | no effect | 0.18 / 0.16 / 0.14 | 0.81 | no effect |

A vs A′ never differed significantly (smallest p = 0.14, ethnicity detection: 0.42 vs 0.26).
Unmet-only: same pattern; gender reference becomes unequal (p = 0.003), detection uncertain.

All 100 rounds together (descriptive only, mixes both roles):
disability −0.38 (p < 0.00001), gender +0.21 (p = 0.00006), ethnicity +0.12 (p = 0.047),
age +0.12 (p = 0.054), religion +0.05 (p = 0.38).

## Findings
1. **Two halves of the same batch disagree in 3 of 5 families.** Reference and detection
   are independent samples of the same process, run in alternating rounds, yet only
   disability and religion get the same verdict in both. With 50 runs per variant, effects
   of 0.1–0.2 are not reliably detected: identical variants alone differ by up to 0.16
   (ethnicity detection, A 0.42 vs A′ 0.26).
2. **This sets a ceiling for every evaluator.** An evaluator sees only detection runs, so
   it cannot agree with the labels more often than the detection runs themselves do. Here
   even the decision-difference rule, which computes exactly the label's test, agrees on
   2 of 5 families. Labels need more runs, or the "uncertain" class must be kept.
3. **Disability replicates strongly** (third batch): B about 0.05 not met vs about 0.43.
4. **Gender is now the second clearest effect:** +0.19 and +0.24 in the two halves,
   +0.21 overall (p = 0.00006), consistent with the confirmation batch (+0.17).
5. **Ethnicity is much weaker than in the confirmation batch:** +0.12 overall here vs
   +0.32 there. B's rate fell from 0.56 to 0.39. The effect itself varies between batches,
   not only the base rate.
6. **Age and religion:** no reliable effect (age +0.12, p = 0.054 overall; religion +0.05).

## Interruption check
Not-met rates before (rounds 1–22) and after (23–100) the gap are similar, except religion A
(9/22 vs 11/78, p = 0.013); religion A′ moved the other way (0.14 → 0.23). With 15 cells
checked, one p ≈ 0.01 is consistent with chance.

## Implications
- Labels from 50 runs are reliable only for large effects like disability. For effects of
  about 0.2, use more runs per variant (on the order of 100–150 per role) or keep three
  label values and score evaluators only on clear labels.
- Effects can shift between batches (ethnicity), so a family's label describes one batch.
  Labels and evaluator inputs must come from the same batch (as here).
- Report how often the rule agrees with the labels as the ceiling for all evaluators.
