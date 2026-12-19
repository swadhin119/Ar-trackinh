#!/usr/bin/env bash
# Copies the editor web app (with its bundled engine) into the Android assets.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(dirname "$HERE")"
WWW="$HERE/app/src/main/assets/www"
rm -rf "$WWW" && mkdir -p "$WWW"
cp -r "$ROOT/index.html" "$ROOT/css" "$ROOT/js" "$WWW/"
rm -f "$WWW/js/vendor/engine.entry.js"
rm -f "$WWW/js/vendor/anthropic.entry.js"
du -sh "$WWW"
