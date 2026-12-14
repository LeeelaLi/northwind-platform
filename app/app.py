"""orders-app: minimal read-only order query API (Flask + PostgreSQL)."""
import os
import time

import psycopg2
from flask import Flask, jsonify, request
from psycopg2.extras import RealDictCursor

app = Flask(__name__)
APP_VERSION = os.environ.get("APP_VERSION", "1.0.0")


def get_conn():
    return psycopg2.connect(
        host=os.environ.get("DB_HOST", "127.0.0.1"),
        port=int(os.environ.get("DB_PORT", "5432")),
        dbname=os.environ.get("DB_NAME", "orders"),
        user=os.environ.get("DB_USER", "orders_app"),
        password=os.environ["DB_PASSWORD"],  # never hard-code; comes from the env file
        connect_timeout=3,
        application_name="orders-app",
    )


def query(sql, params=(), one=False):
    conn = get_conn()
    try:
        with conn.cursor(cursor_factory=RealDictCursor) as cur:
            cur.execute(sql, params)
            return cur.fetchone() if one else cur.fetchall()
    finally:
        conn.close()


def clamp(value, default, lo, hi):
    try:
        return max(lo, min(hi, int(value)))
    except (TypeError, ValueError):
        return default


@app.route("/health")
def health():
    started = time.perf_counter()
    try:
        query("SELECT 1 AS ok", one=True)
    except Exception as exc:  # noqa: BLE001 - health must never raise
        app.logger.error("health check: database unavailable: %s", exc)
        return jsonify(status="degraded", db="down", version=APP_VERSION), 503
    latency_ms = round((time.perf_counter() - started) * 1000, 1)
    return jsonify(status="ok", db="up", version=APP_VERSION, db_latency_ms=latency_ms)


@app.route("/orders")
def list_orders():
    limit = clamp(request.args.get("limit"), 20, 1, 100)
    offset = clamp(request.args.get("offset"), 0, 0, 10_000_000)
    status = request.args.get("status")
    if status:
        rows = query(
            "SELECT id, customer_id, status, total_amount::float AS total_amount, created_at "
            "FROM orders WHERE status = %s ORDER BY created_at DESC LIMIT %s OFFSET %s",
            (status, limit, offset),
        )
    else:
        rows = query(
            "SELECT id, customer_id, status, total_amount::float AS total_amount, created_at "
            "FROM orders ORDER BY created_at DESC LIMIT %s OFFSET %s",
            (limit, offset),
        )
    return jsonify(count=len(rows), items=rows)


@app.route("/orders/<int:order_id>")
def get_order(order_id):
    order = query(
        "SELECT id, customer_id, status, total_amount::float AS total_amount, created_at "
        "FROM orders WHERE id = %s",
        (order_id,),
        one=True,
    )
    if not order:
        return jsonify(error="order not found"), 404
    items = query(
        "SELECT p.sku, p.name, i.quantity, i.unit_price::float AS unit_price "
        "FROM order_items i JOIN products p ON p.id = i.product_id WHERE i.order_id = %s",
        (order_id,),
    )
    order["items"] = items
    return jsonify(order)


@app.route("/customers/<int:customer_id>/orders")
def customer_orders(customer_id):
    customer = query(
        "SELECT id, name, city FROM customers WHERE id = %s", (customer_id,), one=True
    )
    if not customer:
        return jsonify(error="customer not found"), 404
    rows = query(
        "SELECT id, status, total_amount::float AS total_amount, created_at "
        "FROM orders WHERE customer_id = %s ORDER BY created_at DESC LIMIT 100",
        (customer_id,),
    )
    return jsonify(customer=customer, count=len(rows), orders=rows)


@app.route("/reports/summary")
def summary():
    rows = query(
        "SELECT status, count(*) AS orders, round(sum(total_amount), 2)::float AS revenue "
        "FROM orders GROUP BY status ORDER BY status"
    )
    return jsonify(by_status=rows)


@app.errorhandler(psycopg2.Error)
def db_error(exc):
    app.logger.error("database error: %s", exc)
    return jsonify(error="database unavailable"), 503


if __name__ == "__main__":  # local dev only; production uses gunicorn
    app.run(host="127.0.0.1", port=8000)
