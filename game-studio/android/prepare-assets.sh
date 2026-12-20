#!/usr/bin/env bash
# Copies the editor web app (with its bundled engine) into the Android assets.
# Also refreshes player/player.apk (the template used by "Export as Android APK")
# from the :player module when it has been built:  ./gradlew :player:assembleRelease
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(dirname "$HERE")"
PLAYER_APK="$HERE/player/build/outputs/apk/release/player-release-unsigned.apk"
if [ -f "$PLAYER_APK" ]; then mkdir -p "$ROOT/player" && cp "$PLAYER_APK" "$ROOT/player/player.apk"; fi
WWW="$HERE/app/src/main/assets/www"
rm -rf "$WWW" && mkdir -p "$WWW"
cp -r "$ROOT/index.html" "$ROOT/css" "$ROOT/js" "$ROOT/player" "$WWW/"
rm -f "$WWW/js/vendor/engine.entry.js"
rm -f "$WWW/js/vendor/anthropic.entry.js"
du -sh "$WWW"
