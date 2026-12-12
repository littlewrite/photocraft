#!/usr/bin/env bash
# Compile the shared SwiftUI tree for HarmonyOS.
#
# The product UI is one Swift source (`mobile/Sources/PhotoCraftMobile`) that
# iOS compiles with Apple's SwiftUI and Android/Harmony compile with CrossSwift.
# SwiftPM cannot produce the shared library for this target — its own link step
# fails on the static musl SDK's non-PIC libc++ — so this script stops at
# objects and leaves linking to CMake, which is what the runtime probe proved.
#
# Output: .swift/runtime/{SwiftUIRuntime,Combine,SwiftUIHarmony,SwiftUI,
#         PhotoCraftMobile}.o plus the NativeAPI runtime staged by
#         nativeapi/bindings/swift/scripts/build-ohos.sh.
set -euo pipefail

cd "$(dirname "$0")"
app=$(cd .. && pwd)
"$app/tools/panel-audit.sh"
crossswift=$(cd ../../../crossswift && pwd)
nativeapi=${NATIVEAPI_SWIFT_PATH:-$crossswift/../nativeapi/bindings/swift}
work="$PWD/.swift"
inputs="$work/runtime"
sdk_name=swift-6.4.2-RELEASE_static-linux-0.1.0
sdk_path="$sdk_name.artifactbundle/$sdk_name/swift-linux-musl/musl-1.2.5.sdk/aarch64"
archive="${SWIFT_STATIC_SDK_ARCHIVE:-$work/$sdk_name.artifactbundle.tar.gz}"
checksum=3786b179936d9cc9e266dd506bd1654176358d7b25288e243359f4d17cc4dc5a

mkdir -p "$inputs" "$work/sdk"

# Reuse the runtime probe's extracted SDK when it is there: it is the same
# archive and already checksum-verified, so a second 400 MB copy is waste.
probe_sdk="$crossswift/Examples/HarmonyRuntimeProbe/.build/sdk/$sdk_path"
if [[ -n "${PHOTOCRAFT_HARMONY_SDK:-}" ]]; then
  sdk="$PHOTOCRAFT_HARMONY_SDK"
elif [[ -d "$probe_sdk" ]]; then
  sdk="$probe_sdk"
else
  sdk="$work/sdk/$sdk_path"
  if [[ ! -f "$archive" && -z "${SWIFT_STATIC_SDK_ARCHIVE:-}" ]]; then
    url="https://download.swift.org/swift-6.4.2-release/static-sdk/swift-6.4.2-RELEASE"
    curl --fail --location --retry 2 --output "$archive.part" "$url/$sdk_name.artifactbundle.tar.gz"
    mv "$archive.part" "$archive"
  fi
  printf '%s  %s\n' "$checksum" "$archive" | shasum -a 256 -c -
  if [[ ! -f "$work/sdk/.arm64-extracted" ]]; then
    tar -xzf "$archive" -C "$work/sdk" "$sdk_path"
    touch "$work/sdk/.arm64-extracted"
  fi
fi

if [[ -n "${SWIFT_TOOLCHAIN_BIN:-}" ]]; then
  swiftc=("$SWIFT_TOOLCHAIN_BIN/swiftc")
  sdk_args=()
else
  swiftc=(swiftly run swiftc)
  sdk_args=(+6.4.2)
fi
"${swiftc[@]}" --version ${sdk_args[@]+"${sdk_args[@]}"} | grep -F '(swift-6.4.2-RELEASE)'

resources="$sdk/usr/lib/swift_static"
compile() {
  local module="$1" output="$2"
  shift 2
  "${swiftc[@]}" -target aarch64-swift-linux-musl -sdk "$sdk" -resource-dir "$resources" \
    -static-stdlib -parse-as-library -whole-module-optimization -emit-object -emit-module -O \
    -D CROSS_SWIFTUI_HARMONY -swift-version 5 -I "$inputs" \
    -I "$nativeapi/Sources/CNativeAPI/include" \
    -module-name "$module" -emit-module-path "$inputs/$module.swiftmodule" \
    -o "$inputs/$output.o" "$@" ${sdk_args[@]+"${sdk_args[@]}"}
}

# One path per line. bash 3.2 (macOS /bin/bash) has no `read -d`, so the
# list stays newline-separated; source paths in this tree contain no newlines.
collect() {
  local list
  list=$(find "$1" -name '*.swift' | sort)
  if [[ -z "$list" ]]; then
    echo "No Swift sources under '$1'" >&2
    exit 1
  fi
  printf '%s\n' "$list"
}

fill() {
  local name=$1 line
  eval "$name=()"
  while IFS= read -r line; do eval "$name+=(\"\$line\")"; done < <(collect "$2")
}

settle_platform_symbols() {
  # The shared source names Android-only entry points behind `#if os(Android)`
  # since 第二十三刀, so a Harmony compile needs nothing Android here. This guard
  # exists to fail loudly if that ever silently regresses.
  local objects=("$@")
  local nm_bin="${SWIFT_TOOLCHAIN_BIN:-$(dirname "${swiftc[0]}")}/llvm-nm"
  [[ -x "$nm_bin" ]] || nm_bin=$(command -v llvm-nm || true)
  [[ -x "$nm_bin" ]] || return 0
  local leaked
  leaked=$({ "$nm_bin" -u "${objects[@]}" 2>/dev/null |
    grep -oE '\bpc_jni_ai_[A-Za-z0-9_]+|\bphotocraft_jstring_[A-Za-z0-9_]+' || true; } | sort -u)
  if [[ -n "$leaked" ]]; then
    echo "Harmony objects reference Android-only symbols:" >&2
    echo "$leaked" >&2
    exit 1
  fi
}

echo "HarmonyOS Swift build — sdk: $sdk"
bash "$nativeapi/scripts/build-ohos.sh" "$sdk" "$inputs" >/dev/null
observation="$sdk/usr/lib/swift_static/linux-static/libswiftObservation.a"
if [[ -f "$observation" ]]; then cp "$observation" "$inputs/"; fi

modules=()
while IFS= read -r module; do modules+=("$module"); done < <(collect "$crossswift/Sources/SwiftUIRuntime")
compile SwiftUIRuntime SwiftUIRuntime -package-name CrossSwiftUI "${modules[@]}"

modules=()
while IFS= read -r module; do modules+=("$module"); done < <(collect "$crossswift/Sources/Combine")
compile Combine Combine "${modules[@]}"

modules=()
while IFS= read -r module; do modules+=("$module"); done < <(collect "$crossswift/Sources/SwiftUIHarmony")
compile SwiftUIHarmony SwiftUIHarmony -package-name CrossSwiftUI "${modules[@]}"

compile SwiftUI SwiftUI "$crossswift/Sources/SwiftUI/SwiftUI.swift" \
  "$crossswift/Sources/SwiftUI/CombineBridge.swift"

modules=()
while IFS= read -r module; do modules+=("$module"); done < <(collect "$app/Sources/PhotoCraftMobile")
compile PhotoCraftMobile PhotoCraftMobile -package-name PhotoCraftMobile \
  -D PHOTOCRAFT_HARMONY "${modules[@]}"

settle_platform_symbols "$inputs/PhotoCraftMobile.o"
echo "Objects: $(ls -lh "$inputs"/*.o | awk '{print $9, $5}' | paste -sd ' ' -)" | sed 's|'"$inputs"'/||g'
