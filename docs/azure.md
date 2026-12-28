# Azure (opcjonalnie)

Obrazy w **Azure Container Registry**, 5 kontenerów jako jedna grupa w **Azure Container Instances**.
Do działania lokalnie Azure nie jest potrzebny. Wymaga: `az login`, uruchomiony Docker Desktop.

```
./deploy/azure-aci.sh setup     # rejestr ACR
./deploy/azure-aci.sh push      # budowa obrazów (amd64) i wysyłka do ACR
./deploy/azure-aci.sh up        # start; wypisuje adres http://taskboard-….azurecontainer.io
./deploy/azure-aci.sh status    # stan; logi: ./deploy/azure-aci.sh logs worker
echo tak | ./deploy/azure-aci.sh destroy   # usunięcie wszystkiego
```

**Koszty:** ok. 0,11 USD/h gdy działa + 0,17 USD/dzień za rejestr. Po `destroy` – 0.

**Uwagi:**
- Po `up` odczekaj 1–2 min (start Kafki i MySQL).
- Adres otwieraj z `http://` – Chrome przekierowuje na `https://`, którego ACI nie ma.
- Azure for Students pozwala tylko na kilka regionów; domyślnie `polandcentral`.
- Dlaczego nie App Service (jak w instrukcji z zajęć): przyjmuje tylko HTTP, więc MySQL i Kafka byłyby nieosiągalne.
