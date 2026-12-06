cat <<'SCRIPT' > /workspace/runpod_ruach.sh
#!/usr/bin/env bash
set -euo pipefail

REPO_URL="${REPO_URL:-https://github.com/goldhub/Ruach_Studio.git}"
WORKDIR="${WORKDIR:-/workspace/Ruach_Studio}"
QUANT="${QUANT:-BF16}"
FETCH_FULL_YUE2="${FETCH_FULL_YUE2:-0}"
AUTOSTART_SCRIPT="/workspace/autostart_ruach.sh"
LOG_FILE="/workspace/ruach_studio.log"

echo "=== [1/5] Preparing workspace ==="
mkdir -p /workspace
cd /workspace

if [ ! -d "$WORKDIR/.git" ]; then
    git clone "$REPO_URL" "$WORKDIR"
else
    git -C "$WORKDIR" pull --ff-only || true
fi

cd "$WORKDIR"

echo "=== [2/5] Building Ruach Studio ==="
if [ -f "./build.sh" ]; then
    bash ./build.sh
fi

echo "=== [3/5] Checking required models ==="
YUE2_MODEL="models/engine/yue2/YuE2-3B-${QUANT}.gguf"
VAE_MODEL="models/engine/vae/YuE2-Vae-F32.gguf"

if [ ! -s "$YUE2_MODEL" ] || [ ! -s "$VAE_MODEL" ]; then
    [ ! -s "$YUE2_MODEL" ] && rm -f "$YUE2_MODEL"
    [ ! -s "$VAE_MODEL" ] && rm -f "$VAE_MODEL"

    if [ "$FETCH_FULL_YUE2" = "1" ]; then
        bash ./fetch-models.sh --quant "$QUANT" --yes
    else
        bash ./download-models.sh --quant "$QUANT"
    fi
fi

echo "=== [4/5] Installing persistent autostart script and boot hooks ==="
cat <<'AUTOSCRIPT' > "$AUTOSTART_SCRIPT"
#!/usr/bin/env bash
set -euo pipefail

WORKDIR="/workspace/Ruach_Studio"
LOG_FILE="/workspace/ruach_studio.log"

POD_ID="${RUNPOD_POD_ID:-${HOSTNAME:-}}"
if [ -n "$POD_ID" ]; then
    PROXY_HOST="${POD_ID}-7777.proxy.runpod.net"
    case ",${RUACH_HOSTS:-}," in
        *,"$PROXY_HOST",*) ;;
        *) export RUACH_HOSTS="${RUACH_HOSTS:+${RUACH_HOSTS},}${PROXY_HOST}" ;;
    esac
fi

cd "$WORKDIR"

if ! curl -sf http://127.0.0.1:41870/health >/dev/null 2>&1; then
    echo "[$(date -u '+%Y-%m-%d %H:%M:%S UTC')] Starting heresy-lab (port 41870)..." >> "$LOG_FILE"
    ./lab/start-lab.sh >> "$LOG_FILE" 2>&1 || true
fi

if pgrep -f "[y]ue-server" >/dev/null 2>&1; then
    echo "[$(date -u '+%Y-%m-%d %H:%M:%S UTC')] yue-server is already running." >> "$LOG_FILE"
    exit 0
fi

echo "[$(date -u '+%Y-%m-%d %H:%M:%S UTC')] Starting Ruach Studio (RUACH_HOSTS=${RUACH_HOSTS:-unset})..." >> "$LOG_FILE"
nohup ./start.sh >> "$LOG_FILE" 2>&1 &
AUTOSCRIPT
chmod +x "$AUTOSTART_SCRIPT"

if [ -f /post_start.sh ]; then
    grep -qxF "bash $AUTOSTART_SCRIPT" /post_start.sh || echo "bash $AUTOSTART_SCRIPT" >> /post_start.sh
else
    printf '#!/usr/bin/env bash\nbash %s\n' "$AUTOSTART_SCRIPT" > /post_start.sh
    chmod +x /post_start.sh
fi

grep -qxF "bash $AUTOSTART_SCRIPT" /root/.bashrc || echo "bash $AUTOSTART_SCRIPT" >> /root/.bashrc

echo "=== [5/5] Restarting services cleanly ==="
pkill -f "[h]eresy-lab|lab\.py" 2>/dev/null || true
pkill -f "[y]ue-server" 2>/dev/null || true
sleep 1

bash "$AUTOSTART_SCRIPT"
sleep 2

echo "Done. Check status with: ss -tulpn | grep -E '41870|7777' && tail -n 20 $LOG_FILE"
SCRIPT
chmod +x /workspace/runpod_ruach.sh && bash /workspace/runpod_ruach.sh
