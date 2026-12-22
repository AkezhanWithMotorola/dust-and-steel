#!/usr/bin/env bash
# Builds the sound library (godot/bin/) from source: ./build.sh linux | arm64 | arm32 | mac  [work folder]
# Needs cmake, ninja, python3, git; for Android ANDROID_NDK_HOME (r28). The sources are fetched at fixed versions.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
what="${1:?linux, arm64, arm32 or mac}"
work="${2:-$here/.work}"
mkdir -p "$work" "$here/../godot/bin"
get() { # name url commit
	if [ ! -d "$work/$1" ]; then
		git init -q "$work/$1"
		git -C "$work/$1" fetch -q --depth 1 "$2" "$3"
		git -C "$work/$1" -c advice.detachedHead=false checkout -q FETCH_HEAD
	fi
}
get godot-cpp https://github.com/godotengine/godot-cpp 7d69bf214ce5f4bd2a75ce9047f606bdd536e679
get amplitude https://github.com/AmplitudeAudio/sdk 2a832409f2b3830406873a7cb6bb36d5b4bba032
get xsimd https://github.com/xtensor-stack/xsimd 1f8dd9c8e162968d9b4ff0251c56d431b8777f36
get eigen https://gitlab.com/libeigen/eigen.git 549bf8c75b6aae071cde2f28aa48f16ee3ae60b0
opt=()
case "$what" in
	linux) out=libdust_audio.linux.x86_64.so ;;
	mac) out=libdust_audio.macos.dylib; opt=(-DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" -DCMAKE_OSX_DEPLOYMENT_TARGET=11.0) ;;
	arm64|arm32)
		abi=arm64-v8a; [ "$what" = arm32 ] && abi=armeabi-v7a
		out=libdust_audio.android.$what.so
		opt=(-DCMAKE_TOOLCHAIN_FILE="${ANDROID_NDK_HOME:?}/build/cmake/android.toolchain.cmake" -DANDROID_ABI=$abi -DANDROID_PLATFORM=android-24 -DANDROID_STL=c++_static) ;;
	*) echo "linux, arm64, arm32 or mac"; exit 2 ;;
esac
cmake -S "$here" -B "$work/build-$what" -G Ninja -DCMAKE_BUILD_TYPE=Release -DGODOT_CPP="$work/godot-cpp" \
	-DAMPLITUDE="$work/amplitude" -DXSIMD="$work/xsimd" -DEIGEN="$work/eigen" "${opt[@]}" >"$work/$what.log"
ninja -C "$work/build-$what" >>"$work/$what.log" || { grep "error" "$work/$what.log" | cut -c1-300 | head -30; exit 1; }
ext=so; [ "$what" = mac ] && ext=dylib
cp "$work/build-$what/libdust_audio.$ext" "$here/../godot/bin/$out"
ls -la "$here/../godot/bin/$out"
