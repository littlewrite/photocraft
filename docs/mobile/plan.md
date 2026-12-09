# Mobile plan and task board

**Last updated:** 2026-12-06
**Current gate:** G7 — mobile product shell and v3 implementation; remaining hardware, contract and large-file work stays tracked below.
**Status:** Android rendering + FFI + engine slice passes on the emulator: zero-readback surface, 45 MP document, adjustment/undo, lifecycle. The iOS canvas slice also passes on the iPad simulator: CAMetalLayer + wgpu, real `.pcraft` open, adjustment/undo through the same C ABI. AI runs real platform backends (Vision on iPhone, ML Kit on Android); the shared camera page (live view, circular dial, timer/shutter rows, tap-to-focus and white balance) runs on iPad, iPhone SE and the Android emulator over the `camera.*` command + event contract; text input creates real type layers on both hosts. Real camera transport now passes on both hosts: PTP/IP over Wi-Fi drives the ZV-E10 from macOS and from a real iPhone (95 properties, live view 8 fps, S1 focus). IME, AI mask and the hardware-GPU run are closed: iOS composition passes on a real iPhone and Android composition/commit passes on a Xiaomi Pad (Adreno 732, Vulkan). macOS USB control now passes through ImageCaptureCore (SDIO 1–3, PC transfer, 3240-byte property packet), and Android USB now captures: the ZV-E10 shutter over `0x9207` returns a complete 6000×3376 JPEG in 10.5 s. Still open: USB tethering on a phone (the iPhone ImageCaptureCore leg), HarmonyOS camera, and very-large-file streaming (S1-17). The product shell has started (G7): the layers panel now selects, renames, reorders, duplicates, deletes, locks and sets opacity/blend, a canvas Move drag translates a layer as one undo step, and a shared Transform panel applies scale/rotation through one `edit.transform` per apply (M7-01, M7-03). A headless XCUITest suite now drives the hand-built app on the iPad and iPhone SE simulators; twenty-four flows cover adjust, camera (page, shutter, dial, focus, white balance, landscape, Wi-Fi form), AI face, pose, subject mask and its adjustment, crop, text, save, export (studio and 20 MP), layer edits/structure, both transform paths, background/rotation and the photo picker (S18–S21, S27–S29). The portable tether core now exists in Rust (`mobile/tether`): PTP/IP init and event channels, the Sony SDIO handshake, property descriptors, S1/S2, live view and the neutral camera mapping, pinned by 15 tests (S22/S23). `camera.*` now opens an explicit Wi-Fi body through that core and keeps the simulator for fixtures; a per-thread camera worker owns every Wi-Fi session, the page has a manual host/port form, and a failed connect arrives as a `camera.error` event instead of blocking the UI (S24). Live-view display and captured-file fetch are closed on the simulators (S25/S26); Android's phone USB tether leg remains open.

## Principles

1. **Feasibility before features.** A demo that proves the risky path is worth
   more than a polished screen on an unproven runtime.
2. **One vertical slice at a time.** Android first, iOS second, Harmony last.
3. **Measure, do not assume.** Every gate has numbers; a gate without evidence is
   not passed.
4. **Keep the desktop green.** Mobile work must not change desktop behavior in
   the default build.
5. **Record the pitfall before fixing it.** The fix is not complete until
   [pitfalls.md](pitfalls.md) is updated.
6. **Stop at a failed gate.** If a gate fails, change the plan or the platform
   choice. Do not push feature work through a broken foundation.

## Gates

| Gate | Goal | Timebox | Pass condition |
|---|---|---|---|
| G0 | Docs, environment, baselines | 1–2 days | Toolchains known; CrossSwift and PhotoCraft build baselines recorded |
| G1 | Android vertical slice | 2–3 weeks | Real document opens, renders and edits through the C ABI at acceptable speed |
| G2 | iOS canvas and platform leaves | 2 weeks | CAMetalLayer + wgpu + Vision + document picker + Chinese IME work |
| G3 | HarmonyOS canvas spike | 2 weeks | XComponent + wgpu GLES frame; one HMS AI call; USB/Wi-Fi probe |
| G4 | Contract freeze and first mobile MVP | 4–6 weeks | One platform has a usable core workflow; contract v1 is frozen |
| G5 | Second platform and beta hardening | 4–8 weeks | Two platforms share the contract; crash/memory/store checks pass |

A failed gate produces a written decision in [decisions.md](decisions.md). The
fallback is allowed: Android can fall back to Compose, Harmony can fall back to
native ArkUI, and the engine contract remains.

## G0 — Documentation and baseline

| ID | Priority | Task | Status | Acceptance / evidence |
|---|---|---|---|---|
| M0-01 | P0 | Create the mobile doc set | DONE | `docs/mobile/` exists and is linked from `docs/contributing.md` |
| M0-02 | P0 | Activate the pinned Rust 1.100.0 toolchain and install mobile targets | DONE | `rustc -V` = 1.100.0; std for `aarch64-linux-android`, `x86_64-linux-android`, `aarch64-apple-ios` present in the toolchain |
| M0-03 | P0 | Install/verify `cargo-ndk`, Android NDK, `adb` and a test device | DONE | cargo-ndk 4.1.2; NDK 27.3.13750724; `emulator-5554` |
| M0-04 | P0 | Build PhotoCraft desktop baseline | TODO | `cargo build -p photocraft` and `cargo test -p photocraft-doc` pass; record warnings |
| M0-05 | P1 | Build CrossSwift `Counter` for macOS | TODO | `swift run Counter` launches; record startup and binary size |
| M0-06 | P0 | Build a CrossSwift SwiftUI APK for Android | DONE | `mobile/` APK installs, launches on the emulator (cold start 475–528 ms); see S1 report |
| M0-07 | P0 | Add the missing `nativeapi` sibling if needed | DONE | No `../nativeapi`; Swift 6.4.2 + Android SDK builds and runs the Android-only path |
| M0-08 | P1 | Choose the first Android test device | DONE | Emulator `sdk_gphone16k_arm64`, Android 17/API 37, arm64-v8a, ANGLE/SwiftShader (CPU). Hardware device still needed for performance |
| M0-09 | P1 | Record the current CrossSwift commit | DONE | `ad6055d` (2026-12-04). Pin this commit in the mobile branch; upgrade only with the S1 regression |

### G0 exit checklist

- [ ] Toolchain versions recorded.
- [ ] Desktop build and one test suite pass.
- [ ] CrossSwift macOS sample runs.
- [ ] CrossSwift Android sample runs.
- [ ] Test device recorded.
- [ ] Any setup pitfall added to [pitfalls.md](pitfalls.md).

## G1 — Android vertical slice

This is the decisive experiment. Do not build the full UI before it passes.

### G1 tasks

| ID | Priority | Task | Status | Acceptance / evidence |
|---|---|---|---|---|
| S1-01 | P0 | Add `mobile` feature gates to `engine-core` | PARTIAL | Everything compiles on Android without gates; printing and desktop prefs still link. Gate for size/policy and compare symbols |
| S1-02 | P0 | Compile the engine for `aarch64-linux-android` | DONE | `cargo ndk -t arm64-v8a check` (13m29s cold) and `build` (3m07s, dev) both succeed; release/LTO still to measure |
| S1-03 | P0 | Create `photocraft-ffi` with the C ABI | DONE | `pc_engine_abi_version`, create, execute, string free and destroy verified on the emulator; events poll through `pc_engine_poll_event`, and AI jobs poll/cancel through `pc_ai_job_poll/cancel` (12 Rust tests) |
| S1-04 | P0 | Add panic containment and error mapping | DONE | Every entry point catches unwinds; `debug.panic` through `pc_engine_execute` logs `debug.panic panicked`, returns `{"ok":false,"error":"engine panicked"}`, and the process stays alive on the emulator |
| S1-05 | P0 | Add surface attach/detach/redraw | DONE (spike) | wgpu clears and presents on the Android surface; SwiftUI button changes the color; rotation recreates the surface. Evidence in `spikes/S1-android-vertical-slice.md` |
| S1-06 | P0 | Open a small document and render it | DONE | A real `file.new` document composites straight into the surface with no CPU readback; screenshot pixel `(51,102,204)`; first frame 77 ms, later frames 3–31 ms on CPU GL. Evidence: `spikes/assets/S1-android-zero-readback.png` |
| S1-07 | P0 | Open a 45MP image and use the proxy path | DONE | 8192×5464: full composite 1362 ms first / 336–411 ms cached; 2048×1366 proxy builds in 1685–1936 ms, then presents in 9–19 ms (20–40× faster); PSS ~150 MB, no OOM. Incremental proxy invalidation still needed (P-034) |
| S1-08 | P0 | Run one adjustment through the C ABI | DONE | `brightnessContrast +40` (11 ms) changed `(51,102,204)`→`(66,132,232)`; `edit.undo` restored the pixel, `edit.redo` reapplied it; the UI holds no document state |
| S1-09 | P0 | Test Chinese IME in a text field | DONE (spike) | **iOS real iPhone:** the Text panel recorded the full pinyin trail `n → ni → ni h → … → nihao → 你好` (intermediate values carry U+2006 between syllables), committed `U+4F60 U+597D`, and `type.create` created layers 14/15/16. **Android Xiaomi Pad (2410CRP4CC, Android 15):** the system keyboard committed `你好` (`U+4F60 U+597D`) and `type.create` returned `{"ok":true,…"layer":6}` then layer 7; logcat `PhotoCraftText` records every binding change. The emulator image's missing pinyin pack is an emulator-only limitation (P-063/P-064, closed) |
| S1-10 | P0 | Test a Kotlin SAF file picker | DONE | `ActivityResultContracts.OpenDocument` returns a URI and the engine opens the real `.pcraft` behind it: `Triangle` 800×600 (3 ms from the picked fd), `Red` 400×300 in 6 ms; pixels and geometry verified. The fd path replaced the earlier cache copy (S1-17) |
| S1-11 | P0 | Test background/foreground and surface loss | DONE | Rotation and background/resume recreate the surface and re-attach wgpu; the document survives; pixel stays correct; 20+40 presents plateaued PSS at ~141 MB (no leak) |
| S1-12 | P1 | Test crash symbolication | DONE | Rust null-write probe → SIGSEGV with `pc_engine_crash_probe+36` and `Java_..._nativeCrashRust+8`; Swift force-unwrap → SIGTRAP with `PhotoCraftDemo.swift:374:19` and the runtime message; `ndk-stack` against the unstripped symbols resolves both. Rust file:line needs a debug-info symbol package |
| S1-13 | P1 | Measure APK size and startup | DONE | Release arm64 APK **121 MB** with R8 + thin LTO (FFI 54 MB, Swift 61 MB, spike 8 MB, dex 2.4 MB); steady launch TotalTime 0.15–0.21 s, first canvas ~0.25–0.4 s; first install 3.5 s. Under the 150 MB and 2 s targets; mobile feature gates still needed for headroom (P-038) |
| S1-14 | P1 | Test one AI mask overlay | DONE (spike) | Mask arrives as an engine result and renders on the canvas, not through SwiftUI state. **Android:** ML Kit selfie segmentation on `portrait.pcraft` produced an 825×1100 GRAY8 mask (2.2% foreground), `pc_ai_job_complete_mask` stored it, `pc_ai_job_apply_mask` attached it to the active layer, and the composited snapshot was 95% transparent. **iOS real iPhone 16 Pro:** the Metal surface attached at 1134×1711, `VNGeneratePersonSegmentationRequest` returned a 1512×2016 mask, the job completed, and the masked composite was 95% transparent with foreground bbox `387,570–653,901` — matching macOS Vision on the same image. Mask pixels go engine → layer mask → compositor, never through SwiftUI state. Detail: `spikes/S6-ai-mask.md` |
| S1-15 | P0 | Present engine chunks without CPU readback | DONE | `Compositor::render` sink records a blit pass per chunk into the surface texture; the frame path never calls `render_to_vec`; 45 MP and adjustment frames verified |
| S1-16 | P0 | Round-trip a real `.pcraft` bundle on Android | DONE | Save active doc to bytes (`save_to_bytes`), load it back (`load_from_bytes`), make it active; 1024×768: 5,778 bytes, save 13 ms, load 1 ms; 8192×5464: 127,431 bytes, save 13 ms, load 1 ms; pixel stays `(51,102,204)` |
| S1-17 | P0 | Open a `.pcraft`/PSD through a SAF URI and the engine VFS | PARTIAL | The picker's `ParcelFileDescriptor` now reaches Rust directly (`pc_engine_open_pcraft_fd`, dup + read + `load_from_bytes`): `Triangle` 800×600 opens in 3 ms from a 21,055-byte fd, no cache copy, no fake POSIX path. Remaining: stream a very large file through the VFS instead of reading it into memory |

