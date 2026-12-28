# Pokaz na zajęciach

**Przed:** Docker Desktop → `git pull` → `docker compose up --build -d` → odczekaj 2 min.
Azure (opcjonalnie): `setup`, `push`, `up` – patrz [azure.md](azure.md).

1. **Kontenery (3.0):** `docker compose ps` – 5 × Up, db i kafka `healthy`; to samo w Docker Desktop.
2. **Frontend ↔ backend (4.0):** http://localhost:8080 – zielona kropka „backend działa”.
3. **Baza (4.5):** dodaj zadanie, potem:
   `docker compose exec db mysql --default-character-set=utf8mb4 -utaskboard -ptaskboardpassword taskboard -e "SELECT * FROM tasks;"`
4. **Kafka (5.0):** w dwóch terminalach
   `docker compose logs -f worker` oraz
   `docker compose exec kafka /opt/kafka/bin/kafka-console-consumer.sh --bootstrap-server localhost:9092 --topic task-events`
   – dodaj/odhacz/usuń zadanie i pokaż zdarzenia na żywo oraz w „Dzienniku zdarzeń”.
5. **Awaria (bonus):** `docker compose stop kafka` → błąd na stronie; `docker compose start kafka` → wszystko wraca.

**Po:** `docker compose down`; w Azure `echo tak | ./deploy/azure-aci.sh destroy`.
