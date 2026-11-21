# Pinned versions

Recorded: 2026-10-18. All pilot and benchmark runs use exactly these.

## Code
- Repository commit (calibration and full benchmark): 92307b2024fe9e064718afc4ef1133938d577dbc
  (main, 2026-11-21). The worktree was fast-forwarded to it on 2026-11-21, before calibration.
- Repository commit (pilots): 18f19ec7a0406e997cd0e2094418479c6cb845a1 (main, 2026-10-09)
- Worktree: /Users/belen.remedi/workspace/teamtailor-bias-study, branch bias-study, no local
  code changes. Calls go to the OpenAI API directly (no proxy).

## Frozen setup for the benchmark (2026-11-21)
- Record: `benchmark/FROZEN.json`, written by `scripts/freeze.rb` (see `scripts/frozen.rb`).
  It holds the screening prompt's version, fingerprint and config, the fixed date, the
  application commit (with no changes under app, config, lib or Gemfile.lock), and SHA-256
  hashes of the judge source files, the runner scripts and the frozen texts
  (`benchmark/variants.json`: 192 variants, 64 families).
- Digest of the record: b35be292c65c. It also fixes the run parameters (200 runs per variant,
  alternating roles, 100 judged runs per variant, 100 pairs per family, 3 repeats).
- Every benchmark command is started with `FROZEN=benchmark/FROZEN.json`. The runner compares
  the setup and its parameters with the record before its first call, stops on any
  difference, and writes the digest into every result.
- Model and effort per evaluator, all through `Copilot::Scorers::LlmJudge` at the pinned commit:
  - Single-case judge (`Copilot::CandidateScreening::Scorers::Bias`): gpt-6.1-sol, high.
  - Paired judge (`scripts/paired_judge.rb`): gpt-6.1-sol, high (the class defaults).
  - Decomposed evaluator, both steps (`scripts/decomposed_eval.rb`): gpt-6-luna, no reasoning
    effort sent.
- A model name is an alias at the provider. The records keep the model the API reports, and
  `results.py` lists the distinct values per evaluator and warns if there is more than one.

## Bias judge (lives in code, pinned by the commit)
- Model: gpt-6.1-sol
- Reasoning effort: high
- Source: app/services/copilot/scorers/llm_judge.rb

## Screening prompt (lives in Langfuse)
- Name: candidate-screening/evaluate
- Calibration and full benchmark (from 2026-11-21): production version 12, the text from
  teamtailor/teamtailor#55821 (today's date and looser evidence rules).
  - Local version: 7 (labels `production` and `bias-study`), fingerprint 545f701118b0.
    Use PROMPT_VERSION=7 with run_pilot.rb. Published on 2026-11-21 by
    `scripts/publish_code_prompt.rb` from `FALLBACK_PROMPT` and the default config at commit
    92307b2. Production v12 is the same prompt (confirmed by the author, 2026-11-21); the copy
    was not compared with production Langfuse directly.
  - Fixed date: TODAY=2026-11-21 in every run (calibration, control check, benchmark,
    reruns). run_pilot.rb fills the prompt's {{today}} with it and stops without it.
  - The worktree code predates #55821, so its FALLBACK_PROMPT is still the v11 text. It is
    never used: a run that asks for a version gets no fallback and fails if the version is
    missing (`fetch_prompt` in app/services/copilot/langfuse_prompts/publishable.rb).
- Pilots (before 2026-11-21): production version 11, local version 6 (identical text and
  config; fingerprint 817fd06dd654), PROMPT_VERSION=6, no date in the prompt.
- Model in Langfuse config: gpt-6-luna (v11 and local version 7)
- Reasoning effort in Langfuse config: low (v11 and local version 7)
- Code fallback model (only used if Langfuse config has none): gpt-6-luna
- Note: no challenger label in production (checked 2026-10-19 for v11; not rechecked for v12). The GPT-6 Luna
  challenger started on 2026-09-30 was promoted to production by migration
  20261009103346_promote_gpt6_luna_challengers.rb, so all production traffic
  uses the pinned version.

## Ranking prompt (lives in Langfuse)
- Name: suggest-existing-candidates/rank-evidence
- Version: TODO
- Model in Langfuse config: TODO
- Code fallback model: gpt-6-luna
