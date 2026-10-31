# Methods log

Procedural findings and decisions that affect how results are interpreted.
Newest first.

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