### G1 acceptance numbers

**Scope decision (2026-12-04):** this phase validates *can it run*, not a
performance matrix. Timings below are recorded as run evidence for the
frame path; no cross-scheme benchmark or GPU-vs-CPU comparison is in scope
until the product flow exists. Optimize only when a real flow is slow.

These are starting budgets, not promises. Adjust with evidence and record why.

| Metric | Target | Notes |
|---|---:|---|
| Pan/zoom on a proxy | 60 fps | Use Choreographer/vsync; measure p95 frame time |
| 45MP open | < 5 s to first useful frame | Proxy preview first; full-res in background |
| Peak memory | < 1.5 GB | Record device RAM and jetsam threshold |
| Cold start | < 2 s | From tap to first usable canvas |
| APK size | < 150 MB | arm64 only for the slice; ABI splits later |
| Cross-language crashes | 0 | No panic across FFI; no use-after-free |
| Chinese IME | Pass | Composition and commit verified on device |
| File open | Pass | SAF URI -> VFS -> engine, no fake POSIX path |

### G1 decision

- **Pass:** proceed to G2 and freeze the first C ABI shape.
- **Fail on performance:** keep CrossSwift for panels but add a `SurfaceView`
  canvas variant or move the canvas to a native view.
- **Fail on toolchain/startup/size:** Android falls back to Compose; keep the
  C ABI and engine.
- **Fail on IME/file access:** fix the platform leaf; do not weaken the engine
  contract.

**Current status:** conditional pass on the emulator. Surface, zero-readback
rendering, 45 MP document + proxy navigation, adjustment/undo, lifecycle,
panic containment, crash symbolication and a picked-fd `.pcraft` open have
evidence. S1-17 now hands the picker's descriptor to Rust directly; true
streaming for very large files is the remaining piece. Do not freeze the C ABI
until S1-09 (IME), S1-14 (one AI mask) and a hardware-GPU frame run close. The
G2/G3 canvas slices have started and pass; their platform leaves are separate
tasks. The remaining proxy work is incremental tile invalidation so an edit
does not rebuild the whole proxy (P-034).

## G2 — iOS canvas and platform leaves

| ID | Priority | Task | Status | Acceptance / evidence |
|---|---|---|---|---|
| S2-01 | P0 | `UIViewRepresentable` + `CAMetalLayer` + wgpu | DONE (spike) | `attached 2016x2343 format=Bgra8Unorm ... backend=Metal`; 1024×768 renders `(51,102,204)` at exactly 4:3; `Triangle.pcraft` and `Red.pcraft` open; adjust/undo/redo verified by pixel. Evidence: `spikes/S1-ios-vertical-slice.md` |
| S2-02 | P0 | Surface resize, background and foreground | PARTIAL (iOS functional checks pass; leak check open) | SwiftUI layout changes re-attach the layer (the attach log shows 2016×2342 then 2016×2343 without losing the document). `testBackgroundForegroundKeepsDocument` returns with `图层 7` unchanged and `testRotationKeepsEditorUsable` passes at 667×375 after P-115; drawable-leak measurement is still TODO (S28) |
| S2-03 | P0 | Vision/Core ML backend smoke test | DONE (real iPhone) | The same `VisionBackend` runs through the engine job contract on an iPhone 16 Pro / iOS 18.7.7: face, pose and torso each return 1 region on the private portrait fixture. The simulator cannot build a Vision inference context, so this check is device-only |
| S2-04 | P0 | `UIDocumentPicker` + security-scoped URL | DONE (spike) | `Open…` uses SwiftUI `fileImporter` for `.pcraft`; the picked URL is opened with `startAccessingSecurityScopedResource`, handed to `pc_engine_open_pcraft_fd`, and `Save` writes back through `pc_engine_save_pcraft_fd`. The system picker opens (`spikes/assets/S2-ios-picker.png`); the same URL path runs end to end in `pick-flow`: copy `studio.pcraft` to Documents, open, brightness −20, save back 60,908 bytes, reopen and see the darker pixels (`spikes/assets/S2-ios-pick-flow.png`) |
| S2-05 | P0 | Chinese IME and text overlay | DONE (device) | `TextPanel` is the native `TextField` + `type.create`. On a real iPhone the system Pinyin keyboard composed `nihao` and committed `你好` (`U+4F60 U+597D`), and `type.create` returned layer 14 with bounds `[124,200,1103,300]`; further commits created layers 15/16. The same run wrote `Documents/ime_log.txt` and `text_layer.png` (1600×1200). The simulator `text-flow` already OCRed `你好 PhotoCraft` on the canvas |
| S2-06 | P1 | PencilKit/touch/pressure path | TODO | A brush stroke matches the engine's expected input |
| S2-07 | P1 | Memory warning and background save | TODO | Cache drops; document survives; no data loss |

## G3 — HarmonyOS canvas spike

| ID | Priority | Task | Status | Acceptance / evidence |
|---|---|---|---|---|
| S3-01 | P0 | Add an XComponent host to the CrossSwift Harmony sample | DONE (native ArkUI) | A minimal HAP at `mobile/harmony` mounts an ArkTS `XComponent(type: surface)`, loads a NAPI module and receives `OHNativeWindow`. The CrossSwift host itself is still unproven: `SwiftUIHarmony` does not expose the surface, and its runtime probe needs absent checkouts |
| S3-02 | P0 | Pass the native window to Rust and create a wgpu GLES surface | DONE (spike) | `pc_engine_attach/create/present` all return 0 on the OHOS window; the 1024×768 document renders `#3366cc` as `(50,102,204)` in a 1650×1237 (4:3) rect. `brightnessContrast -40` → `(39,79,167)`, undo → `(50,102,204)`, redo → `(39,79,167)` |
| S3-03 | P0 | Touch, resize and foreground/background | TODO | No crash; surface recreates. This pass only proves the first surface |
| S3-04 | P0 | HMS ML Kit or MindSpore Lite smoke test | TODO | One result returns to the engine |
| S3-05 | P1 | USB/Wi-Fi transport probe | TODO | Device enumeration or a TCP/HTTP probe works |
| S3-06 | P1 | HAP size, signing, startup and crash log | PARTIAL | Unsigned debug HAP 53 MB (FFI .so 52 MB stripped); crash log path `/data/log/faultlog/faultlogger`; startup and release signing still TODO |

### G3 decision

- **Pass:** schedule Harmony after the first mobile MVP.
- **Fail on surface:** keep Harmony deferred; prototype native ArkUI shell later.
- **Fail on toolchain:** do not put Harmony on the critical path.

## G4 — Contract freeze and first mobile MVP

Only start after G1 passes.

