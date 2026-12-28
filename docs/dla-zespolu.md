# TaskBoard – przewodnik dla zespołu

Ten plik ma wam pozwolić **uruchomić projekt u siebie, zrozumieć go i obronić**.
Zacznijcie od diagramu w [przeplyw.png](przeplyw.png) – pokazuje cały przepływ w 7 krokach.

---

## 1. Co robi aplikacja (w jednym akapicie)
TaskBoard to lista zadań w przeglądarce: można dodać zadanie, odhaczyć je i usunąć.
Każda taka operacja wysyła **zdarzenie** do Kafki, a osobny program (**worker**) odbiera je
i zapisuje w **dzienniku zdarzeń**, widocznym na dole strony. Całość to **5 kontenerów Dockera**
uruchamianych jedną komendą `docker compose up --build`.

| Kontener | Technologia | Rola |
|---|---|---|
| `frontend` | nginx + HTML/CSS/JS | strona WWW na porcie 8080; przekazuje `/api/...` do backendu |
| `backend` | Python 3.12, Flask | REST API: zapis zadań w bazie, wysyłanie zdarzeń do Kafki |
| `db` | MySQL 8.4 | tabele `tasks` (zadania) i `event_log` (dziennik zdarzeń) |
| `kafka` | Apache Kafka 3.8 (KRaft) | kolejka zdarzeń, topic `task-events` |
| `worker` | Python 3.12 | czyta zdarzenia z Kafki i zapisuje je w `event_log` |

## 2. Co jest w repozytorium (plik po pliku)
```
docker-compose.yml        ← serce projektu: definicja 5 kontenerów, sieci, wolumenu, healthchecków
.env.example              ← przykładowe hasła (opcjonalne, compose ma wartości domyślne)
frontend/
  Dockerfile              ← obraz nginx:alpine + pliki strony
  default.conf.template   ← konfiguracja nginx: serwuje stronę, /api/ → backend:5000
  index.html, style.css, app.js, favicon.svg  ← strona (czysty JS, bez frameworków)
backend/
  Dockerfile              ← obraz python:3.12-slim + zależności z requirements.txt
  app.py                  ← API: GET/POST /tasks, PATCH/DELETE /tasks/<id>, GET /events, GET /health
  requirements.txt        ← flask, mysql-connector-python, kafka-python
worker/
  Dockerfile, requirements.txt
  worker.py               ← KafkaConsumer (grupa "event-logger") → INSERT do event_log
db/
  Dockerfile              ← obraz mysql:8.4 + init.sql
  init.sql                ← tworzy tabele i 2 przykładowe zadania przy pierwszym starcie
deploy/
  azure-aci.sh            ← wdrożenie do Azure (ACR + Container Instances)
  aci_template.py         ← definicja grupy kontenerów w Azure (odpowiednik compose)
docs/
  przeplyw.png / .svg     ← diagram przepływu
  prezentacja.md          ← scenariusz pokazu na zajęciach + lista kroków przed zajęciami
  azure.md                ← szczegóły Azure, koszty, znane problemy
  dla-zespolu.md          ← ten plik
```
**Czego nie ma w repo (celowo):** `.env` z hasłami, folder `materialy/` z PDF-ami od prowadzącej.

## 3. Jak uruchomić u siebie
**Wymagania:** Docker Desktop (Windows: z WSL2), ok. 4 GB RAM dla Dockera (Settings → Resources), wolny port 8080.
Nic więcej – Pythona, MySQL ani Kafki **nie trzeba instalować**, wszystko jest w kontenerach.

```
git clone https://github.com/lamiinate22/taskboard-docker.git
cd taskboard-docker
docker compose up --build
```
Potem: **http://localhost:8080**. Pierwsze uruchomienie trwa kilka minut (Docker pobiera obrazy),
a Kafka startuje ok. 1–2 minut – do tego czasu strona może pokazywać „backend niedostępny”.

Przydatne komendy:
```
docker compose ps                 # stan kontenerów (db i kafka powinny być "healthy")
docker compose logs -f worker     # zdarzenia odbierane z Kafki
docker compose down               # zatrzymanie (dane zostają)
docker compose down -v            # zatrzymanie + usunięcie danych bazy
```
Sprawdzone 28.12.2026: świeży klon z GitHuba, bez pliku `.env`, uruchamia się i działa w całości.

## 4. Podział tematów (żeby każdy umiał obronić swoją część)
Prowadząca może zapytać każdego z nas o dowolny element, ale warto, żeby każdy miał „swoją” część opanowaną najlepiej:

| Osoba | Temat | Pliki |
|---|---|---|
| 1 | Docker i compose: obrazy, Dockerfile, sieć, wolumen, healthchecki; frontend i nginx | `docker-compose.yml`, `frontend/` |
| 2 | Backend i baza: API, zapis do MySQL, init.sql, użytkownik bazy | `backend/`, `db/` |
| 3 | Kafka i worker, wdrożenie w Azure | `worker/`, Kafka w `docker-compose.yml`, `deploy/`, `docs/azure.md` |

Scenariusz pokazu krok po kroku: [prezentacja.md](prezentacja.md).

---

## 5. Pytania, które może zadać prowadząca (z odpowiedziami)

### Podstawy Dockera
**Czym różni się obraz od kontenera?**
Obraz to „przepis” tylko do odczytu (system plików + konfiguracja), zbudowany z Dockerfile.
Kontener to uruchomiona instancja obrazu – z jednego obrazu można uruchomić wiele kontenerów.

**Co robi Dockerfile? Omów jeden.** (np. `backend/Dockerfile`)
`FROM python:3.12-slim` – obraz bazowy; `WORKDIR /app` – katalog roboczy; `COPY requirements.txt` +
`RUN pip install` – instalacja zależności; `COPY . .` – kod aplikacji; `CMD ["python", "app.py"]` – co uruchomić.

**Dlaczego `requirements.txt` kopiujemy przed resztą kodu?**
Każda instrukcja to warstwa z cache. Gdy zmienia się tylko kod, Docker używa zapisanej warstwy z zainstalowanymi
pakietami i nie instaluje ich od nowa – budowanie trwa sekundy zamiast minut.

**Co robi `docker compose up --build`?**
Buduje obrazy (`--build` wymusza przebudowę po zmianach), tworzy sieć i wolumen, uruchamia wszystkie kontenery
w kolejności zależności.

**Jak kontenery się ze sobą komunikują?**
Przez wspólną sieć Dockera `my_network` (typ `bridge`). Docker ma wbudowany DNS, więc kontener łączy się z innym
**po nazwie usługi**: backend łączy się z `db:3306` i `kafka:9092`, nginx z `backend:5000`.

**Które porty są dostępne z zewnątrz i dlaczego tylko one?**
Tylko `8080` (frontend). Baza, Kafka i backend są dostępne wyłącznie wewnątrz sieci Dockera – mniej rzeczy
wystawionych na świat = bezpieczniej.

**Czym jest `depends_on` z `condition: service_healthy`?**
Backend i worker startują dopiero, gdy healthcheck bazy (`mysqladmin ping`) i Kafki (`kafka-broker-api-versions`)
zgłosi gotowość. Samo `depends_on` czekałoby tylko na uruchomienie kontenera, a nie na gotowość usługi.

**Co się stanie z danymi po `docker compose down`?**
Zostają – baza zapisuje dane w wolumenie `db_data`. Dopiero `down -v` usuwa wolumen i dane.

**Po co `restart: unless-stopped`?**
Backend i worker same wstają po awarii (np. gdy Kafka zniknie i wróci).

**Skąd biorą się hasła?**
Ze zmiennych środowiskowych: z pliku `.env` albo z wartości domyślnych w `docker-compose.yml`. Plik `.env`
jest w `.gitignore`, więc nie trafia do repozytorium.

### Aplikacja i baza
**Jak działa backend?**
Flask udostępnia REST API: `GET /tasks`, `POST /tasks`, `PATCH /tasks/<id>` (przełącza „zrobione”),
`DELETE /tasks/<id>`, `GET /events`. Każda zmiana: zapis w MySQL, potem zdarzenie do Kafki.

**Skąd baza ma tabele i dane na starcie?**
Obraz MySQL przy **pierwszym** starcie (pusty wolumen) wykonuje skrypty z `/docker-entrypoint-initdb.d/`,
gdzie Dockerfile kopiuje `init.sql`.

**Dlaczego aplikacja nie łączy się jako `root`?**
Zasada najmniejszych uprawnień: kontenery używają użytkownika `taskboard` z dostępem tylko do bazy `taskboard`.

**Po co nginx, skoro jest backend?**
nginx serwuje pliki strony i działa jako **reverse proxy**: `/api/...` przekazuje do backendu. Przeglądarka
rozmawia z jednym adresem, więc nie ma problemu CORS, a backend nie musi być wystawiony na zewnątrz.

