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

Domyślnie: region **italynorth**, maszyna **Standard_D1ps_v7** (Arm64, 1 vCPU, 4 GB RAM).
W subskrypcji Azure for Students (stan na 12.2026) dozwolonych jest 5 regionów, ale maszyny z 4 GB RAM
były dostępne tylko w italynorth. Inny rozmiar/region: `VM_SIZE=... LOCATION=... ./deploy/azure-vm.sh create`
(maszyna x64 wymaga też `VM_IMAGE=Canonical:ubuntu-24_04-lts:server:latest`).

Pierwsze `deploy` buduje obrazy na 1 vCPU, więc trwa kilka minut dłużej niż lokalnie.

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

Cena `Standard_D1ps_v7` w italynorth: ok. 0,064 USD/h (cennik Azure, 12.2026). Kilka godzin na pokaz
to kilkadziesiąt centów, ale **włączona przez cały miesiąc zużyłaby ok. 46 USD – prawie połowę kredytu studenckiego**.

## Bezpieczeństwo
- Hasła do bazy na maszynie są **losowe**, generowane przy pierwszym `deploy` w pliku `~/taskboard/.env`.
  Nie trafiają do repozytorium. Nie zmieniaj ich ręcznie, bo baza zapamiętuje hasło przy pierwszym starcie.
- Z internetu dostępny jest tylko port 8080 (frontend) i 22 (SSH, tylko z kluczem).
  MySQL i Kafka nie są wystawione na zewnątrz.
- Klucz SSH powstaje w `~/.ssh/` osoby, która uruchomiła `create`. Tylko ta osoba może wdrażać.
