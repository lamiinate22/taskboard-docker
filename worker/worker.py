import json
import os
import time

import mysql.connector
from kafka import KafkaConsumer
from kafka.errors import KafkaError
from mysql.connector import Error

DB_CONFIG = {
    "host": os.getenv("DB_HOST", "db"),
    "user": os.getenv("DB_USER", "taskboard"),
    "password": os.getenv("DB_PASSWORD", "taskboardpassword"),
    "database": os.getenv("DB_NAME", "taskboard"),
}
KAFKA_BROKER = os.getenv("KAFKA_BROKER", "kafka:9092")
TOPIC = os.getenv("KAFKA_TOPIC", "task-events")


def connect_db():
    while True:
        try:
            return mysql.connector.connect(**DB_CONFIG)
        except Error as e:
            print(f"DB niedostępna: {e}. Ponawiam za 3 s...")
            time.sleep(3)


def connect_consumer():
    while True:
        try:
            return KafkaConsumer(
                TOPIC,
                bootstrap_servers=KAFKA_BROKER,
                group_id="event-logger",
                auto_offset_reset="earliest",
                value_deserializer=lambda b: json.loads(b.decode("utf-8")),
            )
        except KafkaError as e:
            print(f"Kafka niedostępna: {e}. Ponawiam za 3 s...")
            time.sleep(3)


def handle(event):
    print(f"Odebrano zdarzenie: {event}")
    conn = connect_db()
    try:
        cur = conn.cursor()
        cur.execute(
            "INSERT INTO event_log (event_type, task_id, payload) VALUES (%s, %s, %s)",
            (event["event_type"], event.get("task_id"), event.get("payload")),
        )
        conn.commit()
    finally:
        conn.close()


def main():
    while True:  # po utracie połączenia z Kafką łączymy się ponownie
        consumer = connect_consumer()
        print(f"Worker nasłuchuje topicu '{TOPIC}'")
        try:
            for msg in consumer:
                handle(msg.value)
        except KafkaError as e:
            print(f"Utracono połączenie z Kafką: {e}. Łączę ponownie...")
            consumer.close()
            time.sleep(3)


if __name__ == "__main__":
    main()
