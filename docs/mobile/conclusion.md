# PhotoCraft Mobile — feasibility conclusion

**Date:** 2026-12-04
**Gate:** G1 Android vertical slice; G2 iOS canvas; G3 HarmonyOS canvas
**Verdict:** The architecture is sound. The load-bearing assumptions — a Rust
engine behind a C ABI, a native GPU surface owned by the engine, and one UI
language across Android and Harmony — are proven on the three canvas surfaces:
the same `pc_engine_*` calls drive an `ANativeWindow`, a `CAMetalLayer`, and an
`OHNativeWindow`. The Harmony feasibility run used a native ArkUI XComponent host; since then the
CrossSwift `SwiftUIHarmony` host has been proven in the HarmonyRuntimeProbe: a
SwiftUI tree owns an XComponent `nativeSurface`, the real PhotoCraft engine
presents wgpu pixels into it, and the file bridge imports a picked photo through
`pc_engine_import_fd` (see editor-interaction.md, 第十六/十七刀). The product
Harmony UI is now being migrated onto that shared SwiftUI path. G1/G2 platform
leaves (Chinese IME and full Rust debug symbols) remain open. The AI mask now passes
on both hosts: a real ML Kit mask and a real iPhone Vision mask each reach a
layer mask and composite through the engine.

**Scope of this verdict.** It answers *can the architecture run on each
platform* and *is the demo reproducible from source*. It is not a performance
comparison: the user-facing decision is to keep the demos running, measure only
when a product flow is visibly slow, and defer optimization. All timings in this
document are single-run evidence from emulators/simulators, not release budgets.

## What the slice proved

