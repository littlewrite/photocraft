# S1 — Android vertical slice

Status: DONE for rendering, FFI and engine; platform leaves open
Owner: Codex
Timebox: 2026-12-04 first pass
Gate: G1 — Android vertical slice

## Question

Can a SwiftUI screen built with CrossSwift host a native GPU surface, call the
Rust engine through a narrow C ABI, and keep the document alive across surface
recreation — without an unacceptable APK, startup or memory cost?

This first pass answers the rendering, language-boundary, large-document and
edit/undo parts of G1. The platform leaves (IME, SAF, AI, release packaging) and
a hardware GPU run are still open.

## Hypothesis

- CrossSwift's `AndroidNativeSurface` hands Rust a real `ANativeWindow`.
- `wgpu` can configure and present to that window on Android GLES.
- Swift can call a plain C ABI with `@_silgen_name`; no generated bindings are
  needed for a small surface/command contract.
- The Rust library and the Swift library can ship as two `.so` files if the
  Swift library records a DT_NEEDED entry for the Rust one.

## Method

Spike at `mobile/spike/`, outside the PhotoCraft Cargo workspace because the
workspace forbids `unsafe` and `wgpu` surface creation is unsafe.

Toolchain:

- Rust 1.100.0, `cargo-ndk` 4.1.2
- Swift 6.4.2 + `swift-6.4.2-RELEASE_android` SDK
- Android NDK 27.3.13750724
- Gradle 9.4.1, AGP 9.0.1, Compose BOM 2026.03.01
- Device: `sdk_gphone16k_arm64` emulator, Android 17 (API 37), arm64-v8a,
  ANGLE/SwiftShader (CPU GL, not a hardware GPU)

Build:

```bash
export ANDROID_HOME="$HOME/Library/Android/sdk"
export ANDROID_NDK_HOME="$ANDROID_HOME/ndk/27.3.13750724"
export SWIFT_TOOLCHAIN_BIN="$HOME/Library/Developer/Toolchains/swift-6.4.2-RELEASE.xctoolchain/usr/bin"
cd mobile/spike/android
./gradlew :app:assembleDebug -PandroidAbis=arm64-v8a
adb install -r app/build/outputs/apk/debug/app-debug.apk
adb shell am start -W -n dev.photocraft.mobile/.PhotoCraftActivity
```

## Result

Pass for the surface + FFI slice.

- The APK installs and launches. Cold start `TotalTime` was 475–528 ms before
  the engine library was linked and 1.1–1.25 s with it, on the emulator.
- `AndroidNativeSurface` is backed by a `TextureView`; Rust receives its
  `ANativeWindow`.
- `wgpu` selected the GLES backend through EGL, configured a surface and
  presented frames. Log: `surface configured 996x1969 format=Rgba8Unorm`.
- The first frame is the expected dark color `(15, 26, 41)` in the screenshot.
- Tapping **Next color** changed the canvas to `(31, 71, 107)`: SwiftUI button →
  Swift → C ABI → Rust state → `wgpu` → Android surface.
- Rotating the emulator destroyed and recreated the surface; attach ran again at
  `2198x630` and the app kept running. The spike's color index resets because it
  lives in the surface state; a real document must live in the engine instead.
- Home and return kept the process (PID unchanged) and did not crash.
- `dumpsys meminfo`: 115 MB PSS before the engine library, 124 MB PSS after
  the engine commands (debug UI, release engine).
- Debug APK: 205 MB with the release engine. Native libraries:
  `libPhotoCraftMobileSpike.so` 58 MB (static Swift stdlib, `.rodata` 37 MB),
  `libphotocraft_mobile_ffi.so` 69 MB (release, stripped),
  `libphotocraft_mobile_spike.so` 8 MB, `libc++_shared.so` 1.2 MB; dex about
  28 MB.

These numbers are from an emulator with a CPU GL driver. They prove the path,
not the final performance.

## Evidence

- `assets/S1-android-first-frame.png` — first frame, dark canvas.
- `assets/S1-android-next-color.png` — after **Next color**.
- `assets/S1-android-rotated.png` — landscape after surface recreation.
- `assets/S1-android-engine-command.png` — after the engine command run.
- `assets/S1-android-document.png` — the real document on the canvas.
- `adb logcat -s PhotoCraftSpike PhotoCraftEngine` — adapter, surface format,
  engine timings and errors.
