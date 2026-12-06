# Run-Ruach-Studio-on-RunPod

One-line automated installer and launcher for **[Ruach Studio](https://github.com/igrbible/Ruach_Studio)** (`YuE2`, `YuE2-VAE-RS`, `SheetSage2` + `MERT-v2` cover transcriber, and `heresy-lab`) on **RunPod GPU Pods**.

This script handles workspace preparation on persistent `/workspace` storage, Python virtual environment setup (`./lab/install-venv.sh`), building the engine and web UI (`./build.sh`), downloading pinned models via `./fetch-models.sh`, configuring `RUACH_HOSTS` for RunPod's HTTP proxy, and starting both `heresy-lab` and `yue-server` on port **`7777`** with restart persistence.

---

## 1. Recommended RunPod Pod Configuration

| Setting | Recommended Value | Notes |
| :--- | :--- | :--- |
| **Instance Type** | **GPU Pod** (not Serverless) | Required for persistent `/workspace` storage and Web UI proxy |
| **GPU** | **NVIDIA GPU (16 GB–24 GB+ VRAM)** | 24 GB+ runs larger quants/full precision smoothly; smaller VRAM uses lighter quants automatically or via `QUANT` |
| **Container Image** | `runpod/pytorch:2.2.0-cu1281-torch280-ubuntu2404` (or CUDA 12.8 Ubuntu 24.04) | Upstream targets Linux x86_64 (Ubuntu 24.04) with CUDA toolkit 12.8 (`nvcc`) |
| **Min CUDA Version** | **12.8** (or higher) | Set this in the GPU deployment filter |
| **Volume Disk (`/workspace`)** | **60 GB** (Core) / **100+ GB** (All Packs) | Keeps `.venv`, `.venv-art`, models, build artifacts, and `/workspace/.ruach_state` markers across restarts |
| **Expose HTTP Ports** | `8888, 7777` | Port **`7777`** serves the Ruach Studio Web UI |

> **Disk Space Note:** Upstream installation including Python environments and core models typically takes around **30–40 GB**, while `--all` (`WITH_ALL_PACKS=1`) pulls additional packs/rooms that require substantially more disk space.

---

## 2. Quick Start (One-Line Terminal Command)

Open your Pod's **Web Terminal** and run one of the following commands:

### Option A: Core + Cover Models (Default)
Downloads the core models (`YuE2`, VAE, and `SheetSage2` + `MERT-v2` transcriber) via `./fetch-models.sh --yes`:

```bash
curl -fsSL https://raw.githubusercontent.com/rico-hariara/Run-Ruach-Studio-on-RunPod/main/runpod_ruach.sh | bash
```

### Option B: Core + LoRA Pack
Adds the LoRA pack (`--only loras`) on top of the core setup:

```bash
curl -fsSL https://raw.githubusercontent.com/rico-hariara/Run-Ruach-Studio-on-RunPod/main/runpod_ruach.sh | WITH_LORAS=1 bash
```

### Option C: Full Suite — All Packs (`--all`)
Downloads the full set of models and packs supported by `./fetch-models.sh --all --yes` (ensure plenty of `/workspace` disk space):

```bash
curl -fsSL https://raw.githubusercontent.com/rico-hariara/Run-Ruach-Studio-on-RunPod/main/runpod_ruach.sh | WITH_ALL_PACKS=1 bash
```

### Optional Environment Variables
You can combine environment variables when running `runpod_ruach.sh`:

* `QUANT=...` — Passed to `./fetch-models.sh --quant <QUANT>` (e.g., `BF16`, `Q8_0`, `Q6_K`, `Q5_K_M`).
* `FORCE_REBUILD=1` — Forces `./lab/install-venv.sh` and `./build.sh` to run again even if completion markers already exist in `/workspace/.ruach_state`.
* `WORKDIR=/workspace/Ruach_Studio` — Target directory for the cloned repository.
* `REPO_URL=https://github.com/igrbible/Ruach_Studio.git` — Upstream repository URL.

> **First Run vs. Restart:** On the first run, setting up Python environments, building CUDA kernels/engine (`./build.sh`), and downloading models can take a while. Markers are stored in `/workspace/.ruach_state/` so subsequent runs skip already-completed steps unless `FORCE_REBUILD=1` is set or the repository updates.

---

## 3. Zero-Click Auto-Start (Docker Command)

The script installs `/workspace/autostart_ruach.sh` and hooks it into `/post_start.sh` and interactive `/root/.bashrc` sessions. If you also want to trigger the installer/starter in the RunPod **Docker Command** field:

1. Open your Pod settings in RunPod and click **Edit Pod**.
2. In the **Docker Command** field, set:
   ```bash
   bash -c "/start.sh & sleep 5 && curl -fsSL https://raw.githubusercontent.com/rico-hariara/Run-Ruach-Studio-on-RunPod/main/runpod_ruach.sh | bash"
   ```
3. Save the Pod configuration.

---

## 4. Accessing the Web UI & Useful Checks

* **Open Web UI:** In RunPod, click **Connect** -> **HTTP Service [Port 7777]** (or open `https://<YOUR-POD-ID>-7777.proxy.runpod.net`). `autostart_ruach.sh` automatically appends `<POD_ID>-7777.proxy.runpod.net` to `RUACH_HOSTS` when `RUNPOD_POD_ID` or `HOSTNAME` is available.
* **Check Logs & Ports:**
  ```bash
  ss -tulpn | grep -E '41870|7777' || true
  tail -n 30 /workspace/ruach_studio.log
  ```
* **Song Covers from Audio:** Upload an audio or MIDI input in the Studio to transcribe melody/chords with `SheetSage2` + `MERT-v2` and re-arrange with your lyrics and style prompt.
* **Custom LoRAs:** Place custom `.safetensors` LoRAs under `/workspace/Ruach_Studio/loras/<your-lora-name>/` and refresh the Studio UI.

---

## 5. Credits & Acknowledgments

This repository provides an automated RunPod deployment wrapper. Full credit for the software, fine-tunes, and underlying AI models belongs to their respective creators:

* **[Ruach Studio](https://github.com/igrbible/Ruach_Studio)** by **igrbible** (Viktor & contributors) — The all-in-one local AI music workstation, `yue2.cpp` integration, `YuE2-RS-FTW-4.6B` / `RS-TW` / `RS-FW` fine-tunes, `YuE2-VAE-RS-x3` decoder, and `heresy-lab` backend (licensed under **AGPL-3.0**; see upstream `LICENSE` and `MODEL_LICENSE` for details).
* **[YuE / YuE2 (M-A-P — Multimodal Art Projection)](https://huggingface.co/m-a-p)** — Original open-source foundation song generation models (licensed under **CC BY-NC 4.0** with individual creator permissions; refer to upstream `MODEL_LICENSE`).
* **[Serveurperso](https://huggingface.co/Serveurperso)** — GGUF quantization work for YuE2 models.
* **Transcriber & Audio Ecosystem** — **SheetSage2**, **MERT-v2**, **Whisper** (`whisper-large-v3`), **BS-Roformer / HTDemucs**, and **UniverSR** contributors whose models power the Studio's transcription, stem separation, and audio restoration pipelines.
