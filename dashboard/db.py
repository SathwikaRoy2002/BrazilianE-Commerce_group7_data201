"""db.py - shared MySQL helper (same pattern as the in-class flask_mysql_chart demo)."""
import os
import time
from pathlib import Path

import pymysql

# load dashboard/.env (KEY=VALUE lines) so nobody hard-codes a password
_env = Path(__file__).with_name(".env")
if _env.exists():
    for _line in _env.read_text().splitlines():
        if "=" in _line and not _line.strip().startswith("#"):
            _k, _v = _line.split("=", 1)
            os.environ.setdefault(_k.strip(), _v.strip())

_CACHE = {}


def get_connection():
    kw = dict(
        host=os.getenv("OLIST_DB_HOST", "localhost"),
        port=int(os.getenv("OLIST_DB_PORT", "3306")),
        user=os.getenv("OLIST_DB_USER", "root"),
        password=os.getenv("OLIST_DB_PASSWORD", ""),
        database=os.getenv("OLIST_DB_NAME", "olist"),
        cursorclass=pymysql.cursors.DictCursor,
        autocommit=True,
    )
    if os.getenv("OLIST_DB_SOCKET"):  # optional unix socket
        kw["unix_socket"] = os.getenv("OLIST_DB_SOCKET")
    if os.getenv("OLIST_DB_SSL") == "1":  # cloud databases (TiDB Cloud) need an encrypted connection
        import certifi
        kw.update(ssl_ca=certifi.where(), ssl_verify_cert=True, ssl_verify_identity=True)
    return pymysql.connect(**kw)


def _clean(v):
    # make Decimal / datetime JSON friendly
    if v is None or isinstance(v, (int, float, str)):
        return v
    try:
        return float(v)
    except (TypeError, ValueError):
        return str(v)


def query(sql, params=None, cache=True):
    """Run a SELECT and return (rows, milliseconds). Results are cached per (sql, params)."""
    key = (sql, tuple(params or ()))
    if cache and key in _CACHE:
        return _CACHE[key], 0.0
    conn = get_connection()
    try:
        with conn.cursor() as cur:
            t0 = time.perf_counter()
            cur.execute(sql, params if params else None)   # None = no %-formatting, so DATE_FORMAT "%Y" works
            rows = [{k: _clean(v) for k, v in r.items()} for r in cur.fetchall()]
            ms = (time.perf_counter() - t0) * 1000
    finally:
        conn.close()
    if cache:
        _CACHE[key] = rows
    return rows, ms


def payload(sql, params=None, cache=True, **extra):
    """Standard API response: the rows, the exact SQL that produced them, and its run time."""
    rows, ms = query(sql, params, cache)
    shown = sql
    if params:
        for p in params:  # inline params so the SQL panel shows runnable SQL
            shown = shown.replace("%s", f"'{p}'" if isinstance(p, str) else str(p), 1)
        shown = shown.replace("%%", "%")
    return {"rows": rows, "sql": shown.strip(), "ms": round(ms, 1), "cached": ms == 0.0, **extra}