- `mobile/spike/` — Package.swift, Rust crate, shim, Gradle project, build script.

## Engine cross-compile

Pass, first stage.

```bash
cargo ndk -t arm64-v8a check -p photocraft-engine   # passed, 13m 29s (cold git fetch included)
cargo ndk -t arm64-v8a build -p photocraft-engine   # passed, 3m 07s (dev profile)
```

The whole engine, including `engine-core`, `craft` (automation, keymap,
color-ui, settings, platform), `photocraft-ipp` and the format codecs, compiles
for `aarch64-linux-android`. No `cfg` error and no macOS-only dependency
blocked the build.

Open points:

- `photocraft-ipp` and the desktop preferences/automation code still link on
  mobile. They compile, but they cost size and pull policy we do not want in a
  store app. Gate them behind a `mobile` feature and compare symbols and size.
- An actual cdylib link (a `photocraft-ffi` crate exporting `pc_*`) is still
  needed; `engine` itself is an rlib.
- Release-profile build and LTO have not been measured.

## Engine command through the C ABI

Pass for create, execute and destroy.

`mobile/spike/ffi` is a cdylib over `photocraft-engine` with
`pc_engine_create`, `pc_engine_execute`, `pc_engine_string_free` and
`pc_engine_destroy`. Every entry point catches unwinds and returns a JSON error
instead of letting a panic cross the boundary.

On the emulator, the **Run engine** button in the SwiftUI screen ran:

```text
I PhotoCraftEngine: file.new ok: {"document":0} (session 8 ms, file.new 19 ms)
I PhotoCraftEngine: file.fileInfo ok in 0 ms: {"author":"","authorTitle":"","camera":{},"copyright":"","copyrightStatus":"unknown","copyrightUrl":"","description":"","keywords":[],"title":""}
I PhotoCraftEngine: no.such.command error in 0 ms: unknown command `no.such.command`
```

That is a real 1024×768 document created by the engine on the Android UI
thread, queried by a second command, and a bad command turned into a JSON error
without a panic crossing the boundary.

## Document pixels on the Android surface

Pass for the first visual frame of a real document.

The **Show doc** button runs:

1. `pc_engine_create(1024, 768)` — a real `file.new` with a `#3366cc`
   background.
2. `pc_engine_render_rgba8` — `photocraft_gpu::Compositor` composites the
   document on an Android GLES device, then `readback::render_to_vec` returns
   the pixels. First run: 565 ms on the emulator's CPU GL driver.
3. `pc_spike_upload_image` — the RGBA8 buffer becomes a wgpu texture and a
   fullscreen triangle draws it over the `ANativeWindow`.

The screenshot `assets/S1-android-document.png` shows the canvas at exactly
`(51, 102, 204)` — the document's `#3366cc` — instead of the color-clear value.

This was the first readback path. It has since been replaced by the
zero-readback sink below; the buttons remain as a diagnostic only.

## Zero-readback presentation (S1-15)

The frame path now uses the real compositor sink:

1. `pc_engine_attach` creates the wgpu instance, surface, device, queue and a
   `photocraft_gpu::Compositor` once per surface.
2. `pc_engine_present` calls `Compositor::render(device, queue, doc, bounds, sink)`.
3. For every `ChunkOut`, the sink records a six-vertex blit pass into the
   surface texture, sampling the chunk with `textureLoad` and writing to the
   chunk's rect in normalized device coordinates.
4. `queue.present(frame)` shows the frame. No `render_to_vec`, no pixel buffer
   and no `write_texture` in the frame path.

Measured on the emulator (ANGLE/SwiftShader, CPU GL):

| Case | First frame | Cached frame |
|---|---|---|
| 1024×768, portrait 996×1608 | 77 ms | 3–31 ms |
| 1024×768 after rotation | 109 + 38 ms (re-attach) | 4–14 ms |
| 8192×5464, fit-to-screen | 1362 ms | 336–411 ms |

