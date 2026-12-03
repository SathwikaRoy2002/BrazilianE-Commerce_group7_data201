"""drumil.py - Drumil Patil - Customers: 2 charts (D5, D8)."""
from members import filters, state_only

CB = {"light": ["#0072B2", "#E69F00"], "dark": ["#56B4E9", "#E69F00"]}   # colour-blind safe blue/orange

CHARTS = [
    {
        "id": "D5", "theme": "Customers", "palette": CB, "owner": "Drumil Patil", "type": "bar", "x": "ym",
        "title": "New customers each month",
        "question": "How many new customers did Olist gain each month, and how fast did the total grow?",
        "technique": "CTE + window function SUM() OVER (running total)",
        "series": [["new_customers", "New customers"]],
        "extra": [["total_customers_so_far", "Customers so far"]],
    },
    {
        "id": "D8", "theme": "Customers", "palette": CB, "owner": "Drumil Patil", "type": "bar", "x": "spend_band",
        "title": "Customers vs revenue by spending level",
        "question": "How are customers spread across spending levels, and which level brings the most revenue?",
        "technique": "VIEW vw_customer_summary + CASE bands + scalar subqueries",
        "series": [["pct_of_customers", "% of customers"], ["pct_of_revenue", "% of revenue"]],
        "extra": [["customers", "Customers"], ["revenue", "Revenue (R$)"]],
        "note": "reads the view, so it covers all months",
    },
]


def D5():
    # same as queries/drumil_queries.sql D5; month/state filters apply to each person's first purchase
    f, p = filters(o="fb", z="fb")
    sql = f"""
WITH first_buy AS (
    SELECT c.customer_unique_id,
           MIN(z.state)        AS state,
           MIN(o.purchase_ts)  AS purchase_ts          -- the day each person first bought
    FROM customer c
    JOIN zip_code z    ON z.zip_code_prefix = c.zip_code_prefix
    JOIN orders o      ON o.customer_id = c.customer_id
    JOIN order_item oi ON oi.order_id = o.order_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY c.customer_unique_id
),
monthly AS (
    SELECT DATE_FORMAT(fb.purchase_ts, '%%Y-%%m') AS ym,
           COUNT(*)                              AS new_customers
    FROM first_buy fb
    WHERE 1 = 1{f}
    GROUP BY ym
)
SELECT ym, new_customers,
       SUM(new_customers) OVER (ORDER BY ym) AS total_customers_so_far   -- running total
FROM monthly
ORDER BY ym"""
    return sql, p


def D8():
    # same as queries/drumil_queries.sql D8 (reads the view); the state filter narrows both the bands and the totals
    f, p = state_only("state")
    sql = f"""
SELECT CASE WHEN total_spent < 50  THEN '1. Under R$50'
            WHEN total_spent < 100 THEN '2. R$50-99'
            WHEN total_spent < 200 THEN '3. R$100-199'
            WHEN total_spent < 500 THEN '4. R$200-499'
            ELSE                        '5. R$500+' END                         AS spend_band,
       COUNT(*)                                                                 AS customers,
       ROUND(100 * COUNT(*) / (SELECT COUNT(*) FROM vw_customer_summary WHERE 1 = 1{f}), 1) AS pct_of_customers,
       ROUND(SUM(total_spent), 2)                                               AS revenue,
       ROUND(100 * SUM(total_spent) / (SELECT SUM(total_spent) FROM vw_customer_summary WHERE 1 = 1{f}), 1) AS pct_of_revenue
FROM vw_customer_summary
WHERE 1 = 1{f}
GROUP BY spend_band
ORDER BY spend_band"""
    return sql, p * 3 if p else []
