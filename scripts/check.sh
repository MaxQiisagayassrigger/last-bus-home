#!/usr/bin/env bash
# Static checks: StyLua formatting + luau-lsp analysis with Roblox types.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export PATH="$ROOT/tools/bin:$PATH"

cd "$ROOT"
rojo sourcemap default.project.json -o sourcemap.json

echo "== stylua --check"
stylua --check src

echo "== luau-lsp analyze"
luau-lsp analyze \
  --definitions=tools/globalTypes.d.luau \
  --sourcemap=sourcemap.json \
  --settings=.luau-lsp.json \
  --ignore "tools/**" \
  src

echo "OK"