| ID | Priority | Task | Status | Acceptance / evidence |
|---|---|---|---|---|
| S4-01 | P0 | Freeze C ABI v1 and command schema v1 | PARTIAL | Header `mobile/ffi/include/photocraft_mobile.h` declares all 37 exported symbols (compile-checked, none missing) and [contract.md](contract.md) records versioning, ownership, threads and the command envelope. Remaining: the event and platform-service lists once S4-02/S4-03 land |
| S4-02 | P0 | Define the event model | TODO | Progress, error, document-changed, surface-lost, AI-result |
| S4-03 | P0 | Define the platform service ABI | TODO | File, photo, camera, USB transport, share, lifecycle |
| S4-04 | P0 | Implement the mobile tool subset | PARTIAL | Crop ships on both hosts: a drawn frame maps through `pc_engine_view_transform` to `image.crop` (Studio 1600×1200 → 700×500 at (100, 80) on iOS, 788×788 at (414, 36) on Android); undo restores the canvas, redo re-applies. Move, brush and selection remain |
| S4-05 | P0 | Implement snapshot-based rendering | TODO | UI never shares `Session`; render thread reads a snapshot |
| S4-06 | P1 | Add the AI job skeleton | TODO | One shared model and one platform backend behind a trait |
| S4-07 | P1 | Add the tether skeleton | DONE (skeleton; host wiring in S4-07b) | `mobile/tether` is a std-only Rust crate: `Link`/`LinkFactory` (the platform supplies whole-packet control and event connections), all six initiator formats with fallback, the Sony SDIO 1–3 handshake with the `0x2003` OpenSession fallback, `0x9204`/`0x9205` properties, `0x9207` S1/S2, live view on `0xFFFFC002`, the `0xFFFFC003` captured-image package, and the `pc-ptpip-replay 1` transcript. 13 tests cover the handshake byte for byte, a refused-init fallback, property forms 0/1/2, Sony write framing and a TCP header split from its body; clippy is clean, and `cargo check` passes for `aarch64-apple-ios` and `aarch64-linux-android`. Still open: route `camera.*` through it and add USB/Network.framework adapters. Detail: `spikes/S22-tether-skeleton.md` |
| S4-07b | P1 | Route `camera.*` through the tether | DONE (device-independent; hardware pass open) | `camera.open {}` keeps the simulated body; `camera.open {"mode":"wifi","host":…,"port":15740}` opens `TetherCamera`. Sony descriptors map to shutter/aperture/ISO/EV/WB, writes use the body's own choices and confirm by `0x9204` read-back, and snapshots carry `simulated/model/propertyCount`. 15 tether tests, 22 FFI tests including a loopback Sony server, iOS 18/18 on both fixed simulators, Android arm64 build. Live view, captured-file fetch, product connection UI and an off-thread camera worker remain. Detail: `spikes/S23-camera-ffi-tether.md` |
| S4-07c | P1 | Camera worker and manual Wi-Fi form | DONE (simulator + loopback; hardware pass open) | Wi-Fi open/set/focus/capture queue to a per-thread `photocraft-camera` worker and answer `pending` + events. A stalled-socket test returns in <250 ms; the shared host/port form reports `连接失败` without freezing. 16 tether + 24 FFI tests, iOS 19/19 on iPad and iPhone SE, Android arm64 build. Live view and `0xFFFFC003` fetch remain. Detail: `spikes/S24-camera-worker.md` |
| S4-08 | P1 | Add crash, logging and metrics hooks | TODO | Rust/Swift/Kotlin traces correlate by session id |
| S4-09 | P0 | Layers panel on both demo hosts | DONE (spike) | `layer.list` (flat) renders a list; select, show/hide, new, duplicate and delete all go through `pc_engine_execute` on Android and iOS. iOS sheet OCR: `Layers (2)`, `Layer 1`, `Background`; Android: `Layers (1)`, `Background`. Evidence: task log 2026-12-04 |
| S4-10 | P0 | Open a multi-layer scene fixture | DONE (spike) | `fixtures/studio.pcraft` (1600×1200, background + two nested groups, 6 shapes): iOS opens in 27 ms, Android in 16 ms; `layer.list` reports 7 rows with depth 0/1; all four shape colours sampled exactly on both hosts |
| S4-11 | P0 | Viewport FFI: zoom and pan | DONE (spike) | `pc_engine_set_viewport(zoom, panX, panY)` shared by the full and proxy present paths; Android 2× + pan +300 moved the red centre from x=540 to x=840, iOS 2× + pan +480 moved it from 1008 to 1488; `Fit`/`2×`/`½×`/`Pan →` buttons |
| S4-11b | P0 | Touch pan/pinch gestures | PARTIAL | One-finger drag pans on Android (adb swipe 300 px → the red centre moved 540→240, 1:1 surface pixels) and is wired on iOS but not driven there (no touch injection). Pinch is not available: CrossSwift has no `MagnificationGesture`, so two-finger zoom needs custom input handling |
| S4-12 | P1 | Save from the mobile UI | DONE (spike) | `pc_engine_save_pcraft_fd` / `pc_engine_save_pcraft_path`; Android SaveTest wrote 60,908 bytes in 27 ms and reopened that file in 7 ms; iOS wrote the same size to Documents in 47 ms and reopened in 18 ms. Android also has a SAF `CreateDocument` button |


## G5 — Second platform and beta hardening

- Second platform uses the frozen contract; no engine fork.
- Crash-free sessions, memory, startup and store review measured.
- Camera/USB QA matrix limited to tested models.
- Model download/licensing and privacy review complete.

## G6 — Camera control and AI (started 2026-12-04)

| ID | Priority | Task | Status | Acceptance / evidence |
|---|---|---|---|---|
| S6-01 | P0 | Shared camera capture page | DONE (simulator UI; transport separate) | `CameraPanel.swift` is shared by both hosts: full 4:3 preview with grid/AF/LIVE/exposure, four parameter chips, a four-band circular dial, `照片 / 3 秒 / 10 秒`, album–shutter–settings, settings sheet and transfer status. Every value comes from `camera.*`; the shutter is a sibling of the mode row. iPad and iPhone SE show `ZV-E10 模拟`, `LIVE`, `1/250 f/4 ISO 6400`, all three timer modes and `已传输 1 张 · 相机已连接 · 模拟机身`. Detail: `spikes/S17-camera-page.md` |
| S6-02 | P0 | Port the capture page to CrossSwift/Android | DONE (spike) | The same shared page runs on the Android emulator. A clean launch and ring drag `717,1603 → 667,1699` changed the preview from `f/4` to `f/5.6`; 3 秒 showed a countdown, then `1 张` and `已传输 1 张 · 已拍摄 · 模拟机身`. CrossSwift does not paint custom arcs or trimmed circles reliably, so the ring is a full circle plus offset tick capsules and applies the drag endpoint in `onEnded` (P-094/P-095) |
| S6-03 | P0 | Camera command and event contract | DONE | All four operations now route through `pc_engine_execute("camera.open/state/set/capture")`; `pc_engine_poll_event` returns `camera.status` / `camera.captured`, and both the iOS host and the Android/SwiftUI dial drain it after every command. Consecutive status events coalesce and the queue is capped at 16 (P-062); 12 Rust tests pass, including `drag_burst_coalesces_status_events` and `event_queue_is_bounded`. iOS simulator log: `camera capture 1 (simulated)` then `ios spike: camera event captured`; Android OCR: `Captured 1 (simulated)`. Legacy `pc_camera_*` remain as wrappers for older callers |
| S6-04 | P0 | First real transport | DONE (Wi-Fi + USB spike) | **Wi-Fi PTP/IP runs on macOS and on a real iPhone against the ZV-E10.** `mobile/tools/macos-ptpip-probe` (Python) and `mobile/tools/iphone-camera-probe/WifiProbe.swift` (BSD sockets on the phone, no Mac) speak the same sequence: init (`standard`) → event channel → OpenSession → SDIO 1–3 → 95 properties. Measured: battery 94→86→79 % across runs (live data), `0x5007` aperture f/22, `0xD20D` shutter, `0xD21E` ISO 400→800 written with polled read-back, live view 1024×576 at 6–9 fps on both hosts (41 frames/5 s, avg 149 KB per frame on the iPhone), S1 half press answering `0x2001` with `0xC20C` focus events on macOS. Pitfalls found and fixed: whole-packet reads (P-065), write-then-poll read-back (P-066), stable client GUID (P-068), iOS Local Network grant (P-067). USB path (`iphone-camera-probe`, ImageCaptureCore) builds and installs. **macOS USB measured in this spike:** `mobile/tools/macos-usb-probe` finds `054C:0D97`, opens an ImageCaptureCore session, reads `Sony Corporation ZV-E10 firmware 2.00`, completes SDIO 1–3 after `ExtendedDeviceInfo 0x9202`, sets PC transfer/store destination, and receives a 3240-byte property packet. USB writes are then verified by read-back: `0xD26A` 2→1→2, ISO 400→800→400, and EV +0.3 (with Auto ISO), while live view returns a 1024×576 JPEG directly from StartLiveView. The shutter was not pressed. Direct IOKit is blocked by `ptpcamerad` (P-072); SDIO 3 needs extended info first (P-073), and form-2 properties carry two value lists (P-076). `Compositor/IO` is the read-only protocol reference |
| S6-05 | P0 | AI job API | DONE (spike mock) | `pc_ai_job_start/poll/cancel` with `running → done/cancelled`, progress and normalized boxes. Android and iOS both show `face · done 100%` with two face boxes; Android cancel shows `pose · cancelled 0%`. Deterministic mock only: no model, no mask pixels. Screenshots: `spikes/assets/S6-ai-ios.png`, `S6-ai-android.png` |
| S6-06 | P0 | Face / pose / torso backend | DONE (spike) | iOS: Apple Vision through the engine job on a real iPhone gives face/pose/torso 1 region each. Android: bundled ML Kit (face 16.1.7, pose 18.0.0-beta5) gives face 1, person 1 and torso 1 on the same portrait; `DynamiteModule` selects the local model, so no Play services. Harmony uses HMS AI later |
| S6-07 | P0 | AI result overlay on the canvas | DONE (spike) | `pc_engine_view_transform` (ABI v2) returns scale/origin/surface size from a thread-safe metrics snapshot; both hosts map normalized boxes to canvas points. iOS draws both face boxes; Android box edges land within 1–3 px of the computed rects. Screenshots: `spikes/assets/S6-ai-overlay-ios.png`, `S6-ai-overlay-android.png`. Mask handles now pass: `pc_ai_job_complete_mask` + `pc_ai_job_apply_mask` carry a GRAY8 mask into a layer mask on Android; pixels are not in UI state |

## G7 — Mobile product shell (B: full editing, started 2026-12-05)

The spike proved the runtime; this gate turns the button wall into the app a
phone user would keep. Full editing (option B) on iOS and Android remains the
scope. The current product review target is v4.1 at `prototypes/product/` (2026-12-07),
awaiting review; this does not mark native implementation as aligned or accepted.
The prior v3 direction (2026-12-06) established these implementation goals:
capture results are the camera page's main content, batch processing is general
editing with optional model steps, and phone/pad frames share rules driven by
available window size. The earlier radial-camera-only shell is superseded.
The existing editor panels are being integrated into this product shell.

