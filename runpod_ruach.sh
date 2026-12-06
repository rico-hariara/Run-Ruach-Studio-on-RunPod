#!/usr/bin/env bash
set -euo pipefail

# Base configuration
REPO_URL="https://github.com/goldhub/Ruach_Studio.git" # Change if using a custom fork
WORKDIR="/workspace/Ruach_Studio"
QUANT="${QUANT:-BF16}"                 # Options: BF16, Q8_0, Q6_K, Q5_K_M
FETCH_FULL_YUE2="${FETCH_FULL_YUE2:-0}" # Set to 1 to download the full YuE2 bundle via fetch-models.sh

echo "=== [1/5] Preparing workspace & dependencies ==="
mkdir -p /workspace
cd /workspace

if [ ! -d "$WORKDIR/.git" ]; then
    git clone "$REPO_URL" "$WORKDIR"
else
    cd "$WORKDIR"
    git pull --ff-only || true
fi

cd "$WORKDIR"

echo "=== [2/5] Building Ruach Studio & CUDA engine ==="
if [ -f "./build.sh" ]; then
    bash ./build.sh
fi

echo "=== [3/5] Checking & downloading required GGUF models ==="
YUE2_MODEL="models/engine/yue2/YuE2-3B-${QUANT}.gguf"
VAE_MODEL="models/engine/vae/YuE2-Vae-F32.gguf"

if [ ! -s "$YUE2_MODEL" ] || [ ! -s "$VAE_MODEL" ]; then
    # Remove empty or corrupted files left over from failed downloads
    [ ! -s "$YUE2_MODEL" ] && rm -f "$YUE2_MODEL"
    [ ! -s "$VAE_MODEL" ] && rm -f "$VAE_MODEL"

    if [ "$FETCH_FULL_YUE2" = "1" ]; then
        bash ./fetch-models.sh --quant "$QUANT" --yes
    else
        bash ./download-models.sh --quant "$QUANT"
    fi
else
    echo "Models already present: $YUE2_MODEL & $VAE_MODEL"
fi

echo "=== [4/5] Configuring RunPod proxy host & cleaning stale processes ==="
# Automatically whitelist the RunPod proxy domain to avoid 'Refused GET /' host-header blocks
if [ -n "${RUNPOD_POD_ID:-}" ]; then
    PROXY_HOST="${RUNPOD_POD_ID}-7777.proxy.runpod.net"
    if [ -n "${RUACH_HOSTS:-}" ]; then
        export RUACH_HOSTS="${RUACH_HOSTS},${PROXY_HOST}"
    else
        export RUACH_HOSTS="${PROXY_HOST}"
    fi
    echo "Allowed RunPod Proxy Host: $RUACH_HOSTS"
else
    echo "Warning: RUNPOD_POD_ID not detected. Set RUACH_HOSTS manually if accessing via reverse proxy."
fi

# Stop any stale processes holding port 41870 or 7777
pkill -f "heresy-lab" 2>/dev/null || true
pkill -f "yue-server" 2>/dev/null || true
sleep 1

echo "=== [5/5] Starting heresy-lab (port 41870) and Ruach Studio Web UI (port 7777) ==="
cd "$WORKDIR"
exec ./start.sh
