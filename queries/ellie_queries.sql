-- =====================================================================
-- ellie_queries.sql - Ellie Le
-- Theme: SALES TRENDS 
-- 2 basic + 6 advanced
-- Run after sql/01_load.sql -> 02_schema.sql -> 03_Cleaning.sql -> 05_indexes.sql
-- Results are saved in results/ellie_results.txt
-- =====================================================================
USE olist;


-- =====================================================================
-- E1 | BASIC | GROUP BY + COUNT                       (mid-presentation)
-- Question: How many orders are in each order status?
-- =====================================================================
SELECT order_status,
       COUNT(*) AS order_count
FROM orders
GROUP BY order_status
ORDER BY order_count DESC;


-- =====================================================================
-- E2 | BASIC | GROUP BY + SUM/AVG                     (mid-presentation)
-- Question: What is the total and average payment value per payment type?
-- =====================================================================
SELECT payment_type,
       COUNT(*)                     AS payment_count,
       ROUND(SUM(payment_value), 2) AS total_value,
       ROUND(AVG(payment_value), 2) AS avg_value
FROM payment
GROUP BY payment_type
ORDER BY total_value DESC;


-- =====================================================================
-- E3 | ADVANCED | 3-table JOIN + GROUP BY + HAVING    (mid-presentation)
-- Question: Which product categories made at least R$100,000 in revenue?
-- =====================================================================
SELECT c.category_name_en                          AS category,
       ROUND(SUM(oi.quantity * oi.unit_price), 2)  AS revenue
FROM order_item oi
JOIN product  p ON oi.product_id   = p.product_id
JOIN category c ON p.category_name = c.category_name
GROUP BY c.category_name, c.category_name_en
HAVING SUM(oi.quantity * oi.unit_price) >= 100000
ORDER BY revenue DESC;

-- =====================================================================
-- E4 | ADVANCED | 4-table JOIN + HAVING on a ratio    (mid-presentation)
-- Question: Which sellers (30+ shipments) hand orders to the carrier late too often?
-- =====================================================================
SELECT s.seller_id,
       z.state,
       COUNT(*)                                                           AS shipments,
       SUM(o.delivered_carrier_ts > sh.shipping_limit_ts)                 AS late_shipments,
       ROUND(100 * AVG(o.delivered_carrier_ts > sh.shipping_limit_ts), 1) AS late_pct
FROM shipment sh
JOIN orders   o ON sh.order_id       = o.order_id
JOIN seller   s ON sh.seller_id      = s.seller_id
JOIN zip_code z ON s.zip_code_prefix = z.zip_code_prefix
WHERE o.order_status = 'delivered'
  AND o.delivered_carrier_ts IS NOT NULL
GROUP BY s.seller_id, z.state
HAVING COUNT(*) >= 30
   AND AVG(o.delivered_carrier_ts > sh.shipping_limit_ts) > 0.10
ORDER BY late_pct DESC
LIMIT 10;


-- =====================================================================
-- E5 | ADVANCED | SUBQUERY (scalar subquery inside HAVING)               (final presentation)
-- Question: Which days had more than double the average daily orders?
-- =====================================================================
SELECT DATE(o.purchase_ts) AS order_day,
       COUNT(*)            AS orders
FROM orders o
WHERE o.order_status NOT IN ('canceled', 'unavailable')
  AND o.purchase_ts >= '2017-01-01' AND o.purchase_ts < '2018-09-01'
GROUP BY order_day
HAVING COUNT(*) > 2 * (SELECT COUNT(*) / COUNT(DISTINCT DATE(purchase_ts))   -- average orders per day
                       FROM orders
                       WHERE order_status NOT IN ('canceled', 'unavailable')
                         AND purchase_ts >= '2017-01-01' AND purchase_ts < '2018-09-01')
ORDER BY orders DESC
LIMIT 10;


-- =====================================================================
-- E6 | ADVANCED | CTE (WITH ... AS)                                      (final presentation)
-- Question: Which months earned more than the average month?
-- =====================================================================
WITH monthly AS (
    SELECT DATE_FORMAT(o.purchase_ts, '%Y-%m')         AS ym,
           ROUND(SUM(oi.quantity * oi.unit_price), 2)  AS revenue
    FROM orders o
    JOIN order_item oi ON oi.order_id = o.order_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
      AND o.purchase_ts >= '2017-01-01' AND o.purchase_ts < '2018-09-01'
    GROUP BY ym
)
SELECT ym, revenue
FROM monthly
WHERE revenue > (SELECT AVG(revenue) FROM monthly)
ORDER BY ym;


-- =====================================================================
-- E7 | ADVANCED | WINDOW FUNCTION (SUM OVER, running total)             (final presentation)
-- Question: How much revenue had we earned in total by the end of each month?
-- =====================================================================
WITH monthly AS (
    SELECT DATE_FORMAT(o.purchase_ts, '%Y-%m')  AS ym,
           SUM(oi.quantity * oi.unit_price)     AS revenue
    FROM orders o
    JOIN order_item oi ON oi.order_id = o.order_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
      AND o.purchase_ts >= '2017-01-01' AND o.purchase_ts < '2018-09-01'
    GROUP BY ym
)
SELECT ym,
       ROUND(revenue, 2)                          AS revenue,
       ROUND(SUM(revenue) OVER (ORDER BY ym), 2)  AS running_revenue    -- total so far
FROM monthly
ORDER BY ym;


-- =====================================================================
-- E8 | ADVANCED | WINDOW FUNCTION (RANK OVER PARTITION BY)              (final presentation)
-- Question: Which were the 3 best months of each year?
-- =====================================================================
WITH monthly AS (
    SELECT YEAR(o.purchase_ts)                      AS yr,
           DATE_FORMAT(o.purchase_ts, '%Y-%m')      AS ym,
           ROUND(SUM(oi.quantity * oi.unit_price), 2) AS revenue
    FROM orders o
    JOIN order_item oi ON oi.order_id = o.order_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
      AND o.purchase_ts >= '2017-01-01' AND o.purchase_ts < '2018-09-01'
    GROUP BY yr, ym
),
ranked AS (
    SELECT yr, ym, revenue,
           RANK() OVER (PARTITION BY yr ORDER BY revenue DESC) AS rank_in_year   -- restarts each year
    FROM monthly
)
SELECT yr, rank_in_year, ym, revenue
FROM ranked
WHERE rank_in_year <= 3
ORDER BY yr, rank_in_year;