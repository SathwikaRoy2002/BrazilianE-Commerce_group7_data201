-- =====================================================================
-- drumil_queries.sql - Drumil Patil
-- Theme: CUSTOMERS - who buys, how many we gain, do they come back, how much they spend
-- 2 basic + 6 advanced (derived table, CTE + window SUM() OVER, view, scalar subqueries)
-- Run after sql/01_load.sql -> 02_schema.sql -> 03_Cleaning.sql -> 05_indexes.sql
-- customer_id is per ORDER in Olist; customer_unique_id identifies the PERSON.
-- Results are saved in results/drumil_results.md
-- =====================================================================
USE olist;


-- =====================================================================
-- D1 | BASIC | INNER JOIN                              (mid-presentation)
-- Question: Which customer placed each order? (first 20 orders)
-- =====================================================================
SELECT   o.order_id,
         o.purchase_ts,
         c.customer_unique_id,
         c.city
FROM     orders o
INNER JOIN customer c
         ON o.customer_id = c.customer_id
ORDER BY o.purchase_ts
LIMIT    20;
-- Result:  every one of the 99,441 orders matches a customer (0 orphans).
-- Insight: The orders -> customer FK holds, so customer joins never drop orders.


-- =====================================================================
-- D2 | BASIC | LEFT JOIN + IS NULL                     (mid-presentation)
-- Question: Which orders never received a review?
-- =====================================================================
SELECT   o.order_id,
         o.order_status,
         orv.review_id
FROM     orders o
LEFT JOIN order_review orv
         ON o.order_id = orv.order_id
WHERE    orv.review_id IS NULL;
-- Result:  768 orders have no review.
-- Insight: Review coverage is 99.2%, so review-based metrics are representative.


-- =====================================================================
-- D3 | ADVANCED | 3-table JOIN + GROUP BY + HAVING     (mid-presentation)
-- Question: Which customers spent more than R$500 in total?
-- =====================================================================
SELECT   c.customer_unique_id,
         COUNT(DISTINCT o.order_id)       AS orders_placed,
         SUM(oi.quantity * oi.unit_price) AS total_spent
FROM     customer c
JOIN     orders o      ON c.customer_id = o.customer_id
JOIN     order_item oi ON o.order_id    = oi.order_id
GROUP BY c.customer_unique_id
HAVING   SUM(oi.quantity * oi.unit_price) > 500     -- fix: HAVING was described but missing in the mid version
ORDER BY total_spent DESC;
-- Result:  3,753 people spent over R$500.
-- Insight: About 3.9% of buyers are high-value; they are the target for loyalty offers.


-- =====================================================================
-- D4 | ADVANCED | JOIN to a derived table (subquery in FROM)  (mid-presentation)
-- Question: What is each customer's most recent order?
-- =====================================================================
SELECT   c.customer_unique_id,
         o.order_id,
         o.purchase_ts
FROM     customer c
JOIN     orders o
         ON c.customer_id = o.customer_id
JOIN (SELECT   c2.customer_unique_id,
               MAX(o2.purchase_ts) AS last_date
      FROM     customer c2
      JOIN     orders o2 ON c2.customer_id = o2.customer_id
      GROUP BY c2.customer_unique_id) lo
         ON  c.customer_unique_id = lo.customer_unique_id
         AND o.purchase_ts        = lo.last_date
ORDER BY o.purchase_ts DESC
LIMIT    20;
-- Result:  96,096 people; 96,367 rows because 271 same-second orders tie.
-- Insight: Each person's latest order shows how recently they bought; almost everyone
--          has only one order, which D6 measures directly.


-- =====================================================================
-- D5 | ADVANCED | CTE + WINDOW FUNCTION SUM() OVER (running total)      NEW
-- Question: How many new customers did Olist gain each month, and how fast
--           did the total customer base grow?
-- =====================================================================
WITH first_buy AS (
    SELECT c.customer_unique_id,
           MIN(o.purchase_ts) AS first_purchase              -- the day each person first bought
    FROM customer c
    JOIN orders o      ON o.customer_id = c.customer_id
    JOIN order_item oi ON oi.order_id   = o.order_id         -- only orders that contain items
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY c.customer_unique_id
),
monthly AS (
    SELECT DATE_FORMAT(first_purchase, '%Y-%m') AS first_month,
           COUNT(*)                             AS new_customers
    FROM first_buy
    WHERE first_purchase >= '2017-01-01'
      AND first_purchase <  '2018-09-01'                     -- full months only
    GROUP BY first_month
)
SELECT first_month,
       new_customers,
       SUM(new_customers) OVER (ORDER BY first_month) AS total_customers_so_far   -- running total
FROM monthly
ORDER BY first_month;
-- Result:  752 new customers in Jan 2017 -> peak of 7,188 in Nov 2017 (Black Friday, +64% vs Oct);
--          2018 levels off at 5,900-7,000 a month; 94,693 customers in total by Aug 2018.
-- Insight: New-customer growth has been flat since Black Friday 2017, so more revenue now has
--          to come from getting existing customers to buy again.


