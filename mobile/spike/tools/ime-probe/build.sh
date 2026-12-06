#!/usr/bin/env bash
# Build and sign the deterministic IME probe with the SDK build tools only.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
sdk=${ANDROID_HOME:-$HOME/Library/Android/sdk}
build_tools=$(ls -d "$sdk"/build-tools/* | sort -V | tail -1)
platform=$(ls -d "$sdk"/platforms/android-* | sort -V | tail -1)
android_jar="$platform/android.jar"
out="$here/build"
rm -rf "$out"
mkdir -p "$out/classes" "$out/dex"

"$build_tools/aapt2" compile --dir "$here/res" -o "$out/res.zip"
"$build_tools/aapt2" link -o "$out/ime-probe.apk" -I "$android_jar" \
  --min-sdk-version 24 --target-sdk-version 36 \
  --manifest "$here/AndroidManifest.xml" "$out/res.zip"
javac -classpath "$android_jar" -d "$out/classes" \
  "$here/src/dev/photocraft/ime/ProbeIme.java"
"$build_tools/d8" --lib "$android_jar" --output "$out/dex" \
  "$out/classes/dev/photocraft/ime/ProbeIme.class"
(cd "$out/dex" && zip -q "$out/ime-probe.apk" classes.dex)
"$build_tools/apksigner" sign --ks "$HOME/.android/debug.keystore" \
  --ks-pass pass:android --key-pass pass:android "$out/ime-probe.apk"
echo "built $out/ime-probe.apk"
