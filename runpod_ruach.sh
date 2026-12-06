#!/usr/bin/env bash
set -Eeuo pipefail

REPO_URL="${REPO_URL:-https://github.com/igrbible/Ruach_Studio.git}"
WORKDIR="${WORKDIR:-/workspace/Ruach_Studio}"
STATE_DIR="/workspace/.ruach_state"
VENV_MARKER="${STATE_DIR}/venv.ok"
BUILD_MARKER="${STATE_DIR}/build.ok"
EXTRAS_BUILD_MARKER="${STATE_DIR}/llama_extras.ok"

WITH_LORAS="${WITH_LORAS:-0}"
WITH_WRITER="${WITH_WRITER:-0}"
WITH_ALL_PACKS="${WITH_ALL_PACKS:-0}"
FORCE_REBUILD="${FORCE_REBUILD:-0}"
QUANT="${QUANT:-}"

AUTOSTART_SCRIPT="/workspace/autostart_ruach.sh"
LOG_FILE="/workspace/ruach_studio.log"

export CUDA_HOME="${RUACH_CUDA_HOME:-/usr/local/cuda-12.8}"
export RUACH_CUDA_HOME="$CUDA_HOME"
export PATH="$CUDA_HOME/bin:$HOME/.local/bin:$PATH"
export LD_LIBRARY_PATH="$CUDA_HOME/lib64${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

# RunPod sets HF_HUB_ENABLE_HF_TRANSFER=1 globally, which crashes Ruach Studio's
# pinned huggingface_hub in .venv when hf_transfer is not installed.
export HF_HUB_ENABLE_HF_TRANSFER=0

log() {
    printf '[%s] %s\n' "$(date -u '+%Y-%m-%d %H:%M:%S UTC')" "$*" | tee -a "$LOG_FILE"
}

get_vram_mib() {
    if command -v nvidia-smi >/dev/null 2>&1; then
        nvidia-smi --query-gpu=memory.total --format=csv,noheader,nounits 2>/dev/null | head -n1 | tr -d '[:space:]'
    else
        echo "0"
    fi
}

mkdir -p /workspace "$STATE_DIR"
touch "$LOG_FILE"

echo "=== [1/5] Preparing workspace ==="
if [ ! -d "$WORKDIR/.git" ]; then
    log "Cloning $REPO_URL into $WORKDIR..."
    git clone "$REPO_URL" "$WORKDIR"
    rm -f "$VENV_MARKER" "$BUILD_MARKER" "$EXTRAS_BUILD_MARKER"
else
    BEFORE_HEAD="$(git -C "$WORKDIR" rev-parse HEAD 2>/dev/null || true)"
    log "Updating existing repository in $WORKDIR..."
    git -C "$WORKDIR" pull --ff-only || log "Warning: git pull --ff-only failed; keeping current checkout."
    AFTER_HEAD="$(git -C "$WORKDIR" rev-parse HEAD 2>/dev/null || true)"
    if [ -n "$BEFORE_HEAD" ] && [ -n "$AFTER_HEAD" ] && [ "$BEFORE_HEAD" != "$AFTER_HEAD" ]; then
        rm -f "$BUILD_MARKER" "$EXTRAS_BUILD_MARKER"
    fi
fi

cd "$WORKDIR"

echo "=== [2/5] Preparing Python venv & building Ruach Studio ==="
if [ -f "./lab/install-venv.sh" ]; then
    if [ "$FORCE_REBUILD" = "1" ] || [ ! -f "$VENV_MARKER" ] || [ ! -d "$WORKDIR/.venv" ]; then
        log "Installing Python environments via ./lab/install-venv.sh..."
        bash ./lab/install-venv.sh 2>&1 | tee -a "$LOG_FILE"
        date -u '+%Y-%m-%d %H:%M:%S UTC' > "$VENV_MARKER"
    else
        log "Venv marker found ($VENV_MARKER); skipping ./lab/install-venv.sh."
    fi
fi

if [ -f "./build.sh" ]; then
    if [ "$FORCE_REBUILD" = "1" ] || [ ! -f "$BUILD_MARKER" ] || [ ! -f "$WORKDIR/build/build/yue-server" ]; then
        log "Building Ruach Studio via ./build.sh..."
        bash ./build.sh 2>&1 | tee -a "$LOG_FILE"
        date -u '+%Y-%m-%d %H:%M:%S UTC' > "$BUILD_MARKER"
    else
        log "Build marker found ($BUILD_MARKER); skipping ./build.sh (set FORCE_REBUILD=1 to force)."
    fi
