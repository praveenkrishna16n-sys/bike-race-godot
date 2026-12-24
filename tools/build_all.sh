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

# Web first: the apps carry its engine (not its game data) to serve browsers that join their Wi-Fi race.
rm -rf "$OUT/web" && mkdir -p "$OUT/web"
godot --headless --path . --export-release Web "$OUT/web/index.html" > logs/export_web.log 2>&1
rm -rf web_client && mkdir -p web_client
cp "$OUT/web/index.html" "$OUT/web/index.js" "$OUT/web/index.wasm" "$OUT/web/index.audio.worklet.js" "$OUT/web/index.audio.position.worklet.js" web_client/
# Served over plain http on the Wi-Fi, which browsers don't count as "secure": the engine copes (older audio API),
# so drop the page's secure-context check from the served copy only.
perl -0pi -e 's/(threads: GODOT_THREADS_ENABLED,\n\t\}\))/$1.filter((m) => !m.startsWith("Secure Context"))/' web_client/index.html
grep -q 'startsWith("Secure Context")' web_client/index.html || { echo "web_client/index.html: secure-context patch failed"; exit 1; }
# Without a secure context there is no AudioWorklet; the engine mixes through its older fallback, but one helper
# (only used by per-sound "sample" playback, which this game doesn't use) calls it unguarded.
perl -pi -e 's/GodotAudio\.audioPositionWorkletPromise=ctx\.audioWorklet\.addModule\(path\);/GodotAudio.audioPositionWorkletPromise=ctx.audioWorklet?ctx.audioWorklet.addModule(path):Promise.resolve();/' web_client/index.js
grep -q 'audioPositionWorkletPromise=ctx.audioWorklet?' web_client/index.js || { echo "web_client/index.js: audio patch failed"; exit 1; }

rm -f "$OUT/LAN-Bike-Race-Web.zip" && (cd "$OUT/web" && zip -q -9 -r ../LAN-Bike-Race-Web.zip .)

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


if grep -hE "^(ERROR|SCRIPT ERROR)" logs/export_*.log | grep -v "No project icon"; then exit 1; fi
ls -la "$OUT"
