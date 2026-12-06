#!/usr/bin/env bash
# Wdrożenie TaskBoard do Azure: obrazy w Azure Container Registry (ACR),
# uruchomienie wszystkich 5 kontenerów jako jednej grupy w Azure Container Instances (ACI).
#
# Użycie:  ./deploy/azure-aci.sh <komenda>
#   setup    – tworzy grupę zasobów i rejestr ACR (Basic)
#   push     – buduje obrazy (linux/amd64) i wypycha je do ACR, kopiuje obraz Kafki
#   up       – tworzy grupę kontenerów w ACI i wypisuje publiczny adres aplikacji
#   status   – stan grupy i kontenerów + adres
#   logs     – logi kontenera, np.: ./deploy/azure-aci.sh logs worker
#   stop     – zatrzymuje kontenery (ACI nie nalicza wtedy opłat; ACR nadal tak)
#   start    – uruchamia kontenery ponownie (baza startuje od nowa – dane demo)
#   down     – usuwa grupę kontenerów (rejestr z obrazami zostaje)
#   destroy  – usuwa WSZYSTKO z Azure: kontenery, rejestr, grupę zasobów
#
# Ustawienia można nadpisać zmiennymi środowiskowymi, np. LOCATION=italynorth.
set -euo pipefail

LOCATION="${LOCATION:-polandcentral}"        # Azure for Students: dozwolone tylko wybrane regiony
RESOURCE_GROUP="${RESOURCE_GROUP:-taskboard-aci-rg}"
GROUP_NAME="${GROUP_NAME:-taskboard}"
TAG="${TAG:-latest}"
KAFKA_IMAGE="apache/kafka:3.8.0"

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

command -v az >/dev/null || { echo "Brak Azure CLI – zobacz docs/azure.md"; exit 1; }

# Nazwy muszą być unikalne w całym Azure, więc doklejamy fragment ID subskrypcji.
SUFFIX="$(az account show --query id -o tsv | tr -d '-' | cut -c1-6)"
ACR_NAME="${ACR_NAME:-taskboard${SUFFIX}}"
DNS_LABEL="${DNS_LABEL:-taskboard-${SUFFIX}}"
REGISTRY="${ACR_NAME}.azurecr.io"

cmd_setup() {
  # Na nowej subskrypcji usługi ACR i ACI są wyłączone – rejestracja jest darmowa i jednorazowa.
  for provider in Microsoft.ContainerRegistry Microsoft.ContainerInstance; do
    if [ "$(az provider show -n "$provider" --query registrationState -o tsv)" != "Registered" ]; then
      echo ">> Rejestruję usługę $provider w subskrypcji (jednorazowo, ok. 1–2 min)"
      az provider register -n "$provider" --wait
    fi
  done

  echo ">> Grupa zasobów $RESOURCE_GROUP ($LOCATION)"
  az group create -n "$RESOURCE_GROUP" -l "$LOCATION" -o none
  echo ">> Rejestr ACR $REGISTRY (SKU Basic)"
  az acr create -g "$RESOURCE_GROUP" -n "$ACR_NAME" --sku Basic --admin-enabled true -o none
  echo ">> Gotowe. Następny krok: ./deploy/azure-aci.sh push"
}

cmd_push() {
  echo ">> Logowanie Dockera do $REGISTRY"
  az acr login -n "$ACR_NAME"

  # ACI uruchamia tylko obrazy linux/amd64 – na Macu z Apple Silicon budujemy krzyżowo.
  for svc in frontend backend worker db; do
    echo ">> Buduję i wypycham taskboard-$svc"
    docker buildx build --platform linux/amd64 \
      -t "$REGISTRY/taskboard-$svc:$TAG" --push "$ROOT_DIR/$svc"
  done

  echo ">> Kopiuję $KAFKA_IMAGE do ACR (z Docker Hub, bez pobierania lokalnie)"
  docker buildx imagetools create -t "$REGISTRY/kafka:${KAFKA_IMAGE#*:}" "$KAFKA_IMAGE"

  echo ">> Obrazy w rejestrze:"
  az acr repository list -n "$ACR_NAME" -o table
}