| ID | Priority | Task | Status | Acceptance / evidence |
|---|---|---|---|---|
| M7-01 | P0 | Layers panel v2 | DONE (Android emulator + iOS simulator; pad pending) | Rows carry eye, selection, lock, opacity and blend; the detail block renames, moves, locks, changes opacity in −10/+10 steps and picks a blend chip. `layer.list` rows now include `opacity`, `blend` and `locked`. Android script (new layer → rename 测试层 → 0.4 multiply → lock → sendBackward → undo → redo → unlock → list) all `ok`; taps moved 40 % → 70 %, switched to 滤色 and locked. The same `LayersPanel.swift` compiles into the iOS app (OCR `图层 7`, `透明度 -10 100% +10`, chips) and its `layers` action drove 1 → 2 → 3 → 2 layers. XCUITest now also drives duplicate → arrange → delete on the seven-layer studio project (13 rows after duplicating the Scene group, 7 after delete). Detail: `spikes/S9-layers-panel.md`, `spikes/S18-ui-test-harness.md` |
| M7-02 | P0 | PSD import channel in the mobile FFI | DONE (iOS verified) | `pc_engine_import_path/fd` reusing `photocraft_io::import`; `pc_engine_import_path_approved` carries the desktop's High Memory approval (`ImportOptions.psd_high_memory_approved`). iPad sim: `IMG_7738.psd` (14 MB) → 1200×1800, 6 layers, 670 ms; iPhone SE: 485 ms. 705 MB `IMG_0827.psd` → 4667×10000, 15 top-level layers, 1.46 s warm / 2.28 s cold, peak RSS 1.9 GB, steady 754 MB, poster renders. Without approval the engine refuses with a 2.88 GB estimate (P-090). Android builds and the intent path is wired; the pad run waits for an unlock |
| M7-03 | P0 | Canvas direct manipulation | DONE (move; explicit scale/rotate) | Move mode hit-tests the topmost visible layer under the finger and translates it live under one `coalesce` key: Android swipe moved the red triangle 550 → 983 px and one undo restored 550; iOS `move-gesture` moved Scene 150,200 → 277,263, one undo restored it. The shared Transform panel previews scale/rotation and sends one `edit.transform` on `应用变换`, with 90° and flip quick actions: iPad Scene 90° 1300×830 → 830×1200 and 150 % → 1600×1200, each one Undo restored the exact prior bounds; Android `已右转 90° · 图层 2`; 6/6 XCUITest on both simulators. Gesture pinch/rotate is deferred because CrossSwift Android delivers one pointer. Detail: `spikes/S10-move-gesture.md`, `spikes/S19-transform-panel.md` |
| M7-04 | P0 | Adjustment sheet | DONE (Android UI + both engines) | `AdjustPanel.swift` (shared): 亮度/对比度, 曝光, 饱和度, 色温 sliders on adjustment layers above the active layer, each group's layer created on the first tick with the drag's key, reset per row. Android emulator touch: red triangle 217→254 after a brightness drag, one Undo → exactly 217; layer count 7→8→7. iOS `adjust` action: create + two sets under one key, one undo removed the layer, probe center 0.851→0.973→0.851. Panel OCR on iPad and iPhone SE. P-099 is closed: the headless XCUITest drag on the 24 MP photo keeps one coalesce key (`k1 t7` / `k1 t12`) and one Undo removes the layer (S18). Detail: `spikes/S12-adjustment-sheet.md` |
| M7-05 | P0 | Editor chrome | DONE — initial shell; visual refinement in S39 | Shared top bar (Library back, PhotoCraft, size, Undo/Redo, Files) and seven icon tools (layers/move/transform/crop/text/adjust/selection). Camera is primary navigation; open/save/export/view controls are in Files. Debug controls stay behind explicit debug entries. Details: `spikes/S38-library-navigation.md`, `spikes/S39-mobile-shell.md` |
| M7-06 | P0 | Large project capacity and streaming | PARTIAL (capacity done; streaming open) | 705 MB PSD (4667×10000, 15 layers) imports and renders on the iPad sim: 1.46 s warm / 2.28 s cold, first frame 72–91 ms, peak RSS 1.70 GB, steady 582 MB. A generated 20-layer 6000×4000 `.pcraft` (~1.9 GB of decompressed tiles) opens in 276 ms, first present 935 ms, later presents 7 ms, ~245 MB steady on the iPad; Android emulator 239 ms open, 4.64 s first present, 386 MB PSS; the same fixture adjusts in 189 ms, saves 2,279,271 bytes in 664 ms and reopens in 197 ms. The full 705 MB PSD → 278 MiB `.pcraft` → reopen loop passes on the iPad: import 2.1 s, save 7.7 s, reopen 2.8 s with 15 layers, ~2.46 GB peak. mmap was measured and rejected (P-091). Still open: streaming a very large file instead of reading it whole (S1-17). Detail: `spikes/S14-capacity.md` |
| M7-07 | P1 | Camera capture page | DONE (presentation + simulated body incl. Android live view; real transport open) | The shared `CameraPanel.swift` implements the approved capture page on both hosts: 4:3 preview, grid/AF/LIVE/exposure, parameter chips, four-segment circular dial, separate timer and shutter rows, settings, and `camera.*` state/events. The current product-level HTML prototype is `prototypes/product/`; the old camera-only HTML is removed from the active prototype set. The shared page remains the implementation reference. Preview taps now send `camera.focus`; the settings block cycles white balance through `camera.set wb` and displays confirmed snapshot values. The settings block sits below the preview so it stays reachable on a phone. Real live view and the real Sony property writes remain transport work; the page still says 模拟. Detail: `spikes/S17-camera-page.md`, `spikes/S21-camera-focus-white-balance.md` |
| M7-09 | P0 | Open any supported file + high-memory approval | DONE (simulators) | Picker accepts `.pcraft` plus PSD/PSB/TIFF/PNG/JPEG/HEIC; `.pcraft` opens in place and everything else imports through the provider descriptor. `pc_engine_import_approval` carries the estimate behind a refusal and `pc_engine_import_fd_approved` retries; both hosts show 需要更多内存 with the 2.9 GB figure. iPad: 705 MB PSD imports in 1,621 ms after approval; Android emulator: picked PSD imports 1200×1800 in 135 ms and a picked `.pcraft` opens in 28 ms. Detail: `spikes/S15-open-any-file.md` |
| M7-10 | P1 | Headless simulator UI regression | DONE | `mobile/tools/ios-ui-test` generates a UI-test runner for the hand-built app. Twenty-four flows (`24 MP adjust`, `camera + shutter + live view`, `camera dial`, `camera focus + white balance`, `camera landscape`, `camera Wi-Fi form`, `AI face row → selection`, `AI pose skeleton`, `AI subject mask → selection`, `AI mask add`, `AI subject → adjustment`, `crop + undo`, `text panel → named layer`, `save project`, `export to Photos`, `export 20 MP`, `layers opacity/lock/rename`, `layer duplicate/arrange/delete`, `editor chrome + layers`, `transform rotate`, `transform scale slider`, `background/foreground`, `rotation`, `photo picker`) pass 24/24 on the iPad Pro 13-inch and iPhone SE simulators; the adjust flow is the P-099 regression, the two transform flows are S19, the skeleton flow is S20, the camera settings flow is S21, and the crop/text/save flows also closed P-105 (sheets captured stale rows on the compact screen). Detail: `spikes/S18-ui-test-harness.md`, `spikes/S19-transform-panel.md`, `spikes/S20-pose-keypoints.md`, `spikes/S21-camera-focus-white-balance.md` |
| M7-11 | P0 | Export the finished image | DONE (iOS + Android) | `导出` composites the active document at full size through the existing `pc_ai_snapshot` readback, encodes a 0.92 JPEG, writes `Documents/Exports/export-<ms>.jpg` and adds the image to Photos; the status only says `已导出到相册 · 已渲染 W×H · N KB` after `PHAssetChangeRequest` succeeds. iPad: 1600×1200, 59 KB, 4.2 s; `DCIM/100APPLE/IMG_0009.JPG` is 1600×1200. A 20 MP document (3376×6000) exports in ~1.8 s as a 5,029 KB JPEG. iPhone SE: 4.3 s. Android: `pc_engine_export_jpeg` + `pc_android_publish_image` publish through MediaStore (`Pictures/PhotoCraft`); studio exports 1600×1200/55,311 bytes and the default document 1024×768/12,918 bytes. FFI 28/28. Detail: `spikes/S27-export-photo.md` |
| M7-12 | P0 | Import from the system photo picker | DONE (iOS simulators + Android emulator) | iOS `PhotosPicker` copies the item's bytes to a temporary file; Android 13+ uses `PickVisualMedia` with a `GetContent` fallback. Both reach `pc_engine_import_fd` without library-wide access. iPad and iPhone SE pass flow 24; Android imports `191.jpg` as a 1024×768 document and presents it. Detail: `spikes/S29-photo-picker.md` |
| M7-13 | P0 | Android end-to-end product flow | DONE (emulator) | DocumentsUI opens `studio.pcraft` (7 layers), a 20 MP portrait imports as 3376×6000, ML Kit returns face 100% / pose 15 points / torso 100%, the simulated shutter places a Smart Object, and export publishes a 3376×6000 image to MediaStore. P-116 fixed the stale header before AI. Detail: `spikes/S30-android-product-flow.md` |
| M7-08 | P1 | AI actions from the overlay | DONE (first version) | Shared `AIPanel.swift` presents 人脸/姿态/躯干/人物 as a job with state and confidence rows; a subject mask offers `用作选区` and `生成蒙版`, and detection never changes pixels. `pc_ai_job_apply_selection` writes the mask into `doc.selection` as an undoable `Select Subject` edit, and `生成蒙版` is now an undoable `Add Layer Mask` edit (P-071 closed); a following adjustment layer takes that selection as its mask, so the local edit is non-destructive. iPad face 90 %, iPhone SE layout, Android face 100 %; Android real ML Kit subject mask 825×1100 → `已设为选区`, brightness +40 changed only the mask's 36,959 px, and 调整 created `亮度/对比度 · 图层 5` masked by the selection. iPad/iPhone selection verified with a synthetic debug mask because Vision segmentation needs a device (E5RT); on the iPad the following adjustment layer (图层 5) changed exactly the 27.1 % oval mask and left both corners untouched. Each detection row now offers `设为选区`: `pc_ai_job_apply_region_selection` turns the row's normalized box into a soft ellipse (face) or rectangle (person/torso) and writes it as an undoable `Select AI Region`; iPad/iPhone Vision face 90 % and Android ML Kit face 100 % both changed only the face box (normalized bbox 0.499,0.340,0.099,0.055 / 0.494,0.325,0.100,0.075), corners untouched, undo byte-identical. Pose now returns normalized keypoints from Vision and ML Kit, and the shared skeleton overlay draws them (S20). Open: skin/background masks and per-face retouch presets. Detail: `spikes/S16-ai-sheet.md` |
| M7-14 | P1 | General batch processing | PARTIAL — initial slice implemented | Shared photo selection, exposure/hue/saturation/proportional resize, Rust worker-owned registered batch executor, per-image progress/errors, cancel after current photo and exported copies. FFI 32/32, Swift model checks, iOS build, iPad/iPhone SE native flows and Android arm64 APK build pass. Gallery selection now feeds this processor (S38). Accurate white balance, preview, presets/local operations and project history/undo remain open. Detail: `spikes/S36-general-batch.md` |
| M7-15 | P1 | Adaptive editor workspace | IMPLEMENTED — iOS/Android; hardware fold verification open | Shared content-fit rules, trailing/bottom/overlay layers/adjust/transform, stable canvas and transform drafts, scrolling controls, iOS split-view eligibility and Android resize/hinge adapter. Verification and limits: `spikes/S37-adaptive-workspace.md`. Library/project/editor navigation is implemented in S38; camera results/session integration and history navigation remain open. |
| M7-16 | P1 | Library, projects and editor navigation | IMPLEMENTED — initial product flow | App-owned library persistence and bounded thumbnails; selected photos feed general batch processing; processed copies open in the editor; save/project entry and return/resume preserve sessions; replacement confirmation protects the current edit. Final iPhone 6/6 and iPad 5/5 UI flows pass. Project cards record size/layers/date, the History list jumps to any step, hold-to-compare shows the opened document, and a camera connection's captures feed batch (S41); project covers and the tether review layout remain open. Detail: `spikes/S38-library-navigation.md`, `spikes/S41-history-compare-projects.md` |

