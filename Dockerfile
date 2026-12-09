# Plan B: Slim dependencies-only custom Docker image for RunPod See-through
# Base: pytorch/pytorch:2.8.0-cuda12.8-cudnn9-runtime (~3.99 GiB compressed, no nvcc/devel bloat)
# Drops PyQt6, pytest, and training/annotator deps; includes minimal JupyterLab for RunPod 8888 proxy.
# Model weights (12.51 GiB) are NOT baked in — they are mounted read-only via RunPod Global Volume
# at /models (Plan B), with automatic fallback to hf_xet download (Plan A).
FROM pytorch/pytorch:2.8.0-cuda12.8-cudnn9-runtime

LABEL org.opencontainers.image.source="https://github.com/islandkuron-afk/see-through-runpod" \
      org.opencontainers.image.description="Slim headless See-through inference image for RunPod (Plan B)"

ARG SEETHROUGH_REPO=https://github.com/shitagaki-lab/see-through.git
ARG SEETHROUGH_COMMIT=fc4440db7c076518e313f378e28b1504e9886a95

ENV DEBIAN_FRONTEND=noninteractive \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    HF_XET_HIGH_PERFORMANCE=1 \
    HF_HOME=/tmp/hf_cache \
    PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True \
    SEETHROUGH_DIR=/opt/see-through

# Minimal OS packages: git (pinned clone) + OpenGL/GLib runtime libs for opencv-python
RUN apt-get update && \
    apt-get install -y --no-install-recommends git ca-certificates libgl1 libglib2.0-0 && \
    rm -rf /var/lib/apt/lists/* && \
    mkdir -p /workspace /models /tmp/hf_cache

# Layer 1: Python inference dependencies + lightweight JupyterLab for RunPod HTTPS 8888 proxy
COPY requirements-headless.txt /tmp/requirements-headless.txt
RUN pip install --no-cache-dir --disable-pip-version-check \
        -r /tmp/requirements-headless.txt \
        "jupyterlab>=4.2,<5" && \
    rm -f /tmp/requirements-headless.txt

# Layer 2 (top, fast rebuild): Pinned See-through code in /opt/see-through (never hidden by mounts)
RUN mkdir -p "${SEETHROUGH_DIR}" && \
    git -C "${SEETHROUGH_DIR}" init -q && \
    git -C "${SEETHROUGH_DIR}" remote add origin "${SEETHROUGH_REPO}" && \
    git -C "${SEETHROUGH_DIR}" -c http.version=HTTP/1.1 fetch --depth 1 origin "${SEETHROUGH_COMMIT}" && \
    git -C "${SEETHROUGH_DIR}" checkout -q FETCH_HEAD && \
    ln -sf common/assets "${SEETHROUGH_DIR}/assets" && \
    pip install --no-cache-dir --disable-pip-version-check --no-deps -e "${SEETHROUGH_DIR}/common"

COPY requirements-headless.txt "${SEETHROUGH_DIR}/requirements-headless.txt"
COPY start.sh /start.sh
RUN chmod +x /start.sh

# Build-time smoke test: catch missing deps or import issues before spending GPU money
RUN python3 -c "\
import torch, diffusers, transformers, huggingface_hub, hf_xet, psd_tools, cv2, pycocotools, einops, jupyter_server, terminado; \
from utils import inference_utils; \
print('smoke OK:', torch.__version__, 'diffusers', diffusers.__version__, 'hf_hub', huggingface_hub.__version__)" && \
    cd "${SEETHROUGH_DIR}" && python3 inference/scripts/inference_psd.py --help > /dev/null

WORKDIR /workspace
EXPOSE 8888
CMD ["/start.sh"]
