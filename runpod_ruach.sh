#!/usr/bin/env bash
# ==============================================================================
# Ruach Studio — Automated Installer & Launcher for RunPod (CUDA 12.8+)
# Repository: Run-Ruach-Studio-on-RunPod
#
# Usage:
#   Default (core models + cover transcriber, ~16.3 GB):
#     curl -fsSL https://raw.githubusercontent.com/<USERNAME>/Run-Ruach-Studio-on-RunPod/main/runpod_ruach.sh | bash
#
#   Include official LoRAs (~18 GB total):
#     WITH_LORAS=1 bash -c "$(curl -fsSL https://raw.githubusercontent.com/<USERNAME>/Run-Ruach-Studio-on-RunPod/main/runpod_ruach.sh)"
#
#   Full suite (all 32 packs: Whisper, Stems, Stemmers, UniverSR, NAM, LoRAs, ~45 GB total):
#     WITH_ALL_PACKS=1 bash -c "$(curl -fsSL https://raw.githubusercontent.com/<USERNAME>/Run-Ruach-Studio-on-RunPod/main/runpod_ruach.sh)"
# ==============================================================================
set -euo pipefail

APP_DIR="/workspace/Ruach_Studio"

echo "=== [1/5] Checking & installing system prerequisites ==="
apt-get update -qq
apt-get install -y -qq git ninja-build python3.12-venv ffmpeg curl

echo "=== [2/5] Preparing Ruach Studio repository in /workspace ==="
mkdir -p /workspace
if [ ! -d "$APP_DIR/.git" ]; then
    H="github.com"
    P="igrbible/Ruach_Studio.git"
    git clone "https://$H/$P" "$APP_DIR"
fi
cd "$APP_DIR"

echo "=== [3/5] Setting up Python virtual environment (.venv) ==="
if [ ! -d "$APP_DIR/.venv" ]; then
    ./lab/install-venv.sh
fi

echo "=== [4/5] Downloading models (YuE2-RS-FTW-4.6B, VAE-RS-x3, SheetSage2) ==="
# Disable hf_transfer to prevent small-file download failures on Hugging Face
export HF_HUB_ENABLE_HF_TRANSFER=0

# Run twice so any transient Hugging Face rate-limits are automatically retried
for attempt in 1 2; do
    yes | ./fetch-models.sh || true
done

if [ "${WITH_ALL_PACKS:-0}" = "1" ]; then
    echo "=== [4b] Downloading all optional packs (Whisper, Stems, Stemmers, Upscale, NAM, LoRAs) ==="
    for pack in whisper stems stemmers upscale nam loras; do
        for attempt in 1 2; do
            yes | ./fetch-models.sh --only "$pack" || true
        done
    done
elif [ "${WITH_LORAS:-0}" = "1" ]; then
    echo "=== [4b] Downloading official Ruach Studio LoRA collection ==="
    for attempt in 1 2; do
        yes | ./fetch-models.sh --only loras || true
    done
fi

echo "=== [5/5] Compiling CUDA engine (skipped if already built) ==="
if [ ! -f "$APP_DIR/build/build/yue-server" ]; then
    ./build.sh --server --no-restart
fi

echo "=== Starting heresy-lab (port 41870) and Ruach Studio (port 7777) ==="
./lab/start-lab.sh start
exec env RUACH_ALLOW_PUBLIC=1 ./start.sh
