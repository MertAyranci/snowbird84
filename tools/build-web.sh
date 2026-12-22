#!/bin/bash
# Exports the web client to client/build. Needs Godot 4.7.2 with the web export templates installed.
set -e
cd "$(dirname "$0")/.."
cp shared/content/*.json client/content/
mkdir -p client/build && touch client/build/.gdignore && rm -f client/build/*.import
"${GODOT:-godot}" --headless --path client --import >/dev/null 2>&1 || true
"${GODOT:-godot}" --headless --path client --export-release Web build/index.html 2>&1 | grep -E "ERROR|WARNING" || true
test -f client/build/index.wasm && ls -la client/build
