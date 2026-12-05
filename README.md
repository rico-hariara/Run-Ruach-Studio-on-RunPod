# Run-Ruach-Studio-on-RunPod

One-line automated installer and launcher for **[Ruach Studio](https://github.com/igrbible/Ruach_Studio)** (`YuE2-RS-FTW-4.6B`, `YuE2-VAE-RS-x3`, `SheetSage2` cover transcriber, and `heresy-lab`) on **RunPod GPU Pods**.

This script handles system dependencies, persistent `/workspace` setup, Python virtual environment installation, reliable Hugging Face model downloads (with automatic retry and `hf_transfer` bug workaround), CUDA kernel compilation, and starting both background (`heresy-lab`) and frontend (`yue-server`) services on port **`7777`**.

---

## 1. Recommended RunPod Pod Configuration

| Setting | Recommended Value | Notes |
| :--- | :--- | :--- |
| **Instance Type** | **GPU Pod** (not Serverless) | Required for persistent storage and Web UI proxy |
| **GPU** | **RTX 3090** or **RTX 4090** (24 GB VRAM) | Ideal for `YuE2-RS-FTW-4.6B-Q8_0` and long-form tracks |
| **Container Image** | `runpod/pytorch:2.2.0-cu1281-torch280-ubuntu2404` | Includes CUDA 12.8 (`nvcc`), PyTorch 2.8, and Ubuntu 24.04 |
| **Min CUDA Version** | **12.8** (or higher) | Set this in the GPU deployment filter |
| **Volume Disk (`/workspace`)** | **50 GB** (Core) / **80 GB** (All Packs) | Keeps `.venv`, models, and compiled CUDA binaries across restarts |
| **Expose HTTP Ports** | `8888, 7777` | Port **`7777`** serves the Ruach Studio Web UI |

---

## 2. Quick Start (One-Line Terminal Command)

Open your Pod's **Web Terminal** and run one of the following commands depending on how many models you want to download:

### Option A: Core + Cover Models (~16.3 GB — Recommended)
Includes `YuE2-RS-FTW-4.6B-Q8_0`, `YuE2-3B-BF16`, `YuE2-VAE-RS-x3`, and `SheetSage2 + MERT-v2` (for audio-to-song covers):

```bash
curl -fsSL https://raw.githubusercontent.com/rico-hariara/Run-Ruach-Studio-on-RunPod/main/runpod_ruach.sh | bash
```

### Option B: Core + Official LoRAs (~18 GB)
Adds Ruach Studio's built-in vocal and instrument LoRA collection:

```bash
curl -fsSL https://raw.githubusercontent.com/rico-hariara/Run-Ruach-Studio-on-RunPod/main/runpod_ruach.sh | WITH_LORAS=1 bash
```

### Option C: Full Suite — All Feature Packs (~45 GB, requires 80 GB+ disk)
Downloads everything including Whisper large-v3 karaoke, stem separators (BS-Roformer / HTDemucs), UniverSR audio upscaler, NAM amps, and LoRAs:

```bash
curl -fsSL https://raw.githubusercontent.com/rico-hariara/Run-Ruach-Studio-on-RunPod/main/runpod_ruach.sh | WITH_ALL_PACKS=1 bash
```

> **Note:** On the first run, compiling CUDA kernels and Flash Attention (`./build.sh`) takes roughly **5–10 minutes** with minimal terminal output. On subsequent restarts, the script skips installation and compilation and starts the server in seconds.

---

## 3. Zero-Click Auto-Start (Docker Command)

To make Ruach Studio start automatically every time your Pod boots or restarts without opening the terminal:

1. Go to your Pod in RunPod and click **Edit Pod**.
2. In the **Docker Command** field, paste:
   ```bash
   bash -c "/start.sh & sleep 5 && curl -fsSL https://raw.githubusercontent.com/rico-hariara/Run-Ruach-Studio-on-RunPod/main/runpod_ruach.sh | bash"
   ```
3. Click **Save**.

---

## 4. Accessing the Web UI & Using Features

* **Open Web UI:** In your RunPod dashboard, click **Connect** -> **HTTP Service [Port 7777]** (or open `https://<YOUR-POD-ID>-7777.proxy.runpod.net`).
* **Song Covers from Audio:** Upload an audio or MIDI track in the Studio input panel. Ruach Studio uses `SheetSage2` + `MERT-v2` (or `SheetSage2-Refined` for anime/J-Pop styles) to transcribe the melody and chords and re-arrange it with your lyrics and style prompt.
* **Adding Custom LoRAs:** Place each `.safetensors` file inside its own subfolder under `/workspace/Ruach_Studio/loras/<your-lora-name>/` (accessible via JupyterLab on port `8888`) and refresh the Ruach Studio page.