-- =====================================================================
-- D6 | ADVANCED | VIEW + CASE + scalar subqueries                       NEW
-- Question: What share of customers shop only once, and how much of the
--           revenue do repeat customers bring?
-- =====================================================================
CREATE OR REPLACE VIEW vw_customer_summary AS            -- one row per person; reused by D7 and D8
SELECT c.customer_unique_id,
       MIN(z.state)                         AS state,          -- 37 people ordered from 2 states; keep one
       COUNT(DISTINCT o.order_id)           AS orders,
       COUNT(DISTINCT DATE(o.purchase_ts))  AS shopping_days,  -- 2 orders on the same day = 1 trip
       SUM(oi.quantity * oi.unit_price)     AS total_spent,
       MIN(o.purchase_ts)                   AS first_purchase,
       MAX(o.purchase_ts)                   AS last_purchase
FROM customer c
JOIN zip_code z    ON z.zip_code_prefix = c.zip_code_prefix
JOIN orders o      ON o.customer_id     = c.customer_id
JOIN order_item oi ON oi.order_id       = o.order_id
WHERE o.order_status NOT IN ('canceled', 'unavailable')
GROUP BY c.customer_unique_id;

SELECT CASE WHEN shopping_days = 1 THEN 'One-time customers'
            ELSE 'Repeat customers' END                                              AS customer_type,
       COUNT(*)                                                                      AS customers,
       ROUND(100 * COUNT(*) / (SELECT COUNT(*) FROM vw_customer_summary), 1)         AS pct_of_customers,
       ROUND(SUM(total_spent), 2)                                                    AS revenue,
       ROUND(100 * SUM(total_spent)
                 / (SELECT SUM(total_spent) FROM vw_customer_summary), 1)            AS pct_of_revenue,
       ROUND(AVG(total_spent), 2)                                                    AS avg_spend
FROM vw_customer_summary
GROUP BY customer_type
ORDER BY customers DESC;
-- Result:  92,919 people (97.8%) shopped on only one day and brought 95.8% of revenue;
--          2,064 repeat customers (2.2%) spend R$271.87 on average vs R$139.19 (about 2x).
--          823 people placed 2+ orders on the same day only - counted as one shopping trip.
-- Insight: Almost nobody comes back, but those who do are worth about twice as much - a small
--          lift in repeat buying is the biggest growth lever.


-- =====================================================================
-- D7 | ADVANCED | SCALAR SUBQUERY (each state vs the national average)  NEW
-- Question: In which states does the average customer spend more than the
--           national average?
-- =====================================================================
SELECT state,
       COUNT(*)                                                      AS customers,
       ROUND(AVG(total_spent), 2)                                    AS avg_spend_per_customer,
       ROUND((SELECT AVG(total_spent) FROM vw_customer_summary), 2)  AS national_avg,
       CASE WHEN AVG(total_spent) > (SELECT AVG(total_spent) FROM vw_customer_summary)
            THEN 'Above average'
            ELSE 'Below average' END                                 AS vs_national
FROM vw_customer_summary
GROUP BY state
ORDER BY avg_spend_per_customer DESC;
-- Result:  National average = R$142.07 per customer. 22 of 27 states are above it (PB R$223.26,
--          AC R$207.57, AL R$201.29); the 5 below are RS, MG, PR, ES and SP. SP is lowest
--          (R$129.94) but holds 42% of all customers, which pulls the national average down.
-- Insight: Customers in the North and North-East spend about 40-60% more per person, likely because
--          high freight makes small orders not worth it (see S7). RR, AP and AC have under 80
--          customers each, so their averages should be read with care.


-- =====================================================================
-- D8 | ADVANCED | VIEW + CASE bands + scalar subqueries                 NEW
-- Question: How are customers spread across spending levels, and which
--           level brings the most revenue?
-- =====================================================================
SELECT CASE WHEN total_spent < 50  THEN '1. Under R$50'
            WHEN total_spent < 100 THEN '2. R$50-99'
            WHEN total_spent < 200 THEN '3. R$100-199'
            WHEN total_spent < 500 THEN '4. R$200-499'
            ELSE                        '5. R$500+' END                              AS spend_band,
       COUNT(*)                                                                      AS customers,
       ROUND(100 * COUNT(*) / (SELECT COUNT(*) FROM vw_customer_summary), 1)         AS pct_of_customers,
       ROUND(SUM(total_spent), 2)                                                    AS revenue,
       ROUND(100 * SUM(total_spent)
                 / (SELECT SUM(total_spent) FROM vw_customer_summary), 1)            AS pct_of_revenue
FROM vw_customer_summary
GROUP BY spend_band
ORDER BY spend_band;
-- Result:  57.2% of customers spend under R$100 but bring only 21.5% of revenue; the R$500+ band
--          is 3,738 people (3.9%) bringing 25.7% of revenue. (D3 finds 3,753 over R$500 because
--          it also counts canceled orders.)
-- Insight: A small group of high spenders carries a quarter of the revenue - they are the VIP
--          customers to protect with loyalty offers.
