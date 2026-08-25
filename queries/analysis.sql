-- =====================================================================
-- Olist e-commerce: ten business questions
--
-- Run with:  .\sql.ps1 analysis
-- Table grain, join keys and column meanings are documented in SCHEMA.md.
--
-- Each question is answered in three parts: the PLAN in plain language,
-- the query, and the READING -- what the result means, with the caveat
-- attached to the number rather than buried below it.
--
-- Table and column names are kept as they arrive in the source dataset,
-- which is Brazilian and therefore partly in Portuguese.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. SANITY CHECK
-- ---------------------------------------------------------------------

-- PLAN: find out how large the dataset is before claiming anything about
--     it: how many orders, from when to when, and how they are spread
--     across statuses.

SELECT
    COUNT(*)                        AS orders,
    MIN(order_purchase_timestamp)   AS first_purchase,
    MAX(order_purchase_timestamp)   AS last_purchase,
    COUNT(DISTINCT customer_id)     AS distinct_customers
FROM pedidos;

SELECT
    order_status,
    COUNT(*)                                            AS orders,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)  AS pct
FROM pedidos
GROUP BY order_status
ORDER BY orders DESC;

SELECT
    strftime(order_purchase_timestamp, '%Y-%m') AS month,
    COUNT(*)                                    AS orders
FROM pedidos
GROUP BY month
ORDER BY month;

-- READING: the dataset holds 99,441 orders recorded between 2016-09-04 and
--     2018-10-17. The vast majority (97.02%) carry the status delivered, so
--     the base is overwhelmingly made of completed orders. Looking at orders
--     per month, however, the period is not uniform. Volume grows through
--     2017 and stays high during 2018, but the edges are nearly empty: only
--     4 orders in September 2016, 324 in October 2016, 1 in December 2016,
--     plus 16 in September 2018 and 4 in October 2018. November 2016 has no
--     orders at all. So although MIN and MAX suggest a span of more than two
--     years, the ends of the series are not complete periods and must not be
--     used to read trends. For reliable time comparisons the usable window
--     is where volume is consistent: January 2017 to August 2018.


-- ---------------------------------------------------------------------
-- 2. MONTHLY REVENUE, with the previous month and the percent change
-- ---------------------------------------------------------------------

-- PLAN: compute revenue per month by summing the price of every item in
--     delivered orders, use LAG to bring the previous month's revenue
--     alongside, compute the percent change between them, and list the
--     result in chronological order.

WITH monthly_revenue AS (
    SELECT
        strftime(p.order_purchase_timestamp, '%Y-%m') AS month,
        SUM(i.price)                                  AS revenue
    FROM pedidos p
    JOIN itens i ON p.order_id = i.order_id
    WHERE p.order_status = 'delivered'
      -- drop 2016 (Sep: 4 orders, Nov: none at all, Dec: 1)
      -- and the 2018 tail, which contains no delivered orders
      AND p.order_purchase_timestamp >= '2017-01-01'
      AND p.order_purchase_timestamp <  '2018-09-01'
    GROUP BY month
)
SELECT
    month,
    ROUND(revenue, 2)                            AS revenue,
    ROUND(LAG(revenue) OVER (ORDER BY month), 2) AS previous_month,
    ROUND(100.0 * (revenue - LAG(revenue) OVER (ORDER BY month))
          / LAG(revenue) OVER (ORDER BY month), 2) AS change_pct
FROM monthly_revenue
ORDER BY month;

-- READING: the series shows a first stretch of growth through 2017,
--     strongest between January and March, followed by some swings over the
--     rest of the year. From 111,798 in Jan/2017 to 987,765 in Nov/2017 the
--     increase is roughly 8.8x. From 2018 onwards monthly revenue is far
--     steadier, holding at a high level. Note that the query counts
--     delivered orders only and that the analysed window runs from January
--     2017 to August 2018.


-- ---------------------------------------------------------------------
-- 3. DELIVERY LATENESS VS REVIEW SCORE
-- ---------------------------------------------------------------------

-- PLAN: join orders to reviews and classify lateness into bands with CASE,
--     then group by band and compute the average review score of each one.
--     Lateness is the real delivery date minus the promised date, in days.

