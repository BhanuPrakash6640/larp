#!/bin/bash
# LARP AI/ML toolkit - runs INSIDE the LARP system during the build.
# A global, ready-to-use ML stack. Per-project venvs inherit it, so
# `larp new` projects are light and everything "just works".
set -e
export DEBIAN_FRONTEND=noninteractive
APT="apt-get install -y -qq --no-install-recommends"
PIP="pip3 install --break-system-packages --no-cache-dir --ignore-installed -q"

echo "    [ai] system packages"
$APT python3 python3-pip python3-venv python3-dev build-essential pkg-config \
     git git-lfs curl wget jq unzip zip p7zip-full tmux vim htop \
     ca-certificates gnupg graphviz ffmpeg \
     sqlite3 libsqlite3-dev parted >/dev/null

echo "    [ai] infra (OOM shield, sandbox, telemetry, GPU setup)"
$APT earlyoom bubblewrap firejail cgroup-tools libnotify-bin nvtop \
     pciutils ubuntu-drivers-common >/dev/null
# #1 OOM shield: kill the runaway job, protect the desktop + shells
cat > /etc/default/earlyoom <<'EOF2'
EARLYOOM_ARGS="-r 60 -m 4 -s 4 --avoid '^(Xorg|openbox|polybar|picom|dunst|bash|alacritty|systemd)$' --prefer '^(python3?|java|node)$' -n"
EOF2
systemctl enable earlyoom >/dev/null 2>&1 || true

# micromamba: per-project CUDA toolkits without global conflicts (#2)
if command -v micromamba >/dev/null 2>&1; then
    echo "    [ai] micromamba already present"
elif curl -fsSL https://micro.mamba.pm/api/micromamba/linux-64/latest | tar -xj -C /usr/local bin/micromamba 2>/dev/null; then
    echo "    [ai] micromamba installed"
else
    echo "    (micromamba skipped - larp cuda unavailable, optional)"
fi
git lfs install --system >/dev/null 2>&1 || true

echo "    [ai] core data science (numpy, pandas, polars, sklearn, viz)"
$PIP numpy pandas polars scipy scikit-learn matplotlib seaborn plotly \
     duckdb pyarrow openpyxl tqdm rich requests httpx >/dev/null

echo "    [ai] notebooks + experiment tracking (JupyterLab, MLflow)"
$PIP jupyterlab notebook ipywidgets jupyterlab-code-formatter mlflow >/dev/null

echo "    [ai] deep learning (PyTorch CPU) + Hugging Face"
# CPU wheel is small; fall back to the default PyPI wheel if the index is blocked
$PIP torch torchvision --index-url https://download.pytorch.org/whl/cpu >/dev/null 2>&1 \
  || $PIP torch torchvision >/dev/null 2>&1 \
  || echo "    WARNING: PyTorch install failed (install later: larp env add torch)"
$PIP transformers datasets accelerate sentence-transformers huggingface_hub \
     tokenizers safetensors >/dev/null 2>&1 \
  || echo "    WARNING: some Hugging Face libs failed"

echo "    [ai] LLM / GenAI app tooling (langchain, llama-cpp)"
$PIP langchain langchain-community langchain-core openai tiktoken \
     chromadb faiss-cpu >/dev/null 2>&1 || echo "    WARNING: some LLM libs failed"
$PIP llama-cpp-python >/dev/null 2>&1 || echo "    (llama-cpp-python skipped - needs compiler, optional)"

echo "    [ai] serving / MLOps (FastAPI, uvicorn)"
$PIP fastapi "uvicorn[standard]" pydantic python-multipart gunicorn >/dev/null

# Ollama - run local LLMs offline (Llama, Mistral, Qwen, Gemma ...)
if command -v ollama >/dev/null 2>&1; then
    echo "    [ai] Ollama already installed, skipping"
elif curl -fsSL https://ollama.com/install.sh | sh >/tmp/ollama-install.log 2>&1; then
    echo "    [ai] Ollama installed"
else
    echo "    WARNING: Ollama install failed (install later: larp ai setup)"
fi

# Docker - containers for reproducible MLOps
if command -v docker >/dev/null 2>&1; then
    echo "    [ai] Docker already installed, skipping"
elif $APT docker.io docker-compose-v2 >/dev/null 2>&1; then
    echo "    [ai] Docker installed"
else
    echo "    WARNING: Docker install failed"
fi

# VS Code in the browser (code-server) - optional, non-fatal
if command -v code-server >/dev/null 2>&1; then
    echo "    [ai] code-server already installed, skipping"
elif curl -fsSL https://code-server.dev/install.sh | sh >/tmp/cs-install.log 2>&1; then
    echo "    [ai] code-server (VS Code) installed"
else
    echo "    (code-server skipped - optional)"
fi

apt-get clean
# trim pip caches to keep the image smaller
rm -rf /root/.cache/pip /tmp/*.whl 2>/dev/null || true
echo "    [ai] toolkit ready"
