# Wdrożenie na Azure: Container Registry + Container Instances

Obrazy projektu trafiają do **Azure Container Registry (ACR)**, a wszystkie 5 kontenerów
uruchamia się jako jedna grupa w **Azure Container Instances (ACI)**, z publicznym adresem
`http://taskboard-xxxxxx.polandcentral.azurecontainer.io`.
Lokalne uruchamianie (`docker compose up --build`) działa bez zmian.

```
docker buildx (Mac/PC) ──push──► ACR: taskboard-frontend, -backend, -worker, -db, kafka
                                    │ pull
                                    ▼
internet :80 ──► ACI (grupa kontenerów, wspólna sieć 127.0.0.1)
                 frontend → backend → db
                               └→ kafka → worker → db
```

## Dlaczego ACI, a nie App Service (jak w DockeryAzure.pdf)
App Service przyjmuje z zewnątrz tylko ruch HTTP(S). MySQL (3306) i Kafka (9092) używają TCP,
więc baza i Kafka jako osobne Web Appy nie byłyby osiągalne dla backendu.
Grupa kontenerów w ACI to najbliższy odpowiednik `docker-compose.yml`: kontenery startują razem
i łączą się przez `127.0.0.1` (dlatego adresy usług w ACI różnią się od compose – patrz `deploy/aci_template.py`).

## Różnice względem docker compose
| | docker compose | ACI |
|---|---|---|
| definicja | `docker-compose.yml` | `deploy/aci_template.py` (generuje definicję grupy) |
| adresy usług | nazwy serwisów (`db`, `kafka`, `backend`) | `127.0.0.1` |
| kolejność startu | `depends_on` + healthcheck | brak – backend i worker ponawiają połączenie |
| dane bazy | wolumen `db_data` | ulotne (po restarcie grupy baza startuje z `init.sql`) |
| hasła | `.env` | losowe przy każdym `up`, jako `secureValue` (niewidoczne w portalu) |
| architektura obrazów | natywna (np. ARM na Macu) | tylko `linux/amd64` (budowane krzyżowo) |

## 1. Przygotowanie (jednorazowo)
1. Konto Azure for Students i Azure CLI (`brew install azure-cli` / `winget install Microsoft.AzureCLI`).
2. `az login`
3. Docker Desktop uruchomiony (do budowania obrazów).

## 2. Wdrożenie
```bash
./deploy/azure-aci.sh setup   # grupa zasobów + rejestr ACR (Basic)
./deploy/azure-aci.sh push    # buduje obrazy linux/amd64 i wypycha do ACR (kilka minut)
./deploy/azure-aci.sh up      # tworzy grupę kontenerów i wypisuje adres aplikacji
```
Po `up` Kafka i MySQL startują jeszcze ok. 1–2 minuty. Podgląd: `./deploy/azure-aci.sh status`
oraz logi, np. `./deploy/azure-aci.sh logs worker`.

Weryfikacja zawartości rejestru (jak w instrukcji z zajęć):
`az acr repository list --name <nazwa-rejestru> --output table`

## 3. Aktualizacja po zmianach w kodzie
```bash
./deploy/azure-aci.sh push
./deploy/azure-aci.sh down && ./deploy/azure-aci.sh up
```

## 4. Koszty (cennik Azure, polandcentral, 12.2026)
| Zasób | Cena | Kiedy |
|---|---|---|
| ACI: 2 vCPU + 3,6 GB | ok. 0,11 USD/h | tylko gdy kontenery działają |
| ACR Basic | 0,17 USD/dzień | dopóki rejestr istnieje |

Pokaz (kilka godzin) + usunięcie zaraz po nim: poniżej 1 USD.
```bash
./deploy/azure-aci.sh stop      # zatrzymuje kontenery – ACI przestaje naliczać
./deploy/azure-aci.sh destroy   # usuwa wszystko (kontenery + rejestr) – koszt 0
```
Subskrypcja Azure for Students (Uniwersytet VIZJA) pozwala tylko na regiony: polandcentral,
germanywestcentral, italynorth, switzerlandnorth, norwayeast. Inny region: `LOCATION=italynorth ./deploy/azure-aci.sh ...`.

## Bezpieczeństwo
- Z internetu dostępny jest tylko port 80 (frontend). Backend, MySQL i Kafka nie są wystawione.
- Hasła do bazy i rejestru nie trafiają do repozytorium: powstają podczas `up` w pliku tymczasowym, który jest od razu usuwany.

## Znane problemy (z pierwszych wdrożeń, 12.2026)
| Objaw | Przyczyna | Rozwiązanie |
|---|---|---|
| `RequestDisallowedByPolicy` przy tworzeniu zasobów | Azure for Students pozwala tylko na kilka regionów | sprawdź dozwolone: `az policy assignment list --query "[].parameters.listOfAllowedLocations.value" -o tsv`, potem `LOCATION=<region> ./deploy/azure-aci.sh ...` |
| `MissingSubscriptionRegistration` | usługi ACR/ACI nie są włączone na nowym koncie | `setup` rejestruje je sam; ręcznie: `az provider register -n Microsoft.ContainerInstance --wait` |
| `MemoryRequirementNotTimesOfOneTenthGB` | ACI przyjmuje pamięć tylko w krokach co 0,1 GB | w `deploy/aci_template.py` używaj np. 0.3, nie 0.25 |
| strona nie działa zaraz po `up`/`start` | Kafka i MySQL startują 1–2 min; backend w tym czasie ponawia połączenie | odczekaj, sprawdź `status` i `logs backend` |
| Chrome pokazuje błąd połączenia | Chrome przekierowuje na `https://`, a ACI udostępnia tylko HTTP (port 80) | wpisz adres z `http://`, kliknij „Kontynuuj do witryny” albo użyj Safari |
| `exec format error` w logach kontenera | obraz zbudowany dla ARM (Mac Apple Silicon) | obrazy buduje tylko `push` (`--platform linux/amd64`), nie wypychaj ich ręcznie |
| `unauthorized` przy `push` | wygasło logowanie Dockera do rejestru | `az acr login --name <nazwa-rejestru>` i ponów `push` |

### Dlaczego nie maszyna wirtualna
Na subskrypcji Azure for Students (Uniwersytet VIZJA) nie dało się utworzyć żadnej maszyny wirtualnej:
dostępne rozmiary miały limit rdzeni 0, a rodziny z limitem były zablokowane. ACI ma osobny limit (6 rdzeni na region),
który wystarcza. Wniosek o zwiększenie limitu VM: portal Azure → Quotas → Compute.
