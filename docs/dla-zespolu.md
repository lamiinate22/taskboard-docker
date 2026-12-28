# Dla zespołu

## Uruchomienie
Potrzebny tylko Docker Desktop (ok. 4 GB RAM, wolny port 8080).
```
git clone https://github.com/lamiinate22/taskboard-docker.git
cd taskboard-docker
docker compose up --build        # http://localhost:8080 (Kafka startuje 1–2 min)
```

## Co jest czym
| Kontener | Co robi | Pliki |
|---|---|---|
| frontend | nginx: strona + przekazywanie `/api` do backendu | `frontend/` |
| backend | Flask API: zapis zadań w MySQL, zdarzenia do Kafki | `backend/app.py` |
| db | MySQL: tabele `tasks`, `event_log` | `db/init.sql` |
| kafka | kolejka zdarzeń, topic `task-events` | `docker-compose.yml` |
| worker | czyta zdarzenia z Kafki, zapisuje do `event_log` | `worker/worker.py` |

Przepływ: [przeplyw.png](przeplyw.png). Pokaz: [prezentacja.md](prezentacja.md).

## Najważniejsze pytania
- **Obraz a kontener?** Obraz to szablon zbudowany z Dockerfile, kontener to jego uruchomiona instancja.
- **Jak kontenery się komunikują?** Przez sieć `my_network`, po nazwach usług (`db`, `kafka`, `backend`).
- **Które porty są otwarte?** Tylko 8080 (frontend); reszta jest dostępna tylko w sieci Dockera.
- **Po co healthcheck i `depends_on`?** Backend i worker startują dopiero, gdy baza i Kafka są gotowe.
- **Co z danymi po `down`?** Zostają w wolumenie `db_data`; `down -v` je usuwa.
- **Skąd tabele w bazie?** MySQL przy pierwszym starcie wykonuje `init.sql`.
- **Po co nginx?** Serwuje stronę i przekazuje `/api` do backendu, więc backend nie jest wystawiony na zewnątrz.
- **Po co Kafka?** Komunikacja asynchroniczna: backend wysyła zdarzenie i nie czeka; gdy worker nie działa, zdarzenia czekają w Kafce.
- **Topic, producer, consumer?** Topic to kanał, backend do niego zapisuje (producer), worker czyta (consumer).
- **Consumer group i offset?** Kafka pamięta, dokąd grupa `event-logger` doczytała, więc po restarcie worker nic nie gubi.
- **KRaft?** Kafka bez Zookeepera – wystarcza jeden kontener.
- **Azure?** Obrazy w ACR, kontenery w ACI; nie App Service, bo ten obsługuje tylko HTTP.
