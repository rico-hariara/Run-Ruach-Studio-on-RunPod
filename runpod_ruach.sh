cat <<'EOF' > "$AUTOSTART_SCRIPT"
#!/usr/bin/env bash
set -e

WORKDIR="/workspace/Ruach_Studio"
LOG_FILE="/workspace/ruach_studio.log"

# Resolve Pod ID from RUNPOD_POD_ID or container HOSTNAME
POD_ID="${RUNPOD_POD_ID:-${HOSTNAME:-}}"
if [ -n "$POD_ID" ]; then
    PROXY_HOST="${POD_ID}-7777.proxy.runpod.net"
    case ",${RUACH_HOSTS:-}," in
        *,"$PROXY_HOST",*) ;;
        *) export RUACH_HOSTS="${RUACH_HOSTS:+${RUACH_HOSTS},}${PROXY_HOST}" ;;
    esac
fi

cd "$WORKDIR"

# Start heresy-lab (port 41870) if not already running
if ! curl -sf http://127.0.0.1:41870/health >/dev/null 2>&1; then
    echo "[$(date)] Starting heresy-lab (port 41870)..." >> "$LOG_FILE"
    ./lab/start-lab.sh >> "$LOG_FILE" 2>&1 || true
else
    echo "[$(date)] heresy-lab is already healthy on port 41870." >> "$LOG_FILE"
fi

# Start Ruach Studio / yue-server (port 7777) if not already running
if pgrep -f "yue-server" >/dev/null 2>&1; then
    echo "[$(date)] yue-server is already running." >> "$LOG_FILE"
    exit 0
fi

echo "[$(date)] Starting Ruach Studio (RUACH_HOSTS=${RUACH_HOSTS:-unset})..." >> "$LOG_FILE"
nohup ./start.sh >> "$LOG_FILE" 2>&1 &
EOF
chmod +x "$AUTOSTART_SCRIPT"
