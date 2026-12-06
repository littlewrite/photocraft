# Run the three feasibility demos

**Updated:** 2026-12-05
**Purpose:** reproduce the evidence in [conclusion.md](conclusion.md) on this
machine. These are feasibility demos, not product builds: each one opens a real
document, renders it through the Rust engine into a native surface, applies an
adjustment and undoes it. No performance matrix is required; see the scope note
in [plan.md](plan.md).

All paths are relative to the repository root. Work on the `feat_oh_my` branch.

## What each demo proves

| Demo | Proves | Does not prove |
|---|---|---|
| Android (APK) | CrossSwift SwiftUI shell → C ABI → engine → wgpu → `ANativeWindow`; SAF fd open; rotation; panic containment; ML Kit face/pose and a selfie mask through the engine; Chinese IME commit and a Vulkan surface on a Xiaomi Pad | hardware GPU timing (no benchmark), Harmony camera |
| iOS (simulator + real iPhone) | Apple SwiftUI → same C ABI → wgpu Metal → `CAMetalLayer`; real `.pcraft`; adjust/undo; Apple Vision face/pose/torso and person mask on device; Pinyin composition/commit | Pencil, USB tethering |
| HarmonyOS (HAP) | ArkTS XComponent → NAPI → same C ABI → wgpu GLES → `OHNativeWindow`; adjust/undo | CrossSwift `SwiftUIHarmony` host, resize/foreground, HMS AI |
| macOS USB camera | Sony ZV-E10 over ImageCaptureCore: SDIO session, 93 properties, ISO/EV writes verified by read-back, 1024×576 live view | Capture (shutter not pressed), phone USB tethering |

## Android

```bash
cd mobile/spike/android
export PATH="$HOME/.cargo/bin:$PATH"
export ANDROID_HOME="$HOME/Library/Android/sdk"
export ANDROID_NDK_HOME="$ANDROID_HOME/ndk/27.3.13750724"
export SWIFT_TOOLCHAIN_BIN="$HOME/Library/Developer/Toolchains/swift-6.4.2-RELEASE.xctoolchain/usr/bin"
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
./gradlew :app:assembleDebug -PandroidAbis=arm64-v8a
"$ANDROID_HOME/platform-tools/adb" install -r \
  app/build/outputs/apk/debug/app-debug.apk
"$ANDROID_HOME/platform-tools/adb" shell am start -n \
  dev.photocraft.mobile/.PhotoCraftActivity
```

Expected: a 4:3 document canvas. `adb exec-out screencap -p` and sample the
canvas center — it is `(51, 102, 204)` for the default `#3366cc` document. The file button opens `Triangle.pcraft` / `Red.pcraft` through the system
picker (push the fixtures to the emulator first), then adjust brightness and
undo/redo. **Layers** opens the layer panel: the row circle selects, `shown` /
`hidden` toggles visibility, and `+` / `Dup` / `Del` mutate the tree through
`layer.*` commands. **Studio project** opens `fixtures/studio.pcraft`
(1600×1200, nested groups); its layers list 7 rows. **变换** opens the
Transform panel: 90° turns and flips run immediately, while the scale/rotation
sliders write one `edit.transform` on **应用变换** (one Undo each, S19).
**Fit** / **2×** / **½×** /
**Pan →** drive `pc_engine_set_viewport` — at 2× the document is cropped to the
canvas and pan moves it by the requested pixel count. **Save .pcraft** uses SAF
`CreateDocument`; **SaveTest** writes to cache and reopens the saved file, which
is the automated save round-trip. Dragging on the canvas pans by the swiped
distance (Android verified with `adb shell input swipe`); iOS has the same
gesture but needs touch injection to drive it. **Crop** draws a frame on the canvas (drag) and **Apply crop** runs
`image.crop` with the mapped document rectangle; **Undo** restores the full
canvas. **Camera** opens the simulated
exposure dial; dragging to the ISO band shows `ISO 12800` and the shutter shows
`Captured 1 (simulated)`. Every dial move and capture runs through
`pc_engine_execute("camera.*")` and the client drains `pc_engine_poll_event`
after each command; consecutive `camera.status` events are coalesced in Rust so
a drag does not queue one event per sample (P-062). **AI** opens the
job-contract panel: `Face` starts a job and polls once, `Poll` advances it, and
after three polls the panel reads `face · done 100%` with two normalized boxes;
`Cancel` reads `pose · cancelled 0%`. **Text** opens a platform text field
whose binding is shown live; typing updates `Field: …` while the keyboard
composes, a candidate tap commits, and **Create text layer** runs `type.create`
with the field text. On the emulator, Gboard English verified composing
(`helo`), commit (`hello `) and cancel; the created layer shows in **Layers**.
Chinese conversion needs a keyboard with a bundled dictionary (P-063). Closing the panel shows those boxes on the
canvas, positioned by `pc_engine_view_transform` (open **Studio project** first;
Android box edges land within 1–3 px of the computed rects). The crash probes
exercise panic containment and symbolication.

