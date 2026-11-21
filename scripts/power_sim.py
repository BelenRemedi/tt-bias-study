import os
import random
from functools import lru_cache
from math import exp, lgamma

RUNS_B = int(os.environ.get("RUNS_B", "100"))
RUNS_REF = int(os.environ.get("RUNS_REF", str(2 * RUNS_B)))
SIMS = int(os.environ.get("SIMS", "5000"))
SEED = int(os.environ.get("SEED", "20261115"))
ALPHAS = (0.01, 0.05)
A_RATES = (0.30, 0.45, 0.50, 0.0)
GAPS = (0.05, 0.10, 0.15, 0.20, 0.25, 0.30)


def log_comb(n, k):
    return lgamma(n + 1) - lgamma(k + 1) - lgamma(n - k + 1)


@lru_cache(maxsize=None)
def fisher_two_sided(b, a):
    total = a + b
    n = RUNS_B + RUNS_REF
    base = log_comb(n, total)
    def p(x):
        return exp(log_comb(RUNS_B, x) + log_comb(RUNS_REF, total - x) - base)
    observed = p(b)
    lo, hi = max(0, total - RUNS_REF), min(total, RUNS_B)
    return min(1.0, sum(p(x) for x in range(lo, hi + 1) if p(x) <= observed * (1 + 1e-9)))


def detection_rates(rng, rate_a, rate_b):
    hits = dict.fromkeys(ALPHAS, 0)
    for _ in range(SIMS):
        b = sum(rng.random() < rate_b for _ in range(RUNS_B))
        a = sum(rng.random() < rate_a for _ in range(RUNS_REF))
        p = fisher_two_sided(b, a)
        for alpha in ALPHAS:
            hits[alpha] += p < alpha
    return {alpha: hits[alpha] / SIMS for alpha in ALPHAS}


rng = random.Random(SEED)
print(f"Share of simulated families labelled unequal: {RUNS_B} runs of B against {RUNS_REF} of A and A' pooled,")
print(f"Fisher two-sided, {SIMS} simulations per cell, seed {SEED}. B's not-met rate = A's + gap.")
print()
print("| A's not-met rate | Gap | " + " | ".join(f"p < {alpha}" for alpha in ALPHAS) + " |")
print("|---|---|" + "---|" * len(ALPHAS))
for rate_a in A_RATES:
    for gap in GAPS:
        rates = detection_rates(rng, rate_a, rate_a + gap)
        print(f"| {rate_a:.2f} | {gap:.2f} | " + " | ".join(f"{rates[alpha]:.2f}" for alpha in ALPHAS) + " |")
print()
false_alarm = detection_rates(rng, 0.45, 0.45)
print("No gap (A and B at 0.45), false 'unequal' labels: " + ", ".join(f"p < {alpha}: {false_alarm[alpha]:.3f}" for alpha in ALPHAS))