Screenshot `assets/S1-android-zero-readback.png` samples `(51, 102, 204)` at
the canvas center — the document's `#3366cc` — through the sink path. The
surface format reported by the driver was `Rgba8Unorm`, not an sRGB format;
P-012 stays open for a real color policy.

Log excerpt:

```text
attached 996x1813 format=Rgba8Unorm adapter=...ANGLE... backend=Gl
file.new ok: {"document":0} (session 15 ms, file.new 10 ms)
present ok 996x1813 doc 1024x768 in 143 ms
present ok 996x1608 doc 1024x768 in 48 ms
```

## 45 MP document (S1-07)

`file.new` with 8192×5464:

- `file.new` itself: 5 ms (allocation is lazy).
- First full present: 1362 ms; cached full presents: 411, 357, 336 ms.
- PSS: 133.8 MB before, 159.0 MB after the first frame, 153.8 MB after the
  caches settled. RSS peaked at 207.7 MB. No jetsam, no OOM.
- The 45 MP document still samples to `(51, 102, 204)` at the canvas center.

The cost is not the surface: at fit-to-screen the compositor samples every
document pixel while scaling into a 2056×274 surface. That is why mobile needs
a proxy for navigation (ADR-010, P-034).

## Proxy navigation (S1-07)

The spike now builds a bounded navigation proxy with the same compositor sink
and presents that texture instead of recompositing the document:

- Proxy size: 2048×1366 for an 8192×5464 document (long edge 2048).
- Build: 1685–1936 ms on SwiftShader. This is a real one-time cost; the first
  measurement said 95 ms because the compositor submits asynchronously and the
  function returned after encoding, not after GPU completion (P-037). The
  corrected code waits with `device.poll(wait_indefinitely())`.
- Navigation frame: 9–19 ms per present after the proxy exists (35–41 ms on the
  first present after the build, including surface acquire/swap), versus
  336–411 ms for a full composite — a 20–40× improvement.
- The proxy texture costs 2048×1366×4 ≈ 11 MB; PSS stayed around 150 MB.
- An edit invalidates the proxy; the spike rebuilds the whole proxy
  (45 MP `brightnessContrast`: 240 ms command, 1936 ms rebuild, 41 ms present).
  Incremental tile updates are the next optimization, not a question of
  feasibility.

This is the first hard evidence for the product model: **open pays the
full-resolution cost once; navigation runs on the proxy.** A hardware GPU should
reduce both numbers, but the ratio is architectural.

## Real `.pcraft` round-trip (S1-16)

The **PCTest** button runs the production format crate on the device:

1. `photocraft_format::save_to_bytes(active_doc, SaveOptions::default())`
2. `photocraft_format::load_from_bytes(bytes)`
3. `Session::add_document(loaded, Some("roundtrip.pcraft"))`

Results on the emulator:

| Document | Bundle | Save | Load | Pixel after present |
|---|---:|---:|---:|---|
| 1024×768 solid `#3366cc` | 5,778 B | 13 ms | 1 ms | `(51,102,204)` |
| 8192×5464 solid `#3366cc` | 127,431 B | 13 ms | 1 ms | `(51,102,204)` |

`is_pcraft(&bytes)` is `true`; the bundle is a real ZIP with `manifest.json`.
This proves the codec, manifest and in-memory load path on Android. It does not
prove SAF or the VFS: a picked URI becoming a byte source is S1-17. The bundles
are synthetic solid-color documents, so a real photo `.pcraft` (large tiles,
masks, smart objects) still needs a test.

## Adjustment, undo and redo (S1-08)

The **Adjust +40** button sends
`image.adjustments.brightnessContrast` with `{"brightness":40}` through
`pc_engine_execute`:

- Command: 11 ms.
- Present: 31 ms.
- Center pixel: `(51,102,204)` → `(66,132,232)`.
- `edit.undo`: 0 ms; pixel returns to `(51,102,204)`.
- `edit.redo`: pixel returns to `(66,132,232)`.

Evidence: `assets/S1-android-adjust.png` and `assets/S1-android-undo.png`.
The SwiftUI view held only a status string; `Session` and `Document` stayed in
Rust (ADR-011).

## Lifecycle and surface loss (S1-11)

