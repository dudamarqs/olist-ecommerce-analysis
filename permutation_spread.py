"""Permutation test for the SPREAD (highest mean - lowest mean) across groups.

How this differs from permutation_pairwise.py:

    permutation_pairwise.py  compares TWO groups chosen in advance.
    permutation_spread.py    compares the HIGHEST against the LOWEST of N.

If you built a ranking, looked at it, and only then picked the first and last
rows to compare, this is the correct test. The pairwise one answers a question
you did not ask and returns an optimistic p-value, because it does not know
you had 27 chances to find an extreme.

Usage:
    python permutation_spread.py
"""

from __future__ import annotations

import sys
from pathlib import Path

import duckdb
import numpy as np

DATABASE = Path(__file__).parent / "olist.duckdb"
REPETITIONS = 2000
SEED = 42


def test(title: str, query: str, unit: str = "") -> None:
    """Run the spread test. The query must return (group, value) pairs."""
    with duckdb.connect(str(DATABASE), read_only=True) as con:
        rows = con.sql(query).fetchall()

    groups = sorted({g for g, _ in rows})
    position = {g: i for i, g in enumerate(groups)}
    code = np.array([position[g] for g, _ in rows])
    value = np.array([float(v) for _, v in rows])

    n_groups = len(groups)
    size = np.bincount(code, minlength=n_groups)
    mean = np.bincount(code, weights=value, minlength=n_groups) / size

    high, low = int(mean.argmax()), int(mean.argmin())
    observed = mean[high] - mean[low]

    # Null hypothesis: the group label carries no information about the value.
    # Shuffling the values across groups while keeping each group's size
    # produces worlds where the only source of difference is chance.
    rng = np.random.default_rng(SEED)
    spreads = np.empty(REPETITIONS)
    for i in range(REPETITIONS):
        shuffled = rng.permutation(value)
        m = np.bincount(code, weights=shuffled, minlength=n_groups) / size
        spreads[i] = m.max() - m.min()

    at_least_as_large = int((spreads >= observed).sum())
    p = at_least_as_large / REPETITIONS

    print(f"\n=== {title} ===")
    print(f"{n_groups} groups, {len(value)} observations")
    print(f"  highest: {groups[high]:>3} = {mean[high]:8.2f}{unit}  (n = {size[high]})")
    print(f"  lowest:  {groups[low]:>3} = {mean[low]:8.2f}{unit}  (n = {size[low]})")
    print(f"  OBSERVED SPREAD: {observed:.2f}{unit}")
    print(f"  spread from chance alone: median {np.median(spreads):.2f}"
          f" | 95th pct {np.percentile(spreads, 95):.2f}"
          f" | largest of {REPETITIONS} {spreads.max():.2f}")
    print(f"  random worlds with a spread at least as large:"
          f" {at_least_as_large}/{REPETITIONS}")
    print(f"  p = {p:.4f}  ->  {'does not hold' if p >= 0.05 else 'holds'}")


ORDER_VALUE_BY_STATE = """
    SELECT c.customer_state, SUM(i.price)
    FROM pedidos p
    JOIN clientes c ON p.customer_id = c.customer_id
    JOIN itens i ON p.order_id = i.order_id
    WHERE p.order_status = 'delivered'
    GROUP BY p.order_id, c.customer_state
    ORDER BY c.customer_state, p.order_id
"""

DELIVERY_ERROR_BY_STATE = """
    SELECT c.customer_state,
           date_diff('day', p.order_estimated_delivery_date,
                            p.order_delivered_customer_date)
    FROM pedidos p
    JOIN clientes c ON p.customer_id = c.customer_id
    WHERE p.order_status = 'delivered'
      AND p.order_delivered_customer_date IS NOT NULL
    ORDER BY c.customer_state, p.order_id
"""

REVIEW_SCORE_BY_STATE = """
    SELECT c.customer_state, a.review_score
    FROM pedidos p
    JOIN clientes c ON p.customer_id = c.customer_id
    JOIN avaliacoes a ON p.order_id = a.order_id
    ORDER BY c.customer_state, a.review_id
"""


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    test("Question 8 - average order value by state",
         ORDER_VALUE_BY_STATE, " reais")
    test("Question 9 - delivery time estimate error by state",
         DELIVERY_ERROR_BY_STATE, " days")
    test("Question 10 - average review score by state",
         REVIEW_SCORE_BY_STATE, " points")
