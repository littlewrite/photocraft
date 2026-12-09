# Mobile spike reports

These are historical records, kept as written, and they refer to the old
`mobile/spike/` layout, `PhotoCraftMobileSpike`, `PhotoCraftDemo.app`,
`dev.photocraft.iosspike` and `PC_SPIKE_*`. The app now lives at `mobile/` as
`PhotoCraftMobile` / `PhotoCraft.app` / `dev.photocraft.mobile` / `PC_UI_*`; read
paths in these reports accordingly.

One file per spike, named after its task id and topic:

```text
S1-android-vertical-slice.md
S2-ios-canvas.md
S3-harmony-canvas.md
```

Keep the report short. The decision and the evidence matter more than the prose.

## Template

```text
# S-XX — Title

Status: TODO | DOING | BLOCKED | DONE
Owner:
Timebox:
Gate:

## Question

What single uncertainty does this spike remove?

## Hypothesis

What do we expect, and why?

## Method

Devices, OS versions, toolchain, commit, commands run.

## Result

What happened. Include numbers, not impressions.

## Evidence

Logs, screenshots, APK/HAP size, frame timings, memory readings, crash reports.

## Decision

Pass / fail / inconclusive. What changes in the plan?

## Follow-ups

Tasks created or closed. Pitfalls updated.
```

## Index

