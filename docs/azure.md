# Wdrożenie na Azure (maszyna wirtualna)

Aplikacja działa w Azure dokładnie tak jak lokalnie: maszyna wirtualna z Linuxem uruchamia ten sam
`docker-compose.yml`. Kod aplikacji się nie zmienia, a lokalne uruchamianie (`docker compose up --build`) działa jak wcześniej.

```
internet → Azure VM (publiczne IP, otwarty tylko port 8080)
             └─ docker compose: frontend → backend → db
                                              └→ kafka → worker → db
```

Wdrożenie robi **jedna osoba z grupy** (na swoim koncie Azure for Students). Pozostali nie muszą nic instalować.

## 1. Przygotowanie (jednorazowo)
1. Konto [Azure for Students](https://azure.microsoft.com/free/students/) (logowanie mailem uczelnianym, kredyt bez karty).
2. Azure CLI:
   - macOS: `brew install azure-cli`
   - Windows: `winget install Microsoft.AzureCLI` (skrypt uruchamiaj w WSL lub Git Bash)
   - Linux: [instrukcja Microsoft](https://learn.microsoft.com/cli/azure/install-azure-cli-linux)
3. Logowanie: `az login`

## 2. Utworzenie maszyny i wdrożenie
```bash
./deploy/azure-vm.sh create   # maszyna + Docker + port 8080 (ok. 5 min)
./deploy/azure-vm.sh deploy   # kopiuje projekt i uruchamia kontenery
```
Na końcu skrypt wypisze adres `http://<publiczne-IP>:8080`.

Jeśli `create` zgłosi, że region lub rozmiar maszyny jest niedostępny w subskrypcji studenckiej,
spróbuj innego regionu: `LOCATION=northeurope ./deploy/azure-vm.sh create`.

## 3. Aktualizacja po zmianach w kodzie
Zatwierdź zmiany (`git commit`) i uruchom ponownie `./deploy/azure-vm.sh deploy`.
Wdrażana jest wersja z **ostatniego commita**, niezatwierdzone zmiany są pomijane.

## 4. Koszty – wyłączaj maszynę po pokazie
```bash
./deploy/azure-vm.sh stop      # wyłącza maszynę, CPU/RAM przestają kosztować
./deploy/azure-vm.sh start     # włącza ponownie
./deploy/azure-vm.sh status    # stan maszyny i kontenerów
./deploy/azure-vm.sh destroy   # usuwa wszystko z Azure (po zaliczeniu)
```
Skrypt ustawia tańszy dysk (Standard SSD) i **codzienne automatyczne wyłączenie maszyny o 21:00 UTC**,
na wypadek gdyby ktoś zapomniał zrobić `stop`. Wyłączona maszyna nadal nalicza drobne opłaty za dysk i publiczny IP,
więc najtaniej jest: `create` + `deploy` tuż przed pokazem, `destroy` zaraz po nim.

Rozmiar `Standard_B2s` (4 GB RAM) to minimum dla Kafki. Włączona przez cały miesiąc zużyłaby
kilkadziesiąt dolarów kredytu, więc wyłączaj ją, gdy nie jest potrzebna.

## Bezpieczeństwo
- Hasła do bazy na maszynie są **losowe**, generowane przy pierwszym `deploy` w pliku `~/taskboard/.env`.
  Nie trafiają do repozytorium. Nie zmieniaj ich ręcznie, bo baza zapamiętuje hasło przy pierwszym starcie.
- Z internetu dostępny jest tylko port 8080 (frontend) i 22 (SSH, tylko z kluczem).
  MySQL i Kafka nie są wystawione na zewnątrz.
- Klucz SSH powstaje w `~/.ssh/` osoby, która uruchomiła `create`. Tylko ta osoba może wdrażać.
