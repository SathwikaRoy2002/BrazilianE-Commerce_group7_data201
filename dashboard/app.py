"""
app.py - Group 7 Olist dashboard, SIMPLE version (8 charts, 2 per member).
Run:  python3 app.py  (from this folder)   then open http://127.0.0.1:5001
Each member file in members/ holds that member's chart settings and SQL.
"""
import os
import sys
from pathlib import Path

from flask import Flask, abort, jsonify, render_template

sys.path.insert(0, str(Path(__file__).resolve().parent))
from db import payload  # noqa: E402
from members import aimaan, drumil, ellie, sathwika, filters  # noqa: E402

app = Flask(__name__)
app.json.sort_keys = False

MEMBERS = [ellie, drumil, aimaan, sathwika]
CHARTS = [c for m in MEMBERS for c in m.CHARTS]           # chart settings shown on the page
SQL = {c["id"]: getattr(m, c["id"]) for m in MEMBERS for c in m.CHARTS}   # chart id -> SQL builder


@app.get("/")
def index():
    return render_template("index.html", charts=CHARTS)


@app.get("/api/home")
def home():
    # headline numbers for the landing page (react to the filters)
    f, p = filters()
    sql = f"""
SELECT COUNT(DISTINCT o.order_id) AS orders,
       COUNT(DISTINCT c.customer_unique_id) AS customers,
       COUNT(DISTINCT oi.seller_id) AS sellers,
       COUNT(DISTINCT oi.product_id) AS products,
       ROUND(SUM(oi.quantity * oi.unit_price), 2) AS revenue,
       ROUND(SUM(oi.quantity * oi.unit_price) / COUNT(DISTINCT o.order_id), 2) AS avg_order_value
FROM orders o
JOIN customer c    ON c.customer_id = o.customer_id
JOIN zip_code z    ON z.zip_code_prefix = c.zip_code_prefix
JOIN order_item oi ON oi.order_id = o.order_id
WHERE o.order_status NOT IN ('canceled', 'unavailable'){f}"""
    return jsonify(payload(sql, p))


@app.get("/api/tables")
def tables():
    # final row count of every table in our 3NF schema
    sql = """
SELECT 'zip_code' AS tbl, COUNT(*) AS n FROM zip_code UNION ALL
SELECT 'customer', COUNT(*) FROM customer UNION ALL
SELECT 'seller', COUNT(*) FROM seller UNION ALL
SELECT 'category', COUNT(*) FROM category UNION ALL
SELECT 'product', COUNT(*) FROM product UNION ALL
SELECT 'orders', COUNT(*) FROM orders UNION ALL
SELECT 'shipment', COUNT(*) FROM shipment UNION ALL
SELECT 'order_item', COUNT(*) FROM order_item UNION ALL
SELECT 'payment', COUNT(*) FROM payment UNION ALL
SELECT 'review', COUNT(*) FROM review UNION ALL
SELECT 'order_review', COUNT(*) FROM order_review"""
    return jsonify(payload(sql))


@app.get("/api/<chart_id>")
def data(chart_id):
    # run the member's SQL with the current filters and return the rows + the SQL text
    if chart_id not in SQL:
        abort(404)
    sql, params = SQL[chart_id]()
    return jsonify(payload(sql, params, cache=True))


if __name__ == "__main__":
    app.run(debug=True, port=int(os.getenv("PORT", "5001")))
