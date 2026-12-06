# TaskBoard – jak to działa i jak to zaprezentować

## Przed zajęciami (zacznij ok. 20 minut wcześniej)
Domyślnie w Azure **nic nie istnieje** (po `destroy` – zero kosztów), więc trzeba postawić całość od nowa.

1. Uruchom **Docker Desktop** i poczekaj, aż wystartuje.
2. W katalogu projektu pobierz najnowszą wersję: `git pull`.
3. Wersja lokalna:
   ```
   docker compose up --build -d
   ```
4. Wersja w Azure (osoba z kontem Azure, ok. 10 min):
   ```
   az login                         # jeśli sesja wygasła
   ./deploy/azure-aci.sh setup
   ./deploy/azure-aci.sh push
   ./deploy/azure-aci.sh up         # wypisze adres strony
   ```
5. Odczekaj **2 minuty** (start Kafki i MySQL), potem sprawdź:
   - lokalnie: `docker compose ps` – 5 kontenerów `Up`, strona http://localhost:8080 pokazuje zieloną kropkę „backend działa”,
   - Azure: `./deploy/azure-aci.sh status` – 5 kontenerów `Running`, strona `http://taskboard-…azurecontainer.io` działa (otwieraj z `http://`).
6. Otwórz z góry terminale do kroków 3–4 scenariusza poniżej.

Jeśli kontenery w Azure są tylko zatrzymane (`stop`, rejestr istnieje), zamiast kroku 4 wystarczy `./deploy/azure-aci.sh start`.

**Po zajęciach:** `echo tak | ./deploy/azure-aci.sh destroy` – inaczej strona nalicza koszty (ok. 0,11 USD/h + 0,17 USD/dzień).

## Jak to działa
```
przeglądarka → frontend (nginx) → backend (Flask) → db (MySQL)
                                     │ zdarzenie
                                     ▼
                                   kafka → worker → db (tabela event_log)
```
1. Dodajesz zadanie na stronie. Frontend wysyła je do backendu przez `/api`.
2. Backend zapisuje zadanie w MySQL **i** wysyła do Kafki zdarzenie `TASK_CREATED`.
3. Worker, osobny kontener, odbiera zdarzenie z Kafki **asynchronicznie** i zapisuje je w tabeli `event_log`.
4. Frontend pokazuje listę zadań i „Dziennik zdarzeń”. Wpis w dzienniku pojawia się z lekkim opóźnieniem, bo przechodzi przez Kafkę.

**Lokalnie** wszystko uruchamia `docker-compose.yml`, a kontenery łączą się po nazwach (`db`, `kafka`, `backend`). **W Azure** te same obrazy leżą w Azure Container Registry, a uruchamia je Azure Container Instances.

## Scenariusz pokazu (ok. 10 minut)
Zakłada, że wykonane są kroki z sekcji „Przed zajęciami”.

### Krok 1. Kontenery działają (ocena 3.0)
```
docker compose ps
```
Pokaż 5 kontenerów `Up` (db i kafka mają `healthy`) oraz ten sam widok w Docker Desktop, bo lab tego wymaga.

### Krok 2. Frontend ↔ backend w sieci Dockera (ocena 4.0)
Otwórz http://localhost:8080. Zielona kropka „backend działa” oznacza, że frontend łączy się z backendem. Pokaż w `docker-compose.yml` sieć `my_network`: na zewnątrz wystawiony jest tylko port 8080.

### Krok 3. Backend ↔ baza (ocena 4.5)
Dodaj zadanie na stronie, a potem pokaż je bezpośrednio w MySQL:
```
docker compose exec db mysql --default-character-set=utf8mb4 -utaskboard -ptaskboardpassword taskboard -e "SELECT * FROM tasks;"
```
(`--default-character-set=utf8mb4` jest potrzebne, inaczej polskie znaki wyświetlą się jako „?”.)

### Krok 4. Kafka, komunikacja asynchroniczna (ocena 5.0)
Najmocniejszy moment pokazu. Otwórz dwa terminale:
```
docker compose logs -f worker
docker compose exec kafka /opt/kafka/bin/kafka-console-consumer.sh --bootstrap-server localhost:9092 --topic task-events
```
Dodaj, odhacz i usuń zadanie na stronie. Na żywo widać, jak zdarzenie trafia do Kafki, worker je odbiera, a wpis pojawia się w „Dzienniku zdarzeń” na stronie.

### Krok 5 (bonus). Odporność na awarię
```
docker compose stop kafka
```
Dodanie zadania pokaże na stronie czerwony komunikat błędu, a aplikacja się nie zawiesi. Potem:
```
docker compose start kafka
```
Po chwili wszystko działa dalej, a zaległe zdarzenie dociera do workera. Ten krok pokazuje, po co jest komunikacja asynchroniczna.

### Krok 6. Azure (nawiązanie do instrukcji „DockeryAzure”)
```
az acr repository list --name taskboardcff275 -o table
./deploy/azure-aci.sh status
```
Pierwsza komenda pokazuje 5 obrazów w ACR, czyli weryfikację z instrukcji prowadzącego. Druga pokazuje 5 kontenerów `Running` i publiczny adres.

Otwórz **http://taskboard-cff275.polandcentral.azurecontainer.io** w Safari albo z `http://` w Chrome (jeśli Chrome przekieruje na `https://`, kliknij „Kontynuuj do witryny”), dodaj zadanie i pokaż:
```
./deploy/azure-aci.sh logs worker
```

## Pytania, które mogą paść
- **Po co Kafka, skoro backend mógłby sam zapisać log?** Backend nie czeka na zapis dziennika, worker może być wyłączony, a zdarzenia poczekają w Kafce. To pokazuje krok 5.
- **Dlaczego ACI, a nie App Service jak w instrukcji?** App Service przepuszcza tylko HTTP, więc baza (3306) i Kafka (9092) byłyby nieosiągalne. Grupa kontenerów w ACI działa jak compose.
- **Co, gdy Kafka padnie po zapisaniu zadania?** Zadanie jest w bazie, a backend zwraca błąd. W produkcji rozwiązuje się to wzorcem „outbox”.

## Po lekcji
```
echo tak | ./deploy/azure-aci.sh destroy
```
Usuwa wszystko z Azure i koszt spada do zera.
