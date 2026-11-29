#!/bin/bash
# Export Mac (Apple Silicon dmg), Windows (zip), Android (signed apk) and web into ../BikeRaceBuild.
# usage: tools/build_all.sh    (from the project folder)
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=../BikeRaceBuild
KEYS=$(cd ../BikeRaceKeys && pwd)
mkdir -p "$OUT" logs

# Every platform uses the slim engines from tools/build_engines.sh (custom templates in ../godot-build/templates).
[ -f ../godot-build/templates/macos_slim.zip ] || { echo "Run tools/build_engines.sh first"; exit 1; }

# Mac (Apple Silicon), signed ad hoc.
rm -rf "$OUT/mac" && mkdir -p "$OUT/mac"
godot --headless --path . --export-release macOS "$OUT/mac/LAN Bike Race.app" > logs/export_mac.log 2>&1
codesign --force --deep -s - "$OUT/mac/LAN Bike Race.app"
ln -s /Applications "$OUT/mac/Applications"
hdiutil create -volname "LAN Bike Race" -srcfolder "$OUT/mac" -format UDZO -imagekey zlib-level=9 -ov "$OUT/LAN-Bike-Race-Mac.dmg" > /dev/null
rm -rf "$OUT/mac"

# Windows: one exe with the game data inside, zipped.
rm -rf "$OUT/windows" && mkdir -p "$OUT/windows"
godot --headless --path . --export-release Windows "$OUT/windows/LAN Bike Race.exe" > logs/export_win.log 2>&1
rm -f "$OUT/LAN-Bike-Race-Windows.zip" && (cd "$OUT/windows" && zip -q -9 -r ../LAN-Bike-Race-Windows.zip .)
rm -rf "$OUT/windows"

# Android: signed with the game's own key (password stays in a file outside the project).
GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$KEYS/bikerace.keystore" GODOT_ANDROID_KEYSTORE_RELEASE_USER=bikerace \
GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$(cat "$KEYS/keystore_password.txt")" \
	godot --headless --path . --export-release Android "$OUT/LAN-Bike-Race.apk" > logs/export_android.log 2>&1

# Web: solo only (no UDP in browsers).
rm -rf "$OUT/web" && mkdir -p "$OUT/web"
godot --headless --path . --export-release Web "$OUT/web/index.html" > logs/export_web.log 2>&1

if grep -hE "^(ERROR|SCRIPT ERROR)" logs/export_*.log | grep -v "No project icon"; then exit 1; fi
ls -la "$OUT"