fi

echo "=== [3/5] Fetching models & building llama.cpp extras ==="
VRAM_MIB="$(get_vram_mib)"

if [ -f "./fetch-models.sh" ]; then
    QUANT_ARGS=()
    if [ -n "$QUANT" ]; then
        QUANT_ARGS=(--quant "$QUANT")
    fi

    if [ "$WITH_ALL_PACKS" = "1" ]; then
        log "Downloading full model & feature pack suite (--all)..."
        HF_HUB_ENABLE_HF_TRANSFER=0 bash ./fetch-models.sh "${QUANT_ARGS[@]}" --all --yes 2>&1 | tee -a "$LOG_FILE"
    else
        log "Downloading core models (YuE2, VAE, SheetSage2 + MERT-v2)..."
        HF_HUB_ENABLE_HF_TRANSFER=0 bash ./fetch-models.sh "${QUANT_ARGS[@]}" --yes 2>&1 | tee -a "$LOG_FILE"

        if [ "$WITH_LORAS" = "1" ]; then
            log "Downloading LoRA pack (--only loras)..."
            HF_HUB_ENABLE_HF_TRANSFER=0 bash ./fetch-models.sh --only loras --yes 2>&1 | tee -a "$LOG_FILE"
        fi

        if [ "$WITH_WRITER" = "1" ] && [ -f "./heresy/fetch-heresy.sh" ]; then
            WRITER_TIER="quality"
            if [ "${VRAM_MIB:-0}" -gt 0 ] && [ "$VRAM_MIB" -lt 11500 ]; then
                WRITER_TIER="compact"
            fi
            if [ "${VRAM_MIB:-0}" -gt 0 ] && [ "$VRAM_MIB" -lt 7500 ]; then
                WRITER_TIER=""
            fi
            if [ -n "$WRITER_TIER" ]; then
                log "Downloading Writer model (--writer $WRITER_TIER) for ${VRAM_MIB} MiB VRAM..."
                HF_HUB_ENABLE_HF_TRANSFER=0 bash ./heresy/fetch-heresy.sh --writer "$WRITER_TIER" --yes 2>&1 | tee -a "$LOG_FILE"
            else
                log "Skipping Writer download: GPU VRAM (${VRAM_MIB} MiB) is below 7500 MiB."
            fi
        fi
    fi
else
    log "Warning: ./fetch-models.sh not found in $WORKDIR."
fi

LLAMA_DIR="$WORKDIR/vendor/llama.cpp"
WRITER_DIR="$WORKDIR/models/writer/Qwopus3.5-9B-GGUF"
LISTENER_DIR="$WORKDIR/models/listener/Qwen2.5-Omni-7B-GGUF"

NEED_SERVER=0
NEED_MTMD=0