| Assumption | Evidence |
|---|---|
| SwiftUI (CrossSwift) drives a real engine through a flat C ABI | `pc_engine_execute("file.new")` 4–19 ms; `pc_engine_open_pcraft_path` opens a real file in 6–23 ms |
| The engine composites straight into the platform surface, no readback | `Compositor::render` → blit per `ChunkOut` → `ANativeWindow`; 1024×768 presents in 3–49 ms |
| A 45 MP document is usable in navigation | Full fit-to-screen 1362 ms first / 336–411 ms cached; 2048×1366 proxy builds in 1.7–2.2 s, then 9–35 ms per frame |
| Edits go through the session and undo cleanly | `image.adjustments.brightnessContrast` 11 ms; undo/redo verified by pixel |
| A canvas tool can be a real engine edit, not a UI crop | The Crop frame maps view points to document pixels and runs `image.crop`: Studio 1600×1200 → 700×500 at (100, 80) on iOS, 788×788 at (414, 36) on Android; undo restores the full canvas |
| Both hosts can hand a picked document to the engine | Android SAF `ParcelFileDescriptor` and iOS `fileImporter` both reach `pc_engine_open_pcraft_fd`. On iOS the same picked URL saves back through `pc_engine_save_pcraft_fd`: `pick-flow` wrote 60,908 bytes and reopened a visibly darkened project. The system picker opens in the simulator |
| Documents round-trip and open from the platform picker | `.pcraft` save/load 13 ms / 1 ms; SAF `OpenDocument` → fd → `Triangle` 800×600 (3 ms) and `Red` 400×300 render correctly |
| Panics stay inside Rust and crashes symbolize | `debug.panic` returns `{"ok":false,"error":"engine panicked"}` with the PID alive; Rust SIGSEGV shows `pc_engine_crash_probe+36`, Swift SIGTRAP shows `PhotoCraftDemo.swift:374:19` |
| Lifecycle and surface loss are handled | Rotation and background/resume re-attach; 60 presents leave PSS flat |
| The package can ship | arm64 release APK **121 MB**, launch 0.15–0.21 s, first canvas ~0.25–0.4 s |
| Real mobile GPUs run the surface path | Xiaomi Pad (Adreno 732) attaches `3112x1396 Rgba8Unorm` on **Vulkan**, presents the 1024×768 document in 73–105 ms, and runs the ML Kit mask end to end; no emulator-only GL path |
| The same ABI drives a second platform | iOS `CAMetalLayer` attaches at 2016×2343 with Metal; `#3366cc` renders exactly `(51,102,204)` at 4:3; `Triangle.pcraft` / `Red.pcraft` open; brightness −40 → `(201,20,20)`, undo/redo verified by pixel |
| Edits save back to a real file | `pc_engine_save_pcraft_fd/path` wrote 60,908 bytes (Android 27 ms, iOS 47 ms) and the saved file reopened with the same size, name and 1600×1200 bounds |
| A nested multi-layer project opens and navigates | `studio.pcraft` (1600×1200, two nested groups, six shapes) opens in 27 ms (iOS) / 16 ms (Android); `layer.list` reports depth 0–2; `pc_engine_set_viewport` zooms and pans with the frame moving by the requested pixels |
| The UI stack can hold a real panel, not just a canvas | `layer.list` (flat) renders a selectable layer list on both hosts; select/show/hide/new/duplicate/delete go through `pc_engine_execute`. iOS sheet OCR reads `Layers (2)` / `Layer 1` / `Background`; Android reads `Layers (1)` / `Background` |
| AI results can be presented without moving pixels through the UI | `pc_engine_view_transform` (ABI v2) maps normalized boxes to canvas points from a thread-safe metrics snapshot; iOS and Android both draw the two mock face boxes, and Android edges match the computed rects within 1–3 px |
| AI can be one cancellable engine job on every host | `pc_ai_job_start/poll/cancel` drives the same panel on iOS and Android. The contract shape is exercised by the mock, and the platform backends now run behind it: Apple Vision on a real iPhone and bundled ML Kit on the Android emulator both return face/pose/torso regions on the same portrait, and pose also carries normalized joints that one shared skeleton view draws (S20) |
| A platform AI mask can become canvas pixels without UI state | **Android:** ML Kit selfie segmentation returned an 825×1100 mask (2.2% foreground); **iOS real iPhone:** Vision returned a 1512×2016 mask while the Metal surface was attached at 1134×1711. In both cases `pc_ai_job_complete_mask` stored the mask, `pc_ai_job_apply_mask` attached it as a layer mask, and the 825×1100 composite was 95% transparent. The iPhone foreground bbox `387,570–653,901` matches macOS Vision exactly; the mask never entered SwiftUI state. `spikes/S6-ai-mask.md` |
| A platform AI mask can drive a local edit, not only a cutout | Android ML Kit mask (825×1100) → `pc_ai_job_apply_selection` writes `doc.selection` as an undoable `Select Subject`; the 调整 sheet's new layer then takes that selection as its mask, and brightness +40 changed only the mask's 36,959 px. iPad (synthetic mask): the adjustment layer changed exactly the oval (27.1 %, every changed pixel inside, corners untouched). `生成蒙版` and `用作选区` are both undoable (P-071 closed). `spikes/S16-ai-sheet.md` |
| A detection box alone can drive a local edit | `pc_ai_job_apply_region_selection` turns a result row into a soft ellipse (face) or feathered rectangle (person/torso) and writes it as an undoable `Select AI Region`. iPad/iPhone SE Vision face 90 % and Android ML Kit face 100 %: the next brightness layer changed only the face box (normalized bbox ≈0.499,0.340,0.099,0.055 and 0.494,0.325,0.100,0.075), corners stayed byte-identical, and undo restored the composite. The earlier multi-Undo synthetic swipe was the UI's coalesce-key bug, not the engine; P-099 is closed and the 24 MP XCUITest now shows one key and one Undo (S18). Region action is a tappable row because CrossSwift truncates native button titles (P-098). `spikes/S16-ai-sheet.md` |
| Camera controls can share one backend contract | The simulated `camera.open/state/set/focus/capture` body drives the same radial dial and settings page on iOS and Android; every command also queues a `camera.status` / `camera.focused` / `camera.captured` event that the clients drain through `pc_engine_poll_event` (status coalesced, queue capped at 16). The shared page now sends tap-to-focus and confirmed white-balance changes: iOS `对焦 · camera.focus` and `白平衡 AWB -> 日光`, Android the same `AF-S 已合焦` / `白平衡 日光` rows. Seventeen XCUITests pass on both fixed simulators. Presentation + ABI only; the real Sony transport is separate (S21) |
| A real Sony body is controllable over USB | On macOS ImageCaptureCore, the ZV-E10 (firmware 2.00) returned 93 property descriptors, accepted `0xD21E` ISO 400→800 and `0x5010` +0.3 EV with polled read-back, and delivered a 1024×576 JPEG directly from `StartLiveView`. On iPhone 16 Pro (iOS 18.7.7) the same body returned 95 descriptors, streamed live view at 9.2 fps (146 KB frames), accepted ISO 125→200 with read-back and restore, and a full S1/S2 press produced a 6000×3376 JPEG fetched over the tether (S32) |
| A real Sony body is controllable over Wi-Fi too | On the Xiaomi Pad, a cold launch of `dev.photocraft.mobile` over PTP/IP connected to the ZV-E10 (95 properties), streamed nine changing ~88 KB frames, and `camera.capture` saved `DSC02888.JPG` (4,684,715 bytes, 6000×3376). Wi-Fi live view stays `GetObject 0xFFFFC002`; a capture needs `0xD222=0x0011` and the host package `0xFFFFC003` while `0xD215` reports the RAM range (S33, S35) |
| Text input can become a real engine layer | The Android Text panel takes a platform `TextField` (IME composes into the binding) and runs `type.create` — `{"layer":3}` and **Layers (2)** with `hello`. On a real iPhone the system Pinyin keyboard recorded the full trail `n → ni → ni h → … → nihao → 你好`, committed `U+4F60 U+597D`, and `type.create` created layers 14/15/16 (`Documents/ime_log.txt`). On a Xiaomi Pad the system keyboard committed `你好` and `type.create` created layer 6 (`[121,199,553,288]`) then layer 7, with every binding change in logcat. iOS `text-flow` also OCRs `你好 PhotoCraft` on the canvas. The emulator image's missing pinyin pack is emulator-only (P-063/P-064, closed) |
| The same ABI drives a third platform | HarmonyOS `OHNativeWindow` through `OhosNdk`; attach/create/present all 0; `#3366cc` in a 1650×1237 (4:3) rect; brightness −40 → `(39,79,167)`, undo/redo verified by pixel |

