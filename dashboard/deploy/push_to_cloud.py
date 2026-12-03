"""
push_to_cloud.py - copy our finished 11-table olist database (+ the 3 views) from your
local MySQL to a free cloud MySQL (TiDB Cloud Starter), so the dashboard can run on Render.

Run from the dashboard folder:
    python3 deploy/push_to_cloud.py --host <TiDB host> --user <TiDB user> --password <TiDB password>
Local login comes from the same .env the dashboard uses.
"""
import argparse
import sys
from pathlib import Path

import certifi
import pymysql

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from db import get_connection  # noqa: E402  local connection (reads .env)

# parents before children, so foreign keys line up
TABLES = ["zip_code", "customer", "seller", "category", "product", "orders",
          "shipment", "order_item", "payment", "review", "order_review"]
VIEWS = ["vw_customer_summary", "vw_seller_scorecard", "vw_state_delivery"]
BATCH = 5000

ap = argparse.ArgumentParser()
ap.add_argument("--host", required=True)
ap.add_argument("--port", type=int, default=4000)            # TiDB Cloud uses 4000
ap.add_argument("--user", required=True)
ap.add_argument("--password", required=True)
ap.add_argument("--db", default="olist")
ap.add_argument("--no-ssl", action="store_true", help="only for testing against a local server")
a = ap.parse_args()

src = get_connection()
ssl = {} if a.no_ssl else dict(ssl_ca=certifi.where(), ssl_verify_cert=True, ssl_verify_identity=True)
dst = pymysql.connect(host=a.host, port=a.port, user=a.user, password=a.password, autocommit=True, **ssl)

with src.cursor() as s, dst.cursor() as d:
    d.execute(f"CREATE DATABASE IF NOT EXISTS `{a.db}`")
    d.execute(f"USE `{a.db}`")
    d.execute("SET FOREIGN_KEY_CHECKS = 0")
    for v in VIEWS:
        d.execute(f"DROP VIEW IF EXISTS `{v}`")
    for t in reversed(TABLES):
        d.execute(f"DROP TABLE IF EXISTS `{t}`")

    for t in TABLES:
        # same table definition (columns, keys, indexes) as the local database
        s.execute(f"SHOW CREATE TABLE `{t}`")
        d.execute(list(s.fetchone().values())[1])
        s.execute(f"SELECT COUNT(*) AS n FROM `{t}`")
        total = s.fetchone()["n"]
        s.execute(f"SELECT * FROM `{t}`")
        cols = [c[0] for c in s.description]
        sql = f"INSERT INTO `{t}` ({', '.join(f'`{c}`' for c in cols)}) VALUES ({', '.join(['%s'] * len(cols))})"
        done = 0
        while True:
            rows = s.fetchmany(BATCH)
            if not rows:
                break
            d.executemany(sql, [tuple(r[c] for c in cols) for r in rows])
            done += len(rows)
            print(f"\r{t:<13} {done:>9,} / {total:,}", end="", flush=True)
        print()

    for v in VIEWS:
        # view SQL without the local DEFINER, which the cloud user can't own
        s.execute(f"SELECT VIEW_DEFINITION AS q FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = %s", (v,))
        row = s.fetchone()
        if row:
            s.execute("SELECT DATABASE() AS db")
            q = row["q"].replace(f"`{s.fetchone()['db']}`.", "")   # drop the local database name from table references
            d.execute(f"CREATE VIEW `{v}` AS {q}")
            print(f"view {v} created")
    d.execute("SET FOREIGN_KEY_CHECKS = 1")
    for t in TABLES:
        d.execute(f"ANALYZE TABLE `{t}`")   # fresh statistics, otherwise the optimizer picks slow join orders
        d.fetchall()
    print("statistics updated")

print("Done - cloud database is ready.")
