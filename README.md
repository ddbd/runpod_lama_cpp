# RunPod llama.cpp - Qwen3.6-35B-A3B

OpenAI-kompatibler API-Server fur Qwen3.6-35B-A3B (UD-IQ4_XS, ~18.2 GB) auf RunPod Serverless.

## Dateien

```
Dockerfile    - CUDA 12.4 + llama.cpp Build + RunPod Handler
start.sh      - Startet Model-Download (falls nötig) + llama-server + Handler
handler.py    - RunPod Serverless Handler, leitet an llama-server weiter
```

## Setup-Anleitung

### 1. Network Volume anlegen (einmalig)

RunPod Dashboard -> Storage -> Network Volumes -> "+ Network Volume"
- Name: `qwen-models`
- Size: **50 GB**
- Region: z.B. `EU-RO-1` oder `US-TX-3`

Das Modell wird beim ersten Start heruntergeladen (~18 GB) und danach wiederverwendet.

### 2. Docker Image bauen und pushen

```bash
# Docker Hub oder ghcr.io
docker build -t deinusername/runpod-qwen3:latest .
docker push deinusername/runpod-qwen3:latest
```

### 3. Serverless Endpoint erstellen

RunPod Dashboard -> Serverless -> "+ New Endpoint"

| Einstellung         | Wert                                      |
|---------------------|-------------------------------------------|
| Name                | qwen3-llama                               |
| Container Image     | deinusername/runpod-qwen3:latest          |
| Container Disk      | 10 GB (Code/Logs, Modell ist auf Volume)  |
| Network Volume      | qwen-models (dein Volume von Schritt 1)   |
| GPU                 | RTX 4090 (24GB) oder A40 (48GB)           |
| Min Workers         | 0                                         |
| Max Workers         | 1                                         |
| Idle Timeout        | 60s                                       |
| Execution Timeout   | 300s                                      |

**Environment Variables (optional):**
- `HF_TOKEN` = dein HuggingFace Token (nur nötig bei private Modellen)
- `CTX_SIZE` = 8192 (Standard, kann erhoht werden z.B. 32768)
- `N_PARALLEL` = 1 (erhohen fur parallele Requests, braucht mehr VRAM)

### 4. API verwenden

Der Endpoint akzeptiert OpenAI-kompatible Requests:

```python
import requests

RUNPOD_API_KEY = "dein-runpod-api-key"
ENDPOINT_ID    = "havyf9nvo5kj6h"  # deine Endpoint ID

response = requests.post(
    f"https://api.runpod.ai/v2/{ENDPOINT_ID}/runsync",
    headers={"Authorization": f"Bearer {RUNPOD_API_KEY}"},
    json={
        "input": {
            "messages": [
                {"role": "user", "content": "Erkläre mir Quantisierung in 2 Satzen."}
            ],
            "max_tokens": 1024,
            "temperature": 1.0,
            "top_p": 0.95,
            "top_k": 20
        }
    },
    timeout=300
)

result = response.json()
# result["output"]["choices"][0]["message"]["content"]
print(result["output"]["choices"][0]["message"]["content"])
```

### 5. Erster Start (Cold Start)

Beim allerersten Start wird das Modell von HuggingFace heruntergeladen (~18 GB).
Das dauert je nach Verbindung **5-15 Minuten**.
Danach liegt es auf dem Network Volume und der Start dauert nur noch ~30 Sekunden.

## MTP (Multi-Token Prediction)

Das Modell wurde mit MTP trainiert. Der llama-server ist so konfiguriert dass MTP automatisch genutzt wird (`--spec-type draft-mtp --spec-draft-n-max 2`). Das gibt ca. **1.5-2x schnellere Inferenz** ohne Qualitatseinbuse.

## Empfohlene Sampling-Parameter

| Modus                    | temperature | top_p | top_k | presence_penalty |
|--------------------------|-------------|-------|-------|------------------|
| Thinking (allgemein)     | 1.0         | 0.95  | 20    | 1.5              |
| Thinking (Code/WebDev)   | 0.6         | 0.95  | 20    | 0.0              |
| Non-Thinking (allgemein) | 0.7         | 0.8   | 20    | 1.5              |