WITH review_per_order AS (
    SELECT
        p.order_id,
        p.order_estimated_delivery_date,
        p.order_delivered_customer_date,
        AVG(r.review_score) AS avg_review
    FROM pedidos p
    JOIN avaliacoes r
        ON p.order_id = r.order_id
    WHERE p.order_status = 'delivered'
    GROUP BY
        p.order_id,
        p.order_estimated_delivery_date,
        p.order_delivered_customer_date
),
banded AS (
    SELECT
        date_diff(
            'day',
            order_estimated_delivery_date,
            order_delivered_customer_date
        ) AS days_late,
        avg_review
    FROM review_per_order
)
SELECT
    CASE
        WHEN days_late < 0               THEN 'Ahead of schedule'
        WHEN days_late BETWEEN 0 AND 3   THEN '0-3 days late'
        WHEN days_late BETWEEN 4 AND 7   THEN '4-7 days late'
        WHEN days_late BETWEEN 8 AND 14  THEN '8-14 days late'
        ELSE                                  'More than 14 days late'
    END AS lateness_band,
    ROUND(AVG(avg_review), 2) AS avg_review_score,
    COUNT(*)                  AS orders
FROM banded
GROUP BY lateness_band
ORDER BY MIN(days_late);

-- READING: the relationship between orders and reviews was collapsed by
--     order_id first, so that orders carrying more than one review do not
--     distort the average. The result shows a clear negative relationship
--     between lateness and satisfaction: orders delivered ahead of schedule
--     average 4.29, while the latest bands sit near 1.7. The later the
--     delivery, the lower the recorded satisfaction. Note that the two
--     latest bands are close to each other (1.67 and 1.74) and rest on far
--     fewer orders than the first band, so the ordering between those two is
--     not meaningful.


-- ---------------------------------------------------------------------
-- 4. TOP 10 CATEGORIES BY REVENUE, with their share of the total
-- ---------------------------------------------------------------------

-- PLAN: compute total revenue per category, sort from largest to smallest,
--     take the top ten, and use a window function to express each one as a
--     share of total revenue without needing a second query.

WITH revenue_per_category AS (
    SELECT
        pr.product_category_name,
        SUM(i.price) AS revenue
    FROM pedidos p
    JOIN itens i
        ON p.order_id = i.order_id
    JOIN produtos pr
        ON i.product_id = pr.product_id
    WHERE p.order_status = 'delivered'
    GROUP BY
        pr.product_category_name
)
SELECT
    product_category_name,
    ROUND(revenue, 2) AS revenue,
    ROUND(
        100.0 * revenue / SUM(revenue) OVER (),
        2
    ) AS share_of_total_pct
FROM revenue_per_category
ORDER BY
    revenue DESC
LIMIT 10;

-- READING: revenue is heavily concentrated in the leading categories.
--     beleza_saude (health and beauty) leads with 9.33% of total revenue,
--     followed by relogios_presentes (watches and gifts) at 8.82% and
--     cama_mesa_banho (bed, table and bath) at 7.74%. The rest of the top
--     ten still carry meaningful weight: even the tenth, brinquedos (toys),
--     accounts for 3.56%. Together the ten leading categories hold roughly
--     62.4% of total revenue, leaving about 37.6% spread across every other
--     category. Revenue is therefore materially concentrated in the top ten.


-- ---------------------------------------------------------------------
-- 5. SELLER CONCENTRATION: how many sellers hold half the revenue?
-- ---------------------------------------------------------------------

-- PLAN: compute total revenue per seller, sort from largest to smallest,
--     build the running total with SUM() OVER (ORDER BY ...), and find how
--     many sellers are needed to reach 50% of total revenue.

WITH revenue_per_seller AS (
    SELECT
        s.seller_id,
        SUM(i.price) AS revenue
    FROM pedidos p
    JOIN itens i ON p.order_id = i.order_id
    JOIN vendedores s ON i.seller_id = s.seller_id
    WHERE p.order_status = 'delivered'
    GROUP BY s.seller_id
),
running AS (
    SELECT
        seller_id,
        revenue,
        SUM(revenue) OVER (
            ORDER BY revenue DESC
        ) AS running_revenue,
        SUM(revenue) OVER () AS total_revenue,
        ROW_NUMBER() OVER (
            ORDER BY revenue DESC
        ) AS seller_count
    FROM revenue_per_seller
)
SELECT seller_count AS sellers_holding_half_the_revenue
FROM running
WHERE running_revenue >= total_revenue * 0.5
ORDER BY seller_count
LIMIT 1;

