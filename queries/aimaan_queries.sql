-- =====================================================================
-- aimaan_queries.sql - Aimaan Khan
-- Theme: SELLERS & QUALITY - which sellers and categories earn the money,
--        and which ones make customers unhappy
-- 2 basic + 5 advanced. Techniques: subqueries (A1, A2, A6), CTEs (A3, A4, A5),
--   correlated NOT EXISTS (A4), window function (A5), view (A7)
-- Every query is written in small named steps so it reads top to bottom.
-- Run after sql/01_load.sql -> 02_schema.sql -> 03_Cleaning.sql -> 05_indexes.sql
-- Results are saved in results/aimaan_results.md
-- =====================================================================
USE olist;


-- =====================================================================
-- A1 | BASIC | subquery in WHERE                       (mid-presentation)
-- Question: Which payments are bigger than the average payment?
-- How: the inner query works out ONE number (the average payment),
--      the outer query keeps every payment above it.
-- =====================================================================
SELECT   order_id,
         payment_type,
         installments,
         payment_value
FROM     payment
WHERE    payment_value > (SELECT AVG(payment_value) FROM payment)   -- the average, about R$154
ORDER BY payment_value DESC
LIMIT    10;
-- Result:  31,012 of 103,886 payments are above the R$154.10 average; the largest is
--          R$13,664.08 by credit card.
-- Insight: A long tail of large payments drives a big part of total value.


-- =====================================================================
-- A2 | BASIC | subquery with IN + JOIN                 (mid-presentation)
-- Question: Which states have the most unhappy (1-star) customers?
-- How: the inner query lists every customer who left a 1-star review,
--      the outer query counts those customers per state.
-- =====================================================================
SELECT   z.state,
         COUNT(DISTINCT c.customer_unique_id) AS unhappy_customers
FROM     customer c
JOIN     zip_code z ON z.zip_code_prefix = c.zip_code_prefix
WHERE    c.customer_id IN (
            SELECT o.customer_id                           -- customers with a 1-star review
            FROM   orders o
            JOIN   order_review orv ON orv.order_id = o.order_id
            JOIN   review r         ON r.review_id  = orv.review_id
            WHERE  r.score = 1)
GROUP BY z.state
ORDER BY unhappy_customers DESC;
-- Result:  SP (3,965) and RJ (2,128) lead.
-- Insight: Raw counts follow population - A5 and the dashboard compare within states.


-- =====================================================================
-- A3 | ADVANCED | CTE + subquery                       (mid-presentation)
-- Question: Which sellers earn more than the average seller?
-- How: step 1 totals each seller's revenue,
--      step 2 keeps sellers above the average of those totals.
-- =====================================================================
WITH seller_revenue AS (                                   -- step 1: one row per seller
    SELECT   seller_id,
             COUNT(DISTINCT order_id)   AS orders_sold,
             SUM(quantity * unit_price) AS revenue
    FROM     order_item
    GROUP BY seller_id
)
SELECT   s.seller_id,
         s.city,
         z.state,
         sr.orders_sold,
         sr.revenue
FROM     seller_revenue sr
JOIN     seller s   ON s.seller_id = sr.seller_id
JOIN     zip_code z ON z.zip_code_prefix = s.zip_code_prefix
WHERE    sr.revenue > (SELECT AVG(revenue) FROM seller_revenue)   -- step 2: above the average seller
ORDER BY sr.revenue DESC
LIMIT    10;
-- Result:  only 628 of 3,095 sellers beat the average; the top seller is in Guariba, SP.
-- Insight: Revenue is concentrated - 20% of sellers are above average.


-- =====================================================================
-- A4 | ADVANCED | CTEs + correlated NOT EXISTS         (mid-presentation)
-- Question: Who are our happiest loyal customers?
--           (3+ orders and never rated below 4 stars)
-- How: step 1 finds loyal customers (3+ orders),
--      step 2 finds anyone who ever gave fewer than 4 stars,
--      step 3 keeps loyal customers who are NOT in step 2.
-- =====================================================================
WITH loyal_customers AS (                                  -- step 1
    SELECT   customer_unique_id,
             COUNT(*) AS orders_placed                     -- each customer_id row is one order
    FROM     customer
    GROUP BY customer_unique_id
    HAVING   COUNT(*) >= 3
),
low_raters AS (                                            -- step 2
    SELECT DISTINCT c.customer_unique_id
    FROM   customer c
    JOIN   orders o         ON o.customer_id = c.customer_id
    JOIN   order_review orv ON orv.order_id  = o.order_id
    JOIN   review r         ON r.review_id   = orv.review_id
    WHERE  r.score < 4
)
SELECT   lc.customer_unique_id,
         z.state,
         lc.orders_placed
