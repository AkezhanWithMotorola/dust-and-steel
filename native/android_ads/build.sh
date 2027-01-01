#!/usr/bin/env bash
# Builds godot/addons/yandex_ads/dust_ads.aar. Needs a JDK 17+, the Android SDK (ANDROID_HOME, platform 36) and
# Godot's android_source.zip (from the 4.8 export templates):  ./build.sh android_source.zip [work folder]
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; src="$(realpath "${1:?android_source.zip}")"; w="${2:-$here/.work}"
V=8.6.0; L=9.8.0; M="${MAVEN:-https://repo1.maven.org/maven2}"
mkdir -p "$w/classes" "$w/out"
unzip -qjo "$src" 'libs/release/*.aar' -d "$w"; unzip -qpo "$w"/godot-lib*.aar classes.jar > "$w/godot.jar"
[ -s "$w/ads.aar" ] || curl -fsSL -o "$w/ads.aar" "$M/com/yandex/android/mobileads/$V/mobileads-$V.aar"
unzip -qpo "$w/ads.aar" classes.jar > "$w/ads.jar"
[ -s "$w/lp.aar" ] || curl -fsSL -o "$w/lp.aar" "$M/com/unity3d/ads-mediation/mediation-sdk/$L/mediation-sdk-$L.aar"
unzip -qpo "$w/lp.aar" classes.jar > "$w/lp.jar"
[ -s "$w/kotlin.jar" ] || curl -fsSL -o "$w/kotlin.jar" "$M/org/jetbrains/kotlin/kotlin-stdlib/2.0.21/kotlin-stdlib-2.0.21.jar"
[ -s "$w/ann.jar" ] || curl -fsSL -o "$w/ann.jar" https://dl.google.com/dl/android/maven2/androidx/annotation/annotation-jvm/1.9.1/annotation-jvm-1.9.1.jar
javac --release 17 -d "$w/classes" -cp "$ANDROID_HOME/platforms/android-36/android.jar:$w/godot.jar:$w/ads.jar:$w/lp.jar:$w/kotlin.jar:$w/ann.jar" \
	"$here"/src/com/dustandsteel/ads/*.java
jar --create --file "$w/out/classes.jar" -C "$w/classes" .
cp "$here/AndroidManifest.xml" "$w/out/"; : > "$w/out/R.txt"
(cd "$w/out" && jar --create --no-manifest --file "$here/../../godot/addons/yandex_ads/dust_ads.aar" AndroidManifest.xml classes.jar R.txt)
ls -la "$here/../../godot/addons/yandex_ads/dust_ads.aar"
