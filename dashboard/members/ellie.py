"""ellie.py - Ellie Le - Sales trends: 2 charts (E6, E7)."""
from members import filters

CHARTS = [
    {
        "id": "E6", "theme": "Sales trends", "owner": "Ellie Le", "type": "bar", "x": "ym",
        "title": "Months that beat the average month",
        "question": "Which months earned more than the average month?",
        "technique": "CTE + subquery (average of the CTE)",
        "series": [["revenue", "Revenue (R$)"]], "ref": ["avg_month", "Average month"],
    },
    {
        "id": "E7", "theme": "Sales trends", "owner": "Ellie Le", "type": "line", "x": "ym",
        "title": "Total revenue earned so far",
        "question": "How much revenue had we earned in total by the end of each month?",
        "technique": "CTE + window function SUM() OVER (running total)",
        "series": [["running_revenue", "Revenue so far (R$)"]], "peak": False,
    },
]


def E6():
    # same CTE as queries/ellie_queries.sql E6; all months are returned so the chart can show which beat the average
    f, p = filters()
    sql = f"""
WITH monthly AS (
    SELECT DATE_FORMAT(o.purchase_ts, '%%Y-%%m')        AS ym,
           ROUND(SUM(oi.quantity * oi.unit_price), 2)  AS revenue
    FROM orders o
    JOIN customer c    ON c.customer_id = o.customer_id
    JOIN zip_code z    ON z.zip_code_prefix = c.zip_code_prefix
    JOIN order_item oi ON oi.order_id = o.order_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable'){f}
    GROUP BY ym
)
SELECT ym, revenue,
       ROUND((SELECT AVG(revenue) FROM monthly), 2) AS avg_month
FROM monthly
ORDER BY ym"""
    return sql, p


def E7():
    # same as queries/ellie_queries.sql E7: running total with SUM() OVER (ORDER BY month)
    f, p = filters()
    sql = f"""
WITH monthly AS (
    SELECT DATE_FORMAT(o.purchase_ts, '%%Y-%%m')  AS ym,
           SUM(oi.quantity * oi.unit_price)      AS revenue
    FROM orders o
    JOIN customer c    ON c.customer_id = o.customer_id
    JOIN zip_code z    ON z.zip_code_prefix = c.zip_code_prefix
    JOIN order_item oi ON oi.order_id = o.order_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable'){f}
    GROUP BY ym
)
SELECT ym,
       ROUND(revenue, 2)                          AS revenue,
       ROUND(SUM(revenue) OVER (ORDER BY ym), 2)  AS running_revenue
FROM monthly
ORDER BY ym"""
    return sql, p