### Android AI (real ML Kit)

The AI panel starts a platform job; Kotlin runs ML Kit on the engine's RGBA
snapshot and returns normalized boxes through `pc_ai_job_complete`. The
bundled models mean no Google Play services dependency.

1. Push a private portrait fixture (never commit it):
   `adb push mobile/spike/fixtures/private/portrait.pcraft /sdcard/Download/portrait.pcraft`
2. In the app, tap **Pick .pcraft** and choose `portrait.pcraft`.
3. Tap **AI**, then **Face**, wait about two seconds, tap **Poll**.
4. Repeat for **Pose** and **Torso**.

Observed: `platform backend`, `face · done 100%` with one box at
`0.65,0.58 0.05x0.05`, `pose · done 100%` with one person, and
`torso · done 100%` with one torso. Logcat shows
`ai job 1 started: face (platform backend)` and
`Selected local version of com.google.mlkit.dynamite.face`.

## iOS (iPad simulator)

```bash
cd /Users/admin/programer/cpp/photocraft
export PATH="$HOME/.cargo/bin:$PATH"
cargo build --release --target aarch64-apple-ios-sim \
  --manifest-path mobile/spike/ffi/Cargo.toml
cd mobile/spike/ios && ./build.sh
cd /Users/admin/programer/cpp/photocraft
xcrun simctl install 0888CF12-7020-4A20-84F5-DA2E3D94DEE8 \
  mobile/spike/ios/build/PhotoCraftDemo.app
SIMCTL_CHILD_PC_SPIKE_ACTION=flow xcrun simctl launch --console \
  0888CF12-7020-4A20-84F5-DA2E3D94DEE8 dev.photocraft.iosspike
```

Expected log: `attached 2016x2343 format=Bgra8Unorm ... backend=Metal`, then
`open pcraft ok 400x300`, `image.adjustments.brightnessContrast ok`,
`edit.undo ok: true`, `edit.redo ok: true`. A screenshot after the flow has
`(201, 20, 20)` at the canvas center. The `.app` embeds the FFI dylib, so it
still launches after `cargo clean` (P-051).

`PC_SPIKE_ACTION=crop-flow` opens `studio.pcraft`, draws a 700×500 frame at
(100, 80), applies `image.crop`, then undoes and redoes it; the log prints
`crop doc 700x500`, `crop undo doc 1600x1200`, `crop redo doc 700x500`.
`PC_SPIKE_ACTION=open` opens the triangle fixture instead of running the flow.
`Open…` in the toolbar opens the system document picker for `.pcraft`; the
picked URL's descriptor goes to `pc_engine_open_pcraft_fd`, so no sandbox path
crosses the ABI. `Save` writes back through `pc_engine_save_pcraft_fd` when a
file was picked. `PC_SPIKE_ACTION=picker` opens the picker for inspection;
`pick-flow` copies `studio.pcraft` to Documents, opens it through the picked-URL
path, applies brightness −20, saves back (60,908 bytes), and reopens it.
`PC_SPIKE_ACTION=layers` opens the layer sheet and exercises new / hide / show /
duplicate / delete through the same `layer.*` commands (OCR of the sheet shows
`Layers (2)` with `Layer 1` and `Background`). `PC_SPIKE_ACTION=project` opens
the studio fixture and its layer sheet (`Layers (7)`). `PC_SPIKE_ACTION=save`
opens the fixture, saves it to Documents (`studio-out.pcraft`, 60,908 bytes) and
reopens the saved file. `PC_SPIKE_ACTION=viewport`
opens it at 2× and then pans by 480 surface pixels; the red triangle centre moves
from x=1008 to x=1488. `PC_SPIKE_ACTION=camera` opens the dial;
`camera-flow` opens it, sets ISO and captures through the same `camera.*`
commands; the host log shows `camera capture 1 (simulated)` followed by
`camera event captured`, which is the queued event being drained and applied. `PC_SPIKE_ACTION=ai-flow`
opens the AI panel, starts a face job and polls it to completion; OCR reads
`face · done 100%` and the two boxes. `PC_SPIKE_ACTION=text-flow` opens
`studio.pcraft`, runs `type.create` with `你好 PhotoCraft` (layer 10, Type,
704×90) and prints `layer.list`; a screenshot OCRs the Chinese string on the
canvas. **Text** in the button row opens the same field for a manual IME check.

