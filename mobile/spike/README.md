# PhotoCraft Mobile platform spikes

Three vertical slices over one Rust engine and one C ABI:

- **Android** — CrossSwift SwiftUI, `AndroidNativeSurface`, `wgpu` GLES on
  `ANativeWindow`.
- **iOS** — native SwiftUI, `CAMetalLayer`, `wgpu` Metal (simulator arm64).
- **HarmonyOS** — ArkTS `XComponent`, a NAPI C++ host, `wgpu` GLES on
  `OHNativeWindow` (2in1 emulator). The CrossSwift `SwiftUIHarmony` host is not
  proven yet; this slice uses native ArkUI.

It is intentionally outside the PhotoCraft Cargo workspace. The workspace forbids
`unsafe`, and `wgpu` surface creation is unsafe. The production FFI crate will
need a scoped exception recorded in `docs/mobile/decisions.md`.

## CrossSwift checkout

Android builds use the sibling `../../../crossswift` checkout from `Package.swift`.
Use CrossSwift commit `61209f5` (or a descendant containing it) for the thin native
slider track, round thumb and suppression of dense tick marks. The earlier
`ad6055d` in the mobile plan records the initial platform baseline. iOS uses
Apple SwiftUI and does not need the Android renderer change.

## What it proves

- CrossSwift compiles a SwiftUI view for Android.
- `AndroidNativeSurface` delivers a raw `ANativeWindow`, resize and vsync
  callbacks.
- Swift can call a Rust C ABI with `@_silgen_name`.
- Rust can create a `wgpu` surface on `ANativeWindow` and present clear frames.
- A SwiftUI button can drive a Rust-side state change and redraw.
- Both hosts show a live **Layers panel** (`layer.list` flat) and run select,
  show/hide, new, duplicate and delete through `pc_engine_execute`; the UI keeps
  ids and names only.
- A nested multi-layer project (`fixtures/studio.pcraft`, two groups, six
  shapes) opens on both hosts and reports depth in the layer tree.
- A shared **Transform panel** applies scale, rotation, 90° turns and flips
  through one `edit.transform` on `应用变换`; the iPad/iPhone UI suite checks
  both the rotate and scale paths and one Undo each (S19).
- Android opens any `.pcraft` through SAF; iOS has `Open…` with the system
  `fileImporter`, hands the picked security-scoped URL to the engine as a
  duplicated descriptor, and saves back to the same URL the same way.
- Both demos carry the **camera control page**: a radial exposure dial
  (shutter/aperture/ISO/EV), a round shutter and a labelled live-view stand-in.
  Empty `camera.open` uses the simulator, so every UI fixture is deterministic;
  an explicit `{mode:"wifi",host,port}` opens the Rust `TetherCamera` instead.
  The tether maps the body's Sony descriptors to the page and confirms writes
  by read-back (S23). Wi-Fi sessions run on a per-thread camera worker, and the
  settings block has a manual host/port form whose failures arrive as events
  (S24). A capture now fetches the body's object through `0xD215` and `0x1009`
  and saves it to `Documents/Captures` (S25). Live view streams through the
  worker (`0xFFFFC002` → `pc_camera_live_frame`) and renders on iOS (S26);
  Android still needs a bitmap decode path.
- An **AI job contract mock** (`pc_ai_job_start/poll/cancel`) runs on both
  hosts: one poll advances one step, three polls finish, and the result carries
  normalized `face`/`pose`/`torso` boxes. It is deterministic data, not
  inference, and no pixels cross the ABI. `pc_engine_view_transform` (ABI v2)
  maps those boxes onto the canvas; both hosts draw them over the document.
- `pc_engine_set_viewport(zoom, panX, panY)` zooms and pans the same frame in
  the full-resolution and proxy paths; the demo buttons move the document by
  exactly the requested pixels.
- The real `photocraft-engine` crate links into a cdylib, creates a 1024×768
  document (`file.new`), runs `file.fileInfo`, and returns JSON through the C
  ABI.
- The real `photocraft-gpu` compositor renders that document **straight into
  the surface**: `Compositor::render`'s sink blits each chunk, with no CPU
  readback (`#3366cc` appears at `(51,102,204)`).
- A 45 MP document (8192×5464) presents without OOM; a 2048×1366 navigation
  proxy builds in 1685–1936 ms and then presents in 9–19 ms per frame (20–40×
  faster than the 336–411 ms full composite).
- `image.adjustments.brightnessContrast` changes the pixels through the C ABI;
  `edit.undo` and `edit.redo` restore and reapply them.
- **Crop** is a real canvas edit through the same ABI: the frame drawn over
  the canvas is mapped from view points to document pixels
  (`pc_engine_view_transform`) and sent as `image.crop`. `studio.pcraft`
  1600×1200 → 700×500 at (100, 80) on iOS and 788×788 at (414, 36) on Android
  from an `adb` swipe; the surface re-presents the smaller document, and
  `edit.undo` restores 1600×1200, `edit.redo` applies the crop again.
