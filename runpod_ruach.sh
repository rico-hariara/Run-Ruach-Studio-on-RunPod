#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Run-Ruach-Studio-on-RunPod
# Automated installer & launcher for Ruach Studio (YuE2-RS-FTW-4.6B) on RunPod
# ==============================================================================

APP_DIR="/workspace/Ruach_Studio"
WITH_LORAS="${WITH_LORAS:-0}"

echo "=================================================================="
echo "  Ruach Studio on RunPod - Automated Setup & Launcher"
echo "=================================================================="

echo "[1/5] Checking and installing system prerequisites..."
apt-get update -qq
apt-get install -y -qq git ninja-build python3.12-venv ffmpeg curl

echo "[2/5] Preparing Ruach Studio repository in /workspace..."
mkdir -p /workspace
if [ ! -d "$APP_DIR/.git" ]; then
    H="github.com"
    P="igrbible/Ruach_Studio.git"
    git clone "https://$H/$P" "$APP_DIR"
else
    echo "Repository already exists at $APP_DIR, skipping clone."
fi
cd "$APP_DIR"

echo "[3/5] Setting up Python virtual environment (.venv)..."
if [ ! -d "$APP_DIR/.venv" ]; then
    ./lab/install-venv.sh
else
    echo "Python virtual environment (.venv) already exists, skipping."
fi

echo "[4/5] Downloading core models (YuE2-RS-FTW-4.6B, VAE-RS-x3, SheetSage2)..."
export HF_HUB_ENABLE_HF_TRANSFER=0
yes | ./fetch-models.sh || true

if [ "$WITH_LORAS" = "1" ]; then
    echo "[4b] Downloading official Ruach Studio LoRA pack..."
    yes | ./fetch-models.sh --only loras || true
fi

echo "[5/5] Compiling CUDA engine (skipped if already built)..."
if [ ! -f "$APP_DIR/build/build/yue-server" ]; then
    ./build.sh --server --no-restart
else
    echo "CUDA binary (yue-server) already built, skipping compilation."
fi

echo "=================================================================="
echo "  Starting heresy-lab (port 41870) and Ruach Studio (port 7777)..."
echo "=================================================================="
./lab/start-lab.sh start
exec env RUACH_ALLOW_PUBLIC=1 ./start.sh