The shared UI flows are also driven headlessly, on the same `.app`:

```bash
cd /Users/admin/programer/cpp/photocraft/mobile/spike/tools/ios-ui-test
ruby make_project.rb
TMPDIR=/tmp xcodebuild test -project PhotoCraftUITest.xcodeproj \
  -scheme PhotoCraftUITests \
  -destination 'platform=iOS Simulator,id=0888CF12-7020-4A20-84F5-DA2E3D94DEE8' \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO
```

The suite covers the 24 MP adjustment drag (one coalesce key, one Undo), the
camera page and simulated shutter, Vision face → `设为选区`, and the seven-layer
editor panel. It also runs unchanged on the iPhone SE simulator. `TMPDIR=/tmp`
avoids the ResultKit `mkstemp` failure (P-101); detail in
`spikes/S18-ui-test-harness.md`.

## iOS (real iPhone)

Vision runs on the phone, not the simulator: `VNDetectFaceRectanglesRequest` and
`VNDetectHumanBodyPoseRequest` fail to build an inference context in this
simulator, while the same `AIVisionBackend` works on macOS and on the device.
This check is therefore the Vision gate, not a UI demo.

Build the Rust device slice, then let Xcode sign a small generated project. The
project is disposable and lives outside the repository (`/tmp/pcdevice`), so no
new `.xcodeproj` is committed:

```bash
export PATH="$HOME/.cargo/bin:$PATH"
cargo build --release --target aarch64-apple-ios \
  --manifest-path mobile/spike/ffi/Cargo.toml
# Generate a one-target Xcode project that compiles
# PhotoCraftIOSDemo.swift + AIVisionBackend.swift, links
# target/aarch64-apple-ios/release/libphotocraft_mobile_ffi.a, and embeds the
# fixtures as resources. Sign with the Compositor team, automatic signing.
xcodebuild -project /tmp/pcdevice/PhotoCraftDevice.xcodeproj \
  -scheme PhotoCraftDemo -configuration Release \
  -destination 'platform=iOS,id=00008140-000E70C01E39801C' \
  -allowProvisioningUpdates -derivedDataPath /tmp/pcdevice/dd build
xcrun devicectl device install app --device 6D02E46A-3C47-5A2B-89EB-1597C31A80FC \
  /tmp/pcdevice/dd/Build/Products/Release-iphoneos/PhotoCraftDemo.app
xcrun devicectl device process launch --device 6D02E46A-3C47-5A2B-89EB-1597C31A80FC \
  --environment-variables '{"PC_SPIKE_ACTION":"ai-portrait"}' --console \
  --terminate-existing dev.photocraft.iosspike
```

Observed on 2026-12-04, iPhone 16 Pro / iOS 18.7.7:

```
attached 1134x1711 format=Bgra8Unorm adapter=Apple A18 Pro GPU backend=Metal
open pcraft ok 825x1100 name="portrait_src.jpg"
ai job 1 completed with 1 region(s)   # face
ai job 2 completed with 1 region(s)   # pose
ai job 3 completed with 1 region(s)   # torso
```

`ai-portrait` uses `fixtures/private/portrait.pcraft`, which stays gitignored.
Never add it, or a user-supplied JPEG, to the repository.

