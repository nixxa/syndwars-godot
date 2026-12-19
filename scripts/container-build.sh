#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-release}"
TARGET="template_${MODE}"

mkdir -p /tmp/godot-config /tmp/godot-cache /tmp/godot-data/godot /workspace/project/bin /workspace/dist
ln -sfn /opt/godot-xdg/godot/export_templates /tmp/godot-data/godot/export_templates
export XDG_DATA_HOME=/tmp/godot-data

echo "[1/3] Building C++ GDExtension (template_debug for editor + ${TARGET})..."
cd /workspace/gdext
scons target=template_debug -j"$(nproc)"
if [[ "${TARGET}" != "template_debug" ]]; then
    scons "target=${TARGET}" -j"$(nproc)"
fi

echo "[2/3] Importing Godot project resources..."
godot --headless --path /workspace/project --import

echo "[3/3] Exporting Linux x86_64 binary (${MODE})..."
if [[ "${MODE}" == "release" ]]; then
    godot --headless --path /workspace/project --export-release "Linux" /workspace/dist/syndwars-godot.x86_64
else
    godot --headless --path /workspace/project --export-debug "Linux" /workspace/dist/syndwars-godot.x86_64
fi

chmod +x /workspace/dist/syndwars-godot.x86_64
echo "Build complete:"
ls -lh /workspace/dist/
