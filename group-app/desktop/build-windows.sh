#!/usr/bin/env bash
# Builds the Windows (laptop/PC) version of the User app.
#   1) dist/BhashaGroup-Windows.zip  -> unzip, double-click "Bhasha Group.exe"
#   2) dist/BhashaGroup-Browser.zip  -> unzip, open "Bhasha Group.html" in Chrome/Edge (Windows, Mac, Linux)
# Needs: curl, unzip, zip. Downloads the official Electron runtime from GitHub and checks its SHA-256.
set -euo pipefail
cd "$(dirname "$0")"
EV=33.2.1
ZIP="electron-v$EV-win32-x64.zip"
CACHE=.cache; OUT=dist; WEB=../web
mkdir -p "$CACHE" "$OUT"
if [ ! -f "$CACHE/$ZIP" ]; then
  curl -fSL -o "$CACHE/$ZIP" "https://github.com/electron/electron/releases/download/v$EV/$ZIP"
  curl -fSL -o "$CACHE/SHASUMS256.txt" "https://github.com/electron/electron/releases/download/v$EV/SHASUMS256.txt"
fi
want=$(grep " \*$ZIP\$" "$CACHE/SHASUMS256.txt" | cut -d' ' -f1)
have=$(sha256sum "$CACHE/$ZIP" | cut -d' ' -f1)
[ "$want" = "$have" ] || { echo "Checksum mismatch for $ZIP"; exit 1; }

# shared web code (+ optional FIREBASE_URL override)
stage_web() {
  mkdir -p "$1/user" "$1/common"
  cp -r "$WEB/user/." "$1/user/"; cp -r "$WEB/common/." "$1/common/"
  if [ -n "${FIREBASE_URL:-}" ]; then sed -i "s#firebaseUrl: '[^']*'#firebaseUrl: '$FIREBASE_URL'#" "$1/common/config.js"; fi
}

# ---- Windows app ----
APP="$OUT/Bhasha Group"
rm -rf "$APP"; mkdir -p "$APP"
unzip -q "$CACHE/$ZIP" -d "$APP"
mv "$APP/electron.exe" "$APP/Bhasha Group.exe"
rm -f "$APP/resources/default_app.asar"
mkdir -p "$APP/resources/app"
cp package.json main.js icon.png "$APP/resources/app/"
stage_web "$APP/resources/app/www"
(cd "$OUT" && rm -f BhashaGroup-Windows.zip && zip -qr -9 BhashaGroup-Windows.zip "Bhasha Group")

# ---- Browser version ----
B="$OUT/BhashaGroup-Browser"
rm -rf "$B"; mkdir -p "$B"
stage_web "$B/app"
cat > "$B/Bhasha Group.html" <<'HTML'
<!DOCTYPE html><meta charset="utf-8"><title>Bhasha Group</title>
<meta http-equiv="refresh" content="0; url=app/user/index.html">
<a href="app/user/index.html">Open Bhasha Group</a>
HTML
(cd "$OUT" && rm -f BhashaGroup-Browser.zip && zip -qr -9 BhashaGroup-Browser.zip BhashaGroup-Browser)
ls -la "$OUT"/*.zip
