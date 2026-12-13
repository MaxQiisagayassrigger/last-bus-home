#!/usr/bin/env bash
# Live-sync source into an open Roblox Studio place (requires the Rojo Studio plugin:
#   tools/bin/rojo plugin install
# then in Studio: Plugins tab -> Rojo -> Connect).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export PATH="$ROOT/tools/bin:$PATH"
cd "$ROOT"
exec rojo serve default.project.json "$@"