-- READING: 127 sellers, out of a total of 2,970, account for half of all
--     Olist revenue. That is 4.3% of sellers holding 50% of the revenue, a
--     strong concentration of sales in a small share of the marketplace.


-- ---------------------------------------------------------------------
-- 6. REPEAT PURCHASE: what share of customers ordered more than once?
-- ---------------------------------------------------------------------

-- PLAN: count orders per person, then measure what share of people placed
--     more than one. The identity column here is customer_unique_id: the
--     customers table carries one row per order, so customer_id would
--     report that nobody ever came back.

WITH orders_per_customer AS (
    SELECT
        c.customer_unique_id,
        COUNT(DISTINCT p.order_id) AS order_count
    FROM pedidos p
    JOIN clientes c
        ON p.customer_id = c.customer_id
    GROUP BY c.customer_unique_id
)
SELECT
    COUNT(*) AS repeat_customers,
    ROUND(
        100.0 * COUNT(*) /
        (SELECT COUNT(DISTINCT customer_unique_id)
         FROM clientes),
        2
    ) AS repeat_rate_pct
FROM orders_per_customer
WHERE order_count > 1;

-- READING: 3.12% of customers ordered more than once, a low repeat rate. In
--     absolute terms that is 2,997 people out of roughly 96,096 in the base.


-- ---------------------------------------------------------------------
-- 7. INSTALMENTS: are instalment orders larger than single-payment ones?
-- ---------------------------------------------------------------------

-- PLAN: group payments by order_id to get one row per order, sum
--     payment_value for each, mark the order as paid in full
--     (payment_installments = 1) or in instalments (> 1), and compare the
--     average order value of the two groups.

WITH payments_per_order AS (
    SELECT
        p.order_id,
        SUM(p.payment_value)        AS order_value,
        MAX(p.payment_installments) AS instalments
    FROM pagamentos p
    GROUP BY p.order_id
)
SELECT
    CASE
        WHEN instalments = 1 THEN 'Single payment'
        ELSE 'Instalments'
    END AS payment_type,
    ROUND(AVG(order_value), 2) AS avg_order_value,
    COUNT(*)                   AS orders
FROM payments_per_order
GROUP BY payment_type;

-- READING: yes, instalment orders are larger on average. Single-payment
--     orders average R$ 121.04 against R$ 198.68 for instalment orders,
--     64.1% higher. This is an association, not a cause: the data cannot
--     tell whether the option to split the payment encourages larger
--     baskets, or whether larger baskets are the ones that get split.


-- ---------------------------------------------------------------------
-- 8. AVERAGE ORDER VALUE BY STATE -- and is the gap real?
-- ---------------------------------------------------------------------

-- PLAN: compute the total value of each order, attach each order to the
--     customer's state, average those values per state, count the orders
--     behind each average, and rank the states. Then test whether the gap
--     between the extremes survives a significance test.

WITH order_totals AS (
    SELECT
        p.order_id,
        c.customer_state,
        SUM(i.price) AS order_value
    FROM pedidos p
    JOIN clientes c ON p.customer_id = c.customer_id
    JOIN itens i ON p.order_id = i.order_id
    WHERE p.order_status = 'delivered'
    GROUP BY p.order_id, c.customer_state
),
avg_by_state AS (
    SELECT
        customer_state,
        AVG(order_value) AS avg_order_value,
        COUNT(*)         AS orders
    FROM order_totals
    GROUP BY customer_state
)
SELECT
    customer_state,
    ROUND(avg_order_value, 2) AS avg_order_value,
    orders
FROM avg_by_state
ORDER BY avg_order_value DESC;