| M7-17 | P1 | Mobile visual shell | PARTIAL — focused review fixes verified | Shared neutral shell, original mobile icon, list-first layers, guarded transforms and Android slider styling. GLES panel/orientation resize correctness verified on emulator after native buffer geometry ordering fix. Library, project and camera tab copy now follows v3, the editor gained history and hold-to-compare controls, and the camera page collects a connection's captures for batch (S41); Android thumbnail fill, the tether review layout, remaining panel visuals, physical performance/fold acceptance and full v3 visuals remain open. Details: `spikes/S39-mobile-shell.md`, `spikes/S40-mobile-review.md`, `spikes/S41-history-compare-projects.md` |

## Task record format

Every non-trivial task or spike gets a short record, either in the task row above
or in a linked note under `docs/mobile/spikes/`:

```text
### S-XX — Title
Status: TODO | DOING | BLOCKED | DONE
Owner:
Timebox:
Question:
Hypothesis:
Method:
Result:
Evidence: (numbers, logs, screenshots, commit)
Decision:
Follow-ups:
Pitfalls updated: yes/no
```

A task is not DONE until its evidence is written down. A spike that produces no
decision is not DONE; it is either repeated with a sharper question or closed as
inconclusive.

## Task log

2026-12-06 — S37: implemented the shared adaptive editor workspace and Android
largest-safe-pane hinge fallback. Phone/pad use current workspace geometry;
transform drafts survive breakpoint changes and rotation. Opening an inspector
ends coordinate-based tools without applying them. Evidence and remaining
product/overlay/hardware work: [S37](spikes/S37-adaptive-workspace.md).

2026-12-06 — S36: the v3 prototype is the mobile product baseline. Batch is general processing; models are optional steps. First native export-copy slice implemented and verified (FFI 32/32, Swift models, iPad/iPhone SE flows, iOS/Android builds); follow-up acceptance is recorded in [S36](spikes/S36-general-batch.md).

| Date | Task | Result | Evidence |
|---|---|---|---|
| 2026-12-04 | M0-01 | Doc set created | `docs/mobile/` |
| 2026-12-04 | Recon | Engine/CrossSwift seams checked | README baseline section |
| 2026-12-04 | M0-02/03 | Rust 1.100.0, cargo-ndk 4.1.2, NDK 27.3, emulator online | `rustc -V`, `cargo ndk --version`, `adb devices` |
| 2026-12-04 | M0-06 | CrossSwift Android APK builds and launches | S1 report, cold start 475–528 ms |
| 2026-12-04 | S1-05 | SwiftUI → C ABI → Rust → wgpu → Android surface passes | S1 report + screenshots; rotation recreates the surface |
| 2026-12-04 | Pitfalls | P-021..P-029 recorded from the spike | `pitfalls.md` |
| 2026-12-04 | S1-02 | Engine cross-compiles to aarch64-linux-android | `cargo ndk check` 13m29s cold, `build` 3m07s dev |
| 2026-12-04 | P-030 | Cold git fetch blocked the first attempt; mirror used | `pitfalls.md` |
| 2026-12-04 | S1-03/04 | `pc_engine_*` C ABI over the real engine on device | `file.new` 4–19 ms, `fileInfo` 0 ms; bad command returns JSON error |
| 2026-12-04 | S1-06 | Real document pixels on the Android surface | `assets/S1-android-document.png`; pixel `(51,102,204)`; 565 ms first composite on emulator CPU GL |
| 2026-12-04 | S1-15 | Zero-readback surface sink implemented | `Compositor::render` blits chunks directly; 1024×768 present 3–31 ms |
| 2026-12-04 | S1-06 | Document pixels on the surface without readback | `assets/S1-android-zero-readback.png`; pixel `(51,102,204)` |
| 2026-12-04 | S1-07 | 45 MP document measured | 8192×5464: 1362 ms first, 336–411 ms cached; PSS 134→159 MB peak; no OOM |
| 2026-12-04 | S1-08 | Adjustment + undo/redo through the C ABI | `assets/S1-android-adjust.png`, `assets/S1-android-undo.png`; 11 ms command |
| 2026-12-04 | S1-11 | Rotation and background/resume survive | Surface re-attach; document survives; no leak over 60 presents |
| 2026-12-04 | P-034 | Fit-to-screen cost scales with document pixels | Proxy path added to the plan before pan/zoom work |
| 2026-12-04 | P-035 | `jni.h` missing unless the Swift toolchain is exported | Recorded in `pitfalls.md` |
| 2026-12-04 | S1-07 | 45 MP proxy path implemented and measured | 2048×1366 proxy: 1685–1936 ms build, 9–19 ms per navigation frame vs 336–411 ms full composite |
| 2026-12-04 | P-037 | Proxy build looked 18× faster until the queue was waited | `device.poll(wait)` added; record encode time vs completion time separately |
| 2026-12-04 | S1-16 | Real `.pcraft` save/load round-trip on Android | 1024×768: 5,778 B, 13 ms save, 1 ms load; 45 MP: 127 KB, 13 ms/1 ms; pixel preserved |
| 2026-12-04 | S1-17 | SAF URI/VFS split out from the codec test | Codec is proven; platform picker/VFS remains |
| 2026-12-04 | S1-13 | Release arm64 APK built and measured | 138 MB with R8, then **121 MB** with thin LTO; launch 0.15–0.21 s, first canvas ~0.25–0.4 s; 45 MP + proxy + PCTest still pass |
| 2026-12-04 | P-038 | Native libraries dominate APK size | Thin LTO cut FFI 72→54 MB and APK 138→121 MB; mobile feature gates still pending |
| 2026-12-04 | S1-10 | Kotlin SAF picker opens a real `.pcraft` | `OpenDocument` → cache copy → `pc_engine_open_pcraft_path`; Triangle 800×600 opened in 23 ms, Red 400×300 in 6 ms. Later replaced by the fd path (S1-17) |
| 2026-12-04 | P-039 | Switching documents left the old frame on screen | The clear pass only ran in the first chunk sink; a render with no chunks (or a failed chunk) presented a stale buffer. Clear the surface before `Compositor::render` and use `LoadOp::Load` in the sink |
| 2026-12-04 | P-040 | Document was squashed with a black band under it | `ChunkOut.texture` is page-sized (1024×1024 for a 1024×768 document); the blit sampled the whole texture instead of the chunk's `rect`. Shader now samples `rect / textureSize` |
| 2026-12-04 | P-041 | Resize did not take on the Android surface | The EGL window surface keeps the size it was created with; `surface.configure` alone presents into the old geometry and `TextureView` stretches it. Detach and re-attach on a size change |
| 2026-12-04 | S1-17 | Android SAF now opens from the picked file descriptor | `contentResolver.openFileDescriptor` → `pc_engine_open_pcraft_fd`: Triangle 800×600 opens in 3 ms from a 21,055-byte fd; no cache copy |
| 2026-12-04 | S2-01 | iOS canvas slice passes | Metal surface; `#3366cc` exact `(51,102,204)`; 4:3 document rect; `Triangle.pcraft` / `Red.pcraft`; brightness −40 → `(201,20,20)`; undo → `(230,26,26)`; redo → `(201,20,20)`. Evidence in `spikes/S1-ios-vertical-slice.md` |
| 2026-12-04 | P-044 | iOS colors were double-encoded as sRGB | Prefer `Bgra8Unorm`; screenshot now matches the engine pixel exactly |
| 2026-12-04 | P-043/045 | Hand-built iOS app was 320×480 and half-resolution | `UIDeviceFamily` fixed the size; `contentsScale`/`contentScaleFactor` fixed the drawable |
| 2026-12-04 | S1-04 | Panic containment verified on device | `debug.panic` logs `panicked`, returns `{"ok":false,"error":"engine panicked"}`, PID survives |
| 2026-12-04 | S1-12 | Crash symbolication verified | Rust SIGSEGV → `pc_engine_crash_probe+36`; Swift SIGTRAP → `PhotoCraftDemo.swift:374:19`; both resolve through `ndk-stack` |
| 2026-12-04 | P-046 | Crash buttons were under the status bar | `windowInsetsPadding(WindowInsets.statusBars)`; tap then verified |
| 2026-12-04 | S3-01/02 | HarmonyOS XComponent + Rust wgpu + engine pass | 2in1 emulator (API 23); attach/create/present 0; `#3366cc` 4:3; adjust/undo/redo by pixel. Evidence in `spikes/S3-harmony-canvas.md` |
| 2026-12-04 | P-047/048 | XComponent callback lifetime and API 23 install | Static callback struct; build with `6.1.0(23)` |
| 2026-12-04 | P-049/050 | CMake NEEDED path and double Init | `-lphotocraft_mobile_ffi`; treat plain import as no-op |
| 2026-12-04 | Audit | iOS demo rebuilt from source; bundle is now self-contained | `cargo build --release --target aarch64-apple-ios-sim` (3m18s) then `ios/build.sh`; `otool -L` shows `@rpath/libphotocraft_mobile_ffi.dylib`; flow log: `attached 2016x2343 format=Bgra8Unorm backend=Metal`, `open pcraft ok 400x300`, adjust/undo/redo ok; screenshot center `(201,20,20)` |
| 2026-12-04 | S4-04 | Crop tool on both hosts | A drag frame maps view → document pixels via `pc_engine_view_transform` and runs `image.crop`. iOS: Studio 1600×1200 → **700×500 at (100,80)**, undo → 1600×1200, redo → 700×500 (`crop-flow` log). Android: `adb shell input swipe` 1600×1200 → **788×788 at (414,36)**, engine reply + present + undo back to 1600×1200 in logcat. Evidence: `spikes/assets/S4-*-crop-*.png` |
| 2026-12-04 | Audit | Android demo re-launched from the installed APK | `topResumedActivity=dev.photocraft.mobile/.PhotoCraftActivity`; screenshot center `(51,102,204)` |
| 2026-12-04 | P-051 | iOS app depended on the cargo build directory | Embed the dylib in `Frameworks` and reference it by `@rpath`; rule 25 added |
| 2026-12-04 | S4-09 | Layers panel in the Android demo | `layer.list` → 1 `Background` row; select/hide/show/new/duplicate/delete logged through the FFI; hiding the background clears the canvas |
| 2026-12-04 | S4-09 | Layers panel in the iOS demo | Sheet renders `Layers (2)` with `Layer 1` / `Background` (Vision OCR); the scripted run created, hid, showed, duplicated and deleted a layer through the same ABI |
| 2026-12-04 | P-052 | Nested row gesture swallowed the visibility button | Separate sibling buttons for select and visibility |
| 2026-12-04 | P-053 | Swift `print` never reached `simctl launch --console` | Use the engine log or `os_log` for iOS spike output; raw `print` is buffered away from the console pipe |
| 2026-12-04 | S4-10 | Multi-layer `studio.pcraft` opens on both hosts | iOS 27 ms / Android 16 ms; `layer.list` 7 rows with depth; blue/red/yellow/green sampled exactly |
| 2026-12-04 | S4-11 | Viewport zoom + pan through the C ABI | `pc_engine_set_viewport`; Android +300 px and iOS +480 px moved the red centre by exactly that; `Fit`/`2×`/`½×`/`Pan →` on both |
| 2026-12-04 | P-054 | CrossSwift `HStack` squeezed ten buttons into unreadable labels | Split the controls into three rows; CrossSwift does not wrap an `HStack` |
| 2026-12-04 | S4-12 | `.pcraft` save round-trip on both hosts | Android fd: 60,908 B in 27 ms, reopen 7 ms; iOS path: 60,908 B in 47 ms, reopen 18 ms. Byte hashes differ, so compare document content (size/name/layers), not bytes |
| 2026-12-04 | P-055 | Kotlin `FileOutputStream.fd` is not an Int | Use `ParcelFileDescriptor.open(file, MODE_CREATE or MODE_WRITE_ONLY).fd` |
| 2026-12-04 | S4-11b | One-finger drag pan on Android | `adb shell input swipe 800 1000 500 1000 400` moved the red centre from x=540 to x=240, exactly the 300 surface pixels swiped |
| 2026-12-04 | P-056 | CrossSwift has no `MagnificationGesture` | Pinch zoom needs a custom two-finger recognizer; buttons carry zoom until then |

