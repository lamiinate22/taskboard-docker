import json
import os
import time

import mysql.connector
from flask import Flask, jsonify, request
from kafka import KafkaProducer
from kafka.errors import KafkaError
from mysql.connector import Error as DBError

app = Flask(__name__)

DB_CONFIG = {
    "host": os.getenv("DB_HOST", "db"),
    "user": os.getenv("DB_USER", "taskboard"),
    "password": os.getenv("DB_PASSWORD", "taskboardpassword"),
    "database": os.getenv("DB_NAME", "taskboard"),
    "connection_timeout": 5,  # żądanie nie czeka w nieskończoność na DB
}
KAFKA_BROKER = os.getenv("KAFKA_BROKER", "kafka:9092")
TOPIC = os.getenv("KAFKA_TOPIC", "task-events")

producer = None


def wait_for_services():
    """Ponawianie połączeń TYLKO przy starcie (jak w lab 2), nie w trakcie żądań."""
    global producer
    while True:
        try:
            mysql.connector.connect(**DB_CONFIG).close()
            print("Połączono z bazą danych", flush=True)
            break
        except DBError as e:
            print(f"DB niedostępna: {e}. Ponawiam za 3 s...", flush=True)
            time.sleep(3)
    while True:
        try:
            producer = KafkaProducer(
                bootstrap_servers=KAFKA_BROKER,
                value_serializer=lambda v: json.dumps(v).encode("utf-8"),
                max_block_ms=5000,  # send() nie blokuje dłużej niż 5 s
            )
            print("Połączono z Kafką", flush=True)
            break
        except KafkaError as e:
            print(f"Kafka niedostępna: {e}. Ponawiam za 3 s...", flush=True)
            time.sleep(3)


def publish(event_type, task_id, payload=None):
    event = {"event_type": event_type, "task_id": task_id, "payload": payload}
    producer.send(TOPIC, event).get(timeout=5)  # czekamy na potwierdzenie brokera


def query(sql, params=(), commit=False):
    conn = mysql.connector.connect(**DB_CONFIG)
    try:
        cur = conn.cursor(dictionary=True)
        cur.execute(sql, params)
        if commit:
            conn.commit()
            return cur.lastrowid
        return cur.fetchall()
    finally:
        conn.close()


@app.errorhandler(DBError)
def db_unavailable(e):
    app.logger.error("Błąd bazy danych: %s", e)
    return jsonify(error="database unavailable"), 503


@app.errorhandler(KafkaError)
def kafka_unavailable(e):
    app.logger.error("Błąd Kafki: %s", e)
    return jsonify(error="event broker unavailable"), 503


@app.get("/health")
def health():
    return jsonify(status="ok")


@app.get("/tasks")
def list_tasks():
    rows = query("SELECT id, title, done FROM tasks ORDER BY id")
    for r in rows:
        r["done"] = bool(r["done"])
    return jsonify(rows)


@app.post("/tasks")
def create_task():
    title = (request.get_json(silent=True) or {}).get("title", "").strip()
    if not title:
        return jsonify(error="title required"), 400
    task_id = query("INSERT INTO tasks (title) VALUES (%s)", (title,), commit=True)
    publish("TASK_CREATED", task_id, title)
    return jsonify(id=task_id, title=title, done=False), 201


@app.patch("/tasks/<int:task_id>")
def toggle_task(task_id):
    query("UPDATE tasks SET done = NOT done WHERE id = %s", (task_id,), commit=True)
    publish("TASK_TOGGLED", task_id)
    return jsonify(ok=True)


@app.delete("/tasks/<int:task_id>")
def delete_task(task_id):
    query("DELETE FROM tasks WHERE id = %s", (task_id,), commit=True)
    publish("TASK_DELETED", task_id)
    return jsonify(ok=True)


@app.get("/events")
def list_events():
    rows = query("SELECT id, event_type, task_id, payload, created_at FROM event_log ORDER BY id DESC LIMIT 20")
    for r in rows:
        r["created_at"] = r["created_at"].isoformat()
    return jsonify(rows)


if __name__ == "__main__":
    wait_for_services()
    app.run(host="0.0.0.0", port=5000)
