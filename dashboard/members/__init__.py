"""Shared filter helpers used by every member's blueprint.

Global filters arrive as query-string args on every API call:
    start=2017-01  end=2018-08  states=SP,RJ
"""
import re

from flask import request

_YM = re.compile(r"^\d{4}-\d{2}$")
_STATE = re.compile(r"^[A-Z]{2}$")


def date_range():
    # month range from the global slider, defaulting to the full clean window
    start = request.args.get("start", "2017-01")
    end = request.args.get("end", "2018-08")
    start = start if _YM.match(start) else "2017-01"
    end = end if _YM.match(end) else "2018-08"
    return start + "-01", end + "-01"


def states():
    raw = request.args.get("states", "")
    return [s for s in raw.split(",") if _STATE.match(s)]


def order_filter(o="o", z="z"):
    """SQL fragment + params for purchase-date range and customer-state filters."""
    start, end = date_range()
    sql = f" AND {o}.purchase_ts >= %s AND {o}.purchase_ts < DATE_ADD(%s, INTERVAL 1 MONTH)"
    params = [start, end]
    st = states()
    if st:
        sql += f" AND {z}.state IN ({','.join(['%s'] * len(st))})"
        params += st
    return sql, params


def int_arg(name, default, lo, hi):
    try:
        return max(lo, min(hi, int(request.args.get(name, default))))
    except ValueError:
        return default


def float_arg(name, default, lo, hi):
    try:
        return max(lo, min(hi, float(request.args.get(name, default))))
    except ValueError:
        return default
