"""aimaan.py - Aimaan Khan - SELLERS & QUALITY tab.
Charts: seller scorecard scatter + drill-down (A7 view), category 1-star rate vs
platform (A6), sellers below their state's average (A5).
Each endpoint is the parameterised version of the query in queries/aimaan_queries.sql.
"""
import re

from flask import Blueprint, abort, jsonify

from db import payload
from members import float_arg, int_arg, order_filter, states

bp = Blueprint("aimaan", __name__, url_prefix="/api/aimaan")


def _state_sql(col):
    st = states()
    return (f" AND {col} IN ({','.join(['%s'] * len(st))})" if st else ""), st


@bp.get("/scorecard")
def scorecard():
    # A7: read the seller scorecard view (all-time; the state filter uses the seller's state)
    min_orders = int_arg("min_orders", 20, 1, 500)
    st_sql, st = _state_sql("state")
    sql = f"""
SELECT seller_id, city, state, orders, items_sold, revenue, reviews, avg_score, late_handoff_pct
FROM vw_seller_scorecard
WHERE orders >= %s AND avg_score IS NOT NULL{st_sql}
ORDER BY revenue DESC"""
    return jsonify(payload(sql, [min_orders] + st, query_id="A7"))


@bp.get("/seller/<seller_id>")
def seller_detail(seller_id):
    # drill-down for one seller: monthly revenue and average review (uses idx_item_seller)
    if not re.fullmatch(r"[0-9a-f]{32}", seller_id):
        abort(400)
    sql = """
WITH sales AS (
    SELECT DATE_FORMAT(o.purchase_ts, '%%Y-%%m') AS ym,
           COUNT(DISTINCT oi.order_id) AS orders,
           ROUND(SUM(oi.quantity * oi.unit_price), 2) AS revenue
    FROM order_item oi
    JOIN orders o ON o.order_id = oi.order_id
    WHERE oi.seller_id = %s AND o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY ym
),
scores AS (
    SELECT DATE_FORMAT(o.purchase_ts, '%%Y-%%m') AS ym, ROUND(AVG(r.score), 2) AS avg_score
    FROM shipment sh
    JOIN orders o         ON o.order_id = sh.order_id
    JOIN order_review orv ON orv.order_id = sh.order_id
    JOIN review r         ON r.review_id = orv.review_id
    WHERE sh.seller_id = %s
    GROUP BY ym
)
SELECT s.ym, s.orders, s.revenue, sc.avg_score
FROM sales s LEFT JOIN scores sc ON sc.ym = s.ym
ORDER BY s.ym"""
    return jsonify(payload(sql, [seller_id, seller_id], query_id="A7-drill"))


@bp.get("/one_star")
def one_star():
    # A6: categories whose 1-star share beats the platform average (scalar subquery in HAVING)
    min_reviews = int_arg("min_reviews", 500, 50, 5000)
    f_sql, params = order_filter()
    sql = f"""
SELECT ct.category_name_en AS category, COUNT(*) AS reviews,
       ROUND(100 * AVG(r.score = 1), 1) AS one_star_pct,
       ROUND(AVG(r.score), 2) AS avg_score,
       ROUND(100 * (SELECT AVG(score = 1) FROM review), 1) AS platform_one_star_pct
FROM category ct
JOIN product p        ON p.category_name = ct.category_name
JOIN order_item oi    ON oi.product_id = p.product_id
JOIN orders o         ON o.order_id = oi.order_id
JOIN customer c       ON c.customer_id = o.customer_id
JOIN zip_code z       ON z.zip_code_prefix = c.zip_code_prefix
JOIN order_review orv ON orv.order_id = oi.order_id
JOIN review r         ON r.review_id = orv.review_id
WHERE 1 = 1{f_sql}
GROUP BY ct.category_name_en
HAVING COUNT(*) >= %s
ORDER BY one_star_pct DESC"""
    return jsonify(payload(sql, params + [min_reviews], query_id="A6"))


@bp.get("/underperformers")
def underperformers():
    # A5: sellers more than `gap` stars below the average seller in their own state (correlated)
    gap = float_arg("gap", 0.5, 0.1, 2.0)
    min_reviews = int_arg("min_reviews", 50, 10, 500)
    st_sql, st = _state_sql("ss.state")
    sql = f"""
WITH seller_stats AS (
    SELECT sh.seller_id, z.state, s.city, COUNT(*) AS reviews, AVG(r.score) AS avg_score
    FROM shipment sh
    JOIN order_review orv ON orv.order_id = sh.order_id
    JOIN review r         ON r.review_id = orv.review_id
    JOIN seller s         ON s.seller_id = sh.seller_id
    JOIN zip_code z       ON z.zip_code_prefix = s.zip_code_prefix
    GROUP BY sh.seller_id, z.state, s.city
)
SELECT ss.seller_id, ss.state, ss.city, ss.reviews, ROUND(ss.avg_score, 2) AS avg_score,
       ROUND((SELECT AVG(s2.avg_score) FROM seller_stats s2
              WHERE s2.state = ss.state AND s2.reviews >= 20), 2) AS state_seller_avg
FROM seller_stats ss
WHERE ss.reviews >= %s{st_sql}
  AND ss.avg_score < (SELECT AVG(s2.avg_score) FROM seller_stats s2
                      WHERE s2.state = ss.state AND s2.reviews >= 20) - %s
ORDER BY ss.avg_score
LIMIT 25"""
    return jsonify(payload(sql, [min_reviews] + st + [gap], query_id="A5"))