if ls "$WRITER_DIR"/*.gguf >/dev/null 2>&1 && [ ! -x "$LLAMA_DIR/build/bin/llama-server" ]; then
    NEED_SERVER=1
fi
if ls "$LISTENER_DIR"/*.gguf >/dev/null 2>&1 && [ ! -x "$LLAMA_DIR/build/bin/llama-mtmd-cli" ]; then
    NEED_MTMD=1
fi

if [ "$FORCE_REBUILD" = "1" ] && [ -d "$LLAMA_DIR" ]; then
    ls "$WRITER_DIR"/*.gguf >/dev/null 2>&1 && NEED_SERVER=1
    ls "$LISTENER_DIR"/*.gguf >/dev/null 2>&1 && NEED_MTMD=1
fi

if [ -d "$LLAMA_DIR" ] && { [ "$NEED_SERVER" = "1" ] || [ "$NEED_MTMD" = "1" ]; }; then
    if [ -x "$CUDA_HOME/bin/nvcc" ]; then
        log "Configuring llama.cpp with CUDA ($CUDA_HOME)..."
        cmake -S "$LLAMA_DIR" -B "$LLAMA_DIR/build" -G Ninja \
            -DCMAKE_BUILD_TYPE=Release \
            -DGGML_CUDA=ON \
            -DCMAKE_CUDA_COMPILER="$CUDA_HOME/bin/nvcc" \
            -DCMAKE_CUDA_ARCHITECTURES=native \
            -DLLAMA_CURL=OFF 2>&1 | tee -a "$LOG_FILE"

        if [ "$NEED_SERVER" = "1" ]; then
            log "Building llama-server for Writer..."
            nice -n 10 cmake --build "$LLAMA_DIR/build" -j "$(nproc)" --target llama-server 2>&1 | tee -a "$LOG_FILE"
        fi
        if [ "$NEED_MTMD" = "1" ]; then
            log "Building llama-mtmd-cli for Listener..."
            nice -n 10 cmake --build "$LLAMA_DIR/build" -j "$(nproc)" --target llama-mtmd-cli 2>&1 | tee -a "$LOG_FILE"
        fi
        date -u '+%Y-%m-%d %H:%M:%S UTC' > "$EXTRAS_BUILD_MARKER"
    else
        log "Warning: nvcc not found at $CUDA_HOME/bin/nvcc; skipping llama.cpp extra build."
    fi
elif [ -f "$EXTRAS_BUILD_MARKER" ]; then
    log "llama.cpp extras marker found ($EXTRAS_BUILD_MARKER); skipping rebuild."
fi

echo "=== [4/5] Installing persistent autostart script and hooks ==="
cat <<'AUTOSCRIPT' > "$AUTOSTART_SCRIPT"
#!/usr/bin/env bash
set -uo pipefail

WORKDIR="/workspace/Ruach_Studio"
LOG_FILE="/workspace/ruach_studio.log"
LOCK_DIR="/workspace/.ruach_state/autostart.lock"

export CUDA_HOME="${RUACH_CUDA_HOME:-/usr/local/cuda-12.8}"
export PATH="$CUDA_HOME/bin:$HOME/.local/bin:$PATH"
export LD_LIBRARY_PATH="$CUDA_HOME/lib64${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export HF_HUB_ENABLE_HF_TRANSFER=0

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

[ -d "$WORKDIR" ] || exit 0
cd "$WORKDIR" || exit 0

if [ -f "./lab/start-lab.sh" ] && ! curl -sf http://127.0.0.1:41870/health >/dev/null 2>&1; then
    if ! pgrep -f "$WORKDIR/lab/start-lab\.sh|$WORKDIR/lab/lab\.py|heresy-lab" >/dev/null 2>&1; then
        printf '[%s] Starting heresy-lab...\n' "$(date -u '+%Y-%m-%d %H:%M:%S UTC')" >> "$LOG_FILE"
        nohup bash ./lab/start-lab.sh >> "$LOG_FILE" 2>&1 &
    fi
fi

if pgrep -f "[y]ue-server" >/dev/null 2>&1; then
    printf '[%s] yue-server is already running.\n' "$(date -u '+%Y-%m-%d %H:%M:%S UTC')" >> "$LOG_FILE"
    exit 0
fi

if [ -f "./start.sh" ]; then
    printf '[%s] Starting Ruach Studio (RUACH_HOSTS=%s)...\n' "$(date -u '+%Y-%m-%d %H:%M:%S UTC')" "${RUACH_HOSTS:-unset}" >> "$LOG_FILE"
    nohup bash ./start.sh >> "$LOG_FILE" 2>&1 &
fi
AUTOSCRIPT
chmod +x "$AUTOSTART_SCRIPT"

HOOK_CMD="bash $AUTOSTART_SCRIPT"

if [ -f /post_start.sh ]; then
    grep -qxF "$HOOK_CMD" /post_start.sh || printf '%s
' "$HOOK_CMD" >> /post_start.sh
else
    printf '#!/usr/bin/env bash
%s
' "$HOOK_CMD" > /post_start.sh
    chmod +x /post_start.sh
fi

if [ -f /root/.bashrc ]; then
    GUARDED_HOOK="[[ \$- == *i* ]] && $HOOK_CMD || true"
    grep -qxF "$GUARDED_HOOK" /root/.bashrc || printf '%s
' "$GUARDED_HOOK" >> /root/.bashrc
fi

echo "=== [5/5] Starting services cleanly ==="
pkill -f "$WORKDIR/lab/start-lab\.sh|$WORKDIR/lab/lab\.py|heresy-lab" 2>/dev/null || true
pkill -f "$WORKDIR/start\.sh|$WORKDIR/build/.*/yue-server|[y]ue-server" 2>/dev/null || true
sleep 2

bash "$AUTOSTART_SCRIPT"
sleep 2

echo "Done. Check status with:"
echo "  ss -tulpn | grep -E '41870|7777' || true"
echo "  tail -n 30 $LOG_FILE"