| 2026-12-04 | S6-01/02 | Camera dial is backend-driven on iOS and Android | `pc_camera_open/state/set/capture`; Android tap ISO → `12800`, shutter → `Captured 1 (simulated)`; iOS `camera-flow` OCR `ISO 6400` / `Captured 1`. P-057 fixed a swallowed shutter button |
| 2026-12-04 | S6-05 | AI job contract runs on both hosts | `pc_ai_job_start/poll/cancel`; three polls → `face · done 100%` with two boxes; Android cancel → `pose · cancelled 0%`. Deterministic mock only |
| 2026-12-04 | S6-07 | AI boxes overlay the canvas on both hosts | ABI v2 `pc_engine_view_transform` from thread-safe surface metrics; iOS boxes at expected pixels; Android edges within 1–3 px. P-058 fixed CrossSwift multi-`position` drift; P-059 fixed a detached-surface re-query |
| 2026-12-04 | S1-14 | AI subject mask reaches the compositor on Android | ML Kit selfie segmentation → 825×1100 GRAY8 → `pc_ai_job_complete_mask` → `pc_ai_job_apply_mask` → layer mask; masked composite 95% transparent; macOS Vision cross-check 3.0% foreground. iOS code built, real-device run pending. Details: `spikes/S6-ai-mask.md`; P-071 records the missing undo entry |
| 2026-12-04 | S1-14 | AI subject mask reaches the compositor on a real iPhone | Real iPhone 16 Pro: `surface: attached 1134x1711`, Vision mask 1512×2016, composite 825×1100 95% transparent, foreground bbox `387,570–653,901`, identical to macOS Vision. Closes S1-14 and the real-device canvas gap |
| 2026-12-04 | S1-09/S2-05 | Chinese IME composes and commits on a real iPhone | Pinyin trail `n → ni → ni h → … → nihao → 你好` with U+2006 syllable separators; commit scalars `U+4F60 U+597D`; `type.create` layers 14/15/16; `Documents/ime_log.txt` + `text_layer.png` pulled from the device |
| 2026-12-04 | S1-09 | Chinese IME commits on a real Android tablet | Xiaomi Pad: `你好` (`U+4F60 U+597D`) → `type.create` layer 6 bounds `[121,199,553,288]`, then layer 7; `PhotoCraftText` log line carries the scalars; `pad_text.png` captured |
| 2026-12-04 | Hardware GPU | Wgpu surface runs on Adreno 732 | Pad attaches `3112x1396 Rgba8Unorm` on Vulkan, presents the 1024×768 doc in 73–105 ms; no emulator-only path |
| 2026-12-04 | S6-04 | macOS USB camera control passes | ImageCaptureCore: ZV-E10 firmware 2.00, SDIO 1–3 `0x2001`, extended info 254 B, PC transfer/store `0x2001`, property packet 3240 B. P-072/P-073 record the IOKit and SDIO-order pitfalls |
| 2026-12-04 | S6-04 | macOS USB settings and live view pass | ImageCaptureCore: ZV-E10 firmware 2.00, 93 descriptors, `0xD26A` 2→1→2, ISO 400→800 after ~0.5 s, EV +0.3 only with Auto ISO, live view 1024×576/136 KB directly from StartLiveView. P-074/P-075/P-076 record the frame, mode-constraint and parser findings. Shutter not pressed |
| 2026-12-04 | S1-14 | Xiaomi Pad runs the AI mask on real hardware | Pad 2410CRP4CC (Android 15): ML Kit mask 825×1100 at 2.2% foreground, applied to layer 2, composite 95% transparent; `PhotoCraftEngine` attaches `3112x1396 Rgba8Unorm`, adapter Adreno (TM) 732, **backend Vulkan**, present 73–105 ms |
| 2026-12-04 | S2-04 | iOS picker path opens and saves back through descriptors | `fileImporter` UI opens; `pick-flow` opens a Documents `.pcraft` via the picked-URL path, saves back 60,908 bytes with `pc_engine_save_pcraft_fd`, reopens it, and the shapes are darker (−20 brightness) |
| 2026-12-04 | Regression | Canvas refactor kept old flows green | iOS `flow` renders red; iOS `project` OCR `Layers (7)`; Android Studio → `Layers (7)` with `Scene Group` / `Shapes Group` |
| 2026-12-04 | Regression | Harmony canvas still runs; camera/AI not ported | Existing HAP launches on `127.0.0.1:5557`; snapshot 3120×2080, centre `(50,102,204)` (JPEG of `#3366cc`). Camera dial and AI job remain iOS/Android-only for now |
| 2026-12-04 | S6-04 | Sony Wi-Fi control works from macOS end to end | Probe `macos-ptpip-probe`: init `standard` format, connection number, Sony data framing, SDIO 1–3 all `0x2001`; device `Sony Corporation ZV-E10` firmware `2.00`; 95 properties (battery 94 %, f/22, ISO 400, `0xD26A` live view quality 2); ISO 800 written and read back after 5 polls; live view 46 frames/5 s at 1024×576; S1 half press returned `0x2001` with `0xC20C` events |
| 2026-12-04 | P-065/066/068 | PTP/IP framing, write latency and client identity | Whole-packet reads fixed `0xFFFFC203` desync (8/8 clean sessions); property read-back polls; stable GUID avoids `init refused 0x00000001` |
| 2026-12-04 | S6-04 | iOS Wi-Fi probe reaches the same code path | `WifiProbe.swift` compiles into the phone app, reports `en0=192.168.31.238`, and fails only at `connect ... (65)` — the Local Network grant, not the protocol (P-067) |
| 2026-12-04 | S6-04 | iPhone drives the ZV-E10 over Wi-Fi with no Mac | After the Local Network grant: `init as standard, connection 4140997147`, `diag 192.168.31.32:15740: connected`, 95 properties (battery 79 %, f/22, ISO 400, live view quality 2), `live view: 41 frames, 8.1 fps, avg 149079 bytes, 1024x576`, saved frame `wifi-liveview.jpg` 149,047 B |
| 2026-12-04 | S7 Android USB | Android USB host camera control and live view pass on the pad | Xiaomi Pad + ZV-E10: `OpenSession`/SDIO 1–3/`ExtendedDeviceInfo` `0x2001`, 32 operations, `0xD26A` 2→1→2 by `0x9209` read-back. 93-descriptor/3240-byte `0x9209` packet and quality 2→1→2 read-back on the pad; live view 2.0 s warm-up (`0x2009`), `GetObject 0xFFFFC002` 103,668 B read in seven 16 KB chunks, JPEG 102,039 B at 1024×576; `action all` repeats with a 102,450 B JPEG. P-079 (usbfs 16 KB URB cap), P-080 (warm-up codes), P-081 (`GetStorageIDs` 0x2013) record the findings. Still capture passes with the authorised shutter: `0xD215` 0→1→`0x8001`, `GetObject 0xFFFFC001` 4,060,412 B read in 248 chunks, JPEG 6000×3376 in 10.5 s; P-082 (0x9207 ControlDevice, held button), P-083 (no 0x100E; RAM handle), P-084 (25 MB RAW container), P-085 (MIUI intent/extras) record the findings |
| 2026-12-04 | P-067 | Distinguishing a blocked LAN from a closed port | Same-subnet connect to the camera's port returned 65 (EHOSTUNREACH) while the grant was missing and `connected` after it; a probe to a second host on the same subnet returned 61 (ECONNREFUSED), proving the network path itself was fine |

