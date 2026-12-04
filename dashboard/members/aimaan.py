"""aimaan.py - Aimaan Khan - Sellers & quality: 2 charts (A6, A7)."""
from members import filters, state_only

CHARTS = [
    {
        "id": "A6", "theme": "Sellers & quality",
        "intro": "Which categories and sellers hurt customer satisfaction? A subquery compares each category to the platform, and a view scores every seller.", "owner": "Aimaan Khan", "type": "hbar", "x": "category",
        "title": "Categories with the most 1-star reviews",
        "question": "Which product categories get the most 1-star reviews?",
        "technique": "CTE + subquery in HAVING",
        "series": [["one_star_pct", "% 1-star reviews"]], "ref": ["platform_one_star_pct", "platform average"],
    },
    {
        "id": "A7", "theme": "Sellers & quality", "owner": "Aimaan Khan", "type": "bar", "x": "tier",
        "title": "Late shipping vs seller rating",
        "question": "Do sellers who ship late also get worse reviews?",
        "technique": "VIEW vw_seller_scorecard + CASE",
        "series": [["avg_late_handoff_pct", "% late hand-offs"]], "note": "all-time, seller's state",
    },
]


def A6():
    f, p = filters()
    sql = f"""
WITH reviewed_items AS (
    SELECT ct.category_name_en                       AS category,
           CASE WHEN r.score = 1 THEN 1 ELSE 0 END    AS is_one_star
    FROM category ct
    JOIN product pr       ON pr.category_name = ct.category_name
    JOIN order_item oi    ON oi.product_id = pr.product_id
    JOIN orders o         ON o.order_id = oi.order_id
    JOIN customer c       ON c.customer_id = o.customer_id
    JOIN zip_code z       ON z.zip_code_prefix = c.zip_code_prefix
    JOIN order_review orv ON orv.order_id = oi.order_id
    JOIN review r         ON r.review_id = orv.review_id
    WHERE 1 = 1{f}
)
SELECT category,
       COUNT(*) AS reviews,
       ROUND(100 * SUM(is_one_star) / COUNT(*), 1) AS one_star_pct,
       ROUND(100 * (SELECT AVG(CASE WHEN score = 1 THEN 1 ELSE 0 END) FROM review), 1) AS platform_one_star_pct
FROM reviewed_items
GROUP BY category
HAVING COUNT(*) >= 500
   AND AVG(is_one_star) > (SELECT AVG(CASE WHEN score = 1 THEN 1 ELSE 0 END) FROM review)
ORDER BY one_star_pct DESC"""
    return sql, p


def A7():
    f, p = state_only("state")
    sql = f"""
SELECT CASE WHEN avg_score >= 4.5 THEN 'A: 4.5+'
            WHEN avg_score >= 4   THEN 'B: 4.0-4.5'
            WHEN avg_score >= 3   THEN 'C: 3.0-4.0'
            ELSE 'D: below 3' END AS tier,
       COUNT(*) AS sellers,
       ROUND(SUM(revenue), 2) AS revenue,
       ROUND(AVG(late_handoff_pct), 1) AS avg_late_handoff_pct
FROM vw_seller_scorecard
WHERE orders >= 20{f}
GROUP BY tier
ORDER BY tier"""
    return sql, p
