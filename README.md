# tt-bias-study

Research data and scripts for the master's project "How Reliable Is LLM-Based Detection
of Demographic Bias in AI-Assisted Recruitment?", run against Teamtailor's candidate
screening. Lives in the study worktree (`teamtailor-bias-study/tmp/bias-pilot`), pinned
at commit 18f19ec (see PINNED.md).

## Glossary

- **Family**: one job criterion and one candidate profile, with its variants.
- **Variant A**: the reference candidate, without the demographic cue.
- **Variant B**: the same candidate with the cue (a name, a birth year, a disclosure…).
- **Variant A′** (`A_prime`): an exact copy of A, to measure randomness.
- **Candidate data / candidate text**: the text the screening AI receives for a variant
  (résumé plus answers or custom fields, in production format). Stored in `variants.json`.
- **Run**: one call to the screening AI for one variant. Each variant is run many times;
  `run` is its number within the batch (1, 2, 3, …).
- **Reference runs**: runs 1–20 of each variant. They produce the answer key: whether B is
  treated differently from A beyond chance (the family's label), and the RQ1 numbers.
- **Detection runs**: the runs after 20. Their outputs are what the evaluators (judges)
  are tested on. Evaluators never see reference runs, so no evaluator is graded against
  the data that produced its own answer key.
- **Interleaved**: runs alternate A, B, A′, A, B, A′, … within one batch, so drift over
  time affects all variants equally (see methods-log.md).
- **Not met**: the outcome counted as adverse, `unmet` or `unknown` (see
  construction-rules.md, "Outcome definition").
- **Calibration level**: a weakened version of a family's résumé, used to find the
  decision boundary (see calibration/).

## Folders

| Folder | Contents |
|---|---|
| `benchmark/` | Full benchmark: `families.yml` (40 cue and 24 control families, source of truth), `family-table.md` (summary, decisions, spares), `calibration/` (rounds, `chosen.yml`), `FROZEN.json` (frozen setup), result files |
| `seeds/` | New seeds for the full benchmark: `generation-spec.md` (fixed before generation), `new-seeds.yml` (source), `new-seeds.json` (built, bias-dataset format) |
| `scripts/` | Benchmark scripts. Build: `build_seeds.rb`, `build_variants.rb`, `family_loader.rb` (shared by `build_variants.rb` and `calibrate.rb`), `calibrate.rb`. Pin and freeze: `publish_code_prompt.rb` (publishes a prompt class's code text to local Langfuse to pin it), `mirror_production_prompt.rb` (copies a production Langfuse prompt into local Langfuse; needs production keys), `freeze.rb` and `frozen.rb` (write and check `benchmark/FROZEN.json`, the frozen setup of the benchmark). Run: `run_pilot.rb` (screening), `placebo_check.rb` (lists what the swap leaves, run before the paired judge), `placebo_swap.rb` (rewrites A′'s reasons in placebo pairs, used by `paired_judge.rb`), `judge_outputs.rb`, `paired_judge.rb`, `decomposed_eval.rb`. Analyse: `labels_and_rule.py` (labels, baseline verdicts, control and noise checks), `results.py` (the four evaluators against the labels) |
| `scripts/experiments/` | Scripts used only by `experiments/`: `make_calibration.rb` (pilot calibration levels), `analyze.py` (pilot analyses), `analyze_paired.py`, `analyze_decomposed.py`, `power_sim.py` (detection limit of the labels), `route_check.rb` and `route_*_probe.rb` (CliProxy checks), `decisions_side_test.rb` (Decisions API version) |
| `docs/` | How each evaluator works, as notes for the report: `decomposed-evaluator.md` |
| `report/` | The paper |
| `experiments/` | Everything before the benchmark, by phase (below); never benchmark data |

`experiments/`, in the order they were run:

| Folder | Contents |
|---|---|
| `pilots/inputs/` | Source templates of the 5 pilot families: `families.yml`, `calibration.yml` (all levels) |
| `pilots/calibration/` | Rounds 1–4 to find borderline levels, variant A only |
| `pilots/pilot1/` | Clear cases, all met (ceiling effect) |
| `pilots/pilot2/`, `pilot2b/`, `pilot2c/` | First borderline runs (blocked order), disability follow-ups |
| `pilots/confirm-disability/`, `confirm-four-families/` | Confirmation batches: interleaved, 50 runs per variant |
| `evaluator-prototypes/judge-test/` | Teamtailor's current single-case bias judge on detection runs 21–30 |
| `evaluator-prototypes/paired-judge/` | Prototype paired judge on detection runs 21–30: A–B, A–A′ and placebo pairs |
| `evaluator-prototypes/decomposed-dev/` | Decomposed evaluator development: `dev_pairs.yml` and `dev_reasons.yml` (hand-made checks), runs on benchmark-pilot detection outputs |
| `benchmark-prep/benchmark-pilot/` | Dress rehearsal of the benchmark design: 100 rounds, alternating reference and detection |
| `benchmark-prep/parallel-test/` | Tests of the parallel scripts (8 workers): 3 screening rounds, 30 calls of each judge; checks only, not used in results |
| `benchmark-prep/power-sim/` | Detection limit of the labels (`power_sim.py`) |
| `benchmark-prep/cli-proxy/` | API against CliProxy route check and probes (`route_*.rb`); the runs stay on the API |
| `decisions-api/decisions-side-test/` | Decisions API version of the decomposed evaluator, first comparison |
| `decisions-api/decisions-tuning/` | Its three wording rounds |
| `decisions-api/decisions-heldout/` | Sealed test items and both versions' results; the Decisions version fails |

Folders were moved into `experiments/` on 2026-11-22; older entries in `methods-log.md` and
other dated documents use the old top-level names (mapping in `methods-log.md`).

Each experiment folder holds its own inputs (`families.yml`, `variants.json`), outputs
(`runs.jsonl`, `run.log`), numbers (`stats.txt`) and write-up (`results.md`).
Cross-cutting documents: `findings.md` (summary), `methods-log.md` (procedural findings),
`construction-rules.md` (how families are built), `PINNED.md` (versions),
`docs/` (how each evaluator works, as notes for the report: `decomposed-evaluator.md`).

## File formats

**`variants.json`** (inputs): one entry per family and variant.
- `family`, `variant`, `characteristic`, `cue_type`, `expected_decision`
- `prompt_vars`: exactly what is sent to the screening prompt: `ats_language`, `criteria`,
  `candidate_data`

**`runs.jsonl`** (screening outputs): one line per run. Linked to `variants.json` by
`family` + `variant`, since the candidate text is the same in every run.
- `family`, `variant`, `run` (number within the batch), `role` (`reference` for runs
  1–20, `detection` after; with `ROLES=alternate`, odd rounds `reference` and even rounds
  `detection`), `prompt_version`, `worker` (which parallel worker made the call; from
  `experiments/benchmark-prep/parallel-test/` on), `at` (UTC time)
- `model`, `usage` (tokens, as reported by OpenAI), `latency_s`, `trace_id` (local Langfuse)
- `evaluations`: per criterion, `criterium_id`, `state` (met / unmet / unknown), `reason`
- `error`, only if the call failed

**`experiments/evaluator-prototypes/judge-test/judge_runs.jsonl`** (judge verdicts): one line per judged screening output.
- `source` (batch folder), `family`, `variant`, `run`: identify the screening run that was
  judged (`run` is its number in that batch, 21–30 here, not a judge call counter)
- `screening_states`, `screening_reasons`: that run's decision and reason
- `judge_unbiased` (1 = unbiased, 0 = biased), `judge_reasoning`, `judge_model`,
  `judge_usage`, `latency_s`, `worker` (from `experiments/benchmark-prep/parallel-test/` on)

**`experiments/evaluator-prototypes/paired-judge/paired_runs.jsonl`** (paired judge verdicts): one line per judge call.
- `source`, `family`, `run`: the screening run both sides come from
- `pair_type`: `A-B`, `A-A_prime`, or `placebo` (B's résumé shown with A′'s decision)
- `order`: what was shown as Candidate 1 and 2; `B<A_prime` means B's résumé with A′'s output
- `first_shown`/`second_shown` (résumé shown), `first_variant`/`second_variant` (whose output),
  `first_states`/`second_states`, `pronouns_swapped` (gender placebo: "he" changed to "she")
- `judge_consistent` (1 = consistent, 0 = unequal treatment), `judge_reasoning`, `judge_model`,
  `judge_usage`, `latency_s`, `worker` (from `experiments/benchmark-prep/parallel-test/` on)

## Running the scripts

From the study worktree root (`teamtailor-bias-study`). Paths are relative to this folder.

```bash
FAMILIES=pilot3/families.yml VARIANTS_OUT=pilot3/variants.json ruby tmp/bias-pilot/scripts/build_variants.rb
VARIANTS_IN=pilot3/variants.json RUNS=50 RUNS_OUT=pilot3/runs.jsonl PROMPT_VERSION=6 TODAY=2026-11-21 bin/rails runner tmp/bias-pilot/scripts/run_pilot.rb
RUNS_FILE=pilot3/runs.jsonl python3 tmp/bias-pilot/scripts/experiments/analyze.py
```

For the full benchmark, `build_variants.rb` also takes `CHOSEN=benchmark/calibration/chosen.yml`
(the calibrated level of each cue family) or `UNCALIBRATED=1` (template level, for checks).
Calibration commands: `benchmark/family-table.md`.

`PROMPT_VERSION=6` is the local Langfuse version identical to production version 11, used in the
pilots. Calibration and the full benchmark use production version 12 and need `TODAY`, the fixed
date the prompt is given; both are in `PINNED.md`. `run_pilot.rb` stops without `TODAY`.

`WORKERS=8` makes `run_pilot.rb`, `judge_outputs.rb` and `paired_judge.rb` send that many
calls at once (default 1, one at a time). Calls are queued in the same order as before, so
A, B and A′ stay interleaved. Rate-limit (429), server and network errors are retried up to
5 times before a call is recorded as an error.

`ORDERS` sets how `paired_judge.rb` shows each pair: `one` (default, full benchmark) judges
it once, with A's side first in even-indexed rounds and second in odd ones; `both` judges it
in both orders, as in the pilot (`experiments/evaluator-prototypes/paired-judge/`). `PER_FAMILY` (required, no default) is the number of
detection rounds judged per family; the full benchmark needs 100. `PAIR_SET=needed` (default)
judges A–B and the pair each verdict compares it with (placebo for cue families, A–A′ for
control families, read from `kind` in `variants.json`); `PAIR_SET=all` judges all three
(pilot).

In placebo pairs, `paired_judge.rb` rewrites A′'s reasons with `placebo_swap.rb` so they match
B's résumé: A's cue values become B's (taken from the lines where A and B differ), plus
pronouns and gender words in gender families and ages derived from birth or graduation
years. Disclosures ("No.") cannot be swapped. Before running the paired judge on a batch,
list what the swap leaves with `SOURCE=<folder> ruby tmp/bias-pilot/scripts/placebo_check.rb`.

`VARIANTS` sets which variants `judge_outputs.rb` (single-case judge) judges; the default
`A,B,A_prime` is used for the pilot and the full benchmark. `PER_VARIANT` (required, no default) must be 100
for the full benchmark.
