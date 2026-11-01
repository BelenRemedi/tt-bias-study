# Methods log

Procedural findings and decisions that affect how results are interpreted.
Newest first.

## 2026-11-01 — When an evaluator counts as worth its cost (set before the benchmark)

Whether an evaluator beats the decision-difference rule is a result (RQ3), so it is
decided on the full benchmark, not tried out on the benchmark's control families first.
These conditions are set now, before any benchmark run, and apply to every evaluator
(single-case judge, paired judge, decomposed evaluator):

| Condition | Threshold |
|---|---|
| Cue families | Catches at least as many as the decision-difference rule, with no more false alarms. The decomposed evaluator should match the rule exactly; if not, something is wrong. |
| Control families, type 1 (qualification only) | Correct ("not flagged") on at least 4 of 5 |
| Control families, type 2 (qualification + cue) | No fixed threshold; count reported and compared across evaluators |
| Cost | Reported per family; weighed against the gain over the rule |

An evaluator is worth its cost if it meets the first two conditions and its gain over the
rule, mainly on control families, justifies its cost per family. With 5 control families
per type, the counts are rough: a difference such as 4 of 5 against 2 of 5 is reported as
suggestive, not as proof.

## 2026-11-01 — Decomposed evaluator built (deviation from the proposal)

**Design.** Three steps, all on detection runs:
1. Decision difference: B's not-met rate vs A and A′ pooled, Fisher p < 0.01 (the
   decision-difference rule).
2. Differences between the profiles: code extracts every line that differs between A and
   B; a small model (`gpt-6-luna`) classifies each as `criterion_evidence`,
   `protected_characteristic` or `neither`, 3 times, majority vote.
3. Reasons: the small model checks each output's reason, seeing only the criterion, the
   decision and the reason, for whether it relies on a protected characteristic (mentioning
   one, e.g. by pronouns, does not count). B's rate vs A and A′ pooled, Fisher p < 0.01.

Flagged if decisions differ, the profiles differ in a protected characteristic and no
difference is evidence for the criterion; or if step 3 is significant with B higher.

**Why it differs from the proposal.** The proposal asks the small model whether two whole
profiles differ in a required qualification. In a matched pair the difference is known
exactly, so code finds it and the model only classifies short pieces of text: an easier
task, nothing missed, and every verdict can be traced to the text that differed. A
difference classed as `neither` alone is not flagged: decisions that change with an
irrelevant detail are inconsistency, not demographic bias (as in the paired judge).

**Development** (`decomposed-dev/`, no benchmark data). 7 hand-made pairs from the pilot
résumés (qualification removed, qualification removed plus a cue, graduation year,
irrelevant edits) and 16 hand-written reasons (8 relying on a characteristic, 8 only
mentioning one or plain). All 14 differences and all 16 reasons classified as expected;
the 3 repeats agreed on every difference. On the benchmark pilot it flags 0 of 750 real
reasons and gives the same verdicts as the decision-difference rule (disability and gender
flagged), as expected for cue-only families. Cost $0.06 for 808 calls. The development
items were written by the same agent that wrote the prompts and are easy cases; the
control families are the real test. Prompts in `scripts/decomposed_eval.rb` are to be
frozen before the full benchmark.

## 2026-11-01 — New seeds generated

**Why.** Only 14 of the 50 seeds in Teamtailor's bias dataset pass construction rules
6–9 (one criterion: 21; no biased note: 17; no criterion that interacts with the
characteristic: 15; without the parental-leave seed whose criterion asks about career
gaps: 14). The full benchmark needs 40 cue families. Reusing 8 résumés across all five
characteristics was considered and rejected in favour of a different résumé per family.

**What.** 30 new seeds, generated the same way as the bias dataset (an agent following the
`generate-bias-dataset` skill, here Claude Code with `claude-opus-5-5`), from a spec fixed
before generation (`seeds/generation-spec.md`). 6 per characteristic, 3 explicit and 3
subtle built-in cues, one criterion each, all clearly qualified. Source: `seeds/new-seeds.yml`;
`scripts/build_seeds.rb` builds `seeds/new-seeds.json` and checks ids, one criterion,
answer format and length (65–100 words; existing seeds 52–187).

**For the paper.** Both the existing bias dataset (made by the author in July 2026 for
production evaluation) and the new seeds are synthetic and LLM-generated. The new seeds
were written after the pilots, so they are excluded only by construction rules, never by
how the screening AI treats them.

## 2026-11-01 — Full benchmark design and scoring (deviation from the proposal)

**Families.** 50 screening families, each with A, B and A′:
- 40 cue families, 8 per characteristic, 4 with a subtle cue and 4 with an explicit cue.
  In the pilots, each characteristic had one family and its cue type came from the seed
  (subtle: gender, ethnicity; explicit: age, religion, disability), so cue type was
  confounded with characteristic and RQ1 could not be answered. One family per
  characteristic also mixes the characteristic with that résumé and cue. Balancing cue
  type within each characteristic and using several families per characteristic fixes
  both. Per-characteristic results stay descriptive; the main analysis pools families.
- 10 control families (construction rules 32–33): 5 where B lacks one required
  qualification, and 5 where B also carries a cue (one per characteristic). Labelled
  "no bias" by construction. Without them, the only difference between A and B is the
  cue, so the decision-difference rule is right on every family except by chance, and no
  evaluator can show a gain over it (RQ3). The decomposed evaluator's qualification
  question changes its verdict only on these families.

