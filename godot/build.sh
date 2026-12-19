#!/usr/bin/env bash
# Builds every version of Dust and Steel. Needs Godot 4.8 with export templates installed.
#   GODOT=/Applications/Godot.app/Contents/MacOS/Godot ./build.sh [poki|web|android|desktop|all]
# Android also needs: Java 17 + Android SDK set in Godot (Editor Settings → Export → Android).
set -euo pipefail
cd "$(dirname "$0")"
GODOT="${GODOT:-godot}"
what="${1:-all}"
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true

build() { mkdir -p "$(dirname "$3")"; "$GODOT" --headless --path . "$1" "$2" "$3"; }

if [[ $what == poki || $what == all ]]; then
  build --export-release "Web (Poki)" build/poki/index.html
  (cd build/poki && rm -f ../dust-and-steel-poki.zip && zip -qr ../dust-and-steel-poki.zip .)
  echo "Poki upload: build/dust-and-steel-poki.zip"
fi
if [[ $what == web || $what == all ]]; then
  build --export-release "Web" build/web/index.html
fi
if [[ $what == android || $what == all ]]; then
  # Release APK signed with the temporary public key in signing-temp/ (the same one GitHub releases use).
  # KEYSTORE / KEY_ALIAS / KEY_PASS choose another key.
  KS="${KEYSTORE:-signing-temp/dust-temp.keystore}"
  # the external disk can be mounted under a different name ("Untitled", "Untitled 1"…): point the
  # Android template, SDK and JDK paths at wherever this checkout is right now
  ROOT="$(cd .. && pwd)"
  for f in export_presets.cfg ../_godot_tmp/editor_data/editor_settings-4.8.tres; do
    [[ -f "$f" ]] && sed -i '' -E "s#\"/Volumes/[^\"]*/dust-and-steel/#\"$ROOT/#g" "$f"
  done
  # apksigner needs Java on PATH
  export JAVA_HOME="${JAVA_HOME:-$(cd .. && pwd)/_android/jdk/Contents/Home}"
  export PATH="$JAVA_HOME/bin:$PATH"
  if [[ -f "$KS" ]]; then
    export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$(cd "$(dirname "$KS")" && pwd)/$(basename "$KS")"
    export GODOT_ANDROID_KEYSTORE_RELEASE_USER="${KEY_ALIAS:-dust-temp}"
    export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="${KEY_PASS:-dust-temp-public}"
    build --export-release "Android" build/android/dust-and-steel.apk
  else
    build --export-debug "Android" build/android/dust-and-steel.apk
  fi
  # the .idsig (v4 signature) is only for adb incremental installs; it is not an APK and confuses phones
  rm -f build/android/*.idsig
fi
if [[ $what == desktop || $what == all ]]; then
  case "$(uname)" in
    Darwin) build --export-release "macOS" build/macos/DustAndSteel.zip ;;
    Linux)  build --export-release "Linux" build/linux/DustAndSteel.x86_64 ;;
  esac
  build --export-release "Windows" build/windows/DustAndSteel.exe || true
fi
echo "Done: see build/"