| Spike | Status | Decision | Report |
|---|---|---|---|
| G1 Android vertical slice | DONE (platform leaves open) | Surface, FFI, engine, 45 MP, edit/undo, release packaging pass | [S1-android-vertical-slice.md](S1-android-vertical-slice.md) |
| G2 iOS canvas | DONE (first slice) | CAMetalLayer + wgpu, real `.pcraft`, edit/undo pass | [S1-ios-vertical-slice.md](S1-ios-vertical-slice.md) |
| G3 Harmony canvas | DONE (canvas/engine) | XComponent + wgpu GLES + engine document/edit/undo pass; CrossSwift host open | [S3-harmony-canvas.md](S3-harmony-canvas.md) |
| S6 AI subject mask | DONE (Android + real iPhone) | GRAY8 mask → job → layer mask → compositor; 95% transparent composite; no UI pixels | [S6-ai-mask.md](S6-ai-mask.md) |
| S2 Chinese IME | DONE (iPhone + Android tablet) | Pinyin composes in the platform field, commits 你好, and creates real type layers on both devices | [S2-chinese-ime.md](S2-chinese-ime.md) |
| S9 Layers panel v2 | DONE (emulator; pad pending) | Select, rename, opacity, blend, lock, arrange and undo/redo through `layer.*`; `layer.list` carries the row state | [S9-layers-panel.md](S9-layers-panel.md) |
| S10 Canvas move gesture | DONE (Android swipe; iOS entry points) | Drag picks the layer under the finger and translates it as one coalesced undo step; −433 px on Android, +127/+63 on iOS, one undo each | [S10-move-gesture.md](S10-move-gesture.md) |
| S6 macOS USB camera | DONE (macOS control) | ImageCaptureCore PTP session, SDIO 1–3, property read/write with polled read-back, 1024×576 live view; shutter not pressed | [S6-usb-macos.md](S6-usb-macos.md) |
| S7 Android USB host | DONE | PTP session, SDIO 1–3, 32 operations, `0xD26A` read-back, 1024×576 live view and an authorised shutter that returns a 6000×3376 JPEG pass on the Xiaomi Pad (P-079 16 KB reads, P-082–P-084 capture) | [S7-android-usb.md](S7-android-usb.md) |
| S8 像素蛋糕 Sony stack | DONE (static) | Its Sony stack uses `0x9210` to open the session and `0x1009`/`0xFFFFC002` for live view, like ours; the state machine, not the code, is what we copy | [S8-pixcake-sony-stack.md](S8-pixcake-sony-stack.md) |
| S16 AI sheet | DONE (both hosts) | Face detection, pose/torso presentation, explicit person mask, selection and masked adjustment; Vision pose/segmentation remain device-only | [S16-ai-sheet.md](S16-ai-sheet.md) |
| S17 Camera page | DONE (simulator UI) | Shared 4:3 page, circular four-band dial, timer/shutter rows and `camera.*` wiring work on iPad, iPhone SE and Android; real transport is the next step | [S17-camera-page.md](S17-camera-page.md) |
| S18 UI test harness | DONE | Headless XCUITest drives the hand-built app: 24 MP adjust history (`k1`, one Undo), camera page + shutter + dial + focus/white balance, AI face row → selection, pose skeleton, AI subject mask → selection and mask add, crop + undo, text-layer create, save, layer opacity/lock/rename/structure and both transform paths plus the landscape camera layout pass 18/18 on iPad and iPhone SE | [S18-ui-test-harness.md](S18-ui-test-harness.md) |
| S19 Transform panel | DONE | Shared scale/rotation panel sends one `edit.transform` on apply; 90° and 150% each undo to the exact prior bounds; 6/6 XCUITest on iPad and iPhone SE, Android panel verified | [S19-transform-panel.md](S19-transform-panel.md) |
| S20 Pose keypoints | DONE (iOS simulator mock + Android real ML Kit) | Vision and ML Kit map into one normalized `points` list; one shared Capsule/Circle skeleton draws on both canvases. Android reports 15 points from the real model, iOS uses a 15-point mock because Vision pose is device-only; the simulator suite is now 18/18 (S18) | [S20-pose-keypoints.md](S20-pose-keypoints.md) |
| S21 Camera focus and white balance | DONE (simulator body) | `camera.focus` and `camera.set wb` drive the shared preview and settings block; iOS tests report `对焦 · camera.focus` and `白平衡 AWB -> 日光`, Android shows `AF-S 已合焦` / `白平衡 日光`; 17/17 on both iOS simulators and Android build successful | [S21-camera-focus-white-balance.md](S21-camera-focus-white-balance.md) |
| S22 Tether skeleton | DONE (skeleton) | `mobile/spike/tether` owns PTP/IP init (six formats), the event channel, Sony SDIO 1–3 with the `0x2003` fallback, property forms 0/1/2, `0x9204`/`0x9205`, `0x9207` S1/S2, live view and the captured-image package; a `pc-ptpip-replay 1` transcript pins the measured handshake and a TCP reader survives a split header. 13/13 tests, clippy clean | [S22-tether-skeleton.md](S22-tether-skeleton.md) |
| S23 Camera FFI tether | DONE (device-independent) | `camera.*` can open a real Wi-Fi `TetherCamera`, map Sony descriptors to the page and confirm writes by read-back; 15 tether tests, 22 FFI tests (loopback Sony server), iOS 18/18 on both simulators and Android arm64 build pass. Live view, object fetch, connection UI and off-thread worker remain | [S23-camera-ffi-tether.md](S23-camera-ffi-tether.md) |
| S24 Camera worker and Wi-Fi form | DONE (simulator + loopback) | Wi-Fi open/set/focus/capture run on a per-thread camera worker; `camera.open` is pending + event-driven, the manual host/port form surfaces `连接失败` without freezing, 16 tether + 24 FFI tests pass, iOS 19/19 on both fixed simulators; read-only `0x500D` falls back to `0xD20D` | [S24-camera-worker.md](S24-camera-worker.md) |
| S26 Live view | DONE (iOS simulator + Android emulator + loopback) | `camera.liveView` starts a worker stream: `0xFFFFC002` → JPEG → newest-frame mailbox → `pc_camera_live_frame` → `UIImage`. The simulated body serves its fixture, the page dims `LIVE` when stopped, and the settings toggle sends the command. tether 18/18, FFI 27/27, iOS 19/19 on both fixed simulators; the Android emulator decodes from `cache/LiveFrames` and completes capture → import | [S26-live-view.md](S26-live-view.md) |
| S25 Capture fetch | DONE (simulator body; real-body fetch open) | `camera.capture {path}` presses the shutter, polls `0xD215`, fetches `0x1009` and writes the object before `camera.captured` carries `file`/`name`/`bytes`; the page shows `已保存`; `导入到画布` places a Smart Object layer into the open project (never replaces it). 17 tether + 25 FFI tests, iOS 19/19 on both fixed simulators, Android arm64 build passes | [S25-capture-fetch.md](S25-capture-fetch.md) |
| S27 Export photo | DONE (iOS simulators + Android emulator) | Full-document readback → JPEG → Photos (iOS) / MediaStore `Pictures/PhotoCraft` (Android); 1600×1200 59 KB on iPad, 54 KB on Android, FFI 28/28 | [S27-export-photo.md](S27-export-photo.md) |
| S28 Lifecycle | DONE (iOS simulators; leak check open) | Background → foreground keeps `图层 7`; rotation to 667×375 keeps the toolbar and sheet reachable after the compact-list fix (P-115) | [S28-lifecycle.md](S28-lifecycle.md) |
| S29 Photo picker | DONE (iOS simulators + Android emulator) | iOS `PhotosPicker` and Android 13+ `PickVisualMedia` return scoped bytes/URIs into the same importer; no library-wide permission. iPad/iPhone SE report `从相册载入`; the Android picker imports a 1024×768 image and presents the canvas | [S29-photo-picker.md](S29-photo-picker.md) |
| S30 Android product flow | DONE (Android emulator) | Real project opens through DocumentsUI, the 20 MP portrait imports, ML Kit reports face 100% / pose 15 points / torso 100%, the simulated shutter places a Smart Object, and export publishes a 3376×6000 MediaStore image. Fixed P-116 (stale header) | [S30-android-product-flow.md](S30-android-product-flow.md) |
| S31 Camera aspect ratio | DONE (simulated body + loopback) | `0xD211` write with read-back; `画幅` sends `camera.set` and the preview follows the confirmed label. Tether 19/19, FFI 28/28, iOS 24/24 on both fixed simulators, Android emulator 4:3 → 1:1 | [S31-camera-aspect.md](S31-camera-aspect.md) |
| S32 iOS USB camera | DONE (iPhone 16 Pro, iOS 18.7.7) | ImageCaptureCore after control authorization: Sony handshake with `0x9202`, 95 properties, 9.2 fps live view, ISO write/read-back/restore, and S1/S2 producing a 6000×3376 JPEG fetched over the tether (P-118–P-120) | [S32-ios-usb.md](S32-ios-usb.md) |
| S33 Android Wi-Fi camera | DONE (Xiaomi Pad) | Real ZV-E10 over PTP/IP on the Xiaomi Pad: two cold launches with 95 properties and nine changing ~149–154 KB frames each. Wi-Fi live view goes straight to `GetObject 0x1009`; `GetObjectInfo` is the Wi-Fi reset path (P-124). Capture fetch is S35 (P-121–P-123, P-125, P-126) | [S33-android-wifi.md](S33-android-wifi.md) |
| S34 Pixel Cake Wi-Fi stack | DONE (static APK analysis) | Kotlin → JNI → C++ Sony controller; `0xD215` last-capture handle, `0xD278` HTTP live-view URL, PTP/MTP contents mode before storage/object listing; reference only, no vendor binary linked (S34) | [S34-pixcake-wifi-stack.md](S34-pixcake-wifi-stack.md) |
| S35 Wi-Fi capture fetch | DONE (Xiaomi Pad + real ZV-E10) | `0xD222=0x0011` at open, S1 wake, shutter, poll `0xD215` for 0x8000–0x8FFF, then `GetObject 0xFFFFC003`: 4.8 MB package → 6000×3376 JPEG. Storage listing stays 0x2013 over PTP/IP (P-127, rule 74) | [S35-wifi-capture-fetch.md](S35-wifi-capture-fetch.md) |
| S36 General batch processing | PARTIAL — initial slice | Ordinary adjustments on selected photos through a private Rust worker; originals preserved, per-photo output/progress/errors and cooperative cancellation. FFI 32/32, Swift models, iPad/iPhone SE native flows, iOS and Android builds pass; preview/WB/project history/local operations remain open | [S36-general-batch.md](S36-general-batch.md) |
| S37 Adaptive editor workspace | IMPLEMENTED — hardware fold verification open | Shared measured-window layout, stable canvas/transform drafts, scrolling layers/transform controls and Android largest-safe-pane hinge fallback; evidence and limitations in the record | [S37-adaptive-workspace.md](S37-adaptive-workspace.md) |
| S38 Library and navigation | IMPLEMENTED — initial product flow | App-owned photo library, project list, selection → general batch → editor, replacement confirmation, save-target isolation and canvas reattachment; final iPhone 6/6 and iPad 5/5 native flows | [S38-library-navigation.md](S38-library-navigation.md) |
| S39 Mobile visual shell | PARTIAL — visual acceptance open | Shared neutral editor chrome/library styling, Android safe-area correction and constrained thumbnail cells; remaining panel/bridge/rotation work in record | [S39-mobile-shell.md](S39-mobile-shell.md) |
| S40 Mobile review | PARTIAL — focused fixes verified | Original mobile icon, list-first layers, Android slider styling, revision-based proxy invalidation and GLES buffer geometry ordering; iPhone/iPad 8/8 each, FFI 33/33, Android resize pixels verified; physical performance/camera product integration open | [S40-mobile-review.md](S40-mobile-review.md) |
| S41 History, compare and project cards | IMPLEMENTED — Android verified; iOS run pending | `pc_engine_history` rows with jump via `history.selectState`; hold-to-compare composites the opened document through the reduced worker (37 ms build, 11 ms present on the AVD); projects record size/layers/date and render cards; the camera page collects a connection's captures for the batch panel; library and batch copy follows v3 | [S41-history-compare-projects.md](S41-history-compare-projects.md) |
| S42 Device camera | DONE on emulators — physical runs open | 本机/联机 switch on the shared page: iOS `AVCaptureSession` preview, flash/lens/EV/timed shutter; Android CameraX delivers frames and state through `files/LocalCamera` (state.json + alternating JPEGs) because CrossSwift has no platform-view embed. Android captured 189,261 B at 960×1280, EV +1.0 reached the camera, batch reproduced the copy; iOS switch test plus tether regression pass. Letterbox on Android and import-without-document open (P-135, P-136) | [S42-local-camera.md](S42-local-camera.md) |