Evidence: `spikes/S1-android-vertical-slice.md`,
`spikes/S1-ios-vertical-slice.md`, `spikes/S3-harmony-canvas.md`, screenshots
in `spikes/assets/`, pitfalls P-001…P-050.

## How the plan answers the four questions

**Why iOS stays native instead of CrossSwift on all three.** iOS is where a
mistake costs the most: the App Store review, `ImageCaptureCore` tethering,
Photos, Core ML and Pencil all live in Apple's frameworks, and SwiftUI/AppKit
already are the native answer. Keeping iOS native keeps the reference
implementation on the platform with the least UI risk, and gives the other two
platforms a behavioral reference to match. CrossSwift is a bet on platforms
that have no equivalent first-class UI stack for this app; it is pinned and
kept behind a fallback (ADR-001, P-015).

**Does the UI framework change how each OS calls AI.** Not architecturally. AI
is an engine job: the UI submits a command and receives an event with a result
handle (ADR-005). The framework only decides where a settings sheet or mask
overlay lives. Platform AI (ML Kit, Core ML, Harmony AI) enters through a thin
per-OS adapter behind the C ABI, because ML Kit is Kotlin/Java and Core ML is
Swift/ObjC; models that must work without Google Play services ship bundled or
run through MediaPipe/LiteRT/ONNX Runtime. Mask pixels stay in the engine and
reach the UI as a handle, never through SwiftUI state (P-017).

**Is FFI binding painful.** It is bounded, not free. The contract is one flat C
ABI — `pc_engine_*` functions, JSON command payloads, handles instead of
`Session`/`Document` pointers — so each platform needs a small generated glue
layer, not a binding generator over the whole engine. The real costs found in
the slice were: a JNI string bridge because Swift cannot call the `JNIEnv`
table directly, panic containment (`catch_unwind`) so a Rust panic never crosses
into Swift, and linking the Swift library to the Rust library by name (P-022).
None of them leak beyond the adapter. Budget roughly a week per platform for
the glue plus its tests, and keep the ABI versioned.

**Is the surface plan right.** Yes, with two corrections the slice found: clear
the surface in its own pass before compositing (P-039), and rebuild the EGL
surface on a size change instead of reconfiguring it (P-041).

## Open risks and what closes them

| Risk | Close with |
|---|---|
| All timings are CPU GL (SwiftShader) | Not a gate. Run a hardware *smoke test* (does the same build render?) when a device is available; timing parity is out of scope this phase |
| A very large `.pcraft` still reads into memory | Normal files open from the picked `ParcelFileDescriptor` today; stream multi-GB files through the VFS if that case matters (S1-17, P-007) |
| No Chinese IME run | IME composition/commit/cancel on a device with a Chinese keyboard (S1-09) |
| Rust frames have no file:line | Ship an unstripped or split-debug symbol package for release symbolication; the function name already resolves |
| iOS colors were sRGB double-encoded | Prefer `Bgra8Unorm`; screenshot now matches the engine pixel (P-044) |
| No AI mask path | One mask as an engine result drawn on the canvas (S1-14) |
| CrossSwift Harmony UI host unproven | The canvas uses ArkUI + NAPI. Prove `SwiftUIHarmony` with a smaller probe that does not need DazzUI/NativeAPI checkouts, or port the XComponent host behind it |
| TextureView composition latency | Measure on hardware; `SurfaceView` variant if it shows (P-005, P-027) |
| Two UIs drift | Extract UI-agnostic tools; the iOS app is the reference (P-016) |

## Next steps, in order

1. Finish the remaining platform leaves in product order: S1-09 (IME),
   S1-14 (AI mask), then S2-03/S2-04/S2-05 on iOS. The frame path itself needs
   no further measurement; a hardware smoke test is enough.
2. Continue G2: rotation/background, `UIDocumentPicker` with security-scoped
   URLs, Vision/Core ML job, Chinese IME, Pencil. The canvas slice (S2-01) is
   done.
3. Finish G3: resize/background, one HMS AI result, and a CrossSwift
   `SwiftUIHarmony` host probe. The canvas itself is no longer a risk.
4. Freeze the C ABI at v0: commands, events, jobs, handles, error shape,
   version negotiation; write the conformance test all three UIs run.
