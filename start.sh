#!/bin/bash
# start.sh — Lightweight RunPod entrypoint for the slim pytorch/pytorch runtime image.
# Launches JupyterLab on 0.0.0.0:8888 with root_dir=/ and JUPYTER_PASSWORD auth,
# matching the HTTP/WebSocket contract expected by run_seethrough.py / jupyter_exec.py.
set -euo pipefail

mkdir -p /workspace /models /tmp/hf_cache

JUPYTER_ARGS=(
    --ip=0.0.0.0
    --port=8888
    --no-browser
    --allow-root
    --ServerApp.root_dir=/
    --ServerApp.base_url=/
    --ServerApp.allow_origin='*'
    --ServerApp.allow_remote_access=True
    --ServerApp.terminado_settings='{"shell_command":["/bin/bash"]}'
)

if [[ -n "${JUPYTER_PASSWORD:-}" ]]; then
    HASH="$(python3 -c 'import os; from jupyter_server.auth import passwd; print(passwd(os.environ["JUPYTER_PASSWORD"]))')"
    JUPYTER_ARGS+=(
        "--IdentityProvider.token="
        "--PasswordIdentityProvider.hashed_password=${HASH}"
        "--ServerApp.password=${HASH}"
    )
fi

exec jupyter lab "${JUPYTER_ARGS[@]}"
