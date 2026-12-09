# S42 — Device camera on the shared capture page

Status: DONE on both emulators; physical-device run open
Timebox: one slice (2026-12-07)

## Question

Can the shared `CameraPanel` drive the phone's own camera on iOS and Android,
next to the existing Wi-Fi tether, without a second capture page?

## Result

The page now has a 本机 / 联机 switch. Both hosts keep one page; only the body
behind it changes. Tether behaviour, the dial and the Wi-Fi form are unchanged.

- iOS: `LocalCamera.swift` owns an `AVCaptureSession` (back/front lens, tap
  focus through the preview layer, exposure bias, flash cycle, timed shutter
  through the page's existing countdown) and writes JPEGs to
  `Documents/Captures/local-*.jpg`. The preview is a
  `AVCaptureVideoPreviewLayer` view. The shared page shows 本机相机不可用 with
  the reason on the simulator, which has no camera device.
- Android: CrossSwift has no generic platform-view embed (only the engine's
  `TextureView`), so `LocalCamera.kt` runs CameraX and publishes through a
  mailbox under the app files directory: `state.json` (available, running,
  error, lens, flash, ev, shots, file/name/bytes, frame sequence) plus
  alternating `live-0/1.jpg`. The shared host reads the mailbox on the page's
  0.2 s poll and copies frames into its own alternating slots for
  `Image(path)`.
- Capture on either host feeds the same 本次拍摄 strip; selecting hands the
  files to the shared batch panel.

### Numbers (Android emulator, CameraX, AVD `Pixel_10`)

- Analysis frames ~8 fps (120 ms throttle), 640-px JPEG, ~25–40 KB each;
  `state.json` advanced 1030 → 1075 → 1143 sequences while streaming.
- Capture: 960×1280 JPEG, 189,261 bytes in `files/Captures`; batch copy
  reproduced it at 960×1280 with EXIF `orientation=upper-left`.
- EV drag −0.0 → +1.0 EV reached the camera (`ev:1` in state) and visibly
  brightened the frame; front lens switch kept streaming (`lens:"前置"`).
- Leaving the page stopped the session (`available:false, running:false`);
  returning and switching to 本机 restarted it.

## Verification

iOS (iPhone SE simulator, `Compositor iPhone SE Tests`):

- `testCameraPageControlsAndShutter`, `testCameraLandscapeLayoutOnPhone` pass —
  tether unchanged.
- New `testCameraSourceSwitchShowsLocalSurface`: 本机 shows 本机相机不可用,
  the tether dial disappears, the shutter stays hittable, 联机 restores the
  dial.
- `ios/build.sh` links with `AVFoundation`; typecheck clean.

Android (emulator-5554):

- 相机 → 本机: live virtual-scene frames, `LIVE` green, 镜头/闪光/EV row,
  status 本机相机运行中.
- Shutter → 已保存 1 张, result row 184.8 KB, 本次拍摄 1 张 → 选择 → batch
  已选 1/1 → 应用并生成副本 → 960×1280 copy.
- 联机 restores the `ZV-E10` page; × releases the camera.
- Device build passes; tether page has no dead controls.

## Limitations

- **iOS with a real camera has not been run** (no device in this session). The
  simulator proves the unavailable path, the switch and layout only.
- **Android letterbox** (P-135): CrossSwift's image control draws
  `ContentScale.Fit` only, so the portrait frame sits inside the 4:3 page
  preview with black side bars. iOS fills and crops the same box.
- **导入到画布 needs an open document** (P-136): the camera page is reachable
  from the library before any document exists, and `file.placeEmbedded` then
  answers `engine not created`. Captures still reach batch.
- Front preview is not mirrored on Android; focus metering uses normalized
  points through `DisplayOrientedMeteringPointFactory`; timed modes rely on
  the page's countdown and fire the platform shutter afterwards.
- Physical rotation and front-camera capture are unverified.

## December 7 external camera follow-up

- The current Android demo queued a Wi-Fi open from the camera form for the
  ZV-E10's previous address, `192.168.5.42:15740`. Six seconds later the
  worker reported `Network is unreachable (os error 101)`, and the form
  displayed the failure. A Mac TCP check also timed out. The run ended
  before the PTP/IP handshake, so it provides no new live-view or capture
  measurements.
- After the body returned to PC Remote pairing, both the Mac and the Android
  emulator reached `192.168.5.42:15740`. The Mac reference probe's previously
  paired identity read 93 properties from the ZV-E10. A separate live-view
  run also read all 93 properties, then timed out on the first frame and on
  `CloseSession`.
- After confirmation on the camera, the Android demo advanced past PTP/IP
  init on two attempts. The first timed out at `SDIO phase 2`, and the second
  at `GetExtendedDeviceInfo`. Running the same Rust tether with the demo's
  client identity on macOS also timed out at `GetExtendedDeviceInfo` with
  both 3-second and 8-second socket timeouts. The reference probe using the
  demo's identity read `GetDeviceInfo` and then timed out at `SDIO phase 1`.
  These timeouts reproduce with both implementations outside the emulator.
  No shutter or file transfer was tested in this run.
- The Mac USB bus enumerated the same Sony body as `054C:096F` with a HID
  interface. The PhotoCraft ImageCaptureCore probe did not open a camera
  within eight seconds. The working PC Remote USB setup in [S6](S6-usb-macos.md)
  enumerated as `054C:0D97`.
- Resume with Wi-Fi PC Remote on the body. Use a single client and first
  establish a Mac transport baseline, then exercise the Android demo and the
  iOS demo on physical devices. Measure first frame and sustained frames,
  verify an ISO change and its read-back, and capture to a file before checking
  the session-to-batch handoff. Run the USB probes after Wi-Fi is released.
  External USB still needs to be wired into the shared capture page.

## Evidence

- `assets/S42-local-android.png` — Android back-camera live view and controls
- `assets/S42-local-front.png` — front lens after 镜头 switch
- `assets/S42-local-capture.png` — saved capture row and 本次拍摄
- `assets/S42-local-batch.png` — local capture in the shared batch panel
- `assets/S42-local-ios-simulator.png` — iOS simulator: 本机 reports no camera

## Decision

Pass on both emulators: one page, one session list, one batch handoff for the
device camera and the tether. A physical iPhone/Android run and the two open
pitfalls gate the "device camera" row in v3.
