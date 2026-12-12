#!/usr/bin/env bash
# Build the iOS app without an Xcode project: one Swift file, the Rust
# static library, and a hand-assembled .app bundle for the simulator.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
"$here/../tools/panel-audit.sh"
app=$(cd "$here/.." && pwd)
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
target=${IOS_TARGET:-arm64-apple-ios18.5-simulator}
lib="$app/ffi/target/aarch64-apple-ios-sim/release"
dylib="$lib/libphotocraft_mobile_ffi.dylib"
out="$here/build/PhotoCraft.app"

# Rebuild the FFI when a Rust source changed: linking a stale dylib silently
# runs an old contract (P-104).
if [ ! -f "$dylib" ] || [ -n "$(find "$app/ffi/src" "$app/ffi/Cargo.toml" -newer "$dylib" 2>/dev/null | head -1)" ]; then
  cargo_bin=$(command -v cargo || echo "$HOME/.cargo/bin/cargo")
  echo "ffi: rebuilding libphotocraft_mobile_ffi for aarch64-apple-ios-sim"
  "$cargo_bin" build --release --target aarch64-apple-ios-sim --manifest-path "$app/ffi/Cargo.toml"
fi

rm -rf "$out"
mkdir -p "$out"
xcrun --sdk iphonesimulator swiftc \
  -target "$target" -sdk "$sdk" -O -parse-as-library \
  -o "$out/PhotoCraft" \
  "$here/Sources/PhotoCraftIOSDemo.swift" \
  "$here/Sources/EditorChromeLayout.swift" \
  "$here/Sources/AIVisionBackend.swift" \
  "$here/Sources/LibraryPhotoImport.swift" \
  "$here/Sources/LocalCamera.swift" \
  "$app/Sources/PhotoCraftMobile/MobileLibrary.swift" \
  "$app/Sources/PhotoCraftMobile/MobileHome.swift" \
  "$app/Sources/PhotoCraftMobile/MobileStyle.swift" \
  "$app/Sources/PhotoCraftMobile/LayersPanel.swift" \
  "$app/Sources/PhotoCraftMobile/AdjustPanel.swift" \
  "$app/Sources/PhotoCraftMobile/DetailAdjustPanel.swift" \
  "$app/Sources/PhotoCraftMobile/DesktopToolPanel.swift" \
  "$app/Sources/PhotoCraftMobile/TransformPanel.swift" \
  "$app/Sources/PhotoCraftMobile/EditorChrome.swift" \
  "$app/Sources/PhotoCraftMobile/PanelChrome.swift" \
  "$app/Sources/PhotoCraftMobile/TextPanel.swift" \
  "$app/Sources/PhotoCraftMobile/HistoryPanel.swift" \
  "$app/Sources/PhotoCraftMobile/WorkspaceLayout.swift" \
  "$app/Sources/PhotoCraftMobile/AdaptiveWorkspace.swift" \
  "$app/Sources/PhotoCraftMobile/CropInteraction.swift" \
  "$app/Sources/PhotoCraftMobile/CropPanel.swift" \
  "$app/Sources/PhotoCraftMobile/EditorDock.swift" \
  "$app/Sources/PhotoCraftMobile/FilterPanel.swift" \
  "$app/Sources/PhotoCraftMobile/EditorFootModel.swift" \
  "$app/Sources/PhotoCraftMobile/BatchModels.swift" \
  "$app/Sources/PhotoCraftMobile/BatchPanel.swift" \
  "$app/Sources/PhotoCraftMobile/AIPanel.swift" \
  "$app/Sources/PhotoCraftMobile/AIPoseSkeletonView.swift" \
  "$app/Sources/PhotoCraftMobile/CameraPanel.swift" \
  "$app/Sources/PhotoCraftMobile/CameraDiscoveryView.swift" \
  -L "$lib" -lphotocraft_mobile_ffi \
  -framework Metal -framework QuartzCore -framework UIKit -framework SwiftUI -framework Photos -framework AVFoundation
cp "$here/Resources/Info.plist" "$out/"
xcrun actool "$here/Resources/Assets.xcassets" --compile "$out" \
  --platform iphonesimulator --minimum-deployment-target 18.0 \
  --app-icon AppIcon --target-device iphone --target-device ipad \
  --output-partial-info-plist "$here/build/AppIcon-info.plist"
python3 - "$out/Info.plist" "$here/build/AppIcon-info.plist" <<'ICON_PLIST'
import plistlib, sys
with open(sys.argv[1], "rb") as source:
    info = plistlib.load(source)
with open(sys.argv[2], "rb") as source:
    info.update(plistlib.load(source))
info["CFBundleDisplayName"] = "PhotoCraft"
with open(sys.argv[1], "wb") as output:
    plistlib.dump(info, output)
ICON_PLIST
cp "$app/fixtures/triangle.pcraft" "$out/"
cp "$app/fixtures/red.pcraft" "$out/"
cp "$app/fixtures/studio.pcraft" "$out/"
if [ -f "$app/fixtures/private/portrait.pcraft" ]; then
  cp "$app/fixtures/private/portrait.pcraft" "$out/"
fi
# The linked install name is cargo's build path. Embed the dylib so the .app
# survives `cargo clean` and can be copied to another machine (P-051).
mkdir -p "$out/Frameworks"
cp "$dylib" "$out/Frameworks/"
install_name_tool -id @rpath/libphotocraft_mobile_ffi.dylib "$out/Frameworks/libphotocraft_mobile_ffi.dylib"
install_name_tool -add_rpath @executable_path/Frameworks "$out/PhotoCraft" 2>/dev/null || true
old=$(otool -L "$out/PhotoCraft" | awk '/libphotocraft_mobile_ffi/ {print $1; exit}')
install_name_tool -change "$old" @rpath/libphotocraft_mobile_ffi.dylib "$out/PhotoCraft"
codesign --force --sign - "$out/Frameworks/libphotocraft_mobile_ffi.dylib" >/dev/null 2>&1 || true
codesign --force --sign - "$out" >/dev/null 2>&1 || true
echo "built $out"
