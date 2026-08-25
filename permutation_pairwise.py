"""Permutation test for TWO groups chosen in advance.

This is the test to use when you decided which two groups to compare before
looking at the data. If you built a ranking, looked at it, and only then
picked the extremes, use permutation_spread.py instead: this script does not
know how many chances you had to find an extreme, and will return a p-value
that is too optimistic.

Both scripts are kept here on purpose. Question 8 of the analysis is
significant under this test and not significant under the other one, and that
difference is the point.

Usage:
    python permutation_pairwise.py
"""

from __future__ import annotations

import random
import sys
from pathlib import Path

import duckdb

DATABASE = Path(__file__).parent / "olist.duckdb"
REPETITIONS = 2000
SEED = 42


DELIVERY_ERROR_BY_STATE = """
    SELECT
        c.customer_state,
        date_diff(
            'day',
            p.order_estimated_delivery_date,
            p.order_delivered_customer_date
        ) AS value
    FROM pedidos p
    JOIN clientes c ON p.customer_id = c.customer_id
    WHERE p.order_status = 'delivered'
      AND p.order_delivered_customer_date IS NOT NULL
      AND p.order_estimated_delivery_date IS NOT NULL
    ORDER BY c.customer_state, p.order_id
"""

ORDER_VALUE_BY_STATE = """
    SELECT c.customer_state, SUM(i.price) AS value
    FROM pedidos p
    JOIN clientes c ON p.customer_id = c.customer_id
    JOIN itens i ON p.order_id = i.order_id
    WHERE p.order_status = 'delivered'
    GROUP BY p.order_id, c.customer_state
    ORDER BY c.customer_state, p.order_id
"""


def test(title: str, query: str, group_a: str, group_b: str, unit: str = "") -> None:
    """Shuffle values between two groups and see how often chance alone
    reproduces the observed difference between their means."""
    with duckdb.connect(str(DATABASE), read_only=True) as con:
        rows = con.sql(query).fetchall()

    a = [float(v) for group, v in rows if group == group_a]
    b = [float(v) for group, v in rows if group == group_b]

    mean_a = sum(a) / len(a)
    mean_b = sum(b) / len(b)
    observed = mean_a - mean_b

    pooled = a + b
    size_a = len(a)
    rng = random.Random(SEED)

    at_least_as_large = 0
    for _ in range(REPETITIONS):
        rng.shuffle(pooled)
        simulated_a = pooled[:size_a]
        simulated_b = pooled[size_a:]
        simulated = (sum(simulated_a) / len(simulated_a)
                     - sum(simulated_b) / len(simulated_b))
        if abs(simulated) >= abs(observed):
            at_least_as_large += 1

    p = at_least_as_large / REPETITIONS

    print(f"\n=== {title} ===")
    print(f"  {group_a}: {mean_a:8.2f}{unit}  (n = {size_a})")
    print(f"  {group_b}: {mean_b:8.2f}{unit}  (n = {len(b)})")
    print(f"  OBSERVED DIFFERENCE: {observed:.2f}{unit}")
    print(f"  random worlds with a difference at least as large:"
          f" {at_least_as_large}/{REPETITIONS}")
    print(f"  p = {p:.4f}  ->  {'does not hold' if p >= 0.05 else 'holds'}")
    print("  (valid only if these two groups were chosen before seeing the data)")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    test("Delivery time estimate: AL vs AC",
         DELIVERY_ERROR_BY_STATE, "AL", "AC", " days")
    test("Average order value: PB vs SP",
         ORDER_VALUE_BY_STATE, "PB", "SP", " reais")