- On iOS the same ABI drives a `CAMetalLayer`: `#3366cc` → `(51,102,204)`,
  `Triangle.pcraft` / `Red.pcraft` open, brightness −40 → `(201,20,20)`,
  undo/redo verified by pixel.
- On HarmonyOS the same ABI drives an `OHNativeWindow` through
  `OhosNdk`: attach/create/present return 0, the document is `(50,102,204)`
  in a 4:3 rect, brightness −40 → `(39,79,167)`, undo/redo verified.
- Rust panic containment and crash symbolication are verified on Android.

It does not yet prove Chinese IME, one AI mask, a hardware-GPU run, or the
CrossSwift UI host on Harmony. Those are the open G1/G2/G3 leaves.

First result on the emulator (`sdk_gphone16k_arm64`, API 37, ANGLE/SwiftShader):
APK installs and launches (cold start 1.0–1.25 s with the engine), wgpu
configures the surface (996×1813, `Rgba8Unorm`), the document appears and
rotation recreates the surface without a crash. Debug APK is 205 MB; the R8
arm64 release APK is 121 MB with R8 + thin LTO (Swift `.so` 61 MB, engine FFI
54 MB, spike `.so` 8 MB, dex 2.4 MB after R8); steady launch is ~0.15–0.2 s.
Details and numbers: `docs/mobile/spikes/S1-android-vertical-slice.md`.

## Layout

- `rust/` — the Android surface spike (wgpu surface, clear, texture upload).
- `ffi/` — the engine C ABI over `photocraft-engine` and `photocraft-gpu`
  (Android, iOS simulator and OHOS arms).
- `shim/` — the libc++ `__hash_memory` shim for the Swift 6.4.2 Android SDK.
- `Sources/PhotoCraftMobileSpike/` — the Android SwiftUI screen and C calls.
- `android/` — the Gradle app, Kotlin SAF/NAPI bridges and crash probes.
- `ios/` — a hand-assembled `.app` (`build.sh`), `CAMetalLayer` host and the
  SwiftUI demo.
- `harmony/` — the Stage-model HAP, ArkTS `XComponent`, NAPI C++ host and the
  prebuilt OHOS FFI `.so`.
- `fixtures/` — `triangle.pcraft` and `red.pcraft`.
- `symbols/arm64-v8a/` — stripped Android libraries used by `ndk-stack`;
  rebuilt locally, ignored by git (327 MB).

## Build

Android:

```bash
export ANDROID_HOME="$HOME/Library/Android/sdk"
export ANDROID_NDK_HOME="$ANDROID_HOME/ndk/27.3.13750724"
export SWIFT_TOOLCHAIN_BIN="$HOME/Library/Developer/Toolchains/swift-6.4.2-RELEASE.xctoolchain/usr/bin"
cd mobile/spike/android
./gradlew :app:assembleDebug -PandroidAbis=arm64-v8a
```

iOS (simulator):

```bash
cargo build --release --target aarch64-apple-ios-sim \
  --manifest-path mobile/spike/ffi/Cargo.toml
cd mobile/spike/ios && ./build.sh
```

`build.sh` embeds `libphotocraft_mobile_ffi.dylib` in `PhotoCraftDemo.app/Frameworks`
and points the executable at it with `@rpath`, so the bundle still launches after
`cargo clean` (P-051).

Run the scripted flow on the fixed iPad simulator:

```bash
xcrun simctl install 0888CF12-7020-4A20-84F5-DA2E3D94DEE8 \
  mobile/spike/ios/build/PhotoCraftDemo.app
SIMCTL_CHILD_PC_SPIKE_ACTION=flow xcrun simctl launch \
  0888CF12-7020-4A20-84F5-DA2E3D94DEE8 dev.photocraft.iosspike
```

HarmonyOS (DevEco SDK 26, 2in1 emulator; FFI built with the OHOS clang):

```bash
export DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk
export SDKN=$DEVECO_SDK_HOME/default/openharmony/native
export CC_aarch64_unknown_linux_ohos=$SDKN/llvm/bin/aarch64-unknown-linux-ohos-clang
export CXX_aarch64_unknown_linux_ohos=$SDKN/llvm/bin/aarch64-unknown-linux-ohos-clang++
export CARGO_TARGET_AARCH64_UNKNOWN_LINUX_OHOS_LINKER=$CC_aarch64_unknown_linux_ohos
cargo build --release --target aarch64-unknown-linux-ohos \
  --manifest-path mobile/spike/ffi/Cargo.toml
# CMake links the prebuilt soname from entry/libs (P-049); strip it for the HAP.
mkdir -p mobile/spike/harmony/entry/libs/arm64-v8a
cp mobile/spike/ffi/target/aarch64-unknown-linux-ohos/release/libphotocraft_mobile_ffi.so \
  mobile/spike/harmony/entry/libs/arm64-v8a/
$SDKN/llvm/bin/llvm-strip --strip-unneeded \
  mobile/spike/harmony/entry/libs/arm64-v8a/libphotocraft_mobile_ffi.so

cd mobile/spike/harmony
ohpm install --all
node /Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw.js \
  --mode module -p product=default assembleHap --no-daemon
```

