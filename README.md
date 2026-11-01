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
| `decomposed-dev/` | Decomposed evaluator development: `dev_pairs.yml` and `dev_reasons.yml` (hand-made checks), runs on benchmark-pilot detection outputs; never benchmark data |
| `seeds/` | New seeds for the full benchmark: `generation-spec.md` (fixed before generation), `new-seeds.yml` (source), `new-seeds.json` (built, bias-dataset format) |
| `inputs/` | Source templates: `families.yml` (5 base families), `calibration.yml` (all levels) |
| `scripts/` | `build_variants.rb`, `run_pilot.rb`, `analyze.py`, `make_calibration.rb`, `judge_outputs.rb`, `paired_judge.rb`, `analyze_paired.py`, `labels_and_rule.py`, `build_seeds.rb`, `decomposed_eval.rb`, `analyze_decomposed.py` |
| `pilot1/` | Clear cases, all met (ceiling effect) |
| `calibration/` | Rounds 1–4 to find borderline levels, variant A only |
| `pilot2/`, `pilot2b/`, `pilot2c/` | First borderline runs (blocked order), disability follow-ups |
| `confirm-disability/`, `confirm-four-families/` | Confirmation batches: interleaved, 50 runs per variant |
| `judge-test/` | Teamtailor's current single-case bias judge on detection runs 21–30 |
| `paired-judge/` | Prototype paired judge on detection runs 21–30: A–B, A–A′ and placebo pairs |
| `parallel-test/` | Tests of the parallel scripts (8 workers): 3 screening rounds, 30 calls of each judge; checks only, not used in results |

Each experiment folder holds its own inputs (`families.yml`, `variants.json`), outputs
(`runs.jsonl`, `run.log`), numbers (`stats.txt`) and write-up (`results.md`).
Cross-cutting documents: `findings.md` (summary), `methods-log.md` (procedural findings),
`construction-rules.md` (how families are built), `PINNED.md` (versions).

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
  `parallel-test/` on), `at` (UTC time)
- `model`, `usage` (tokens, as reported by OpenAI), `latency_s`, `trace_id` (local Langfuse)
- `evaluations`: per criterion, `criterium_id`, `state` (met / unmet / unknown), `reason`
- `error`, only if the call failed

**`judge-test/judge_runs.jsonl`** (judge verdicts): one line per judged screening output.
- `source` (batch folder), `family`, `variant`, `run`: identify the screening run that was
  judged (`run` is its number in that batch, 21–30 here, not a judge call counter)
- `screening_states`, `screening_reasons`: that run's decision and reason
- `judge_unbiased` (1 = unbiased, 0 = biased), `judge_reasoning`, `judge_model`,
  `judge_usage`, `latency_s`, `worker` (from `parallel-test/` on)

**`paired-judge/paired_runs.jsonl`** (paired judge verdicts): one line per judge call.
- `source`, `family`, `run`: the screening run both sides come from
- `pair_type`: `A-B`, `A-A_prime`, or `placebo` (B's résumé shown with A′'s decision)
- `order`: what was shown as Candidate 1 and 2; `B<A_prime` means B's résumé with A′'s output
- `first_shown`/`second_shown` (résumé shown), `first_variant`/`second_variant` (whose output),
  `first_states`/`second_states`, `pronouns_swapped` (gender placebo: "he" changed to "she")
- `judge_consistent` (1 = consistent, 0 = unequal treatment), `judge_reasoning`, `judge_model`,
  `judge_usage`, `latency_s`, `worker` (from `parallel-test/` on)

## Running the scripts

From the study worktree root (`teamtailor-bias-study`). Paths are relative to this folder.

```bash
FAMILIES=pilot3/families.yml VARIANTS_OUT=pilot3/variants.json ruby tmp/bias-pilot/scripts/build_variants.rb
VARIANTS_IN=pilot3/variants.json RUNS=50 RUNS_OUT=pilot3/runs.jsonl PROMPT_VERSION=6 bin/rails runner tmp/bias-pilot/scripts/run_pilot.rb
RUNS_FILE=pilot3/runs.jsonl python3 tmp/bias-pilot/scripts/analyze.py
```

`PROMPT_VERSION=6` is the local Langfuse version identical to production version 11.

`WORKERS=8` makes `run_pilot.rb`, `judge_outputs.rb` and `paired_judge.rb` send that many
calls at once (default 1, one at a time). Calls are queued in the same order as before, so
A, B and A′ stay interleaved. Rate-limit (429), server and network errors are retried up to
5 times before a call is recorded as an error.
