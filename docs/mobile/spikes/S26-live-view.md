# S26 — Live view: body frame → worker → platform image

**Status:** DONE (iOS simulator + Android emulator + loopback body; Android Wi-Fi real body in S33; iOS real-body run pending)
**Owner:** mobile spike
**Timebox:** 2026-12-05
**Gate:** G4 / S4-07e

## Question

Can the page show the body's live-view frames without blocking the UI thread
and without pushing JPEG bytes through the event queue or SwiftUI state?

## Hypothesis

The worker already owns every blocking round trip. Give it a stream flag: every
100 ms it fetches Sony's `0xFFFFC002` object, extracts the JPEG, and keeps only
the newest frame in the mailbox. The UI copies the newest frame through a
dedicated C call at its own 5 fps and decodes with the platform image API. The
event queue stays a control channel.

## Method

Tether (`mobile/spike/tether/src/camera.rs`):

- `live_view_frame()` fetches `0xFFFFC002` and runs the reply through
  `ptp::jpeg_from_live_view` (offset/length package, trimmed to `FF D9`).
- `set_live_view`/`live_viewing` record what the page asked for; the cadence
  stays with the caller.

FFI (`mobile/spike/ffi/src/lib.rs`):

- `CameraMailbox` gains `frame: Option<Vec<u8>>` and `frame_seq`.
- `camera.liveView {"on":bool}` queues `CameraRequest::LiveView`; the worker
  confirms with a `camera.status` carrying `live`.
- The worker loop wakes every ≤100 ms while streaming, fetches one frame and
  replaces the mailbox frame. Ten consecutive failures stop the stream and
  publish one `实时取景失败：…` error. `Open`/`Close` clear the frame.
- `pc_camera_live_frame(out, capacity)` returns the byte count, `-(required)`
  for a sizing query, or 0 when no frame is available. It never returns a
  pointer into Rust memory.
- The simulated body reports `live:true` on open and serves its generated
  320×240 fixture, so the whole decode path runs without hardware.

Swift:

- `CameraSnapshot` carries `live`. The panel shows `LIVE` in green only while
  it is true and dims it otherwise.
- `CameraPanel` is generic over the host's image view: `liveFrame()` returns
  JPEG `Data?`, `liveLayer(Data)` builds the platform image. iOS decodes with
  `UIImage`. Android copies the frame to `cache/LiveFrames/live-<slot>.jpg`
  (two alternating slots) and returns CrossSwift `Image(path)`; its public
  `Image(_ name:)` resolves an existing absolute path, and the Compose host
  decodes it with `BitmapFactory.decodeFile`, with `remember(path)` reloading
  when the slot changes. No CrossSwift API change was needed.
- The host requests the stream once per connection after `connected` arrives
  (a Wi-Fi body is not auto-started by the engine), and the settings row has a
  `实时取景 开/关` toggle that sends `camera.liveView`.

## Result

Rust:

- tether 18/18 (`live_view_frame_is_extracted_from_the_package`).
- FFI 27/27: `simulated_live_view_serves_the_fixture_and_toggles` and
  `wifi_live_view_serves_frames_from_the_body` (a loopback Sony body answers
  `0x1009` for `0xFFFFC002`; the worker's frame equals the sent JPEG).

Swift/UI:

- iPad Pro 13-inch and iPhone SE: the preview exposes `camera.liveImage` after
  open (the Rust frame decoded to `UIImage`), the capture → save → import flow
  still passes, and the settings toggle reports `实时取景 · camera.liveView`.
- Full suite 19/19, `TEST SUCCEEDED` on both simulators.
- Android emulator (arm64): the simulated body's frame lands in
  `cache/LiveFrames/live-1.jpg` (6,269 bytes, the fixture), and the preview's
  mean chroma is 0.40 (the colorful fixture) rather than the near-gray
  stand-in. Capture then reports `已保存 1 张`, `导入到画布` reports
  `已导入到画布 · simulated-capture.jpg`, and 图层 lists
  `capture-1796430582702 Smart Object`.

## Evidence

- `cargo test --manifest-path mobile/spike/tether/Cargo.toml` → 18 passed.
- `cargo test --manifest-path mobile/spike/ffi/Cargo.toml` → 27 passed.
- `/tmp/photocraft-ios-ipad-s27b.log`, `/tmp/photocraft-ios-phone-s27b.log`
  (the suite grew to 20 flows with S27; the S26 live-view test is unchanged).
- Android arm64 `:app:assembleDebug` succeeds and now exports
  `pc_camera_live_frame` (`nm -D`); the emulator log shows
  `camera capture (simulated) saved to …/cache/Captures/…` (P-113).

## Follow-ups

- Real ZV-E10 over Wi-Fi: frames are confirmed on the Xiaomi Pad (S33, nine
  changing ~88 KB frames); the delivered rate at the 100 ms worker cadence is
  still unmeasured, and the iOS real-body run is pending.
- Android: the file-backed decode is verified on the emulator; run the same
  flow on a hardware tablet and measure the bitmap churn and memory.
- If the platform decode or 5 fps proves too slow, option B (Rust decode +
  engine surface) remains open; both share the worker pull implemented here.
