#!/bin/sh
# Export the web build to build/web and serve it at http://localhost:8060 (needs the Godot Web export templates).
# Pass --no-serve to only export.
cd "$(dirname "$0")/.." || exit 1
mkdir -p build/web
godot --headless --path . --export-release Web build/web/index.html || exit 1
mkdir -p build/web/licenses && cp third_party/godot/* build/web/licenses/
[ "$1" = "--no-serve" ] || python3 -m http.server 8060 -d build/web