The Gradle build invokes `build-swift.sh`, which builds the surface crate and
the engine FFI with `cargo-ndk`, strips them, and builds the Swift library with
the Swift 6.4.2 Android SDK. The engine FFI is a release build; set
`SKIP_ENGINE_FFI=1` to reuse the staged `.so` while iterating on the UI.

The FFI crate is outside the PhotoCraft workspace because the workspace forbids
`unsafe`. Its `Cargo.toml` repeats the workspace `[patch.crates-io]` block; a
clean build otherwise resolves the wrong `hayro` for the PDF codec.

## Install and run

```bash
adb install -r app/build/outputs/apk/debug/app-debug.apk
adb shell am start -n dev.photocraft.mobile/.PhotoCraftActivity
adb logcat -s PhotoCraftSpike
```

Expected: the canvas shows the `#3366cc` `file.new` document. **Present** asks
the engine to recomposite; **Clear** clears the surface; **45MP** creates an
8192×5464 document; **Adjust +40**, **Undo** and **Redo** drive the command
history; **Crop** draws a frame whose **Apply crop** runs `image.crop` and
**Undo** restores the previous canvas. Logs go to the `PhotoCraftEngine` tag.

## Linker notes

- The Swift library must record a DT_NEEDED entry for the Rust library, or
  `dlopen` cannot resolve `pc_*` symbols. `Package.swift` adds
  `-lphotocraft_mobile_spike` behind `.when(platforms: [.android])`. Loading both
  libraries from Kotlin is not enough.
- Swift 6.4.2's Android stdlib references
  `std::__ndk1::__hash_memory`, which no released NDK `libc++_shared` exports.
  `shim/hash_shim.cpp` defines the same cityhash helper and is linked into the
  Swift library. Remove it when an NDK exports the symbol.
- `-Xlinker` flags passed to `swift build` also hit macOS build-tool targets.
  Keep Android flags in `Package.swift` `linkerSettings`.

## ABI

```c
uint32_t pc_spike_abi_version(void);
int32_t  pc_spike_upload_image(const uint8_t *pixels, uint32_t width, uint32_t height);
uint32_t pc_engine_abi_version(void);
int32_t  pc_engine_attach(void *window, uint32_t width, uint32_t height);
int32_t  pc_engine_resize(uint32_t width, uint32_t height);
int32_t  pc_engine_clear(float r, float g, float b);
int32_t  pc_engine_present(void);
void     pc_engine_detach(void);
int32_t  pc_engine_create(uint32_t width, uint32_t height);
char    *pc_engine_execute(const char *id, const char *params_json);
int64_t  pc_engine_render_rgba8(uint8_t *out, size_t capacity);
char    *pc_engine_render_probe(void);
void     pc_engine_string_free(char *text);
void     pc_engine_destroy(void);
int32_t  pc_spike_attach(void *window, uint32_t width, uint32_t height);
int32_t  pc_spike_resize(uint32_t width, uint32_t height);
int32_t  pc_spike_render(void);
int32_t  pc_spike_bump(void);
int32_t  pc_spike_reset(void);
void     pc_spike_detach(void);
```

`0` is success; negative values are errors. The production ABI will return a
structured error and expose commands/events/jobs instead of a color counter.

## Opening a real document

`fixtures/` holds two small `.pcraft` documents used by the SAF test:
`triangle.pcraft` (800×600, white with a red triangle) and `red.pcraft`
(400×300, solid). Regenerate and check them on the host:

```bash
cd ffi
cargo run --release --example make_pcraft   # writes ../fixtures/triangle.pcraft
cargo run --release --example make_red      # writes ../fixtures/red.pcraft
cargo run --release --example render_probe -- ../fixtures/triangle.pcraft
cargo run --release --example dump_pcraft  -- ../fixtures/triangle.pcraft
```

`render_probe` composites the file on Metal and prints pixels, so a document
that "opens" but draws nothing is caught before it reaches a device. A shape
layer built in code must fill `ShapeLayer.cache` with
`photocraft_vector::render_shape`; the compositor draws nothing without it
(P-042).

Push a fixture and pick it in the app:

```bash
adb push fixtures/triangle.pcraft /sdcard/Download/
```
