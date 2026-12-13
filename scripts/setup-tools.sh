#!/usr/bin/env bash
# Downloads the pinned toolchain (Rojo, luau-lsp, StyLua) into tools/bin.
# Nothing is installed system-wide. Re-run to refresh.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$ROOT/tools/bin"
TMP="$ROOT/tools/tmp"

ROJO_VERSION="7.7.0"
LUAU_LSP_VERSION="1.69.0"
STYLUA_VERSION="2.5.2"

ARCH="$(uname -m)"
case "$ARCH" in
  arm64|aarch64) ROJO_ARCH="aarch64"; STYLUA_ARCH="aarch64" ;;
  x86_64)        ROJO_ARCH="x86_64";  STYLUA_ARCH="x86_64" ;;
  *) echo "Unsupported arch: $ARCH" >&2; exit 1 ;;
esac

mkdir -p "$BIN" "$TMP"
cd "$TMP"

fetch() { echo "  -> $1"; curl -fsSL -o "$2" "$1"; }

echo "Downloading Rojo $ROJO_VERSION"
fetch "https://github.com/rojo-rbx/rojo/releases/download/v${ROJO_VERSION}/rojo-${ROJO_VERSION}-macos-${ROJO_ARCH}.zip" rojo.zip
echo "Downloading luau-lsp $LUAU_LSP_VERSION"
fetch "https://github.com/JohnnyMorganz/luau-lsp/releases/download/${LUAU_LSP_VERSION}/luau-lsp-macos.zip" luau-lsp.zip
echo "Downloading StyLua $STYLUA_VERSION"
fetch "https://github.com/JohnnyMorganz/StyLua/releases/download/v${STYLUA_VERSION}/stylua-macos-${STYLUA_ARCH}.zip" stylua.zip

for z in rojo luau-lsp stylua; do
  rm -rf "$z" && unzip -oq "$z.zip" -d "$z"
done
cp rojo/rojo luau-lsp/luau-lsp stylua/stylua "$BIN/"
chmod +x "$BIN"/*

echo "Downloading Roblox global types for luau-lsp"
curl -fsSL -o "$ROOT/tools/globalTypes.d.luau" \
  https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau

cd "$ROOT" && rm -rf "$TMP"
echo
"$BIN/rojo" --version
echo "luau-lsp $("$BIN/luau-lsp" --version)"
"$BIN/stylua" --version
echo "Done. Tools are in tools/bin (already on PATH inside scripts/*.sh)."
