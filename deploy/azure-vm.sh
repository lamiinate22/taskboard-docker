#!/usr/bin/env bash
# Wdrożenie TaskBoard na maszynę wirtualną w Azure (ten sam docker-compose.yml co lokalnie).
#
# Użycie:  ./deploy/azure-vm.sh <komenda>
#   create   – tworzy grupę zasobów i maszynę z Dockerem, otwiera port 8080
#   deploy   – kopiuje projekt na maszynę i uruchamia docker compose (też do aktualizacji)
#   status   – stan maszyny i kontenerów + adres aplikacji
#   stop     – wyłącza maszynę (deallocate – nie nalicza kosztów za CPU/RAM)
#   start    – włącza maszynę ponownie i uruchamia kontenery
#   destroy  – usuwa WSZYSTKIE zasoby projektu w Azure (nieodwracalne)
#
# Ustawienia można nadpisać zmiennymi środowiskowymi, np.:
#   LOCATION=northeurope ./deploy/azure-vm.sh create
set -euo pipefail

RESOURCE_GROUP="${RESOURCE_GROUP:-taskboard-rg}"
LOCATION="${LOCATION:-italynorth}"   # Azure for Students: jedyny dozwolony region z dostępnymi maszynami
VM_NAME="${VM_NAME:-taskboard-vm}"
VM_SIZE="${VM_SIZE:-Standard_D1ps_v7}"   # Arm64, 1 vCPU, 4 GB RAM – najtańsza dostępna z 4 GB (minimum dla Kafki)
VM_IMAGE="${VM_IMAGE:-Canonical:ubuntu-24_04-lts:server-arm64:latest}"   # obrazy projektu działają na ARM
VM_USER="azureuser"
APP_PORT=8080
AUTO_SHUTDOWN_UTC="${AUTO_SHUTDOWN_UTC:-2100}"   # codzienne wyłączenie o 21:00 UTC (22:00/23:00 w Polsce)
REMOTE_DIR="taskboard"

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

vm_ip() {
  az vm show -d -g "$RESOURCE_GROUP" -n "$VM_NAME" --query publicIps -o tsv
}

ssh_vm() {
  ssh -o StrictHostKeyChecking=accept-new "$VM_USER@$(vm_ip)" "$@"
}

cmd_create() {
  echo ">> Tworzę grupę zasobów $RESOURCE_GROUP ($LOCATION)"
  az group create -n "$RESOURCE_GROUP" -l "$LOCATION" -o none

  echo ">> Tworzę maszynę $VM_NAME ($VM_SIZE) – to potrwa kilka minut"
  az vm create \
    -g "$RESOURCE_GROUP" -n "$VM_NAME" \
    --image "$VM_IMAGE" --size "$VM_SIZE" \
    --admin-username "$VM_USER" --generate-ssh-keys \
    --public-ip-sku Standard \
    --storage-sku StandardSSD_LRS \
    --disk-controller-type NVMe \
    --os-disk-delete-option Delete \
    --custom-data "$ROOT_DIR/deploy/cloud-init.yaml" \
    -o none

  echo ">> Otwieram port $APP_PORT (tylko frontend; baza i Kafka zostają w sieci Dockera)"
  az vm open-port -g "$RESOURCE_GROUP" -n "$VM_NAME" --port "$APP_PORT" --priority 1010 -o none

  echo ">> Ustawiam automatyczne wyłączanie maszyny o $AUTO_SHUTDOWN_UTC UTC (ochrona przed zapomnieniem)"
  az vm auto-shutdown -g "$RESOURCE_GROUP" -n "$VM_NAME" --time "$AUTO_SHUTDOWN_UTC" -o none

  echo ">> Czekam, aż cloud-init zainstaluje Dockera"
  ssh_vm "cloud-init status --wait" >/dev/null
  echo ">> Gotowe. Następny krok: ./deploy/azure-vm.sh deploy"
}

cmd_deploy() {
  local ip
  ip="$(vm_ip)"
  echo ">> Kopiuję projekt (wersja z ostatniego commita) na $ip"
  # git archive = tylko pliki z repo: bez .env, materialy/ i innych plików lokalnych
  git -C "$ROOT_DIR" archive --format=tar HEAD \
    | ssh_vm "mkdir -p $REMOTE_DIR && tar -x -C $REMOTE_DIR"

  echo ">> Tworzę .env z losowymi hasłami (tylko przy pierwszym wdrożeniu)"
  # Hasła powstają na maszynie i nigdy nie trafiają do repo.
  # Nie zmieniamy ich później: baza zapamiętuje hasło przy pierwszym starcie.
  ssh_vm "cd $REMOTE_DIR && [ -f .env ] || {
    umask 077
    printf 'MYSQL_ROOT_PASSWORD=%s\nMYSQL_DATABASE=taskboard\nMYSQL_USER=taskboard\nMYSQL_PASSWORD=%s\n' \
      \"\$(openssl rand -hex 16)\" \"\$(openssl rand -hex 16)\" > .env
  }"

  echo ">> Buduję i uruchamiam kontenery"
  ssh_vm "cd $REMOTE_DIR && docker compose up --build -d && docker compose ps"
  echo ">> Aplikacja: http://$ip:$APP_PORT"
}

cmd_status() {
  az vm show -d -g "$RESOURCE_GROUP" -n "$VM_NAME" --query "{stan:powerState, ip:publicIps}" -o table
  ssh_vm "cd $REMOTE_DIR && docker compose ps" || true
  echo ">> Aplikacja: http://$(vm_ip):$APP_PORT"
}

cmd_stop() {
  echo ">> Wyłączam maszynę (deallocate)"
  az vm deallocate -g "$RESOURCE_GROUP" -n "$VM_NAME" -o none
  echo ">> Wyłączona. Dysk i publiczny adres IP nadal kosztują grosze; całość usuwa: destroy"
}

cmd_start() {
  az vm start -g "$RESOURCE_GROUP" -n "$VM_NAME" -o none
  echo ">> Uruchamiam kontenery"
  ssh_vm "cd $REMOTE_DIR && docker compose up -d"
  echo ">> Włączona. Adres: http://$(vm_ip):$APP_PORT (po restarcie maszyny IP może być inne)"
}

cmd_destroy() {
  read -r -p "Usunąć grupę $RESOURCE_GROUP z maszyną i danymi? Tego nie da się cofnąć. Wpisz 'tak': " answer
  [ "$answer" = "tak" ] || { echo "Anulowano."; exit 1; }
  az group delete -n "$RESOURCE_GROUP" --yes
  echo ">> Usunięto."
}

command -v az >/dev/null || { echo "Brak Azure CLI – zobacz docs/azure.md"; exit 1; }

case "${1:-}" in
  create)  cmd_create ;;
  deploy)  cmd_deploy ;;
  status)  cmd_status ;;
  stop)    cmd_stop ;;
  start)   cmd_start ;;
  destroy) cmd_destroy ;;
  *) sed -n '2,13p' "$0"; exit 1 ;;
esac
