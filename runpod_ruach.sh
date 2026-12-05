#!/usr/bin/env bash
# ==============================================================================
# Ruach Studio Automated Setup & Launcher for RunPod (CUDA 12.8 / RTX 3090/4090)
# Repository: https://github.com/rico-hariara/Run-Ruach-Studio-on-RunPod
# ==============================================================================
set -euo pipefail

APP_DIR="/workspace/Ruach_Studio"

echo "=== [1/5] Checking and installing system dependencies ==="
apt-get update -qq
apt-get install -y -qq git ninja-build python3.12-venv ffmpeg curl

echo "=== [2/5] Cloning or updating Ruach Studio in /workspace ==="
mkdir -p /workspace
if [ ! -d "$APP_DIR/.git" ]; then
    git clone https://github.com/igrbible/Ruach_Studio.git "$APP_DIR"
fi
cd "$APP_DIR"

echo "=== [3/5] Setting up Python virtual environment (.venv) ==="
if [ ! -d "$APP_DIR/.venv" ]; then
    ./lab/install-venv.sh
fi

echo "=== [4/5] Downloading models (HF_HUB_ENABLE_HF_TRANSFER=0 with auto-retry) ==="
export HF_HUB_ENABLE_HF_TRANSFER=0

# Retry helper to recover smoothly from temporary Hugging Face rate limits
fetch_with_retry() {
    local args=("$@")
    for attempt in 1 2; do
        if yes | ./fetch-models.sh "${args[@]}"; then
            break
        fi
        echo "Download interrupted or rate-limited (attempt $attempt/2). Retrying in 10s..."
        sleep 10
    done
}

# Core models (~16.3 GB: YuE2-RS-FTW-4.6B-Q8_0, YuE2-3B-BF16, VAE-RS-x3, SheetSage2 + MERT-v2)
fetch_with_retry

# Optional: Download official LoRA collection (~1.5 GB) when WITH_LORAS=1
if [ "${WITH_LORAS:-0}" = "1" ]; then
    echo "=== Downloading official Ruach Studio LoRA pack ==="
    fetch_with_retry --only loras
fi

# Optional: Download all feature packs (~45 GB total: Whisper, Stems, Stemmers, Upscale, NAM, LoRAs)
if [ "${WITH_ALL_PACKS:-0}" = "1" ]; then
    echo "=== Downloading all optional feature packs (Whisper, Stems, Upscale, NAM, LoRAs) ==="
    fetch_with_retry --only whisper,stems,stemmers,upscale,nam,loras
fi

echo "=== [5/5] Building CUDA engine (if not built yet) & starting services ==="
if [ ! -f "$APP_DIR/build/build/yue-server" ]; then
    ./build.sh --server --no-restart
fi

echo "=== Starting heresy-lab (port 41870) and Ruach Studio Web UI (port 7777) ==="
./lab/start-lab.sh start
exec env RUACH_ALLOW_PUBLIC=1 ./start.sh
