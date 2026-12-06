#!/usr/bin/env bash
set -Eeuo pipefail

REPO_URL="${REPO_URL:-https://github.com/igrbible/Ruach_Studio.git}"
WORKDIR="${WORKDIR:-/workspace/Ruach_Studio}"
STATE_DIR="/workspace/.ruach_state"
BUILD_MARKER="${STATE_DIR}/build.ok"

WITH_LORAS="${WITH_LORAS:-0}"
WITH_ALL_PACKS="${WITH_ALL_PACKS:-0}"
FORCE_REBUILD="${FORCE_REBUILD:-0}"

# Variabel opsional untuk kompatibilitas mundur jika diperlukan
QUANT="${QUANT:-Q8_0}"
FETCH_FULL_YUE2="${FETCH_FULL_YUE2:-0}"

AUTOSTART_SCRIPT="/workspace/autostart_ruach.sh"
LOG_FILE="/workspace/ruach_studio.log"

log() {
    printf '[%s] %s\n' "$(date -u '+%Y-%m-%d %H:%M:%S UTC')" "$*" | tee -a "$LOG_FILE"
}

mkdir -p /workspace "$STATE_DIR"
touch "$LOG_FILE"

echo "=== [1/5] Preparing workspace ==="
if [ ! -d "$WORKDIR/.git" ]; then
    log "Cloning $REPO_URL into $WORKDIR..."
    git clone --depth=1 "$REPO_URL" "$WORKDIR"
    rm -f "$BUILD_MARKER"
else
    BEFORE_HEAD="$(git -C "$WORKDIR" rev-parse HEAD 2>/dev/null || true)"
    log "Updating existing repository in $WORKDIR..."
    git -C "$WORKDIR" pull --ff-only || log "Warning: git pull --ff-only failed; keeping local state."
    AFTER_HEAD="$(git -C "$WORKDIR" rev-parse HEAD 2>/dev/null || true)"
    if [ -n "$BEFORE_HEAD" ] && [ -n "$AFTER_HEAD" ] && [ "$BEFORE_HEAD" != "$AFTER_HEAD" ]; then
        rm -f "$BUILD_MARKER"
    fi
fi

cd "$WORKDIR"

echo "=== [2/5] Building Ruach Studio ==="
if [ -f "./build.sh" ]; then
    if [ "$FORCE_REBUILD" = "1" ] || [ ! -f "$BUILD_MARKER" ]; then
        log "Running ./build.sh (this may take 5-10 minutes on first run)..."
        bash ./build.sh 2>&1 | tee -a "$LOG_FILE"
        date -u '+%Y-%m-%d %H:%M:%S UTC' > "$BUILD_MARKER"
    else
        log "Build marker found ($BUILD_MARKER); skipping ./build.sh. Set FORCE_REBUILD=1 to rebuild."
    fi
else
    log "No ./build.sh found; skipping build step."
fi

echo "=== [3/5] Checking and downloading models ==="
# CATATAN: Sesuaikan nama skrip/argumen di bawah ini dengan nama aktual di repo igrbible/Ruach_Studio
# jika berbeda dari contoh berikut.
download_core_models() {
    log "Preparing Core + Cover models (YuE2, VAE, SheetSage2 + MERT-v2)..."
    if [ -f "./download-models.sh" ]; then
        bash ./download-models.sh 2>&1 | tee -a "$LOG_FILE"
    elif [ -f "./fetch-models.sh" ]; then
        bash ./fetch-models.sh --quant "$QUANT" --yes 2>&1 | tee -a "$LOG_FILE"
    else
        log "Warning: No core model download script found in $WORKDIR."
    fi
}

download_loras() {
    log "Preparing official LoRA pack (WITH_LORAS=$WITH_LORAS)..."
    if [ -f "./download-loras.sh" ]; then
        bash ./download-loras.sh 2>&1 | tee -a "$LOG_FILE"
    else
        log "Note: Dedicated LoRA downloader not found; verify if handled inside main model script."
    fi
}

download_all_packs() {
    log "Preparing all feature packs (WITH_ALL_PACKS=$WITH_ALL_PACKS)..."
    if [ -f "./download-all-packs.sh" ]; then
        bash ./download-all-packs.sh 2>&1 | tee -a "$LOG_FILE"
    else
        log "Note: Dedicated all-packs downloader not found; verify if handled inside main model script."
    fi
}

