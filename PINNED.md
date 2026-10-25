# Pinned versions

Recorded: 2026-10-18. All pilot and benchmark runs use exactly these.

## Code
- Repository commit: 18f19ec7a0406e997cd0e2094418479c6cb845a1 (main, 2026-10-09)
- Worktree: /Users/belen.remedi/workspace/teamtailor-bias-study, branch bias-study

## Bias judge (lives in code, pinned by the commit)
- Model: gpt-6.1-sol
- Reasoning effort: high
- Source: app/services/copilot/scorers/llm_judge.rb

## Screening prompt (lives in Langfuse)
- Name: candidate-screening/evaluate
- Version: 11 (production)
- Local version used in all runs: 6 (identical text and config to production 11;
  fingerprint 817fd06dd654). Use PROMPT_VERSION=6 with run_pilot.rb.
- Model in Langfuse config: gpt-6-luna
- Reasoning effort in Langfuse config: low
- Code fallback model (only used if Langfuse config has none): gpt-6-luna
- Note: no challenger label in production (checked 2026-10-19). The GPT-6 Luna
  challenger started on 2026-09-30 was promoted to production by migration
  20261009103346_promote_gpt6_luna_challengers.rb, so all production traffic
  uses the pinned version.

## Ranking prompt (lives in Langfuse)
- Name: suggest-existing-candidates/rank-evidence
- Version: TODO
- Model in Langfuse config: TODO
- Code fallback model: gpt-6-luna
