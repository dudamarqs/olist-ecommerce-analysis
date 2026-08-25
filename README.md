# Olist E-Commerce: Ten Business Questions in SQL

An analysis of ~100,000 real orders from the Brazilian marketplace Olist,
written in DuckDB SQL. Every finding is reported with its caveat, and the
findings that do not survive a significance test are reported as failures
rather than quietly dropped.

**Two of the ten findings do not hold.** That is the point of this repository.

## Why this exists

Most junior SQL portfolios show ten queries that all work and ten conclusions
that all sound impressive. Anyone who has worked with data knows that is not
what analysis looks like: most patterns visible in a first pass do not survive
a second one. This project applies the second pass.

Each question is answered in three parts: the plan in plain language, the
query, and the reading, with the caveat attached to the number rather than
buried below it.

## Findings

### What holds

**Late delivery destroys review scores.** Average review score by delivery
lateness, for delivered orders:

| Delivery | Avg. score | Orders |
|---|---|---|
| Ahead of the promised date | 4.29 | 88,163 |
| 0-3 days late | 3.60 | 3,132 |
| 4-7 days late | 2.11 | 1,748 |
| 8-14 days late | 1.67 | 1,446 |
| More than 14 days late | 1.74 | 1,343 |

The effect is large and rests on tens of thousands of orders. Most Olist
orders arrive *early*, so the top row is the bulk of the base. The last two
rows sit within noise of each other, so the ordering between them means
nothing.

**Revenue grew about 8.8x through 2017, then flattened.** From R$ 111,798 in
January 2017 to R$ 987,765 in November 2017, after which every month of 2018
lands between R$ 826,000 and R$ 978,000.

**Sellers are highly concentrated.** 127 sellers out of 2,970 (4.3%) account
for half of all revenue.

**Repurchase is rare.** Only 3.12% of customers (2,997 of 96,096) ordered more
than once. This requires `customer_unique_id`: the customers table has one row
per *order*, so using `customer_id` yields a plausible-looking 0%.

**Instalment orders are larger.** R$ 198.68 average against R$ 121.04 for
single-payment orders, 64.1% higher. This is an association, not a cause: the
data cannot tell whether instalments encourage larger baskets or larger
baskets require instalments.

**Delivery estimates are off by different amounts in different states.**
Alagoas averages 8.71 days early, Acre 20.73 days early, a 12.02-day spread.
This one survives the test below (p = 0.0000): across 2,000 permutations, the
largest spread chance produced was 8.40 days.

### What does not hold

**Average order value by state.** Paraíba leads at R$ 217.77 and São Paulo
trails at R$ 125.12, a 74% gap that looks decisive. It is not. Paraíba has 517
orders against São Paulo's 40,501, and the two states were picked *after*
looking at a ranking of 27. A permutation test on the spread between the
highest and lowest of all 27 states gives **p = 0.0675**: 135 of 2,000 random
worlds produce a spread at least as large. Chance alone reaches R$ 99.03 at
the 95th percentile, above the observed R$ 92.65.

**Average review score by state.** Amapá at 4.19 against Roraima at 3.61, a
0.59-point spread, from 67 and 46 orders respectively. **p = 0.0610**, and the
95th percentile of chance is 0.61 — the observed value sits inside the noise.

Both failures share one cause: comparing the maximum against the minimum of 27
groups after seeing the data. The comparison is defensible only if the two
groups are chosen in advance.

## The significance test

Two scripts, and the difference between them is the whole lesson:

- `permutation_pairwise.py` shuffles values between **two groups chosen in
  advance**.
- `permutation_spread.py` shuffles values across **all groups** and measures
  the spread between the highest and lowest mean.

If you built a ranking, looked at it, and only then picked the extremes, the
second script is the correct one. The first answers a question you did not ask
and returns an optimistic p-value, because it does not know you had 27 chances
to find an extreme.

Question 8 is the demonstration. Run both:

```
permutation_pairwise.py   PB vs SP   p = 0.0000   "holds"
permutation_spread.py     27 states  p = 0.0675   "does not hold"
```

Same data, same number of simulations, opposite conclusions. Only the second
one accounts for how the two states were chosen.

## Data

Brazilian E-Commerce Public Dataset by Olist: 99,441 orders placed between
September 2016 and October 2018, with items, payments, reviews, customers,
sellers and products.

The series is not uniform. September 2016 has 4 orders, November 2016 has none
at all, December 2016 has 1, and the tail holds 16 orders in September 2018 and
4 in October 2018, none of them delivered. Time-series questions here use
**January 2017 to August 2018** and say so. Revenue figures count delivered
orders only; including every status moves 2018 monthly revenue by 2-3% and
changes no conclusion.

The database is not versioned. `load_data.py` downloads the source CSVs and
builds it.

## Running it

```
python -m venv .venv
.venv\Scripts\activate
pip install -r requirements.txt

python load_data.py                # downloads the data, builds olist.duckdb
.\sql.ps1 analysis                 # runs queries/analysis.sql
python permutation_spread.py       # the significance tests
python permutation_pairwise.py     # the same tests done the wrong way
```

The permutation scripts are seeded and their queries are explicitly ordered,
so the p-values above reproduce exactly.

## Layout

```
queries/analysis.sql       the ten questions: plan, query, reading
SCHEMA.md                  table grain, join keys, the columns that matter
load_data.py               downloads the dataset and builds the database
run.py / sql.ps1           runs a .sql file or a single query
permutation_spread.py      permutation test across all groups
permutation_pairwise.py    permutation test for two pre-chosen groups
```

## Stack

DuckDB, Python, NumPy.

---

Maria Eduarda Marques
