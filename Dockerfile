FROM nvidia/cuda:12.4.1-devel-ubuntu22.04

ENV DEBIAN_FRONTEND=noninteractive
ENV MODEL_NAME="unsloth/Qwen3.6-35B-A3B-MTP-GGUF"
ENV MODEL_FILE="UD-IQ4_XS/Qwen3.6-35B-A3B-UD-IQ4_XS.gguf"
ENV MODEL_PATH="/runpod-volume/models/Qwen3.6-35B-A3B-UD-IQ4_XS.gguf"
ENV LLAMA_PORT=8080
ENV CTX_SIZE=8192
ENV N_GPU_LAYERS=99
ENV N_PARALLEL=1

# System dependencies
RUN apt-get update && apt-get install -y \
    build-essential \
    cmake \
    curl \
    git \
    libcurl4-openssl-dev \
    python3 \
    python3-pip \
    pciutils \
    && rm -rf /var/lib/apt/lists/*

# Install RunPod SDK
RUN pip3 install runpod==1.7.3 requests

# Build llama.cpp with CUDA support
RUN git clone https://github.com/ggml-org/llama.cpp /llama.cpp && \
    cmake /llama.cpp -B /llama.cpp/build \
        -DBUILD_SHARED_LIBS=OFF \
        -DGGML_CUDA=ON \
        -DCMAKE_BUILD_TYPE=Release && \
    cmake --build /llama.cpp/build --config Release -j$(nproc) \
        --target llama-server llama-cli && \
    cp /llama.cpp/build/bin/llama-server /usr/local/bin/llama-server && \
    cp /llama.cpp/build/bin/llama-cli /usr/local/bin/llama-cli

WORKDIR /app
COPY start.sh /app/start.sh
COPY handler.py /app/handler.py

RUN chmod +x /app/start.sh

CMD ["/app/start.sh"]