| 2026-12-05 | Decision | Mobile scope is full editing (option B) | The 2026-12-05 questions resolve as: B — the phone app is a real PhotoCraft (open, edit, save), not a file viewer; the camera panel is designed as a clickable HTML radial prototype first. No single reference project file is required for the first mobile pass |
| 2026-12-05 | M7-01 | Layers panel v2 passes on the emulator | `layer.list` rows gained `opacity`/`blend`/`locked` (engine test green); `LayersPanel.swift` replaces the read-only panel; `pcAction layers` script on `studio.pcraft` (7 layers) returns `ok` for new/rename/setProps/arrange/undo/redo; taps moved 40→70 %, blend 滤色, lock on. OCR: `图层 8`, `透明度 -10 70% +10`, `正常 正片叠底 滤色 …`. Pad install pending (P-077) |
| 2026-12-05 | M7-03 | Canvas move gesture passes | `layer.translate` + `coalesce` per gesture; Android swipe +433 px / one undo, iOS entry points +127/+63 / one undo; iPhone SE shows `Crop Move` and the full layers panel |
| 2026-12-05 | M7-05 | Editor chrome lands on both hosts | Shared top bar and toolbar; Android 打开/保存 call the SAF pickers through `pc_ui_bridge_request` and both actually open. Detail: `spikes/S13-editor-chrome.md` |
| 2026-12-05 | M7-06 | 20-layer 6000×4000 project opens on both hosts | Generated fixture (~1.9 GB of decompressed tiles): iPad open 276 ms / first present 935 ms / ~245 MB; Android emulator 239 ms / 4.64 s / 386 MB PSS. mmap A/B rejected (P-091). Detail: `spikes/S14-capacity.md` |
| 2026-12-05 | M7-08 | AI sheet with an explicit subject mask | Face/pose/torso/人物 chips, state and confidence rows; 人物 shows the mask size and 生成蒙版, which applied layer 2 on the emulator; detection alone no longer changes pixels. iOS subject masks are device-only (`E5RT`). Detail: `spikes/S16-ai-sheet.md` |
| 2026-12-05 | M7-08 | Subject mask becomes the document selection | `用作选区` calls `pc_ai_job_apply_selection` (undoable `Select Subject`); Android ML Kit mask 825×1100, brightness +40 changed only the mask's 36,959 px, and 调整 created `亮度/对比度 · 图层 5` masked by the selection. iPad/iPhone sheets show the two actions (selection via a synthetic debug mask; Vision segmentation is device-only). Detail: `spikes/S16-ai-sheet.md` |
| 2026-12-05 | M7-08 | Masked local adjustment verified on both hosts | Android real ML Kit: selection → 调整 created `亮度/对比度 · 图层 5`, only the mask's 36,959 px changed. iPad synthetic selection: 图层 5 changed only the oval (27.1 %, 100 % inside the mask, corners untouched), and `layer.list` shows the Adjustment layer over Background. `生成蒙版` now runs through `Session::edit`, so Undo removes it (95 % → 0 % transparent). Detail: `spikes/S16-ai-sheet.md` |
| 2026-12-05 | M7-09 | Picker opens PSDs and approves high memory | PSD and `.pcraft` both route from the system picker through the descriptor; the 2.9 GB estimate now names itself in a dialog and the approved retry imports the 705 MB PSD in 1.62 s. Detail: `spikes/S15-open-any-file.md` |
| 2026-12-05 | S6-01/02 | Shared camera page passes on all simulator hosts | iPad/iPhone SE: `camera capture 1 (simulated)`, `ISO 6400`, full timer row, `已传输 1 张`; Android clean launch: f/4→f/5.6 by ring drag, 3 s countdown, `已传输 1 张 · 已拍摄`; no control overlap. Detail: `spikes/S17-camera-page.md` |
| 2026-12-05 | M7-08 | A detection row becomes the document selection | Each result row in the shared AI sheet carries `设为选区` → `已设为选区`. `pc_ai_job_apply_region_selection` builds a 1024×1024 soft mask (ellipse for a face, 4.5 %-feather rectangle for person/torso) from the row's normalized box and applies it as an undoable `Select AI Region` edit; Rust tests cover the shapes, undo and an out-of-range index. iPad/iPhone SE Vision face 90 % and Android ML Kit face 100 %: the follow-up brightness layer changed only the face box, corners byte-identical, undo restored the composite. The row is a tappable Text because CrossSwift truncates a native `Button` title to `设为选...` (P-098); a synthetic 700 ms swipe split into several history steps on the 24 MP document (P-099, now closed; the 24 MP XCUITest shows one key and one Undo, S18). Detail: `spikes/S16-ai-sheet.md` |
| 2026-12-05 | S6-06/M7-08 | Face/pose/torso rechecked on the simulator set | Same DSC02782 sample: Android ML Kit face 100 %, pose 人物 99 %, torso 躯干 100 %; iPad and iPhone SE Vision face 1 region / 90 %. iOS pose/torso correctly report that the simulator has no inference context; the real iPhone path remains the evidence for those two. Direct host paths are unreadable in the simulator container (P-096). Detail: `spikes/S16-ai-sheet.md` |

| 2026-12-05 | P-099/M7-10 | One drag is one history step; simulator UI suite | `startKey` now stamps the tick clock, ticks never rotate an open key, and only a 10 s quiet spell starts the next gesture. XCUITest on iPad Pro 13-inch and iPhone SE: `k1 t12` / `k1 t7` on the 24 MP photo, one Undo left `图层 1`; camera capture, AI face 90 % → selection, and the seven-layer panel also pass 4/4 on both. New harness at `mobile/tools/ios-ui-test`; `TMPDIR=/tmp` is required for the result bundle (P-101). Detail: `spikes/S18-ui-test-harness.md` |
| 2026-12-05 | M7-03/S19 | Shared transform panel: scale, rotation and flips | `TransformPanel.swift` previews scale/rotation and calls `edit.transform` once per apply; quick actions are 90° and flips. iPad `studio.pcraft`: Scene 90° bounds 1300×830 → 830×1200, 150 % → 1600×1200, each one Undo back to (150,200,1300,830); Android `已右转 90° · 图层 2`; XCUITest 6/6 on iPad Pro 13-inch and iPhone SE (`已应用：188% · 0° · 图层 8`). Detail: `spikes/S19-transform-panel.md` |
| 2026-12-05 | M7-08/S20 | Pose keypoints land on both hosts | Rust `AiJob.points` holds normalized joints (`label`, `person`, `x`, `y`, `confidence`); Vision maps body-pose points and ML Kit derives neck/root from the shoulder and hip midpoints. The shared `AIPoseSkeletonView` draws rotated capsules and joint dots. Android real ML Kit: 15 points (`ai job 1 completed with 1 region(s) and 15 point(s)`), panel `15 个姿态关键点`; iPad `ai-pose-demo` 15-point mock (Vision pose is device-only) with 8,363 green / 63,176 yellow pixels; XCUITest 7/7 on iPad and iPhone SE. P-104: `ios/build.sh` now rebuilds a stale FFI dylib. Detail: `spikes/S20-pose-keypoints.md` |
| 2026-12-05 | M7-10/S18 | Simulator suite grows to crop, text and save | Three new XCUITest flows: crop drag → `image.crop` (iPad 525×480, SE 547×670, top bar updates immediately, Undo restores 1600×1200), the text panel creates a `Hello` type layer that appears in the layers panel, and 保存 writes 60,908 bytes. Ten flows passed 10/10 on iPad Pro 13-inch and iPhone SE at that point. Fixed two UI bugs: `applyCrop` now refreshes the top-bar size on both hosts, and `LayerSheet` reads rows through bindings so the compact sheet cannot show the pre-tap list (P-105). Detail: `spikes/S18-ui-test-harness.md` |
| 2026-12-05 | M7-10/S18 | Layers edits and AI subject mask join the suite | Two more flows: the layers sheet selects `Scene`, sets opacity to 90%, locks it and renames it (`Scene2, 锁, 90%, Group`), and the AI sheet receives the synthetic subject mask and applies `用作选区` (`已设为选区`). Twelve flows passed 12/12 on both fixed simulators at that point. Detail: `spikes/S18-ui-test-harness.md` |
| 2026-12-05 | M7-10/S18 | The circular camera dial joins the suite | The dial carries `camera.dial` as an accessibility identifier; dragging from the top quadrant to the right one selects 光圈 and sends `camera.set` (`光圈 · camera.set`). Passes on both fixed simulators; Android still builds with the shared modifier. Detail: `spikes/S18-ui-test-harness.md`, `spikes/S17-camera-page.md` |
| 2026-12-05 | M7-10/S18 | Subject selection feeds an adjustment in the UI | After `用作选区`, the test closes the AI sheet, opens 调整 and drags 亮度; the status names `亮度/对比度 · 图层 5`, proving the selection crossed the panel boundary and became the new layer's mask. Fourteen flows pass 14/14 on both fixed simulators. Detail: `spikes/S18-ui-test-harness.md` |
| 2026-12-05 | M7-07/S21 | Camera focus and white balance join the shared page | `camera.focus` requires a connection and emits `camera.focused`; `camera.set` gains `wb` and the snapshot reports `focus`, `wb` and `values.wb` (`AWB/日光/阴天/白炽灯/荧光/5600K`). Tapping the preview moves the AF reticle and the settings block shows the confirmed state below the preview. Rust `camera_` 6/6; iPad and iPhone SE `对焦 · camera.focus` and `白平衡 AWB -> 日光`, full suite 17/17 with `TEST SUCCEEDED`; Android emulator shows `AF-S 已合焦` / `白平衡 日光` and builds arm64-v8a. P-106/P-107 and Rule 50 recorded. Detail: `spikes/S21-camera-focus-white-balance.md` |
| 2026-12-05 | G4/S4-07 | Tether skeleton lands in Rust with replay tests | `mobile/tether` owns PTP/IP init (six formats, fresh connection per attempt), the event channel, Sony SDIO 1–3 with the `0x2003` OpenSession fallback, DeviceInfo/ExtendedDeviceInfo, property forms 0/1/2, `0x9204`/`0x9205`, `0x9207` S1/S2, live view and the captured-image package. A `pc-ptpip-replay 1` transcript pins the measured handshake byte for byte, and `TcpLink` returns three whole packets from a split header plus a coalesced pair. 13/13 tests pass; `cargo clippy --all-targets -D warnings` is clean. Detail: `spikes/S22-tether-skeleton.md` |