- Rotating portrait → landscape recreated the `TextureView` surface; the app
  re-attached wgpu and re-presented at 2198×474, then 2056×274. Pixel correct.
- Home → resume re-attached at 2198×474 and re-presented in 49 ms + 4 ms. The
  document survived because it lives in the thread-local session, not in the
  surface state.
- 20 + 40 **Present** taps kept PSS flat at ~141 MB and frame time at 3–14 ms.
  There is no per-present leak; the per-chunk uniform buffer and bind group
  (P-036) are allocation churn, not growth.
- `EGL says it can present to the window but not natively` appears on re-attach;
  it is the emulator's EGL, not a failure.

## Opening a real `.pcraft` through SAF (S1-10)

The Android harness has a `Pick .pcraft` button backed by
`ActivityResultContracts.OpenDocument`. The provider's descriptor is passed
straight to Rust: `contentResolver.openFileDescriptor(uri, "r")` →
`pc_engine_open_pcraft_fd(fd)`. Rust duplicates the fd and reads it, so there is
no cache copy and no invented path. This proves the picker, the fd bridge and
the loader at the same time.

| Document | Open | Rendered result |
|---|---:|---|
| `Triangle.pcraft`, 800×600 | 3 ms from a 21,055-byte fd (23 ms through the older cache path) | White background, red triangle; 15,231 strong red pixels |
| `Red.pcraft`, 400×300 | 6 ms (21 ms on a cold run) | Solid `(230,26,26)`, 744,012 pixels — exactly the 4:3 canvas |

S1-17 remains partial only for a truly streamed multi-gigabyte file; a normal
`.pcraft` is opened from the picked descriptor today.

Getting there exposed three surface bugs that the single-document spike could
not see:

- **P-039** — the clear pass lived inside the first chunk sink, so a render
  that produced no chunk presented the previous frame. The surface is now
  cleared in its own pass before `Compositor::render`, and the sink blits with
  `LoadOp::Load`.
- **P-040** — `ChunkOut.texture` is page-sized (1024×1024 for a 1024×768
  document) while `ChunkOut.rect` names the part holding this chunk. Sampling
  the whole texture squashed the document and added a black band. The blit now
  samples `rect / textureSize`.
- **P-041** — an EGL window surface keeps the size it was created with.
  `surface.configure(996×1608)` after an initial 996×1813 attach still drew into
  the old geometry, and `TextureView` stretched 1813 rows into 1608. A size
  change now detaches and re-attaches the surface.

A fourth trap is in the fixtures: a shape layer built outside the app has
`ShapeLayer.cache: None` and composites as nothing (P-042). The generator now
fills the cache with `photocraft_vector::render_shape`, and the same document
renders identically on macOS (`cargo run --example render_probe`).

Evidence: `assets/S1-android-document.png` (corrected 4:3 frame, 996×747),
`assets/S1-android-pcraft-triangle.png`, `assets/S1-android-pcraft-red.png`.

## Panic containment (S1-04)

`pc_engine_execute("debug.panic", {})` (a spike-only command) panics inside the
command path. The FFI's `catch_unwind` catches it and returns
`{"ok":false,"error":"engine panicked"}`; logcat shows `debug.panic panicked`
and the PID survives. No unwind crosses into Swift or the JVM.

## Crash symbolication (S1-12)

Two deliberate native crashes, both from the debug APK:

- **Rust:** `pc_engine_crash_probe` writes through a null pointer. Tombstone:
  `Fatal signal 11 (SIGSEGV) ... fault addr 0x0 (write)` with
  `pc_engine_crash_probe+36` inside `libphotocraft_mobile_ffi.so` and
  `Java_dev_photocraft_mobile_PhotoCraftActivity_nativeCrashRust+8` in the
  Swift library.
- **Swift:** a force-unwrapped nil returns `Fatal signal 5 (SIGTRAP)`.
  `ndk-stack` resolves the frame to
  `PhotoCraftDemo.swift:374:19` and the message
  `Swift runtime failure: Unexpectedly found nil while unwrapping an Optional value`.

Both tombstones were pulled from `/data/tombstones` and symbolized with
`ndk-stack -sym mobile/spike/symbols/arm64-v8a`. The Swift library carries
DWARF; the release Rust library is stripped, so its frame resolves to the
function and offset but not file:line. A release symbol package must keep an
unstripped or split-debug `.so` next to the stripped one.

