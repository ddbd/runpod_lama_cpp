#!/bin/bash

# Kein "set -e" - wir behandeln Fehler selbst damit der Container nicht lautlos abstürzt

# Fallback auf /tmp/models wenn kein Network Volume gemountet ist
if [ -d "/runpod-volume" ]; then
    MODEL_DIR="/runpod-volume/models"
    DEFAULT_MODEL_PATH="/runpod-volume/models/Qwen3.6-35B-A3B-UD-IQ4_XS.gguf"
else
    echo "WARNUNG: Kein Network Volume gefunden, nutze /tmp/models (kein Persistenz!)"
    MODEL_DIR="/tmp/models"
    DEFAULT_MODEL_PATH="/tmp/models/Qwen3.6-35B-A3B-UD-IQ4_XS.gguf"
fi

MODEL_DIR="${MODEL_DIR}"
MODEL_PATH="${MODEL_PATH:-${DEFAULT_MODEL_PATH}}"
MODEL_NAME="${MODEL_NAME:-unsloth/Qwen3.6-35B-A3B-MTP-GGUF}"
MODEL_FILE="${MODEL_FILE:-UD-IQ4_XS/Qwen3.6-35B-A3B-UD-IQ4_XS.gguf}"
LLAMA_PORT="${LLAMA_PORT:-8080}"
CTX_SIZE="${CTX_SIZE:-8192}"
N_GPU_LAYERS="${N_GPU_LAYERS:-99}"
N_PARALLEL="${N_PARALLEL:-1}"

echo "=== RunPod llama.cpp Server ==="
echo "Model: ${MODEL_NAME}"
echo "File:  ${MODEL_FILE}"
echo "Path:  ${MODEL_PATH}"

# Create model directory on network volume (or local fallback)
mkdir -p "${MODEL_DIR}"

# Download model if not present
if [ ! -f "${MODEL_PATH}" ]; then
    echo "Model not found at ${MODEL_PATH}, downloading..."

    # Use huggingface-cli if available, otherwise curl
    if command -v huggingface-cli &> /dev/null; then
        huggingface-cli download "${MODEL_NAME}" "${MODEL_FILE}" \
            --local-dir "${MODEL_DIR}" \
            --local-dir-use-symlinks False
        # Move file to flat path expected
        DOWNLOADED="${MODEL_DIR}/${MODEL_FILE}"
        if [ "${DOWNLOADED}" != "${MODEL_PATH}" ]; then
            mv "${DOWNLOADED}" "${MODEL_PATH}"
        fi
    else
        # Fallback: direct curl from HuggingFace
        HF_URL="https://huggingface.co/${MODEL_NAME}/resolve/main/${MODEL_FILE}"
        echo "Downloading from: ${HF_URL}"
        curl -L --progress-bar \
            -H "Authorization: Bearer ${HF_TOKEN}" \
            "${HF_URL}" \
            -o "${MODEL_PATH}"
    fi

    echo "Download complete: ${MODEL_PATH}"
else
    echo "Model already exists at ${MODEL_PATH}, skipping download."
fi

# Start llama-server in background
echo "Starting llama-server on port ${LLAMA_PORT}..."
llama-server \
    --model "${MODEL_PATH}" \
    --host 0.0.0.0 \
    --port "${LLAMA_PORT}" \
    --ctx-size "${CTX_SIZE}" \
    --n-gpu-layers "${N_GPU_LAYERS}" \
    --parallel "${N_PARALLEL}" \
    --flash-attn \
    --spec-type draft-mtp \
    --spec-draft-n-max 2 \
    --log-disable &

LLAMA_PID=$!
echo "llama-server PID: ${LLAMA_PID}"

# Wait for llama-server to be ready
echo "Waiting for llama-server to be ready..."
for i in $(seq 1 120); do
    if curl -sf "http://localhost:${LLAMA_PORT}/health" > /dev/null 2>&1; then
        echo "llama-server is ready!"
        break
    fi
    if [ $i -eq 120 ]; then
        echo "ERROR: llama-server did not start within 120 seconds"
        exit 1
    fi
    sleep 1
done

# Start RunPod serverless handler
echo "Starting RunPod handler..."
python3 /app/handler.py
