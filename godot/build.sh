#!/usr/bin/env bash
# Builds every version of Dust and Steel. Needs Godot 4.8 with export templates installed.
#   GODOT=/Applications/Godot.app/Contents/MacOS/Godot ./build.sh [poki|web|android|desktop|all]
# Android also needs: Java 17 + Android SDK set in Godot (Editor Settings → Export → Android).
set -euo pipefail
cd "$(dirname "$0")"
GODOT="${GODOT:-godot}"
what="${1:-all}"
if [[ $what == android || $what == all ]]; then
  if [[ -z "${JAVA_HOME:-}" && -d ../_android/jdk/Contents/Home ]]; then export JAVA_HOME="$(cd .. && pwd)/_android/jdk/Contents/Home"; fi
  if [[ -n "${JAVA_HOME:-}" ]]; then export PATH="$JAVA_HOME/bin:$PATH"; fi
  : "${KEYSTORE:?Set KEYSTORE to a private keystore outside the repository}" "${KEY_ALIAS:?Set KEY_ALIAS}" "${KEY_PASS:?Set KEY_PASS}"
  [[ -s "$KEYSTORE" ]] || { echo "No release keystore" >&2; exit 1; }
  export KEY_PASS
  CERT=$(keytool -exportcert -keystore "$KEYSTORE" -alias "$KEY_ALIAS" -storepass:env KEY_PASS | openssl dgst -sha256 -r | cut -d' ' -f1)
  if [[ "$CERT" == ffb53d508982095bf32e1339c166d42655ba18368049f815ee28184f6c6282e7 || "$CERT" != "${ANDROID_CERT_SHA256:-$CERT}" ]]; then
    echo "Refusing the retired or unexpected signing certificate" >&2
    exit 1
  fi
fi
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
  # the external disk can be mounted under a different name ("Untitled", "Untitled 1"…): point the
  # Android template, SDK and JDK paths at wherever this checkout is right now
  ROOT="$(cd .. && pwd)"
  for f in export_presets.cfg ../_godot_tmp/editor_data/editor_settings-4.8.tres; do
    [[ -f "$f" ]] || continue
    sed -E "s#\"/Volumes/[^\"]*/dust-and-steel/#\"$ROOT/#g" "$f" > "$f.tmp"
    mv "$f.tmp" "$f"
  done
  export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$(cd "$(dirname "$KEYSTORE")" && pwd)/$(basename "$KEYSTORE")"
  export GODOT_ANDROID_KEYSTORE_RELEASE_USER="$KEY_ALIAS"
  export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$KEY_PASS"
  build --export-release "Android" build/android/dust-and-steel.apk
  unset KEY_PASS GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD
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