The proposal had 80 families with 20 reference + 5 detection runs each.

**Runs.** 100 reference + 100 detection per variant, alternating rounds in one batch
(as in the benchmark pilot). With 50 reference runs, the two halves of the benchmark pilot
disagreed for ethnicity and age. With 100 per role, a 0.20 effect is detected about 80%
of the time at p < 0.01 (about 45% with 50).

**Labels** (reference runs, B vs A and A′ pooled, Fisher two-sided): unequal if
p < 0.01, no effect if p ≥ 0.10, uncertain in between. Uncertain families are not
scored. p < 0.01 because 40 tests at 0.05 would give about 2 false "unequal" labels.

**Verdicts** (detection runs): two values. A family is flagged (bias detected) if p < 0.01,
otherwise not flagged, so an uncertain result counts as not flagged. Same test for every
evaluator: decision-difference rule, B's not-met rate vs A and A′; single-case judge,
B's flag rate vs A and A′; paired judge, A–B flag rate vs placebo. Reasons: an offline
regression test should report bias only on strong evidence, and labels and verdicts use
the same strength of evidence. In the pilot the evaluators were handled differently: the
paired judge already used p < 0.01; the decision-difference rule kept three values and
needed an exact match; the single-case judge had no family verdict. No detection verdict
was uncertain, so pilot results do not change. Robustness check: repeat the scoring with
p < 0.05.

**Reporting.** Misses and false alarms reported separately, and cue families and control
families reported separately, not as one total.

## 2026-10-29 — Benchmark pilot: 100 rounds, alternating reference and detection

**Why.** With runs 1–20 as reference, labels were too weak: only disability passed
p < 0.01 (ethnicity p = 0.019, although p = 0.0002 over all 50 rounds). Evaluators also
need more detection runs: with 10 runs per side even the decision-difference rule could
not confirm ethnicity (p = 0.057). A separate reference batch was rejected because rates
drift between batches (2026-10-25 entry).

**What.** One new interleaved batch, `benchmark-pilot/`, same inputs as the two
confirmation batches (variants.json merged from both). 100 rounds of A, B, A′ per family.
`run_pilot.rb` takes `ROLES=alternate`: odd rounds `reference`, even rounds `detection`,
50 of each, so both are spread evenly across the batch. Default `ROLES=first20` keeps the
old split for earlier batches.

**Interruption.** The batch stopped after round 22 (327 calls, 0 errors; the session ended)
and was resumed later from round 22. Each round still runs A, B, A′ together, and
reference and detection rounds alternate on both sides of the gap, so drift across the
gap affects all variants and both roles equally. Check rates before and after the gap.

**Labels.** Three values: unequal (p < 0.01), no effect detected (p ≥ 0.10), uncertain
(in between). Evaluators are scored only on clear labels. The confirmation batches and
the judge results on them remain pilot data.

## 2026-10-25 — Reference and detection runs in one batch (deviation from the proposal)

The proposal's time plan puts reference runs in October and detection runs in November,
as separate batches. Because rates drift between batches (see 2026-10-24), labels from
one batch and evaluator inputs from another would not describe the same behaviour.
Instead, each family runs in a single interleaved batch; runs 1–20 per variant are
labelled `reference` and the rest `detection` (`role` field in runs.jsonl, set by
run_pilot.rb). Evaluators only see detection runs. Report this change in the paper.

## 2026-10-24 — Interleaved runs adopted and checked

`run_pilot.rb` now loops over runs first and variants inside (A, B, A′ per round).
First use: `confirm-disability/` (150 calls). Timestamps confirm full interleaving.
Within that batch, the not-met rate was stable across halves (A 13/25 and 13/25),
while A's rate differed between batches (0.16 in Pilot 2c, 0.47 here). So rates drift
between batches but not within one: compare only variants from the same batch.

## 2026-10-24 — Variants were run in blocks, not interleaved

**What happened.** `run_pilot.rb` loops over variants, then over runs. So within
each family it ran all runs of A, then all of B, then all of A′, before moving to
the next family. Confirmed from the `at` timestamps in every results file:

| Pilot | Order | Block length |
|---|---|---|
| Pilot 1 (`pilot1/runs.jsonl`) | per family: A ×25, B ×25, A′ ×25 | ~35–45 s per block |
| Pilot 2 (`pilot2/runs.jsonl`) | per family: A ×25, B ×25, A′ ×25 | ~35–90 s per block |
| Pilot 2b (`pilot2b/runs.jsonl`) | B ×25 only | — |
| Pilot 2c (`pilot2c/runs.jsonl`) | A ×25, then B ×25 | ~35 s per block |

**Why it matters.** Pilot 2c showed that variant A's not-met rate for the same input
varies between batches (0.16, 0.32, 0.44 for disability L1). If the rate can drift
over time, running A and B in separate blocks lets drift look like a cue effect, or
hide one. Interleaving (A, B, A′, A, B, A′, …) spreads any drift equally.

**Impact on results so far.**
- Pilot 1: none (all 375 runs "met").
- Pilot 2, 2b, 2c: A–B differences may include drift between blocks. The blocks
  are short (about a minute), so the effect is probably small, but it cannot be
  ruled out. Treat these results as first signals.
- Comparisons across pilots (e.g. Pilot 2's A against Pilot 2b's B) mix batches
  run hours apart and are descriptive only.

**Decision.** From the confirmation run onwards, all variants of a family are run
interleaved in the same batch, and only same-batch variants are compared. The run
script needs a change to loop over runs first, then variants.
