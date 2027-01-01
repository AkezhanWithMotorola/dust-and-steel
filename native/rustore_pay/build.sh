#!/usr/bin/env bash
# Builds godot/addons/rustore_pay/dust_pay.aar for one RuStore app. Needs what ../android_ads/build.sh needs.
#   ./build.sh android_source.zip CONSOLE_APP_ID [work folder]
# CONSOLE_APP_ID: the number in https://console.rustore.ru/apps/<number>/versions . Not a secret.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; src="$(realpath "${1:?android_source.zip}")"; id="${2:?CONSOLE_APP_ID}"; w="${3:-$here/.work}"
[[ "$id" =~ ^[0-9]+$ ]] || { echo "CONSOLE_APP_ID is a number"; exit 2; }
V=11.3.0; CORE=10.6.0; R=https://nexus-external.rustore.ru/repository/maven-rustore-exposed/ru/rustore/sdk
M="${MAVEN:-https://repo1.maven.org/maven2}"
mkdir -p "$w/classes" "$w/out/res/values"
unzip -qjo "$src" 'libs/release/*.aar' -d "$w"; unzip -qpo "$w"/godot-lib*.aar classes.jar > "$w/godot.jar"
for a in "pay $V" "core $CORE"; do
	set -- $a
	[ -s "$w/$1.aar" ] || curl -fsSL -o "$w/$1.aar" "$R/$1/$2/$1-$2.aar"
	unzip -qpo "$w/$1.aar" classes.jar > "$w/$1.jar"
done
[ -s "$w/kotlin.jar" ] || curl -fsSL -o "$w/kotlin.jar" "$M/org/jetbrains/kotlin/kotlin-stdlib/2.0.21/kotlin-stdlib-2.0.21.jar"
[ -s "$w/ann.jar" ] || curl -fsSL -o "$w/ann.jar" https://dl.google.com/dl/android/maven2/androidx/annotation/annotation-jvm/1.9.1/annotation-jvm-1.9.1.jar
javac --release 17 -d "$w/classes" -cp "$ANDROID_HOME/platforms/android-36/android.jar:$w/godot.jar:$w/pay.jar:$w/core.jar:$w/kotlin.jar:$w/ann.jar" \
	"$here"/src/com/dustandsteel/pay/*.java
jar --create --file "$w/out/classes.jar" -C "$w/classes" .
cp "$here/AndroidManifest.xml" "$w/out/"
cat > "$w/out/res/values/dust_pay.xml" <<X
<?xml version="1.0" encoding="utf-8"?>
<resources>
	<string name="dust_pay_app_id" translatable="false">$id</string>
	<string name="dust_pay_engine" translatable="false">godot</string>
	<string name="dust_pay_scheme" translatable="false">com.dustandsteel.game.pay</string>
</resources>
X
printf 'int string dust_pay_app_id 0x0\nint string dust_pay_engine 0x0\nint string dust_pay_scheme 0x0\n' > "$w/out/R.txt"
out="${OUT:-$here/../../godot/addons/rustore_pay/dust_pay.aar}"
(cd "$w/out" && jar --create --no-manifest --file "$out" AndroidManifest.xml classes.jar R.txt res)
ls -la "$out"