FROM     loyal_customers lc
JOIN     customer c ON c.customer_unique_id = lc.customer_unique_id
JOIN     zip_code z ON z.zip_code_prefix    = c.zip_code_prefix
WHERE    NOT EXISTS (SELECT 1                              -- step 3: never a low rating
                     FROM   low_raters lr
                     WHERE  lr.customer_unique_id = lc.customer_unique_id)
GROUP BY lc.customer_unique_id, z.state, lc.orders_placed
ORDER BY lc.orders_placed DESC;
-- Result:  252 people have 3+ orders; 162 of them never rated below 4 stars (166 rows, as a few
--          ordered from 2 states). The top happy customers placed 7 orders each.
-- Insight: The happiest repeat buyers are a tiny, easy-to-reach VIP list.


-- =====================================================================
-- A5 | ADVANCED | CTEs + window function AVG() OVER (PARTITION BY)      NEW
-- Question: Which sellers are rated much worse than other sellers in their state?
--           (50+ reviews, at least half a star below their state's average)
-- How: step 1 gives every seller an average star rating,
--      step 2 writes the state's average next to each seller (window function),
--      step 3 keeps sellers half a star or more below their state.
-- =====================================================================
WITH seller_scores AS (                                    -- step 1: one row per seller
    SELECT   sh.seller_id,
             z.state,
             COUNT(*)     AS reviews,
             AVG(r.score) AS avg_score
    FROM     shipment sh
    JOIN     order_review orv ON orv.order_id      = sh.order_id
    JOIN     review r         ON r.review_id       = orv.review_id
    JOIN     seller s         ON s.seller_id       = sh.seller_id
    JOIN     zip_code z       ON z.zip_code_prefix = s.zip_code_prefix
    GROUP BY sh.seller_id, z.state
),
with_state_avg AS (                                        -- step 2: sellers with 20+ reviews
    SELECT seller_id,
           state,
           reviews,
           avg_score,
           AVG(avg_score) OVER (PARTITION BY state) AS state_avg   -- average seller in the same state
    FROM   seller_scores
    WHERE  reviews >= 20
)
SELECT   seller_id,
         state,
         reviews,
         ROUND(avg_score, 2) AS avg_score,
         ROUND(state_avg, 2) AS state_seller_avg
FROM     with_state_avg
WHERE    reviews >= 50
  AND    avg_score < state_avg - 0.5                       -- step 3: half a star or more below
ORDER BY avg_score
LIMIT    15;
-- Result:  the worst seller (SP, 114 reviews) averages 2.33 vs 4.08 for SP sellers;
--          a second SP seller with 199 reviews averages 2.69.
-- Insight: Comparing to the seller's own state removes the delivery-distance effect,
--          so these sellers have a product/service problem, not a geography problem.
-- Note:    An earlier version used a correlated subquery per row and took ~2 minutes;
--          the window function computes every state average in one pass (<1 s).


-- =====================================================================
-- A6 | ADVANCED | CTE + subquery in HAVING + 5-table JOIN               NEW
-- Question: Which product categories get the most 1-star reviews?
--           (only categories above the platform average, 500+ reviews)
-- How: step 1 marks every reviewed item as 1-star or not,
--      step 2 works out each category's 1-star rate,
--      step 3 keeps categories above the platform's overall rate.
-- =====================================================================
WITH reviewed_items AS (                                   -- step 1
    SELECT c.category_name_en                     AS category,
           CASE WHEN r.score = 1 THEN 1 ELSE 0 END AS is_one_star
    FROM   category c
    JOIN   product p        ON p.category_name = c.category_name
    JOIN   order_item oi    ON oi.product_id   = p.product_id
    JOIN   order_review orv ON orv.order_id    = oi.order_id
    JOIN   review r         ON r.review_id     = orv.review_id
)
SELECT   category,                                         -- step 2
         COUNT(*)                         AS reviews,
         ROUND(100 * SUM(is_one_star) / COUNT(*), 1) AS one_star_pct,
         ROUND(100 * (SELECT AVG(CASE WHEN score = 1 THEN 1 ELSE 0 END) FROM review), 1) AS platform_one_star_pct
FROM     reviewed_items
GROUP BY category
HAVING   COUNT(*) >= 500
   AND   AVG(is_one_star) > (SELECT AVG(CASE WHEN score = 1 THEN 1 ELSE 0 END)
                             FROM review)                  -- step 3: platform 1-star rate
ORDER BY one_star_pct DESC;
-- Result:  office_furniture 18.5% 1-star vs 11.5% platform; bed_bath_table 13.8%,
--          furniture_decor 13.5%, computers_accessories 13.3%.
-- Insight: Bulky furniture/home goods disappoint most - likely damage and slow
--          delivery; these categories need packaging and shipping standards.


-- =====================================================================
-- A7 | ADVANCED | VIEW (seller scorecard) + CASE                        NEW
-- Question: Do sellers who ship late also get worse reviews?
--           (sellers grouped by star rating, using our seller scorecard view)
-- How: the view saves one "report card" row per seller (sales + reviews +
--      late hand-offs) so anyone can reuse it; the query then groups sellers
--      into star-rating tiers and compares how often each tier ships late.
-- =====================================================================
CREATE OR REPLACE VIEW vw_seller_scorecard AS
WITH sales AS (                                            -- money side: what each seller sold
    SELECT   seller_id,
             COUNT(DISTINCT order_id)             AS orders,
             SUM(quantity)                        AS items_sold,
             ROUND(SUM(quantity * unit_price), 2) AS revenue
    FROM     order_item
    GROUP BY seller_id
),
quality AS (                                               -- quality side: reviews and late hand-offs
    SELECT   sh.seller_id,
             COUNT(r.review_id)     AS reviews,
             ROUND(AVG(r.score), 2) AS avg_score,
             ROUND(100 * AVG(CASE WHEN o.delivered_carrier_ts IS NULL THEN NULL        -- never shipped: skip
                                  WHEN o.delivered_carrier_ts > sh.shipping_limit_ts THEN 1   -- handed over late
                                  ELSE 0 END), 1) AS late_handoff_pct
    FROM     shipment sh
    JOIN     orders o              ON o.order_id  = sh.order_id
    LEFT JOIN order_review orv     ON orv.order_id = sh.order_id
    LEFT JOIN review r             ON r.review_id  = orv.review_id
    GROUP BY sh.seller_id
)
SELECT s.seller_id, s.city, z.state,
       sa.orders, sa.items_sold, sa.revenue,
       q.reviews, q.avg_score, q.late_handoff_pct
FROM   seller s
JOIN   zip_code z  ON z.zip_code_prefix = s.zip_code_prefix
JOIN   sales sa    ON sa.seller_id = s.seller_id
LEFT JOIN quality q ON q.seller_id = s.seller_id;

SELECT   CASE WHEN avg_score >= 4.5 THEN 'A: 4.5+'
              WHEN avg_score >= 4   THEN 'B: 4.0-4.5'
              WHEN avg_score >= 3   THEN 'C: 3.0-4.0'
              ELSE 'D: below 3' END      AS tier,
         COUNT(*)                        AS sellers,
         ROUND(SUM(revenue), 2)          AS revenue,
         ROUND(AVG(late_handoff_pct), 1) AS avg_late_handoff_pct
FROM     vw_seller_scorecard
WHERE    orders >= 20                                      -- skip tiny sellers
GROUP BY tier
ORDER BY tier;
-- Result:  late hand-offs rise from 4.8% (A tier) to 14.8% (C) and 38.6% (D);
--          B tier (484 sellers) brings R$7.28M, the bulk of revenue.
-- Insight: Late shipping and low ratings travel together - seller SLAs on hand-off
--          time should improve ratings. The view powers the dashboard scorecard.
