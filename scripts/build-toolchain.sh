#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMAGE_NAME="syndwars-godot-builder:4.6.3"

echo "Building Podman image ${IMAGE_NAME}..."
podman build --platform linux/amd64 -f "${ROOT_DIR}/container/Dockerfile" -t "${IMAGE_NAME}" "${ROOT_DIR}/container"
echo "Done: ${IMAGE_NAME}"
