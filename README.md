<div align="center">

# LARP

### The AI builder's OS

A Linux-based operating system for AI/ML engineers and researchers — where your
whole stack just works, with less effort.

![LARP — larp new, larp train with live metrics, larp dashboard](docs/img/larp-demo.gif)

<sub>`larp new` → `larp train` (live metrics) → `larp dashboard` — the full loop, no setup.</sub>

</div>

---

LARP is a custom operating system built on the Linux kernel and an Ubuntu base,
with everything on top designed from scratch: a custom desktop, a preinstalled
ML stack, an offline AI copilot, a live training dashboard, and an infrastructure
layer that fixes the things that actually slow ML work down.

The idea: most of an ML engineer's time goes to environment setup, OOM freezes,
disk bloat, and babysitting jobs — not the model. LARP bakes solutions to those
into the OS itself.

## Why

Kali/Parrot are built for security; nothing is built for the AI/ML workflow the
way those are built for pentesting. LARP is that: an OS where `larp new` scaffolds
a project, `larp train` runs it with live metrics, `larp dashboard` shows the
curves, and the system itself protects you from the usual ML infra pain.

## Features

**ML workflow**
- `larp new` — scaffold a project (venv that inherits the global stack, notebooks, git)
- `larp lab` / `larp code` — JupyterLab / VS Code in one command
- `larp train` — run training with **live metrics**, memory-capped so an OOM kills the job, not your desktop
- `larp serve` — serve a model as a FastAPI endpoint
- `larp dashboard` — live loss/accuracy curves + CPU/RAM/GPU telemetry

**Offline AI copilot**
- `larp ai` — a local LLM coding/research assistant (via Ollama). **Nothing leaves your machine.**
- `larp models` — manage local models, with a shared weight cache (no duplicate downloads)

**Infrastructure that fixes real ML pain**
- **OOM shield** — earlyoom + cgroup-capped training: a runaway script dies, your desktop survives
- **Agent sandbox** — `larp sandbox <cmd>` runs untrusted repos/agents with no access to `~/.ssh`, `~/.aws`
- **Job alerts** — desktop notification when a run finishes or crashes
- **Shared model cache + dedupe** — one weights store for Hugging Face / Ollama / Torch; `larp models dedupe` reclaims space
- **Cluster export** — `larp ship` generates a Dockerfile + Slurm script to run anywhere
- **GPU-aware** — per-project CUDA (`larp cuda`), a VRAM arbiter that frees the copilot during training, and an iGPU/dGPU split — all auto-activate on real NVIDIA hardware

**Preinstalled:** PyTorch · scikit-learn · pandas · numpy · polars · transformers ·
datasets · langchain · JupyterLab · MLflow · FastAPI · Ollama · Docker · code-server

## Screenshots

| Desktop | Live dashboard |
|---|---|
| ![desktop](docs/img/desktop.png) | ![dashboard](docs/img/dashboard.png) |

## Quick start

Build the ISO (on Ubuntu, or Windows via WSL):

```bash
sudo apt install -y debootstrap squashfs-tools xorriso grub-pc-bin grub-efi-amd64-bin mtools
cd larp
sudo bash build.sh          # first AI build downloads the full stack (20-40 min); later builds are cached
```

Run it in VMware / VirtualBox: new VM, Linux / Ubuntu 64-bit, **8 GB RAM**, point the
CD at `larp-1.1.iso`, power on.

Then:

```bash
larp new my-first-model
larp train train.py          # watch the live metrics
larp dashboard               # loss/accuracy curves open in the browser
larp ai setup                # one-time: install the offline copilot
```

Log metrics from any training loop:

```python
from larplog import log
log(epoch=epoch, loss=loss, accuracy=acc)   # shows up live in larp dashboard
```

## How it's built

LARP is assembled by `build.sh` — a single reproducible pipeline:

1. **Base** — `debootstrap` a minimal Ubuntu root filesystem
2. **System** — kernel, live-boot (casper), Chrome, a Nerd Font, networking
3. **Toolkit** — the AI/ML stack + infra tools (`tools/install-toolkit.sh`)
4. **Branding** — the LARP desktop: a custom indigo theme, top bar (polybar), launcher (rofi), compositor (picom), boot splash (plymouth)
5. **Pack** — squashfs (xz) → bootable ISO (BIOS + UEFI)

The `larp` command and its helpers live in `branding/larp` and `tools/`.

```
build.sh                 the whole OS, one script
branding/larp            the `larp` command
branding/desktop2/       the desktop (theme, bar, launcher, wallpaper)
tools/install-toolkit.sh the AI/ML + infra toolkit
tools/larp-ai.py         offline AI copilot (Ollama)
tools/larp-dashboard.py  live training dashboard
tools/larplog.py         one-line metric logging
```

## Roadmap

- [x] Base OS, custom indigo desktop, boot splash
- [x] AI/ML toolkit, project system, JupyterLab, live training dashboard
- [x] Offline AI copilot, shared model cache, persistence
- [x] ML infra: OOM shield, agent sandbox, job alerts, cluster export, GPU-aware features
- [ ] Bootable USB installer + NVIDIA driver setup for bare-metal GPU
- [ ] Multi-GPU / distributed training helpers

## License

MIT — see [LICENSE](LICENSE).
