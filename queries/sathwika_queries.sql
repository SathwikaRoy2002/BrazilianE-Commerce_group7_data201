-- =====================================================================
-- sathwika_queries.sql - Sathwika Roy Tulasi
-- Theme: DELIVERY & PERFORMANCE - how fast orders arrive, how that drives
--        review scores, and how indexes speed up our queries
-- 2 basic + 5 advanced (EXISTS subquery, scalar subquery, indexing + EXPLAIN
--   ANALYZE, CTE, view)
-- Run after sql/01_load.sql -> 02_schema.sql -> 03_Cleaning.sql
-- and sql/05_indexes.sql. S5 uses the delivery index created by 05_indexes.sql.
-- Results are saved in results/sathwika_results.md
-- =====================================================================
USE olist;


-- =====================================================================
-- S1 | BASIC | LEFT JOIN + COUNT + GROUP BY            (mid-presentation)
-- Question: Which product categories contain the most products?
-- =====================================================================
SELECT
    c.category_name_en  AS category,
    COUNT(p.product_id) AS product_count
FROM category AS c
LEFT JOIN product AS p
       ON p.category_name = c.category_name
GROUP BY c.category_name, c.category_name_en
ORDER BY product_count DESC, category
LIMIT 10;
-- Result:  bed_bath_table 3,029, sports_leisure 2,867, furniture_decor 2,657 products.
-- Insight: The widest catalogues are home and sports goods.


-- =====================================================================
-- S2 | BASIC | 3-table JOIN + WHERE + GROUP BY         (mid-presentation)
-- Question: Which Brazilian states have the most delivered orders?
-- =====================================================================
SELECT
    z.state,
    COUNT(*) AS delivered_order_count
FROM orders AS o
INNER JOIN customer AS c
        ON c.customer_id = o.customer_id
INNER JOIN zip_code AS z
        ON z.zip_code_prefix = c.zip_code_prefix
WHERE o.order_status = 'delivered'
GROUP BY z.state
ORDER BY delivered_order_count DESC, z.state;
-- Result:  SP 40,501 (42%), RJ 12,350, MG 11,354.
-- Insight: Demand is concentrated in the South-East, where most sellers also are.


-- =====================================================================
-- S3 | ADVANCED | JOIN + correlated EXISTS subquery    (mid-presentation)
-- Question: Which delivered orders received a five-star review?
-- =====================================================================
SELECT
    c.customer_id,
    c.city,
    o.order_id,
    o.order_status
FROM customer AS c
INNER JOIN orders AS o
        ON o.customer_id = c.customer_id
WHERE o.order_status = 'delivered'
  AND EXISTS (
      SELECT 1
      FROM order_review AS orv
      INNER JOIN review AS r
              ON r.review_id = orv.review_id
      WHERE orv.order_id = o.order_id
        AND r.score = 5
  )
ORDER BY o.order_id;
-- Result:  56,817 delivered orders (58.9%) have a 5-star review.
-- Insight: Most customers who receive their order are delighted - the problem cases
--          are late deliveries (see S6).


-- =====================================================================
-- S4 | ADVANCED | JOIN + scalar subquery               (mid-presentation)
-- Question: Which order items are priced above the overall average item price?
-- =====================================================================
SELECT
    s.seller_id,
    s.city AS seller_city,
    i.product_id,
    i.unit_price
FROM seller AS s
INNER JOIN order_item AS i
        ON i.seller_id = s.seller_id
WHERE i.unit_price > (
    SELECT AVG(unit_price)
    FROM order_item
)
ORDER BY i.unit_price DESC;
-- Result:  29,775 item lines are above the average unit price.
-- Insight: About 29% of lines are premium items; they carry a big share of revenue.


-- =====================================================================
-- S5 | ADVANCED | INDEXING + EXPLAIN ANALYZE (before vs after)
-- Question: Does the delivery index help find delivered orders from January 2018?
-- The composite index idx_orders_status_ts is created in sql/05_indexes.sql.
-- IGNORE INDEX gives the simple "without index" comparison; FORCE INDEX shows
-- the plan when MySQL uses the delivery index.
-- =====================================================================

-- BEFORE: ignore the delivery index
EXPLAIN ANALYZE
SELECT COUNT(*) AS delivered_orders
FROM orders IGNORE INDEX (idx_orders_status_ts, idx_orders_purchase)
WHERE order_status = 'delivered'
  AND purchase_ts >= '2018-01-01'
  AND purchase_ts <  '2018-02-01';

