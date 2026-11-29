#!/bin/bash
# Build the slim Godot 4.7.2 engines (tools/engine_custom.py) for Mac, Android, Windows and web, and pack them as
# export templates in ../godot-build/templates, which export_presets.cfg points at. Takes 2-3 hours from scratch.
# Needs: Godot source in ../godot-build/src, SCons in ../godot-build/venv, Xcode, the Android NDK, mingw-w64
# (brew), Emscripten 4.0.20 in ../godot-build/emsdk and Swappy (misc/scripts/install_swappy_android.py). Pass "pack" to only repack already-built engines.
# usage: tools/build_engines.sh [pack]
set -euo pipefail
cd "$(dirname "$0")/.."
PROFILE=$(pwd)/tools/engine_custom.py
G=$(cd ../godot-build && pwd)
OFFICIAL="$HOME/Library/Application Support/Godot/export_templates/4.7.2.stable"
T=$G/templates
mkdir -p "$T"
cd "$G/src"

if [ "${1:-}" != "pack" ]; then
	# target on the command line: Android and web pick their own default target, which beats the profile file.
	scons() { ../venv/bin/scons profile="$PROFILE" target=template_release progress=no warnings=no -j6 "$@"; }
	scons platform=macos arch=arm64 vulkan=no opengl3=no angle=no metal=yes
	ANDROID_HOME=$HOME/Library/Android/sdk scons platform=android arch=arm64 vulkan=yes opengl3=no swappy=yes
	scons platform=windows arch=x86_64 use_mingw=yes vulkan=yes opengl3=no angle=no d3d12=no lto=none  # MinGW GCC crashes in full LTO
	(source ../emsdk/emsdk_env.sh > /dev/null && scons platform=web threads=no)
fi

# Mac: the official template app with our arm64 engine in it.
W=$(mktemp -d)
(cd "$W" && unzip -q "$OFFICIAL/macos.zip" -x "*godot_macos_*" \
	&& cp "$G/src/bin/godot.macos.template_release.arm64" macos_template.app/Contents/MacOS/godot_macos_release.arm64 \
	&& rm -f "$T/macos_slim.zip" && zip -q -r -X "$T/macos_slim.zip" macos_template.app)
rm -rf "$W"

# Android: the official template APK (same 4.7.2 Java side) with our engine library swapped in, other CPUs dropped.
cp "$OFFICIAL/android_release.apk" "$T/android_slim.apk"
zip -q -d "$T/android_slim.apk" "lib/armeabi-v7a/*" "lib/x86/*" "lib/x86_64/*" "lib/arm64-v8a/libgodot_android.so" || true  # keep libc++_shared.so
W=$(mktemp -d)
mkdir -p "$W/lib/arm64-v8a"
cp "$G/src/platform/android/java/lib/libs/release/arm64-v8a/libgodot_android.so" "$W/lib/arm64-v8a/libgodot_android.so"
(cd "$W" && zip -q -9 "$T/android_slim.apk" lib/arm64-v8a/libgodot_android.so)  # the APK extracts native libs, so they may be compressed
rm -rf "$W"

# Windows and web: scons already produces the template files.
cp "$G/src/bin/godot.windows.template_release.x86_64.exe" "$T/windows_slim.exe"
cp "$G/src/bin/godot.web.template_release.wasm32.nothreads.zip" "$T/web_slim.zip"
ls -la "$T"
