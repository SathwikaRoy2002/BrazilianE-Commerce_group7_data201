"""
app.py - Group 7 Olist dashboard, SIMPLE version (8 charts, 2 per member).
Run:  python3 app.py  (from this folder)   then open http://127.0.0.1:5001
Each member file in members/ holds that member's chart settings and SQL.
"""
import os
import re
import sys
import threading
from pathlib import Path

from flask import Flask, abort, jsonify, render_template, request

sys.path.insert(0, str(Path(__file__).resolve().parent))
from db import payload  # noqa: E402
from members import aimaan, drumil, ellie, sathwika, filters  # noqa: E402

app = Flask(__name__)
app.json.sort_keys = False

MEMBERS = [ellie, drumil, aimaan, sathwika]
CHARTS = [c for m in MEMBERS for c in m.CHARTS]           # chart settings shown on the page
SQL = {c["id"]: getattr(m, c["id"]) for m in MEMBERS for c in m.CHARTS}   # chart id -> SQL builder (with filters)
QUERY_DIR = Path(__file__).resolve().parent.parent / "queries"


def load_file_queries():
    """Read each chart's query exactly as written in queries/<member>_queries.sql.
    Returns {id: (text shown on the page, statement that is run)}."""
    out = {}
    for f in QUERY_DIR.glob("*_queries.sql"):
        lines = f.read_text(encoding="utf-8").splitlines()
        for i, line in enumerate(lines):
            m = re.match(r"-- ([A-Z]\d+) \|", line)
            if not m or m.group(1) not in SQL or m.group(1).startswith("D"):   # Drumil keeps his dashboard queries
                continue
            j = i + 1
            while not lines[j].startswith("-- ====="):   # skip the question / how notes
                j += 1
            body = []
            for line2 in lines[j + 1:]:
                if line2.startswith(("-- Result", "-- =====")):
                    break
                body.append(line2)
            text = "\n".join(body).strip()
            stmts = [x.strip() for x in re.split(r";[ \t]*(?:--[^\n]*)?\n", text + "\n") if x.strip()]
            out[m.group(1)] = (text, stmts[-1].rstrip(";"))   # a view file shows CREATE VIEW + SELECT, runs the SELECT
    return out


FILE_SQL = load_file_queries()


def no_filters():
    # the page's default view: all 20 months and all states
    return (request.args.get("start", "2017-01") == "2017-01" and request.args.get("end", "2018-08") == "2018-08"
            and not request.args.get("state"))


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
    if no_filters() and chart_id in FILE_SQL:
        # default view: run the member's query exactly as it is in their queries file
        text, run = FILE_SQL[chart_id]
        out = payload(run, None, cache=True)
        out["sql"] = text
        out["source"] = "queries file"
        return jsonify(out)
    sql, params = SQL[chart_id]()   # a filter is set: same query with the filter added
    return jsonify(payload(sql, params, cache=True))


# quick picks on the page: run every chart for these once at startup so visitors get cached answers
PRESETS = [("2017-01", "2018-08"), ("2017-01", "2017-12"), ("2018-01", "2018-08"), ("2017-10", "2017-12")]


def warm_up():
    # background thread: fill the query cache (slow cloud database) before anyone opens the page
    client = app.test_client()
    client.get("/api/tables")
    for start, end in PRESETS:
        for cid in ["home"] + list(SQL):
            try:
                client.get(f"/api/{cid}?start={start}&end={end}&state=")
            except Exception as e:  # one failed query should not stop the rest
                print(f"warm-up {cid} {start}-{end} failed: {e}", flush=True)
    print("warm-up done - all charts cached", flush=True)


if os.getenv("OLIST_DB_SSL") == "1":   # only on the hosted (Render + TiDB) version
    threading.Thread(target=warm_up, daemon=True).start()


if __name__ == "__main__":
    app.run(debug=True, port=int(os.getenv("PORT", "5001")))
