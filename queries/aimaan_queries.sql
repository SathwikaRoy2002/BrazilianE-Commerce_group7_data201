-- =====================================================================
-- aimaan_queries.sql - Aimaan Khan
-- Theme: SELLERS & QUALITY - which sellers and categories earn the money,
--        and which ones hurt customer satisfaction
-- 2 basic + 5 advanced (subqueries: scalar, nested IN, derived table,
--   correlated NOT EXISTS, correlated + CTE, scalar subquery in HAVING, view)
-- Run after sql/01_load.sql -> 02_schema.sql -> 03_Cleaning.sql -> 05_indexes.sql
-- Results are saved in results/aimaan_results.txt
-- =====================================================================
USE olist;


-- =====================================================================
-- A1 | BASIC | scalar subquery in WHERE                (mid-presentation)
-- Question: Which payments are bigger than the average payment? (top 10)
-- =====================================================================
SELECT   order_id,
         payment_type,
         installments,
         payment_value
FROM     payment
WHERE    payment_value > (SELECT AVG(payment_value) FROM payment)   -- inner query returns one number (~154.10)
ORDER BY payment_value DESC
LIMIT    10;
-- Result:  31,012 of 103,886 payments are above the R$154.10 average; the largest is
--          R$13,664.08 by credit card.
-- Insight: A long tail of large payments drives a big part of total value.


-- =====================================================================
-- A2 | BASIC | nested IN subqueries + JOIN             (mid-presentation)
-- Question: Which states have the most customers who gave a 1-star review?
-- =====================================================================
SELECT   z.state,
         COUNT(DISTINCT c.customer_unique_id) AS unhappy_customers
FROM     customer c
JOIN     zip_code z ON z.zip_code_prefix = c.zip_code_prefix
WHERE    c.customer_id IN (
            SELECT o.customer_id
            FROM   orders o
            WHERE  o.order_id IN (
                     SELECT orv.order_id
                     FROM   order_review orv
                     WHERE  orv.review_id IN (SELECT review_id FROM review WHERE score = 1)))
GROUP BY z.state
ORDER BY unhappy_customers DESC;
-- Result:  SP (3,965) and RJ (2,128) lead.
-- Insight: Raw counts follow population - A5 and the dashboard normalise by volume.


-- =====================================================================
-- A3 | ADVANCED | derived table + nested scalar subquery  (mid-presentation)
-- Question: Which sellers earn more than the average seller? (top 10 by revenue)
-- =====================================================================
SELECT   s.seller_id,
         s.city,
         z.state,
         t.orders_sold,
         t.revenue
FROM     (SELECT   seller_id,
                   COUNT(DISTINCT order_id)   AS orders_sold,
                   SUM(quantity * unit_price) AS revenue
          FROM     order_item
          GROUP BY seller_id) t                          -- derived table: one row per seller
JOIN     seller s   ON s.seller_id = t.seller_id
JOIN     zip_code z ON z.zip_code_prefix = s.zip_code_prefix
WHERE    t.revenue > (SELECT AVG(seller_rev)
                      FROM  (SELECT   SUM(quantity * unit_price) AS seller_rev
                             FROM     order_item
                             GROUP BY seller_id) x)      -- average of the per-seller totals
ORDER BY t.revenue DESC
LIMIT    10;
-- Result:  only 628 of 3,095 sellers beat the average; the top seller is in Guariba, SP.
-- Insight: Revenue is concentrated - 20% of sellers are above average.


-- =====================================================================
-- A4 | ADVANCED | IN + GROUP BY/HAVING + correlated NOT EXISTS  (mid-presentation)
-- Question: Which loyal customers (3+ orders) never gave a review below 4 stars?
-- =====================================================================
SELECT   c.customer_unique_id,
         z.state,
         COUNT(*) AS orders_placed                       -- each customer_id row is one order
FROM     customer c
JOIN     zip_code z ON z.zip_code_prefix = c.zip_code_prefix
WHERE    c.customer_unique_id IN (
            SELECT   customer_unique_id
            FROM     customer
            GROUP BY customer_unique_id
            HAVING   COUNT(*) >= 3)                      -- people with 3 or more orders
  AND    NOT EXISTS (
            SELECT 1
            FROM   customer c2
            JOIN   orders o         ON o.customer_id = c2.customer_id
            JOIN   order_review orv ON orv.order_id  = o.order_id
            JOIN   review r         ON r.review_id   = orv.review_id
            WHERE  c2.customer_unique_id = c.customer_unique_id   -- correlated: links to the outer row
              AND  r.score < 4)
GROUP BY c.customer_unique_id, z.state
ORDER BY orders_placed DESC;
-- Insight: The happiest repeat buyers are a tiny, easy-to-reach VIP list.


