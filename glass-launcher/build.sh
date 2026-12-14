#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds build/glass-launcher.apk with the SDK's command-line tools (no Gradle).
#   ANDROID_HOME=/path/to/sdk ./build.sh
set -e
cd "$(dirname "$0")"
SDK="${ANDROID_HOME:?set ANDROID_HOME to the Android SDK}"
BT="$SDK/build-tools/$(ls "$SDK/build-tools" | sort -V | tail -1)"
JAR="$(ls "$SDK"/platforms/android-*/android.jar | sort -V | tail -1)"
O=build
rm -rf "$O" && mkdir -p "$O/classes" "$O/dex" "$O/gen"
"$BT/aapt2" compile --dir res -o "$O/res.zip"
"$BT/aapt2" link -o "$O/base.apk" -I "$JAR" --manifest AndroidManifest.xml --java "$O/gen" \
  --version-code "${VERSION_CODE:-2}" --version-name "${VERSION_NAME:-2.0}" "$O/res.zip"
javac --release 8 -Xlint:-options -cp "$JAR" -d "$O/classes" $(find src "$O/gen" -name '*.java')
"$BT/d8" --release --lib "$JAR" --min-api 26 --output "$O/dex" $(find "$O/classes" -name '*.class')
(cd "$O/dex" && zip -q -j ../base.apk classes.dex)
"$BT/zipalign" -f 4 "$O/base.apk" "$O/aligned.apk"
KS="${KEYSTORE:-release.keystore}"
[ -f "$KS" ] || keytool -genkeypair -keystore "$KS" -storepass glasslauncher -keypass glasslauncher \
  -alias glass -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Glass Launcher" >/dev/null 2>&1
"$BT/apksigner" sign --ks "$KS" --ks-pass pass:glasslauncher --key-pass pass:glasslauncher \
  --out "$O/glass-launcher.apk" "$O/aligned.apk"
ls -l "$O/glass-launcher.apk"
