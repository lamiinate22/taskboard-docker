# TaskBoard – projekt Docker (Tworzenie aplikacji dla środowisk chmurowych)

Lista zadań z dziennikiem zdarzeń. Kontenery: `frontend` (nginx), `backend` (Flask), `db` (MySQL 8.4 LTS), `kafka` (KRaft), `worker` (konsument Kafki).

```
przeglądarka → frontend :8080 → /api → backend → db
                                   └→ kafka (task-events) → worker → db.event_log
```

## Wymagania
- Docker Desktop (Windows: z WSL2, wirtualizacja włączona w BIOS-ie; macOS: Intel lub Apple Silicon; Linux: Docker Engine + Compose)
- ok. 4 GB RAM przydzielone Dockerowi (Kafka) – Docker Desktop → Settings → Resources
- wolny port 8080 (inny? zmień `"8080:80"` w `docker-compose.yml`)

## Uruchomienie
Plik `.env` jest opcjonalny – bez niego używane są domyślne hasła deweloperskie z `docker-compose.yml`.
Baza powstaje lokalnie w kontenerze każdej osoby, więc hasła nie muszą być wspólne.
Windows (PowerShell): zamiast `cp` użyj `copy .env.example .env`.

    cp .env.example .env             # hasła (plik .env nie trafia do gita)
    docker compose up --build        # UI: http://localhost:8080
    docker compose logs -f worker    # zdarzenia odbierane z Kafki
    docker compose down -v           # zatrzymanie + usunięcie danych

## Zgodność z oceną
- 3.0: docker-compose.yml uruchamia aplikację w kontenerze
- 4.0: frontend ↔ backend w sieci `my_network`
- 4.5: backend ↔ db (MySQL, init.sql, wolumen)
- 5.0: backend → Kafka → worker → db, dziennik zdarzeń widoczny we froncie

## Wdrożenie na Azure
Obrazy w Azure Container Registry, kontenery w Azure Container Instances – instrukcja w [docs/azure.md](docs/azure.md).
