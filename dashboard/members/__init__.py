"""Shared filter helper: every chart gets the same 3 filters (start month, end month, state)."""
import re

from flask import request


def filters(o="o", z="z"):
    """Return (sql_fragment, params) for the purchase-month range and customer state."""
    start = request.args.get("start", "2017-01")
    end = request.args.get("end", "2018-08")
    start = start if re.fullmatch(r"\d{4}-\d{2}", start) else "2017-01"
    end = end if re.fullmatch(r"\d{4}-\d{2}", end) else "2018-08"
    sql = f" AND {o}.purchase_ts >= %s AND {o}.purchase_ts < DATE_ADD(%s, INTERVAL 1 MONTH)"
    params = [start + "-01", end + "-01"]
    state = request.args.get("state", "")
    if re.fullmatch(r"[A-Z]{2}", state):
        sql += f" AND {z}.state = %s"
        params.append(state)
    return sql, params


def state_only(col):
    """State filter only, for all-time charts."""
    state = request.args.get("state", "")
    if re.fullmatch(r"[A-Z]{2}", state):
        return f" AND {col} = %s", [state]
    return "", []
