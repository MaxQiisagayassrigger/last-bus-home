#!/usr/bin/env bash
# Builds build/LastBusHome.rbxlx (open it in Roblox Studio and press Play).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export PATH="$ROOT/tools/bin:$PATH"

command -v rojo >/dev/null || { echo "rojo not found; run scripts/setup-tools.sh" >&2; exit 1; }

mkdir -p "$ROOT/build"
rojo build "$ROOT/default.project.json" -o "$ROOT/build/LastBusHome.rbxlx"
echo "Built $ROOT/build/LastBusHome.rbxlx"

if [[ "${1:-}" == "--open" ]]; then
  open "$ROOT/build/LastBusHome.rbxlx"
fi