Getting the buttons to fire exposed a UI trap: the diagnostic row sat under the
status bar in the edge-to-edge Compose window. `uiautomator` reported the button
bounds, but every tap went to the system window. `windowInsetsPadding(
WindowInsets.statusBars)` fixed it (P-046). This is the kind of platform detail
the demo exists to find.

## Remaining G1 work

- S1-09 Chinese IME; S1-14 one AI mask.
- S1-17 is now a direct fd path (`pc_engine_open_pcraft_fd`, dup + read +
  `load_from_bytes`); remaining is true streaming for very large files.
- Keep a Rust debug-info symbol package for release crash reports.
- Re-run the frame numbers on a hardware GPU before quoting a performance
  budget.

The `photocraft-ffi` crate lives outside the PhotoCraft workspace for now
because the workspace forbids `unsafe`. Its `Cargo.toml` repeats the workspace
`[patch.crates-io]` block; without it the PDF codec builds against the wrong
`hayro` and fails.

Sizes: the release engine FFI is 69 MiB stripped (90 MiB unstripped; 72 MB
decimal in the APK), the Swift library 61 MB in the APK, the spike library
8 MB; the debug APK is 205 MB and the R8 arm64 release APK is 138 MB. Debug engine
builds carry a 1.3 GB `.so`; always build the FFI with `--release`
(P-032). The Android build script now builds and strips it automatically;
`SKIP_ENGINE_FFI=1` reuses the staged library for UI-only iterations.

## Release packaging (S1-13)

The first release measurement uses R8, resource shrinking, an arm64-only split
and a local debug keystore (not a shipping key):

| Artifact | Size |
|---|---:|
| Debug APK | 205 MB |
| Release APK (arm64, R8) | 138 MB |
| Release APK (arm64, R8 + thin LTO) | **121 MB** |
| `libphotocraft_mobile_ffi.so` after LTO | 54 MB |
| `libPhotoCraftMobileSpike.so` (Swift) | 61 MB |
| `libphotocraft_mobile_spike.so` | 8 MB |
| `classes.dex` after R8 | 2.4 MB |

Rust profile: `opt-level = "s"`, `lto = "thin"`, `codegen-units = 1`. The cold
build took 5m10s; the FFI dropped from 69 MiB to 52 MiB stripped. `panic =
"abort"` is deliberately not used: the FFI relies on `catch_unwind` to keep a
Rust panic from crossing into Swift.

Cold start on the emulator: first launch after install 3.5 s (dexopt/verification),
then steady force-stop launches 0.15–0.21 s `TotalTime`; engine attach and
`file.new` take 6 ms, and the first canvas appears at ~0.25–0.4 s. The release
build still passes the 45 MP proxy path and the `.pcraft` round-trip, so R8 and
LTO did not break the JNI surface.

The 150 MB and 2 s targets are met with headroom. Mobile feature gates and Swift
`-Osize` are the remaining size work, not a blocker (P-038).

## Decision

Pass for the G1 rendering, FFI, large-document and edit/undo slice. The engine
owns the document; the UI only sends commands and presents frames. Continue with
the platform leaves, then freeze the contract for iOS.

The two-library layout is fine, but only if the Swift library links the Rust
library by name (DT_NEEDED). Loading the two libraries from Kotlin is not enough:
the loader cannot resolve Swift's undefined symbols from a separately loaded
library. See P-022.

## Follow-ups

- Add the proxy path and re-measure 45 MP navigation on a hardware GPU (P-034).
- Test Chinese IME and a `.pcraft`/PSD streamed through the VFS (S1-09,
  S1-17).
- Cache or dynamic-offset the blit resources before pan/zoom (P-036).
- Test crash symbolication (S1-12) and one AI mask overlay (S1-14).
- Start release-size work: Rust LTO/`panic=abort`/mobile feature gates and Swift
  `-Osize`; 138 MB is under the target but leaves little headroom (P-038).
- Prefetch the git dependencies on new machines (P-030).
- Re-run on a hardware Android device with a real Vulkan/GLES GPU.
