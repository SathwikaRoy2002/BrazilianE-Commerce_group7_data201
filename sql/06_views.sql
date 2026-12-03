-- =====================================================================
-- 06_views.sql
-- Step 6 of 6: the 3 views the dashboard reads (charts A7, D8, S7).
-- Same definitions as in the members' query files; safe to re-run.
-- =====================================================================
USE olist;

-- Aimaan, A7 (queries/aimaan_queries.sql)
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

-- Drumil, D6 (queries/drumil_queries.sql)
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

-- Sathwika, S7 (queries/sathwika_queries.sql)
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
