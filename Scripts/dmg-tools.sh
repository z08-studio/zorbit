#!/bin/bash
# Packaging only. No packages are installed into the system Python.
set -euo pipefail
cd "$(dirname "$0")/.."
environment=".build/dmg-tools"
python="$environment/bin/python"
if [[ ! -x "$python" ]]; then
    mkdir -p .build
    if [[ -z "${PYTHON:-}" ]] && command -v uv >/dev/null; then
        uv venv --python 3.12 "$environment"
    else
        candidate="${PYTHON:-python3}"
        if ! "$candidate" -c 'import sys; raise SystemExit(sys.version_info < (3, 11))'; then
            echo "The optional installer tools need Python 3.11+. Use make dmg-tools PYTHON=python3.12 or install uv." >&2
            exit 2
        fi
        "$candidate" -m venv "$environment"
    fi
fi
if command -v uv >/dev/null; then
    uv pip install --python "$python" -r Packaging/build-requirements.txt
else
    "$python" -m pip install -r Packaging/build-requirements.txt
fi
