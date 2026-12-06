# S25 — Capture fetch: shutter → 0xD215 → GetObject → file

**Status:** DONE (simulator body; Android Wi-Fi real body closed by S35; iOS real-body run pending)
**Owner:** mobile spike
**Timebox:** 2026-12-05
**Gate:** G4 / S4-07d

## Question

After the shutter, can the page get the actual frame off the body and prove it
landed on disk, without blocking the UI thread or claiming a transfer that did
not happen?

## Hypothesis

A capture is three steps, not one: press S1/S2 and release, wait for the body to
name the new object on `0xD215`, then `GET_OBJECT` (`0x1009`) that handle. The
whole sequence fits on the existing camera worker; the page only has to pass a
destination path and render the result event.

## Method

Tether (`mobile/spike/tether/src/camera.rs`):

- `capture_and_fetch()` = `capture()` then `fetch_last_capture()`.
- `fetch_last_capture()` polls `0xD215` until the handle is non-zero and
  differs from the previous capture (15 s default timeout), then reads
  `0x1009` and parses the package with `CapturedImage::parse` (JPEG/RAW bytes,
  object name, format code).

FFI (`mobile/spike/ffi/src/lib.rs`):

- `camera.capture` takes an optional `path`. The worker presses the shutter,
  publishes nothing yet, fetches the object, writes the bytes, then publishes
  `camera.captured` with `file`, `name` and `bytes`.
- A fetch or write failure still counts the press in `shots` and publishes
  `camera.error` (`取文件失败：…` / `保存失败：…`).
- The simulated body writes `fixtures/camera-sample.jpg` (6269 bytes, 320×240,
  generated pattern) when a path is given, so the Swift path is exercised
  without hardware.

Swift:

- `CameraSnapshot` decodes `file`, `name`, `bytes`.
- Both hosts create `Documents/Captures/` and pass
  `capture-<epoch-ms>.jpg`. The file name of the body's object is kept in
  `name`; the engine sniffs the bytes, so a `.jpg` destination also accepts RAW.
- The page shows `正在拍摄…` on the press and `已保存 N 张` only when the file
  field is present, followed by a row naming the file and its size.
- `导入到画布` runs `file.placeEmbedded` on the saved path: the capture becomes
  a placed layer (a Smart Object in the default preference) in the open
  project, and one Undo removes it. Import is explicit; a shutter never
  replaces the project the page was launched from.

## Result

Rust:

- `capture_fetches_the_object_named_by_d215` constructs `0xD215 = 0x12345678`
  and a `DSC02782.JPG` package; the test asserts the bytes and format code.
- `simulated_capture_writes_the_fixture_when_a_path_is_given` and the Wi-Fi
  capture test assert the file exists after the event.
- tether 17/17, FFI 25/25.

Swift/UI (iPad Pro 13-inch and iPhone SE, XCUITest):

- Shutter → `已保存 1 张`, file row `simulated-capture.jpg` / `6.1 KB`.
- `导入到画布` → `已导入到画布 · simulated-capture.jpg`; the layer list then
  shows `capture-…, Smart Object` (two runs: `…101565`, `…390007`), so the saved
  bytes became a real layer in the open document rather than a status-only
  claim, and the project the page was launched from is still open.
- Full suite 19/19 with `TEST SUCCEEDED` on both fixed simulators.
- Landscape iPhone SE (667×375): after a capture the file row appears under
  the status line and `导入到画布` stays hittable, so the left column did not
  push the new row off screen.
- Android `:app:assembleDebug -PandroidAbis=arm64-v8a` builds the shared host
  with the new capture form.

## Evidence

- `cargo test --manifest-path mobile/spike/tether/Cargo.toml` → 17 passed.
- `cargo test --manifest-path mobile/spike/ffi/Cargo.toml` → 25 passed.
- iPad Pro 13-inch: 19 tests, 0 failures (`testCameraPageControlsAndShutter`
  printed `已导入到画布 · simulated-capture.jpg` and the placed layer).
- iPhone SE: 19 tests, 0 failures, same placed-layer assertion.
- Logs: `/tmp/photocraft-ios-ipad-s25.log`, `/tmp/photocraft-ios-phone-s25.log`.
- Android arm64: `BUILD SUCCESSFUL`, shared Swift library rebuilt.

## Follow-ups

- Android tablet: capture to file is verified on the Xiaomi Pad (S35); placing
  that file on the canvas is still only exercised in the simulator.
- Real body: closed for Android Wi-Fi in S35 (`DSC02888.JPG`, 4,684,715 bytes,
  6000×3376). An iOS Wi-Fi run through the same tether crate is still pending.
- Live view: closed for Android Wi-Fi (S33); the iOS real-body frame path remains.