cmd_up() {
  local acr_user acr_pass yaml
  acr_user="$(az acr credential show -n "$ACR_NAME" --query username -o tsv)"
  acr_pass="$(az acr credential show -n "$ACR_NAME" --query 'passwords[0].value' -o tsv)"
  yaml="$(mktemp)"
  trap 'rm -f "$yaml"' RETURN

  # Definicja grupy powstaje z szablonu tylko na czas wdrożenia: hasła nie trafiają do repo.
  # Baza w ACI jest ulotna (demo), więc hasła mogą być nowe przy każdym "up".
  ACR_USER="$acr_user" ACR_PASS="$acr_pass" \
  MYSQL_ROOT_PASSWORD="$(openssl rand -hex 16)" MYSQL_PASSWORD="$(openssl rand -hex 16)" \
  LOCATION="$LOCATION" GROUP_NAME="$GROUP_NAME" REGISTRY="$REGISTRY" TAG="$TAG" \
  DNS_LABEL="$DNS_LABEL" KAFKA_TAG="${KAFKA_IMAGE#*:}" \
    python3 "$ROOT_DIR/deploy/aci_template.py" > "$yaml"

  echo ">> Tworzę grupę kontenerów $GROUP_NAME w ACI (pierwszy start: kilka minut)"
  az container create -g "$RESOURCE_GROUP" --file "$yaml" -o none
  echo ">> Aplikacja: http://$DNS_LABEL.$LOCATION.azurecontainer.io"
  echo "   Kafka i baza startują ok. 1–2 min; do tego czasu backend czeka (ponawia połączenie)."
}

cmd_status() {
  az container show -g "$RESOURCE_GROUP" -n "$GROUP_NAME" \
    --query "{stan:instanceView.state, adres:ipAddress.fqdn, ip:ipAddress.ip}" -o table
  az container show -g "$RESOURCE_GROUP" -n "$GROUP_NAME" \
    --query "containers[].{kontener:name, stan:instanceView.currentState.state, restarty:instanceView.restartCount}" -o table
}

cmd_logs() {
  az container logs -g "$RESOURCE_GROUP" -n "$GROUP_NAME" --container-name "${1:-backend}"
}

cmd_stop()  { az container stop  -g "$RESOURCE_GROUP" -n "$GROUP_NAME"; echo ">> Zatrzymano (ACI nie nalicza opłat)."; }
cmd_start() { az container start -g "$RESOURCE_GROUP" -n "$GROUP_NAME"; echo ">> Uruchomiono: http://$DNS_LABEL.$LOCATION.azurecontainer.io"; }
cmd_down()  { az container delete -g "$RESOURCE_GROUP" -n "$GROUP_NAME" --yes -o none; echo ">> Grupa kontenerów usunięta (rejestr zostaje)."; }

cmd_destroy() {
  read -r -p "Usunąć grupę $RESOURCE_GROUP (kontenery + rejestr z obrazami)? Tego nie da się cofnąć. Wpisz 'tak': " answer
  [ "$answer" = "tak" ] || { echo "Anulowano."; exit 1; }
  az group delete -n "$RESOURCE_GROUP" --yes
  echo ">> Usunięto. Koszty spadły do zera."
}

case "${1:-}" in
  setup)   cmd_setup ;;
  push)    cmd_push ;;
  up)      cmd_up ;;
  status)  cmd_status ;;
  logs)    cmd_logs "${2:-}" ;;
  stop)    cmd_stop ;;
  start)   cmd_start ;;
  down)    cmd_down ;;
  destroy) cmd_destroy ;;
  *) sed -n '2,16p' "$0"; exit 1 ;;
esac
