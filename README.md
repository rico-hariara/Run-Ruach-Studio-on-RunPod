# Run-Ruach-Studio-on-RunPod

One-command automated setup and launcher for running **[Ruach Studio](https://github.com/igrbible/Ruach_Studio)** (featuring **`YuE2-RS-FTW-4.6B`**, **`YuE2-VAE-RS-x3`**, and **`SheetSage2`** audio-to-song covers) on **RunPod GPU Pods**.

The script is fully **idempotent** and stores all environments, models, and compiled CUDA binaries inside `/workspace/Ruach_Studio`:
* **First run:** Installs system build tools, clones Ruach Studio, sets up `.venv`, downloads the core models (~16.3 GB) with automatic retry protection, compiles the CUDA engine for your GPU, and launches the web UI on port **`7777`**.
* **Subsequent restarts:** Skips installation and compilation, starting both `heresy-lab` and the studio server in seconds.

---

## 1. Recommended RunPod Pod Configuration

| Setting | Recommended Value | Notes |
| :--- | :--- | :--- |
| **Instance Type** | **GPU Pod** | Do not use Serverless. |
| **GPU** | **RTX 3090** or **RTX 4090** (24 GB VRAM) | Comfortably runs `YuE2-RS-FTW-4.6B` (`Q8_0`) and `YuE2-3B` (`BF16`). |
| **Container Image** | `runpod/pytorch:2.2.0-cu1281-torch280-ubuntu2404` | Includes CUDA 12.8.1 toolkit (`nvcc`), PyTorch 2.8.0, and Python 3.12. |
| **Host CUDA Filter** | **12.8** or higher | Prevents driver mismatch errors during CUDA kernel compilation. |
| **Container / Volume Disk** | **50 GB** (Core) / **75+ GB** (Full Packs) | Mounted at `/workspace` to persist files across Pod stops/restarts. |
| **Expose HTTP Ports** | `8888, 7777` | **`7777`** is the Ruach Studio Web UI; `8888` is JupyterLab. |

---

## 2. Quick Start (Web Terminal)

> **Note:** Replace `<USERNAME>` with your GitHub username before running.

### Option A: Core Installation (~16.3 GB)
Includes `YuE2-RS-FTW-4.6B-Q8_0`, `YuE2-3B-BF16`, `YuE2-VAE-RS-x3`, and `SheetSage2` + `MERT-v2` (for recording-to-song covers):

```bash
curl -fsSL https://raw.githubusercontent.com/<USERNAME>/Run-Ruach-Studio-on-RunPod/main/runpod_ruach.sh | bash
```

### Option B: Core + Official LoRAs (~18 GB)
Includes everything in Option A plus Ruach Studio's built-in vocal and instrument LoRAs:

```bash
WITH_LORAS=1 bash -c "$(curl -fsSL https://raw.githubusercontent.com/<USERNAME>/Run-Ruach-Studio-on-RunPod/main/runpod_ruach.sh)"
```

### Option C: Full Suite (~45 GB — Requires 75+ GB Disk)
Downloads all optional packs (`whisper`, `stems`, `stemmers`, `upscale`, `nam`, and `loras`):

```bash
WITH_ALL_PACKS=1 bash -c "$(curl -fsSL https://raw.githubusercontent.com/<USERNAME>/Run-Ruach-Studio-on-RunPod/main/runpod_ruach.sh)"
```

Once the terminal displays `The Studio's port: 7777`, open your RunPod dashboard, click **Connect**, and select **HTTP Service [Port 7777]**.

---

## 3. Zero-Click Auto-Start on Pod Boot (Optional)

To automatically launch Ruach Studio whenever the Pod boots or restarts without opening the terminal:

1. Open your Pod settings in RunPod (**Edit Pod**).
2. Set the **Docker Command** field to:
   ```bash
   bash -c "/start.sh & sleep 5 && curl -fsSL https://raw.githubusercontent.com/<USERNAME>/Run-Ruach-Studio-on-RunPod/main/runpod_ruach.sh | bash"
   ```
3. Save and deploy/restart the Pod.

---

## 4. Features & Customization

* **Audio-to-Song Covers:** Upload an audio or MIDI reference in the Studio interface. The built-in `SheetSage2` + `MERT-v2` transcriber extracts melody and harmony, allowing `YuE2-RS-FTW-4.6B` to re-arrange and re-sing the track in your chosen style and lyrics.
* **Custom LoRAs:** Place each `.safetensors` LoRA file inside its own subfolder under `/workspace/Ruach_Studio/loras/<your-lora-name>/` (uploadable via JupyterLab on port `8888`) and refresh the Studio web page.
* **License Notice:** Ruach Studio software is licensed under **AGPL**, while the underlying YuE2 / RS model weights carry **CC BY-NC-SA 4.0** (non-commercial) terms.