download_core_models

if [ "$WITH_ALL_PACKS" = "1" ]; then
    download_loras
    download_all_packs
elif [ "$WITH_LORAS" = "1" ]; then
    download_loras
fi

echo "=== [4/5] Installing persistent autostart script and boot hooks ==="
cat <<'AUTOSCRIPT' > "$AUTOSTART_SCRIPT"
#!/usr/bin/env bash
set -uo pipefail

WORKDIR="/workspace/Ruach_Studio"
LOG_FILE="/workspace/ruach_studio.log"
LOCK_DIR="/workspace/.ruach_state/autostart.lock"

mkdir -p "$(dirname "$LOCK_DIR")"
if ! mkdir "$LOCK_DIR" 2>/dev/null; then
    exit 0
fi
trap 'rmdir "$LOCK_DIR" 2>/dev/null || true' EXIT

POD_ID="${RUNPOD_POD_ID:-${HOSTNAME:-}}"
if [ -n "$POD_ID" ]; then
    PROXY_HOST="${POD_ID}-7777.proxy.runpod.net"
    case ",${RUACH_HOSTS:-}," in
        *,"$PROXY_HOST",*) ;;
        *) export RUACH_HOSTS="${RUACH_HOSTS:+${RUACH_HOSTS},}${PROXY_HOST}" ;;
    esac
fi

if [ ! -d "$WORKDIR" ]; then
    printf '[%s] WORKDIR %s missing; skipping autostart.\n' "$(date -u '+%Y-%m-%d %H:%M:%S UTC')" "$WORKDIR" >> "$LOG_FILE"
    exit 0
fi

cd "$WORKDIR" || exit 0

if [ -x "./lab/start-lab.sh" ] && ! curl -sf http://127.0.0.1:41870/health >/dev/null 2>&1; then
    printf '[%s] Starting heresy-lab (port 41870)...\n' "$(date -u '+%Y-%m-%d %H:%M:%S UTC')" >> "$LOG_FILE"
    nohup bash ./lab/start-lab.sh >> "$LOG_FILE" 2>&1 &
fi

if pgrep -f "[y]ue-server" >/dev/null 2>&1; then
    printf '[%s] yue-server is already running.\n' "$(date -u '+%Y-%m-%d %H:%M:%S UTC')" >> "$LOG_FILE"
    exit 0
fi

if [ -x "./start.sh" ] || [ -f "./start.sh" ]; then
    printf '[%s] Starting Ruach Studio (RUACH_HOSTS=%s)...\n' "$(date -u '+%s')" "${RUACH_HOSTS:-unset}" >> "$LOG_FILE"
    nohup bash ./start.sh >> "$LOG_FILE" 2>&1 &
fi
AUTOSCRIPT
chmod +x "$AUTOSTART_SCRIPT"

HOOK_CMD="bash $AUTOSTART_SCRIPT"

if [ -f /post_start.sh ]; then
    grep -qxF "$HOOK_CMD" /post_start.sh || printf '%s\n' "$HOOK_CMD" >> /post_start.sh
else
    printf '#!/usr/bin/env bash\n%s\n' "$HOOK_CMD" > /post_start.sh
    chmod +x /post_start.sh
fi

# Jalankan autostart hanya pada shell interaktif agar tidak mengganggu non-interactive shell
if [ -f /root/.bashrc ]; then
    GUARDED_HOOK="[[ \$- == *i* ]] && $HOOK_CMD || true"
    grep -qxF "$GUARDED_HOOK" /root/.bashrc || printf '%s\n' "$GUARDED_HOOK" >> /root/.bashrc
fi

echo "=== [5/5] Restarting services cleanly ==="
pkill -f "[h]eresy-lab|lab\.py|start-lab\.sh" 2>/dev/null || true
pkill -f "[y]ue-server|start\.sh" 2>/dev/null || true
sleep 2

bash "$AUTOSTART_SCRIPT"
sleep 2

echo "Done. Check status with:"
echo "  ss -tulpn | grep -E '41870|7777' || true"
echo "  tail -n 30 $LOG_FILE"