**Co się stanie, gdy baza jest jeszcze niegotowa przy starcie?**
Backend i worker ponawiają połączenie co 3 sekundy (wzorzec z zadania z lab 2), a w trakcie obsługi żądania
po 5 sekundach zwracają błąd 503 zamiast się zawiesić.

### Kafka (ocena 5.0)
**Po co Kafka w tym projekcie?**
Do komunikacji **asynchronicznej**: backend wysyła zdarzenie i nie czeka, aż ktoś je przetworzy. Worker może
być wolny, wyłączony albo zrestartowany – zdarzenia czekają w Kafce i zostaną przetworzone później.

**Czym jest topic, producer, consumer?**
Topic (`task-events`) to nazwany kanał wiadomości. Producer (backend) do niego zapisuje, consumer (worker) z niego
czyta. Mogłoby być wielu konsumentów, np. drugi worker wysyłający maile – bez zmian w backendzie.

**Co to jest consumer group i offset?**
Worker należy do grupy `event-logger`. Kafka pamięta dla grupy **offset** – do którego miejsca w topicu już
przeczytała. Po restarcie worker czyta dalej od tego miejsca, nic nie gubi i nie dubluje.

**Co to jest KRaft?**
Tryb Kafki bez osobnego Zookeepera – Kafka sama zarządza metadanymi. Dlatego wystarcza jeden kontener `kafka`.

**Jak udowodnić, że Kafka naprawdę działa?**
`docker compose exec kafka /opt/kafka/bin/kafka-console-consumer.sh --bootstrap-server localhost:9092 --topic task-events`
pokazuje na żywo wiadomości w topicu. Drugi dowód: `docker compose stop kafka` → błąd na stronie,
`docker compose start kafka` → wszystko wraca, zaległe zdarzenia docierają do workera.

**Co, jeśli Kafka padnie po zapisaniu zadania w bazie?**
Zadanie zostaje w bazie, a backend zwraca błąd. W produkcji rozwiązuje się to wzorcem *transactional outbox*
(zdarzenie zapisywane w tej samej transakcji co zadanie). W projekcie świadomie uprościliśmy.

### Azure
**Jak wdrożyliście projekt w chmurze?**
Obrazy trafiają do **Azure Container Registry** (`./deploy/azure-aci.sh push`), a wszystkie 5 kontenerów
działa jako jedna grupa w **Azure Container Instances** (`up`), z publicznym adresem `*.azurecontainer.io`.

**Dlaczego ACI, a nie App Service jak w instrukcji z zajęć?**
App Service przyjmuje z zewnątrz tylko ruch HTTP(S). MySQL (3306) i Kafka (9092) używają TCP, więc baza i Kafka
jako osobne Web Appy byłyby nieosiągalne dla backendu. Grupa kontenerów w ACI działa jak compose.

**Czym różni się uruchomienie w ACI od compose?**
W grupie ACI kontenery współdzielą sieć, więc łączą się przez `127.0.0.1`, a nie po nazwach usług. Nie ma
`depends_on` – działa dzięki ponawianiu połączeń. Baza jest ulotna (dane demo).

**Dlaczego obrazy budujecie z `--platform linux/amd64`?**
ACI uruchamia obrazy x86, a Mac z Apple Silicon domyślnie buduje ARM. Bez tego kontenery nie wystartowałyby.

**Ile to kosztuje?**
ACI ok. 0,11 USD/h, gdy działa, rejestr ACR 0,17 USD/dzień. Po pokazie robimy `destroy` – koszt 0.

**Dlaczego nie Kubernetes (AKS)?**
Dla 5 kontenerów to przerost formy: więcej konfiguracji i stały koszt klastra. Sama instrukcja z zajęć
poleca App Service/ACI dla małych projektów.

### Pytania „na zrozumienie”
**Co byście zmienili, żeby to działało produkcyjnie?**
Serwer `gunicorn` zamiast wbudowanego serwera Flaska, HTTPS, hasła w menedżerze sekretów (np. Azure Key Vault),
trwała baza (Azure Database for MySQL), wzorzec outbox dla zdarzeń, healthchecki dla backendu i workera.

**Jak przeskalowalibyście aplikację?**
`docker compose up --scale worker=3` – kilka workerów w jednej grupie konsumentów dzieli się zdarzeniami
(wymaga więcej partycji w topicu). Backend jest bezstanowy, więc też da się go powielić za nginxem.

**Jak debugować, gdy coś nie działa?**
`docker compose ps` (stan i healthchecki), `docker compose logs <usługa>`, `docker compose exec <usługa> sh`
(wejście do kontenera), w Azure: `./deploy/azure-aci.sh status` i `logs <kontener>`.
