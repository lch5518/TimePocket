#!/usr/bin/env bash
# Install packaging tools before entering any signing step.
set -euo pipefail
cd "$(dirname "$0")/../.."
python3 -m venv .cache/dmg-tools
.cache/dmg-tools/bin/python -m pip install --disable-pip-version-check \
    --only-binary=:all: --require-hashes -r script/dmg/requirements.txt
