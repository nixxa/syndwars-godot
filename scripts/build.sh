#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-release}"
if [[ "${MODE}" != "release" && "${MODE}" != "debug" ]]; then
    echo "Usage: $0 [release|debug]" >&2
    exit 1
fi

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMAGE_NAME="syndwars-godot-builder:4.6.3"

podman run --rm \
    --userns=keep-id \
    -v "${ROOT_DIR}:/workspace" \
    -w /workspace \
    "${IMAGE_NAME}" \
    bash /workspace/scripts/container-build.sh "${MODE}"