-- =====================================================================
-- A5 | ADVANCED | CTE + CORRELATED SUBQUERY (in SELECT and WHERE)        NEW
-- Question: Which sellers (50+ reviews) score more than half a star below the
--           average seller in their own state?
-- =====================================================================
WITH seller_stats AS (
    SELECT sh.seller_id,
           z.state,
           COUNT(*)     AS reviews,
           AVG(r.score) AS avg_score
    FROM shipment sh
    JOIN order_review orv ON orv.order_id     = sh.order_id
    JOIN review r         ON r.review_id      = orv.review_id
    JOIN seller s         ON s.seller_id      = sh.seller_id
    JOIN zip_code z       ON z.zip_code_prefix = s.zip_code_prefix
    GROUP BY sh.seller_id, z.state
)
SELECT ss.seller_id,
       ss.state,
       ss.reviews,
       ROUND(ss.avg_score, 2) AS avg_score,
       ROUND((SELECT AVG(s2.avg_score)
              FROM seller_stats s2
              WHERE s2.state = ss.state AND s2.reviews >= 20), 2) AS state_seller_avg   -- correlated on state
FROM seller_stats ss
WHERE ss.reviews >= 50
  AND ss.avg_score < (SELECT AVG(s2.avg_score)
                      FROM seller_stats s2
                      WHERE s2.state = ss.state AND s2.reviews >= 20) - 0.5
ORDER BY ss.avg_score
LIMIT 15;
-- Result:  the worst seller (SP, 114 reviews) averages 2.33 vs 4.08 for SP sellers;
--          a second SP seller with 199 reviews averages 2.69.
-- Insight: Comparing to the seller's own state removes the delivery-distance effect,
--          so these sellers have a product/service problem, not a geography problem.
-- Note:    A first version repeated a 5-table subquery per row and took ~2 minutes;
--          moving the per-seller averages into a CTE brought it to ~0.6 s.


-- =====================================================================
-- A6 | ADVANCED | scalar subquery in HAVING + 5-table JOIN               NEW
-- Question: Which categories (500+ reviews) get more 1-star reviews than the
--           platform average?
-- =====================================================================
SELECT c.category_name_en                           AS category,
       COUNT(*)                                     AS reviews,
       ROUND(100 * AVG(r.score = 1), 1)             AS one_star_pct,
       ROUND(100 * (SELECT AVG(score = 1) FROM review), 1) AS platform_one_star_pct
FROM category c
JOIN product p        ON p.category_name = c.category_name
JOIN order_item oi    ON oi.product_id   = p.product_id
JOIN order_review orv ON orv.order_id    = oi.order_id
JOIN review r         ON r.review_id     = orv.review_id
GROUP BY c.category_name_en
HAVING COUNT(*) >= 500
   AND AVG(r.score = 1) > (SELECT AVG(score = 1) FROM review)   -- compare to the whole platform
ORDER BY one_star_pct DESC;
-- Result:  office_furniture 18.5% 1-star vs 11.5% platform; bed_bath_table 13.9%,
--          furniture_decor 13.5%, computers_accessories 13.3%.
-- Insight: Bulky furniture/home goods disappoint most - likely damage and slow
--          delivery; these categories need packaging and shipping standards.


-- =====================================================================
-- A7 | ADVANCED | VIEW built from derived-table subqueries                NEW
-- Question: How do sellers grouped by review tier compare on revenue and late
--           hand-offs? (seller scorecard)
-- =====================================================================
CREATE OR REPLACE VIEW vw_seller_scorecard AS
SELECT s.seller_id, s.city, z.state,
       rev.orders, rev.items_sold, rev.revenue,
       q.reviews, q.avg_score, q.late_handoff_pct
FROM seller s
JOIN zip_code z ON z.zip_code_prefix = s.zip_code_prefix
JOIN (SELECT seller_id,                                       -- sales per seller
             COUNT(DISTINCT order_id)          AS orders,
             SUM(quantity)                     AS items_sold,
             ROUND(SUM(quantity * unit_price), 2) AS revenue
      FROM order_item
      GROUP BY seller_id) rev ON rev.seller_id = s.seller_id
LEFT JOIN (SELECT sh.seller_id,                               -- quality per seller
                  COUNT(r.review_id)          AS reviews,
                  ROUND(AVG(r.score), 2)      AS avg_score,
                  ROUND(100 * AVG(o.delivered_carrier_ts > sh.shipping_limit_ts), 1) AS late_handoff_pct
           FROM shipment sh
           JOIN orders o              ON o.order_id  = sh.order_id
           LEFT JOIN order_review orv ON orv.order_id = sh.order_id
           LEFT JOIN review r         ON r.review_id  = orv.review_id
           GROUP BY sh.seller_id) q ON q.seller_id = s.seller_id;

SELECT CASE WHEN avg_score >= 4.5 THEN 'A: 4.5+'
            WHEN avg_score >= 4   THEN 'B: 4.0-4.5'
            WHEN avg_score >= 3   THEN 'C: 3.0-4.0'
            ELSE 'D: below 3' END          AS tier,
       COUNT(*)                            AS sellers,
       ROUND(SUM(revenue), 2)              AS revenue,
       ROUND(AVG(late_handoff_pct), 1)     AS avg_late_handoff_pct
FROM vw_seller_scorecard
WHERE orders >= 20
GROUP BY tier
ORDER BY tier;
-- Result:  late hand-offs rise from 4.8% (A tier) to 14.8% (C) and 38.6% (D);
--          B tier (484 sellers) brings R$7.28M, the bulk of revenue.
-- Insight: Late shipping and low ratings travel together - seller SLAs on hand-off
--          time should improve ratings. The view powers the dashboard scorecard.
