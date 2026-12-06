"""Generuje definicję grupy kontenerów Azure Container Instances (odpowiednik docker-compose.yml).

Wszystkie kontenery w grupie ACI współdzielą sieć, więc widzą się pod 127.0.0.1
(w docker compose – po nazwach serwisów: db, kafka, backend).
Dane (hasła, rejestr) przychodzą ze zmiennych środowiskowych ustawianych przez azure-aci.sh.
Wynik to JSON – poprawny YAML, który przyjmuje `az container create --file`.
"""
import json
import os

env = os.environ
registry = env["REGISTRY"]
tag = env["TAG"]


def image(name):
    return f"{registry}/{name}"


def var(name, value):
    return {"name": name, "value": str(value)}


def secret(name, value):
    return {"name": name, "secureValue": value}  # nie jest widoczne w portalu ani w `az container show`


def container(name, img, cpu, memory, env_vars=(), ports=()):
    return {
        "name": name,
        "properties": {
            "image": img,
            "resources": {"requests": {"cpu": cpu, "memoryInGB": memory}},
            "environmentVariables": list(env_vars),
            "ports": [{"port": p, "protocol": "TCP"} for p in ports],
        },
    }


db_user = "taskboard"
db_name = "taskboard"
app_db = [
    var("DB_HOST", "127.0.0.1"),
    var("DB_USER", db_user),
    secret("DB_PASSWORD", env["MYSQL_PASSWORD"]),
    var("DB_NAME", db_name),
    var("KAFKA_BROKER", "127.0.0.1:9092"),
]

containers = [
    container("frontend", image(f"taskboard-frontend:{tag}"), 0.25, 0.25,
              # backend pod adresem IP – nginx nie musi nic rozwiązywać przez DNS;
              # resolver (DNS Azure) jest wymagany tylko składniowo przez szablon nginx
              [var("BACKEND_HOST", "127.0.0.1"), var("BACKEND_PORT", 5000), var("DNS_RESOLVER", "168.63.129.16")],
              ports=[80]),
    container("backend", image(f"taskboard-backend:{tag}"), 0.25, 0.5, app_db),
    container("worker", image(f"taskboard-worker:{tag}"), 0.25, 0.25, app_db),
    container("db", image(f"taskboard-db:{tag}"), 0.5, 1.0, [
        secret("MYSQL_ROOT_PASSWORD", env["MYSQL_ROOT_PASSWORD"]),
        var("MYSQL_DATABASE", db_name),
        var("MYSQL_USER", db_user),
        secret("MYSQL_PASSWORD", env["MYSQL_PASSWORD"]),
    ]),
    container("kafka", image(f"kafka:{env['KAFKA_TAG']}"), 0.75, 1.5, [
        var("KAFKA_NODE_ID", 1),
        var("KAFKA_PROCESS_ROLES", "broker,controller"),
        var("KAFKA_LISTENERS", "PLAINTEXT://127.0.0.1:9092,CONTROLLER://127.0.0.1:9093"),
        var("KAFKA_ADVERTISED_LISTENERS", "PLAINTEXT://127.0.0.1:9092"),
        var("KAFKA_CONTROLLER_LISTENER_NAMES", "CONTROLLER"),
        var("KAFKA_LISTENER_SECURITY_PROTOCOL_MAP", "CONTROLLER:PLAINTEXT,PLAINTEXT:PLAINTEXT"),
        var("KAFKA_CONTROLLER_QUORUM_VOTERS", "1@127.0.0.1:9093"),
        var("KAFKA_INTER_BROKER_LISTENER_NAME", "PLAINTEXT"),
        var("KAFKA_OFFSETS_TOPIC_REPLICATION_FACTOR", 1),
        var("KAFKA_TRANSACTION_STATE_LOG_REPLICATION_FACTOR", 1),
        var("KAFKA_TRANSACTION_STATE_LOG_MIN_ISR", 1),
        var("KAFKA_AUTO_CREATE_TOPICS_ENABLE", "true"),
        var("KAFKA_HEAP_OPTS", "-Xmx768m -Xms768m"),
    ]),
]

group = {
    "apiVersion": "2023-05-01",
    "type": "Microsoft.ContainerInstance/containerGroups",
    "name": env["GROUP_NAME"],
    "location": env["LOCATION"],
    "properties": {
        "osType": "Linux",
        "restartPolicy": "Always",
        "imageRegistryCredentials": [
            {"server": registry, "username": env["ACR_USER"], "password": env["ACR_PASS"]}
        ],
        "ipAddress": {
            "type": "Public",
            "dnsNameLabel": env["DNS_LABEL"],
            "ports": [{"port": 80, "protocol": "TCP"}],  # z internetu widać tylko frontend
        },
        "containers": containers,
    },
}

print(json.dumps(group, indent=2))