-- READING: the highest average order value belongs to Paraiba (PB) at
--     R$ 217.77 across 517 orders, while Sao Paulo (SP) sits at the bottom
--     with R$ 125.12 across 40,501 orders. The observed spread between the
--     highest and the lowest state is R$ 92.65. To check whether that spread
--     could be produced by chance alone, a permutation test with 2,000
--     simulations was run across all 27 states. The result is p = 0.0675:
--     135 of the 2,000 simulations produced a spread between their own
--     highest and lowest state equal to or larger than the observed
--     R$ 92.65. Chance alone reaches R$ 99.03 at the 95th percentile, above
--     the observed value. At a 5% significance level the result is therefore
--     not significant, and the finding does not hold. Two further reasons to
--     distrust it: PB rests on
--     517 orders against 40,501 for SP, and the two states were picked after
--     looking at a ranking of all 27, which is what makes extremes easy to
--     find.


-- ---------------------------------------------------------------------
-- 9. PROMISED VS ACTUAL DELIVERY TIME BY STATE
-- ---------------------------------------------------------------------

-- PLAN: compute how many days early or late each order arrived against its
--     promised date, average that per state, count the orders behind each
--     average, and test whether the spread between states survives the same
--     significance test used in question 8.

WITH lateness_per_order AS (
    SELECT
        p.order_id,
        c.customer_state,
        date_diff(
            'day',
            p.order_estimated_delivery_date,
            p.order_delivered_customer_date
        ) AS days_late
    FROM pedidos p
    JOIN clientes c ON p.customer_id = c.customer_id
    WHERE p.order_status = 'delivered'
        AND p.order_delivered_customer_date IS NOT NULL
        AND p.order_estimated_delivery_date IS NOT NULL
),
error_by_state AS (
    SELECT
        customer_state,
        AVG(days_late) AS avg_days_late,
        COUNT(*)       AS orders
    FROM lateness_per_order
    GROUP BY customer_state
)
SELECT
    customer_state,
    ROUND(avg_days_late, 2) AS avg_days_late,
    orders
FROM error_by_state
ORDER BY avg_days_late DESC;

-- READING: the smallest estimation error belongs to Alagoas (AL) at -8.71
--     days across 397 orders, while Acre (AC) reaches -20.73 days across 80
--     orders. Negative values mean the order arrived before the promised
--     date, so the spread between states is 12.02 days. Running the same
--     spread-based permutation test with 2,000 simulations across all 27
--     states, not one simulation produced a spread equal to or larger than
--     the observed 12.02 days, giving p = 0.0000. The difference is
--     therefore significant and this finding does hold: how far ahead of the
--     promised date an order arrives genuinely varies by state. It does not
--     mean AL delivers late -- both states deliver early, AL simply lands
--     closer to what was promised.


-- ---------------------------------------------------------------------
-- 10. WHICH STATES HAVE THE HIGHEST AVERAGE REVIEW SCORE?
-- ---------------------------------------------------------------------

-- PLAN: average the review score per state, count the orders behind each
--     average, rank the states, and apply the same significance test before
--     claiming any state is better rated than another.

WITH review_by_state AS (
    SELECT
        c.customer_state,
        AVG(a.review_score)        AS avg_score,
        COUNT(DISTINCT p.order_id) AS orders
    FROM pedidos p
    JOIN clientes c
        ON p.customer_id = c.customer_id
    JOIN avaliacoes a
        ON p.order_id = a.order_id
    GROUP BY c.customer_state
)
SELECT
    customer_state,
    ROUND(avg_score, 2) AS avg_score,
    orders
FROM review_by_state
ORDER BY avg_score DESC;

-- READING: the highest average review score belongs to Amapa (AP) at 4.19
--     across 67 orders, while Roraima (RR) holds the lowest at 3.61 across
--     46 orders, a spread of roughly 0.59 points. A permutation test with
--     2,000 simulations gives p = 0.0610, so the difference is not
--     significant at the 5% level: 122 of the 2,000 random worlds produced a
--     spread at least as large. The observed 0.59 also sits just under the
--     0.61 that chance alone reaches at the 95th percentile of the
--     simulations, which places the finding inside the noise. The finding
--     does not hold. Both states rest on very few orders -- 67 and 46 -- so
--     their averages move easily on random variation.
