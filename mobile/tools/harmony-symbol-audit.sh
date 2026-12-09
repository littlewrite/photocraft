#!/usr/bin/env bash
# Audit what the shared Swift source demands of a Harmony native module.
#
# ADR-013 compiles one SwiftUI source for iOS, Android and Harmony. On Harmony
# the objects are linked by CMake into the product's native module (P-049-style
# object link, not SwiftPM's dynamic product), so every symbol the objects leave
# undefined has to be provided by that link: the engine FFI, or a host service the
# Harmony native module implements.
#
# This script exists because "it compiles" is not the link contract. The JNI half
# of PhotoCraftDemo.swift used to sit outside any platform guard, so the Harmony
# objects referenced `pc_jni_ai_*` and `photocraft_jstring_*` — helpers only
# Android's ai_jni.cpp defines — and a link would have failed on symbols that no
# Harmony module can ever provide.
#
# Usage: mobile/tools/harmony-symbol-audit.sh [objects-dir] [ffi-so]
#   objects-dir  directory holding the Harmony objects (default: the debug build
#                of the `PhotoCraftMobile-t` target)
#   ffi-so       the engine library for Harmony (default: the packaged copy)
set -euo pipefail

cd "$(dirname "$0")/../.."

nm_bin="${LLVM_NM:-}"
if [[ -z "$nm_bin" ]]; then
  for candidate in \
    "/Users/admin/swift-toolchain/extracted/swift-6.4.2-RELEASE-osx-package.pkg/Payload/usr/bin/llvm-nm" \
    "$(command -v llvm-nm || true)" \
    "/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/native/llvm/bin/llvm-nm"; do
    if [[ -x "$candidate" ]]; then nm_bin="$candidate"; break; fi
  done
fi
if [[ -z "$nm_bin" ]]; then
  echo "llvm-nm not found; set LLVM_NM to an llvm-nm binary" >&2
  exit 1
fi

objects="${1:-mobile/.build/out/Intermediates.noindex/PhotoCraftMobile.build/Debug-staticlinux-aarch64/PhotoCraftMobile-t.build/Objects-normal/aarch64}"
ffi="${2:-mobile/harmony/entry/libs/arm64-v8a/libphotocraft_mobile_ffi.so}"

if ! compgen -G "$objects/*.o" > /dev/null; then
  echo "no objects in $objects" >&2
  echo "build them first: CROSS_SWIFTUI_HARMONY=1 swift build --swift-sdk swift-6.4.2-RELEASE_static-linux-0.1.0 \\" >&2
  echo "  --triple aarch64-swift-linux-musl --disable-sandbox --product PhotoCraftMobile" >&2
  exit 1
fi
[[ -f "$ffi" ]] || { echo "engine library not found: $ffi" >&2; exit 1; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# What the shared objects need but do not define.
{ "$nm_bin" -u "$objects"/*.o 2>/dev/null | grep -oE "\bpc_[A-Za-z0-9_]+\b" || true; } | sort -u > "$work/required.txt"
# What the engine library offers.
{ "$nm_bin" -D --defined-only "$ffi" 2>/dev/null | grep -oE "\bpc_[A-Za-z0-9_]+\b" || true; } | sort -u > "$work/engine.txt"
comm -23 "$work/required.txt" "$work/engine.txt" > "$work/host.txt"

# Host services a Harmony native module still has to implement. Each entry is
# open work, not an accepted gap: while a name is here the product link would
# fail at load, so the Harmony UI cannot ship on the shared tree without it.
pending=(
  pc_android_publish_image   # publishing a finished render to the photo library
  pc_ui_bridge_request       # host requests: picker, share, system dialogs
)
printf '%s\n' "${pending[@]}" | sort -u > "$work/pending.txt"
comm -23 "$work/host.txt" "$work/pending.txt" > "$work/unexpected.txt"

# Android-only glue must not appear at all: it means a JNI entry point or helper
# escaped its platform guard.
{ "$nm_bin" -u "$objects"/*.o 2>/dev/null \
  | grep -oE "\bpc_jni_ai_[A-Za-z0-9_]+|\bphotocraft_jstring_[A-Za-z0-9_]+" || true; } | sort -u \
  > "$work/android-only.txt"

status=0
echo "required: $(wc -l < "$work/required.txt" | tr -d ' ') symbols, engine provides $(comm -12 "$work/required.txt" "$work/engine.txt" | wc -l | tr -d ' ')"
if [[ -s "$work/host.txt" ]]; then
  echo "host services needed:"
  sed 's/^/  /' "$work/host.txt"
fi
if [[ -s "$work/pending.txt" ]]; then
  echo "PENDING work (not provided on Harmony yet):"
  while read -r name; do
    if grep -qx "$name" "$work/host.txt"; then echo "  $name"; fi
  done < "$work/pending.txt"
fi
if [[ -s "$work/unexpected.txt" ]]; then
  echo "FAIL these symbols are neither in the engine library nor a known host service:" >&2
  sed 's/^/  /' "$work/unexpected.txt" >&2
  status=1
fi
if [[ -s "$work/android-only.txt" ]]; then
  echo "FAIL Android-only symbols reached the Harmony objects (a guard is missing):" >&2
  sed 's/^/  /' "$work/android-only.txt" >&2
  status=1
fi
exit "$status"
