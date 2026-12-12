#!/usr/bin/env bash
set -euo pipefail

app=$(cd "$(dirname "$0")/.." && pwd)
"$app/tools/panel-audit.sh"
output=${1:?Pass the generated jniLibs directory and at least one Android ABI}
shift
if [[ $# == 0 ]]; then
  echo 'Pass at least one Android ABI (arm64-v8a or x86_64).' >&2
  exit 1
fi

: "${ANDROID_NDK_HOME:?Set ANDROID_NDK_HOME to an Android NDK directory}"
ndk_toolchains=("$ANDROID_NDK_HOME"/toolchains/llvm/prebuilt/*)
ndk=${ndk_toolchains[0]}
if [[ ! -x "$ndk/bin/llvm-strip" ]]; then
  echo "No LLVM tools found under $ANDROID_NDK_HOME" >&2
  exit 1
fi

swift=${SWIFT_TOOLCHAIN_BIN:+$SWIFT_TOOLCHAIN_BIN/}swift
sdk_options=(--swift-sdk swift-6.4.2-RELEASE_android)
if [[ -n ${SWIFTUI_ANDROID_SDKS_PATH:-} ]]; then
  sdk_options+=(--swift-sdks-path "$SWIFTUI_ANDROID_SDKS_PATH")
fi
export CROSS_SWIFTUI_ANDROID=1

export PATH="$HOME/.cargo/bin:$PATH"

for abi in "$@"; do
  case "$abi" in
    arm64-v8a) arch=aarch64 ;;
    x86_64) arch=x86_64 ;;
    *) echo "Unsupported Android ABI: $abi" >&2; exit 1 ;;
  esac

  # The engine FFI is a release build: a debug build of the engine carries
  # debuginfo into a 1.3 GB library. SKIP_ENGINE_FFI=1 reuses the staged one.
  # Keep unstripped copies for crash symbolication (S1-12). ndk-stack reads
  # these; the APK always gets the stripped ones.
  symbols="$app/symbols/$abi"
  mkdir -p "$symbols"
  if [[ -z ${SKIP_ENGINE_FFI:-} ]]; then
    cargo ndk -t "$abi" -o "$output" build --manifest-path "$app/ffi/Cargo.toml" --release
    cp "$output/$abi/libphotocraft_mobile_ffi.so" "$symbols/libphotocraft_mobile_ffi.so"
    "$ndk/bin/llvm-strip" --strip-unneeded "$output/$abi/libphotocraft_mobile_ffi.so" \
      -o "$output/$abi/libphotocraft_mobile_ffi.so.tmp"
    mv "$output/$abi/libphotocraft_mobile_ffi.so.tmp" "$output/$abi/libphotocraft_mobile_ffi.so"
  fi

  # Stage the Rust libraries beside the package so the target's Android linker
  # settings can find them without leaking host link flags into build tool targets.
  mkdir -p "$app/.rust"
  cp "$output/$abi/libphotocraft_mobile_ffi.so" "$app/.rust/"
  "$ndk/bin/${arch}-linux-android23-clang++" -std=c++17 -fPIC -O2 \
    -c "$app/shim/hash_shim.cpp" -o "$app/.rust/hash_shim.o"
  "$ndk/bin/${arch}-linux-android23-clang++" -std=c++17 -fPIC -O2 \
    -c "$app/shim/ai_jni.cpp" -o "$app/.rust/ai_jni.o"
  "$ndk/bin/llvm-ar" rcs "$app/.rust/libcxxshim.a" \
    "$app/.rust/hash_shim.o" "$app/.rust/ai_jni.o"

  # The cxxshim archive is linked by name, so SwiftPM does not see changes to
  # shim/*.cpp. Drop the linked product so the link step reruns with the new
  # archive (and the JNI entries it provides).
  unlink "$app/.build/android/$abi/out/Products/Release-android-aarch64/libPhotoCraftMobile.so" 2>/dev/null || true
  options=(--package-path "$app" --scratch-path "$app/.build/android/$abi"
    "${sdk_options[@]}" --triple "$arch-unknown-linux-android23" --static-swift-stdlib
    --configuration release --product PhotoCraftMobile --disable-sandbox)
  "$swift" build "${options[@]}"
  bin=$("$swift" build "${options[@]}" --show-bin-path)
  mkdir -p "$output/$abi"
  cp "$bin/libPhotoCraftMobile.so" "$symbols/libPhotoCraftMobile.so"
  "$ndk/bin/llvm-strip" --strip-unneeded "$bin/libPhotoCraftMobile.so" -o "$output/$abi/libPhotoCraftMobile.so"
  "$ndk/bin/llvm-strip" --strip-unneeded \
    "$ndk/sysroot/usr/lib/$arch-linux-android/libc++_shared.so" -o "$output/$abi/libc++_shared.so"
done
