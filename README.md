# TaskBoard – projekt Docker (Tworzenie aplikacji dla środowisk chmurowych)

Lista zadań z dziennikiem zdarzeń. Kontenery: `frontend` (nginx), `backend` (Flask), `db` (MySQL 8.4 LTS), `kafka` (KRaft), `worker` (konsument Kafki).

![Przepływ działania aplikacji](docs/przeplyw.png)

**Dla zespołu:** jak to działa, co jest w repo i pytania na obronę – [docs/dla-zespolu.md](docs/dla-zespolu.md).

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

## Azure – ściąga
Obrazy leżą w **Azure Container Registry (ACR)**, a wszystkie 5 kontenerów działa jako jedna grupa
w **Azure Container Instances (ACI)** – odpowiednik `docker-compose.yml` w chmurze.
Szczegóły i znane problemy: [docs/azure.md](docs/azure.md).
**Przed zajęciami:** lista kroków i scenariusz pokazu w [docs/prezentacja.md](docs/prezentacja.md).
Domyślnie w Azure nic nie jest uruchomione (zero kosztów) – przed pokazem trzeba zrobić `setup` → `push` → `up`.

**Wymagania:** konto Azure for Students, Azure CLI (`brew install azure-cli` / `winget install Microsoft.AzureCLI`),
`az login`, uruchomiony Docker Desktop. Skrypt jest w bashu – na Windowsie uruchamiaj go w WSL lub Git Bash.

### Co uruchomić
| Sytuacja | Komendy | Czas |
|---|---|---|
| pierwszy raz / po `destroy` | `./deploy/azure-aci.sh setup` → `push` → `up` | ok. 10 min |
| rejestr istnieje, kontenery zatrzymane | `./deploy/azure-aci.sh start` | ok. 2 min |
| zmiany w kodzie | `push`, potem `down` i `up` | ok. 5 min |
| sprawdzenie | `status`, `logs worker` (lub `backend`, `kafka`, `db`, `frontend`) | – |
| pauza (np. po zajęciach) | `./deploy/azure-aci.sh stop` | – |
| koniec, usunięcie wszystkiego | `echo tak \| ./deploy/azure-aci.sh destroy` | ok. 2 min |

Po `up`/`start` Kafka i MySQL potrzebują jeszcze **1–2 minut**, zanim strona zacznie działać.
Adres: `http://taskboard-<6 znaków ID subskrypcji>.polandcentral.azurecontainer.io` (wypisuje go `up` i `status`).
Otwieraj go z **`http://`** – Chrome potrafi przekierować na `https://`, którego ACI nie obsługuje
(wtedy „Kontynuuj do witryny” albo Safari).

### Koszty (cennik Azure, polandcentral, 12.2026)
| Stan | Co nalicza | Koszt |
|---|---|---|
| kontenery działają | ACI (2 vCPU + 3,6 GB) + rejestr | ok. 0,11 USD/h + 0,17 USD/dzień |
| po `stop` | tylko rejestr ACR Basic | 0,17 USD/dzień (ok. 5 USD/mies.) |
| po `destroy` | nic | 0 |

Pokaz na zajęciach (kilka godzin) + `destroy` zaraz po nim: **poniżej 1 USD**.
Jeśli do kolejnego pokazu zostało kilka tygodni, taniej jest `destroy` niż `stop`.
Kredyt Azure for Students nie jest powiązany z kartą – po jego wyczerpaniu subskrypcja się wyłącza, nic nie dopłacasz.

### Ważne
- **Strona nie wyłącza się sama.** Po zajęciach zawsze `stop` albo `destroy`.
- **Po `stop`/`start` baza startuje od nowa** z danymi z `db/init.sql` – zadania dodane w Azure znikają (dane demo).
- Wdrożenie z konta innej osoby tworzy osobny rejestr i inny adres strony (nazwy zależą od ID subskrypcji).