## HarmonyOS (2in1 emulator)

Start the emulator from DevEco (`Emulator -start "MateBook Pro"`) and confirm
`hdc list targets` shows `127.0.0.1:5557`.

```bash
cd /Users/admin/programer/cpp/photocraft
export DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk
export SDKN=$DEVECO_SDK_HOME/default/openharmony/native
export CC_aarch64_unknown_linux_ohos=$SDKN/llvm/bin/aarch64-unknown-linux-ohos-clang
export CXX_aarch64_unknown_linux_ohos=$SDKN/llvm/bin/aarch64-unknown-linux-ohos-clang++
export CARGO_TARGET_AARCH64_UNKNOWN_LINUX_OHOS_LINKER=$CC_aarch64_unknown_linux_ohos
cargo build --release --target aarch64-unknown-linux-ohos \
  --manifest-path mobile/spike/ffi/Cargo.toml
mkdir -p mobile/spike/harmony/entry/libs/arm64-v8a
cp mobile/spike/ffi/target/aarch64-unknown-linux-ohos/release/libphotocraft_mobile_ffi.so \
  mobile/spike/harmony/entry/libs/arm64-v8a/
$SDKN/llvm/bin/llvm-strip --strip-unneeded \
  mobile/spike/harmony/entry/libs/arm64-v8a/libphotocraft_mobile_ffi.so

cd mobile/spike/harmony
export JAVA_HOME=/Applications/DevEco-Studio.app/Contents/jbr/Contents/Home
export PATH="/Applications/DevEco-Studio.app/Contents/tools/node/bin:/Applications/DevEco-Studio.app/Contents/tools/ohpm/bin:$JAVA_HOME/bin:$PATH"
ohpm install --all
node /Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw.js \
  --mode module -p product=default assembleHap --no-daemon
```

Install and launch:

```bash
HDC=/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains/hdc
$HDC -t 127.0.0.1:5557 install -r \
  entry/build/default/outputs/default/entry-default-unsigned.hap
$HDC -t 127.0.0.1:5557 shell aa start \
  -b dev.photocraft.harmonyspike -a EntryAbility
```

Expected: the 1024×768 `#3366cc` document in a 4:3 rect; brightness −40 gives
`(39,79,167)`; undo restores `(50,102,204)` (JPEG rounding of `#3366cc`).
Screenshot with `snapshot_display -f /data/local/tmp/h.jpeg` and
`hdc file recv`. The HAP must be built with `6.1.0(23)` for this emulator
(P-048). If the module is silently missing, check `llvm-readelf -d libentry.so`
for an absolute `DT_NEEDED` (P-049).

## macOS USB camera

Connect the ZV-E10 by USB, close any app that takes the camera, then run the
read-only-leaning probe from `mobile/spike/tools/macos-usb-probe`:

```bash
cd mobile/spike/tools/macos-usb-probe
swiftc -O icprobe.swift -o build/icprobe
./build/icprobe
```

Expected: `device: Sony Corporation ZV-E10 firmware 2.00`, 93 property
descriptors from a 3240-byte `0x9209` packet, `0xD26A` 2→1→2, ISO 400→800→400,
and `live view: JPEG ... 1024x576` at `/tmp/photocraft-zve10-usb/liveview.jpg`.
ISO needs about 0.5 s to settle. EV +0.3 only applies after ISO is set to Auto.
The probe does not press the shutter.

## Fixed devices

| Target | Device |
|---|---|
| Android | emulator `sdk_gphone16k_arm64`, API 37, arm64-v8a, SwiftShader |
| iOS | `Compositor iPad Tests`, iPad Pro 13-inch, iOS 18.5 (`0888CF12-7020-4A20-84F5-DA2E3D94DEE8`) |
| iPhone | `Paul的iPhone`, iPhone 16 Pro, iOS 18.7.7 (`00008140-000E70C01E39801C`); real-device Vision and camera checks |
| HarmonyOS | `MateBook Pro` 2in1 emulator, HarmonyOS 6.1.0.115 (API 23), `127.0.0.1:5557` |

Do not create extra simulators or run iOS tests in parallel.
