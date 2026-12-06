# S40 — Mobile icon, panel density and Android rendering review

Date: 2026-12-06
Status: PARTIAL — icon and focused fixes implemented; physical-device performance and full v3 acceptance open.

## Decision

The screenshots expose problems at different layers. Panel density belongs to
the app's presentation, Android slider appearance belongs to CrossSwift's native
control renderer, and unnecessary navigation-image invalidation belongs to the
app's FFI command path. Android resize artifacts also involve native-window /
GLES presentation lifecycle. These findings do not establish a general Swift,
Rust or cross-platform performance ceiling.

## Implemented

- Original silhouette icon combines a person, a phone and a camera lens. SVG
  masters, preview, opaque iOS icon and Android adaptive/legacy launcher assets
  are supplied. Provenance: [assets README](../assets/README.md).
- Layers use a list-first page, a selected-layer Properties page and a More
  page for structural actions. Visibility, selection, opacity, lock, rename,
  blend, duplicate, grouping, arrangement, deletion and history are retained.
  Rename dismisses focus before returning to the list; each page starts at
  its own scroll origin. The page boundary uses `AnyView` to keep types shallow.
- Transform controls explain locked layers and layers without drawable bounds
  before dispatching commands. Adjustment layers no longer expose a raw
  transform error as their primary UI.
- CrossSwift Android Material sliders use a thin track and a round thumb,
  with dense ticks suppressed. Swift still quantizes values using the supplied
  step. This change is committed as `61209f5` in the sibling `crossswift`
  checkout and must travel with the app change.
- FFI compares active document identity/revision around each command. Read-only
  queries such as `layer.list` preserve the GPU navigation image. Edits,
  document replacement and undo/redo invalidate it; a returned error also
  invalidates if the document changed. Command journal metadata is insufficient
  because undo is not itself journaled.
- Android GLES size changes recreate only the window Surface while preserving
  the device, compositor and navigation image. Apply native buffer geometry
  **after** EGL connects/configures the new surface. Applying it before the
  connection reproduced a narrow/stretched image on landscape → portrait.
  Surface reattachment also preserves the viewport in shared metrics.

## Verification

- Rust FFI: **33/33** pass, including query/edit/undo/redo invalidation,
  camera-worker and batch behavior. Final log:
  `/tmp/photocraft-S40-final2-ffi-tests.log`.
- iOS simulator app, native UI runner and Android arm64 APK build successfully.
  Final Android build: `/tmp/photocraft-S40-egl-order-build.log`.
- iPhone SE and iPad: **8/8 each**, serial on the fixed devices. Flows cover
  layer properties/rename, structure operations, text, rotation/scale, library
  tile hit regions, selected-photo batch/resume and adaptive drafts.
  Logs: `/tmp/photocraft-S40-final-iphone-ui.log` and
  `/tmp/photocraft-S40-final-ipad-ui.log`. Xcode reported success for both;
  the iPhone run warned that its result bundle could not fully import activity
  logs (`mkstemp` / CAS failure). Its console test results are available, but
  that result bundle is incomplete.
- Android `SafeWindowRegionTest`: **5/5** pass.
- Android emulator real saved 1059×1066 three-layer document: three complete
  portrait → landscape → portrait cycles, plus open/close Layers. After each
  cycle, the canvas crop `(0,290)-(1080,2180)` is pixel-identical to the initial
  portrait screenshot. Landscape and panel screenshots were visually inspected.
  Earlier EGL recreation alone fixed panel resizing but **failed** portrait
  restoration; the final geometry-order correction is part of the verified APK.
- iOS installed icon is opaque (`sips hasAlpha: no`). Both repository
  `git diff --check` checks pass.
- Strict host Clippy **does not pass**: the spike has raw-pointer FFI API lints,
  host-only unused items and other warnings promoted by `-D warnings` (37 lib,
  38 lib-test diagnostics). See `/tmp/photocraft-S40-final-clippy.log`.
  No lint suppression or test weakening was introduced to claim a pass.

![Layers list](assets/S40-android-layers.png)
![Transform controls](assets/S40-android-transform.png)
![Landscape canvas](assets/S40-android-landscape.png)
![Portrait restored](assets/S40-android-portrait-restored.png)

## Density and remaining performance work

Library browsing keeps photo tiles and primary navigation; batch actions appear
when photos are selected. Batch means general processing: size, exposure, tone,
white balance and optional local/model operations, subject to each operation's
implementation status in S36. The icon and panel work do not complete all of
those operations.

Screenshots mainly show the **layers** panel; the photo **library** is a
separate surface. Its thumbnail bridge still uses `ContentScale.Fit` even when
Swift requests fill. Project covers, remaining panel polish, consistent
localization and full v3 visual acceptance remain open.

The emulator uses GLES → ANGLE → SwiftShader software rendering. Its timings
cannot establish tablet GPU performance or a frame-rate target. Continuous
zoom and 90-degree edit latency still need a physical-device trace that separates
input/UI, commands, composition, proxy build and present. The FFI fix removes
one avoidable cause; it does not remove all synchronous composition or Swift
proxy rebuilds. iOS navigation and physical fold/resize remain performance and
hardware acceptance items.

## Camera integration assessment

| Path | Verified foundation | Product integration still needed |
|---|---|---|
| Local camera | Photo-picker import and persistent library exist; no native capture pipeline wired into the product | Native/system capture, permission and cancellation handling, then app-owned photo → library → batch/editor; embedded preview/manual controls need platform adapters |
| External Wi-Fi | Rust PTP/IP worker behind `camera.open {mode:"wifi",host,port}`; prior Xiaomi Pad + Sony ZV-E10 live view and real capture fetch in S33/S35 | User-facing connection/reconnect, session destination, captured-photo persistence and library navigation; default page still starts simulated |
| External USB | Android Sony probe proves live view and capture; platform transport investigations recorded separately | Unified transport adapter, permission/disconnect lifecycle and product page wiring; iPhone USB remains open |

Recommended sequence: finish capture-result persistence and session/library
handoff, add local capture via the same import pipeline, then unify USB with
the existing external-camera command path. Keep one shutter on the camera page.
The previous Wi-Fi hardware evidence is documented in
[S33](S33-android-wifi.md) and [S35](S35-wifi-capture-fetch.md); no new physical
camera capture was performed in this review.
