"""sathwika.py - Sathwika Roy Tulasi - Delivery: 2 charts (S6, S7)."""
from members import filters

CHARTS = [
    {
        "id": "S6", "theme": "Delivery", "owner": "Sathwika Roy Tulasi", "type": "bar", "x": "delivery_band",
        "title": "Reviews for late vs on-time orders",
        "question": "Do late deliveries receive lower review scores than on-time orders?",
        "technique": "CTEs + UNION ALL + 3-table join",
        "series": [["avg_review", "Average review (stars)"]],
        "extra": [["orders", "Orders"], ["pct_1_or_2_star", "1-2 star reviews (%)"], ["avg_days_to_deliver", "Avg days to deliver"]],
    },
    {
        "id": "S7", "theme": "Delivery", "owner": "Sathwika Roy Tulasi", "type": "hbar", "x": "state",
        "title": "Slowest states to deliver to",
        "question": "Which states have the slowest deliveries and the highest freight cost?",
        "technique": "VIEW vw_state_delivery (4-table join + derived table)",
        "series": [["avg_days_to_deliver", "Avg days to deliver"]],
        "extra": [["avg_freight_cost", "Avg freight (R$)"], ["late_pct", "Late deliveries (%)"], ["delivered_orders", "Delivered orders"]],
        "note": "reads the view, so it covers all months",
    },
]


def S6():
    # same as queries/sathwika_queries.sql S6, plus the dashboard's month/state filters
    f, p = filters()
    sql = f"""
WITH delivered AS (
    SELECT o.order_id,
           DATEDIFF(o.delivered_customer_ts, o.estimated_delivery_date) AS days_vs_estimate,
           DATEDIFF(o.delivered_customer_ts, o.purchase_ts)            AS days_to_deliver
    FROM orders o
    JOIN customer c ON c.customer_id = o.customer_id
    JOIN zip_code z ON z.zip_code_prefix = c.zip_code_prefix
    WHERE o.order_status = 'delivered' AND o.delivered_customer_ts IS NOT NULL{f}
),
delivery_groups AS (
    SELECT order_id, days_to_deliver, 'On time or early' AS delivery_band, 1 AS band_order
    FROM delivered WHERE days_vs_estimate <= 0
    UNION ALL
    SELECT order_id, days_to_deliver, 'Late' AS delivery_band, 2 AS band_order
    FROM delivered WHERE days_vs_estimate > 0
)
SELECT d.delivery_band,
       COUNT(*)                            AS orders,
       ROUND(AVG(d.days_to_deliver), 1)    AS avg_days_to_deliver,
       ROUND(AVG(r.score), 2)              AS avg_review,
       ROUND(100 * AVG(r.score <= 2), 1)   AS pct_1_or_2_star
FROM delivery_groups d
JOIN order_review orv ON orv.order_id = d.order_id
JOIN review r         ON r.review_id = orv.review_id
GROUP BY d.delivery_band, d.band_order
ORDER BY d.band_order"""
    return sql, p


def S7():
    # reads Sathwika's view directly (queries/sathwika_queries.sql S7); one bar per state
    sql = """
SELECT state, delivered_orders, avg_days_to_deliver, late_pct, avg_freight_cost
FROM vw_state_delivery
ORDER BY avg_days_to_deliver DESC"""
    return sql, []