-- AFTER: use the delivery index
EXPLAIN ANALYZE
SELECT COUNT(*) AS delivered_orders
FROM orders FORCE INDEX (idx_orders_status_ts)
WHERE order_status = 'delivered'
  AND purchase_ts >= '2018-01-01'
  AND purchase_ts <  '2018-02-01';
-- Result:  both count 7,069 delivered orders. Without the index MySQL scans all 99,441 rows; with it,
--          a covering index range scan reads only 7,069 rows - about 10x faster on every machine we ran
--          (MacBook: 23 ms -> 2.3 ms; test server: 32-49 ms -> 3-4 ms).
-- Insight: Both statements answer the same delivery question. EXPLAIN ANALYZE
--          shows whether the indexed version reads fewer rows and finishes faster.


-- =====================================================================
-- S6 | ADVANCED | CTEs + UNION ALL + 3-table JOIN
-- Question: Do late deliveries receive lower review scores than on-time orders?
-- =====================================================================
WITH delivered AS (
    SELECT
        o.order_id,
        DATEDIFF(o.delivered_customer_ts, o.estimated_delivery_date) AS days_vs_estimate,
        DATEDIFF(o.delivered_customer_ts, o.purchase_ts) AS days_to_deliver
    FROM orders AS o
    WHERE o.order_status = 'delivered'
      AND o.delivered_customer_ts IS NOT NULL
),
delivery_groups AS (
    SELECT order_id, days_to_deliver, 'On time or early' AS delivery_band, 1 AS band_order
    FROM delivered
    WHERE days_vs_estimate <= 0

    UNION ALL

    SELECT order_id, days_to_deliver, 'Late' AS delivery_band, 2 AS band_order
    FROM delivered
    WHERE days_vs_estimate > 0
)
SELECT
    d.delivery_band,
    COUNT(*) AS orders,
    ROUND(AVG(d.days_to_deliver), 1) AS avg_days_to_deliver,
    ROUND(AVG(r.score), 2) AS avg_review,
    ROUND(100 * AVG(r.score <= 2), 1) AS pct_1_or_2_star
FROM delivery_groups AS d
JOIN order_review AS orv ON orv.order_id = d.order_id
JOIN review AS r ON r.review_id = orv.review_id
GROUP BY d.delivery_band, d.band_order
ORDER BY d.band_order;
-- Result:  89,944 on-time/early orders average 4.29 stars (9.3% are 1-2 stars); 6,409 late orders
--          average 2.27 stars with 62.4% 1-2 stars, and took 33.8 days vs 10.9.
-- Insight: The first CTE calculates delivery timing. UNION ALL then separates
--          orders into two simple groups before comparing their review scores.


-- =====================================================================
-- S7 | ADVANCED | VIEW over a 4-table JOIN + derived table
-- Question: Which states have the slowest deliveries and the highest freight cost?
-- =====================================================================
CREATE OR REPLACE VIEW vw_state_delivery AS
SELECT
    z.state,
    COUNT(*) AS delivered_orders,
    ROUND(AVG(DATEDIFF(o.delivered_customer_ts, o.purchase_ts)), 1)
        AS avg_days_to_deliver,
    ROUND(100 * AVG(o.delivered_customer_ts > o.estimated_delivery_date), 1)
        AS late_pct,
    ROUND(AVG(f.freight_cost), 2) AS avg_freight_cost
FROM orders AS o
JOIN customer AS c ON c.customer_id = o.customer_id
JOIN zip_code AS z ON z.zip_code_prefix = c.zip_code_prefix
JOIN (
    SELECT
        order_id,
        SUM(quantity * unit_freight) AS freight_cost
    FROM order_item
    GROUP BY order_id
) AS f ON f.order_id = o.order_id
WHERE o.order_status = 'delivered'
  AND o.delivered_customer_ts IS NOT NULL
GROUP BY z.state;

SELECT * FROM vw_state_delivery ORDER BY avg_days_to_deliver DESC;
-- Result:  RR (29.3 days), AP (27.2) and AM (26.4) wait longest; SP is fastest at 8.7 days.
--          Freight is highest in PB (R$48.84) and RR (R$48.34) vs R$17.33 in SP.
-- Insight: The derived table calculates freight per order first. The view then
--          summarizes delivery performance and average freight cost by state.