| 2026-12-05 | M7-10/S18 | Camera landscape layout joins the suite | A new XCUITest sets landscape on the iPhone SE and caught the shutter below the fold at 667×375. `CameraPanel` now uses two columns in landscape: preview left, scrolling chips/dial/timer/settings right, shutter pinned below the scroll. iPhone SE and iPad `18 tests, 0 failures`, `TEST SUCCEEDED`; the printed frame is `(0,0,667,375)`. Android `:app:assembleDebug` also succeeds with the shared layout. P-110 and Rule 53 recorded. Detail: `spikes/S17-camera-page.md`, `spikes/S18-ui-test-harness.md` |
| 2026-12-05 | S4-07e/S26 | Live view reaches a real image on both simulators | `camera.liveView` starts a worker stream over `0xFFFFC002`; only the newest JPEG stays in the mailbox and the UI copies it with `pc_camera_live_frame`. The panel renders a platform image (iOS `UIImage`), dims `LIVE` when stopped, and the settings row toggles the stream. The simulated body serves a generated frame. tether 18/18, FFI 27/27, iOS 19/19 on iPad Pro 13-inch and iPhone SE; the Android emulator now decodes the frame from `cache/LiveFrames` and completes capture → import (P-113). Detail: `spikes/S26-live-view.md` |
| 2026-12-05 | S4-07e/S25 | Android host decodes live view and captures | The emulator now shows the simulated body's frame: `cache/LiveFrames/live-1.jpg` is the 6,269-byte fixture and the preview is colorful (mean chroma 0.40). Capture found P-113: Foundation returned the unwritable `/data/Documents`, so no `path` reached `camera.capture`; `nextCapturePath()` now tries each base until `Captures` is creatable. After the fix: `已保存 1 张`, `已导入到画布 · simulated-capture.jpg`, `capture-… Smart Object` in 图层. Android arm64 build exports `pc_camera_live_frame` (nm). Detail: `spikes/S26-live-view.md`, P-113 |
| 2026-12-05 | M7-11/S27 | The finished image leaves the app | `导出` reuses the full-document `pc_ai_snapshot` readback, writes a 0.92 JPEG to `Documents/Exports` and adds it to Photos only after the asset request succeeds. iPad studio: `已导出到相册 · 已渲染 1600×1200 · 59 KB` in 4.2 s; the simulator library gained `IMG_0009.JPG`, 1600×1200. iPhone SE 4.3 s; suite 20/20. Detail: `spikes/S27-export-photo.md` |
| 2026-12-05 | M7-11/S27 | Android export joins MediaStore | `pc_engine_export_jpeg` composites through the existing readback and encodes at quality 92; `pc_android_publish_image` calls `publishImage` over JNI, which inserts a pending MediaStore row under `Pictures/PhotoCraft`. Emulator: `已导出到相册 · 12 KB` (1024×768, 12,918 bytes) and 54 KB for studio (1600×1200, 55,311 bytes); FFI 28/28 including a JPEG round-trip test. Detail: `spikes/S27-export-photo.md` |
| 2026-12-05 | S2-02/S28 | Lifecycle and rotation checks join the suite | Home → activate keeps `图层 7` on both fixed simulators; landscape on the iPhone SE exposed P-115 (收起 at y = −4), fixed with a height-aware 96-point layer list. Rotation then passes at 667×375. Drawable-leak measurement remains open. Detail: `spikes/S28-lifecycle.md` |
| 2026-12-05 | M7-12/S29 | Photos can start an edit | `相册` uses the out-of-process `PhotosPicker`; the selected bytes go to a temp file and through `pc_engine_import_fd`. iPad and iPhone SE both report `从相册载入 54 KB · imported picked-….jpeg`; flow 24. Android 13+ now uses `PickVisualMedia` (older releases use `GetContent`) and imports the selected URI through the SAF descriptor path: Photo Picker → `191.jpg` → `import ok 1024x768` → `present full 996x1453`, with no library-wide permission. Detail: `spikes/S29-photo-picker.md` |
| 2026-12-05 | M7-13/S30 | Android product flow reaches export | Product controls opened `studio.pcraft` (1600×1200, 7 layers, 218 ms first present) and a 20 MP portrait (3376×6000, 117 ms import, 837 ms present). ML Kit returned face 100%, pose 15 points/99% and torso 100%; simulated capture saved 6.1 KB and placed a Smart Object, and export published MediaStore row 212 at 3376×6000/3711 KB. P-116: the header stayed `1600×1200`; `CanvasController.documentSize` is now published and refreshed by `presentDocument`. Detail: `spikes/S30-android-product-flow.md` |
| 2026-12-05 | M7-14/S31 | Aspect ratio becomes a real body setting | `画幅` now sends `camera.set` and writes Sony `0xD211`, confirmed by `0x9204` read-back in the tether test; the shared page shows only the confirmed label and the preview ratio follows it. Tether 19/19, FFI 28/28, iOS 24/24 on iPad and iPhone SE (`4:3 -> 1:1`), Android emulator shows `画幅 · camera.set` and a 4:3 → 1:1 preview. Detail: `spikes/S31-camera-aspect.md` |
| 2026-12-05 | S4-07d/S25 | Capture fetches the body's object and saves it | `camera.capture {path}` presses S1/S2, polls `0xD215`, fetches `0x1009` and writes the object before publishing `camera.captured` with `file`/`name`/`bytes`. Failure keeps the press in `shots` and reports `取文件失败`. The page shows `正在拍摄…` then `已保存 1 张` with the file row; `导入到画布` runs `file.placeEmbedded` and reports `已导入到画布`, leaving a placed Smart Object layer in the open project. Tether 17/17, FFI 25/25, iOS 19/19 on iPad Pro 13-inch and iPhone SE, Android arm64 build successful. Detail: `spikes/S25-capture-fetch.md` |
| 2026-12-05 | S4-07c/S24 | Camera worker and Wi-Fi form | Wi-Fi sessions moved to a per-thread worker: `camera.open` answers pending, outcomes arrive as `camera.status`/`camera.error`, and the page polls events. A stalled socket proves the caller returns in <250 ms; the manual form passes on iPad and iPhone SE. Tether 16/16, FFI 24/24, iOS 19/19 on both devices, Android arm64 build successful. Read-only `0x500D` now falls back to `0xD20D`. Live view/object fetch open. Detail: `spikes/S24-camera-worker.md` |
| 2026-12-05 | S4-07b/S23 | Camera commands gain a real Wi-Fi body | `TetherCamera` maps Sony property descriptors into the page and confirms every write by polling `0x9204`; FFI `camera.open` selects it only for an explicit `{mode:"wifi",host,port}` and otherwise keeps the simulator. A loopback Sony server drives open → ISO 12800 → focus → capture through the product JSON path. Tether 15/15, FFI 22/22, iOS 18/18 on iPad and iPhone SE, Android arm64 build successful. Live view, object fetch, connection UI and an off-thread worker stay open. Detail: `spikes/S23-camera-ffi-tether.md` |
| 2026-12-05 | S33/CAM-Wi-Fi | Android Wi-Fi camera connects to a real body | Two Xiaomi Pad cold launches against the ZV-E10: 95 properties and nine changing 149–154 KB frames each, never the fixture. The body takes 3.1–4.2 s to finish PTP/IP, so the probe polls `camera.state` instead of a fixed window. Wi-Fi live view is `GetObject 0x1009` on `0xFFFFC002`; the USB `GetObjectInfo 0x1008` preparation resets this body and is not sent (P-124, rule 71). A launch beside a stale macOS probe reset with os error 103 — one client per body (P-126, rule 73). Detail: `spikes/S33-android-wifi.md` |
| 2026-12-05 | S34 | Pixel Cake's Wi-Fi stack, read statically | `com.xiangtian.pixcake` 2.7.5: Kotlin camera managers → JNI → one `libcamerawirelesscontrol.so` (C++, arm64) holding Sony/Canon/Nikon/Fuji/Ricoh controllers, discovery, PTP/IP and HTTP. Sony keeps PTP/IP for properties, shutter and objects, and opens an HTTP live-view stream from `0xD278`; `0xD215` names the last capture. Reference only: no vendor binary or code is linked; the PTP object-stream live view stays the working fallback and the HTTP stream is a candidate upgrade. Detail: `spikes/S34-pixcake-wifi-stack.md` |
| 2026-12-05 | S35/CAM-Wi-Fi | Wi-Fi capture fetches the host package | A shutter wrote the card only until `0xD222=0x0011`. With the host store set and an S1 wake, `0xD215` went 0→1→`0x8001` and `GetObject 0xFFFFC003` returned a 4,796,848-byte package (6000×3376 JPEG); storage and handle listing stay `0x2013` over PTP/IP even after `0x9212 [2,1,0]` (P-127, rule 74). The tether crate now sets the host store best-effort at open and maps the RAM range to `0xFFFFC003`; rebuilt into the APK, the Pad's `camera.capture` saved `DSC02888.JPG` (4,684,715 bytes). Tether 20/20, clippy clean. Detail: `spikes/S35-wifi-capture-fetch.md` |
| 2026-12-06 | M7-16/S38 | Library and editor product navigation | Persistent imported-photo library, bounded thumbnails, project entry, shared replacement confirmation and selected-photo batch flow on both hosts. Native final iPhone 6/6 and iPad 5/5 flows pass; full v3 visuals and camera/history surfaces remain open. Detail: `spikes/S38-library-navigation.md` |
| 2026-12-06 | M7-17/S39 | First mobile visual-shell pass | Shared chrome/library styling and safe-area correction; real-photo review caught thumbnail overflow and Android rotation artifacts. See `spikes/S39-mobile-shell.md` for verification and remaining acceptance. |

## Open questions

- Which Android tablet is the first target? Prefer a device with a known GPU and
  at least 8 GB RAM.
- Which Android API level is the minimum?
- Which iPad/iPhone models and iOS versions are the minimum?
- Which HarmonyOS NEXT version and device are the first target?
- Is the first release China-only or global? This changes ML Kit/GMS and model
  distribution choices.
- AI scope for the first mobile MVP is decided (2026-12-05): face, pose,
  torso, then the person mask as an explicit action, then that mask as the
  document selection for a masked adjustment layer (done in S16). Skin and
  background masks stay behind it.
- Camera: the Sony ZV-E10 is the verified body on USB and Wi-Fi; whether Canon
  ships in the first tether release is still open.
| 2026-12-06 | M7-17/S40 | Icon, panel density and Android review | Original mobile launcher icon, progressive layer pages, slider styling, FFI proxy invalidation and GLES geometry ordering. FFI 33/33; iPhone/iPad 8/8 each; Android safe-region 5/5 and three pixel-identical portrait restoration cycles. Strict host Clippy remains failing; physical latency, thumbnail fill and camera product handoff remain open. See `spikes/S40-mobile-review.md`. |
| 2026-12-07 | M7-17/S42 | Device camera joins the shared capture page | 本机/联机 switch; iOS AVFoundation preview and capture, Android CameraX through a files mailbox (state.json + alternating JPEG frames) because CrossSwift has no platform-view embed. Android verified live view, 960×1280 capture, EV/lens controls, 本次拍摄 → batch copy; iOS simulator switch test and tether regression pass. Letterbox and import-without-document stay open (P-135, P-136). Detail: `spikes/S42-local-camera.md`. |
| 2026-12-07 | M7-16/S41 | History list, hold-to-compare and project cards | `pc_engine_history` lists engine states; the shared History panel jumps with `history.selectState` (1 ms) and marks redo steps `可前进`. Hold-to-compare composites the opened document through the reduced worker (37 ms build, 11 ms present) and restores the live preview on release (36 + 7 ms). Projects record size/layers/date and render cards; library, project and batch copy follows v3; the camera page collects a connection's captures (`本次拍摄 N 张 · 选择`) and hands them to the batch panel. FFI history test and the Android build pass; iOS builds and links, device run pending. Detail: `spikes/S41-history-compare-projects.md`. |
