# Run-Ruach-Studio-on-RunPod

One-command automated installer and launcher for **[Ruach Studio](https://github.com/igrbible/Ruach_Studio)** (featuring **YuE2-RS-FTW-4.6B**, **YuE2-VAE-RS-x3**, **SheetSage2** audio-to-song cover transcription, and **Heresy Lab**) on **RunPod GPU Pods**.

## Recommended RunPod Pod Configuration

| Setting | Recommended Value | Notes |
| :--- | :--- | :--- |
| **Instance Type** | **GPU Pod** | Do not use Serverless |
| **GPU** | **RTX 3090** or **RTX 4090** (24 GB VRAM) | Minimum 12 GB VRAM recommended; 24 GB ideal for `YuE2-RS-FTW-4.6B` |
| **Container Image** | `runpod/pytorch:2.2.0-cu1281-torch280-ubuntu2404` | Includes CUDA 12.8.1 toolkit (`nvcc`) and Ubuntu 24.04 |
| **Host CUDA Filter** | **12.8** or higher | Prevents host driver mismatch |
| **Volume / Container Disk** | **50 GB – 70 GB** (mounted at `/workspace`) | Core models take ~16 GB; `.venv` takes ~8 GB |
| **Expose HTTP Ports** | **`7777, 8888`** | `7777` is the Ruach Studio Web UI; `8888` is JupyterLab |

---

## Quick Start

### Option 1: One-Line Terminal Launch
1. Deploy your RunPod GPU Pod with port **`7777`** exposed in **Expose HTTP Ports**.
2. Open the **Web Terminal** and run:
   ```bash
   curl -fsSL https://raw.githubusercontent.com/<USERNAME>/Run-Ruach-Studio-on-RunPod/main/runpod_ruach.sh | bash
   ```
   *(Optional) To also download the official Ruach Studio voice & instrument LoRA pack automatically, run:*
   ```bash
   curl -fsSL https://raw.githubusercontent.com/<USERNAME>/Run-Ruach-Studio-on-RunPod/main/runpod_ruach.sh | WITH_LORAS=1 bash
   ```
3. Once the logs show `The Studio's port: 7777`, go to your RunPod dashboard, click **Connect**, and open **HTTP Service [Port 7777]**.

### Option 2: Zero-Click Auto-Start on Pod Boot
To make Ruach Studio automatically install (on first boot) and launch every time you start or restart your Pod:
1. Open your Pod settings (**Edit Pod**) in RunPod.
2. Set **Docker Command** to:
   ```bash
   bash -c "/start.sh & sleep 5 && curl -fsSL https://raw.githubusercontent.com/<USERNAME>/Run-Ruach-Studio-on-RunPod/main/runpod_ruach.sh | bash"
   ```
3. Save and start the Pod.

---

## How the Script Works
* **Idempotent & Persistent:** Everything is installed inside `/workspace/Ruach_Studio`. When you stop and restart your Pod later, the script skips cloning, virtual environment setup, model downloads, and CUDA compilation, booting the web UI in seconds.
* **Fixes `hf_transfer` Small-File Errors:** Automatically sets `HF_HUB_ENABLE_HF_TRANSFER=0` so small metadata files (`LICENSE`, `NOTICE.md`) download cleanly without Hugging Face transfer errors.
* **Starts Both Services:** Launches `heresy-lab` (port `41870` internally, required for the Librarian and Forge features) alongside the main `yue-server` web interface (`RUACH_ALLOW_PUBLIC=1` on port `7777`).

## Custom LoRAs & Audio Covers
* **Audio Covers:** Upload an audio or MIDI reference track directly in the Studio UI; `SheetSage2` and `MERT-v2` are pre-installed to transcribe melody and chords into your new cover.
* **Custom LoRAs:** Place any `.safetensors` LoRA file inside its own subfolder under `/workspace/Ruach_Studio/loras/<lora-name>/` and refresh the browser page.
