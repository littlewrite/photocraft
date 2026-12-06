# S34 — Pixel Cake Wi-Fi camera stack (static APK analysis)

Status: DONE (static APK analysis)
Owner: Codex
Timebox: 2026-12-05
Gate: reference only; no code or binary imported

## Question

How does Pixel Cake connect a phone to a Sony body over Wi-Fi, control it, draw
live view and fetch a shot, and which parts should PhotoCraft adopt?

## Target

- Package: `com.xiangtian.pixcake`, version 2.7.5 (versionCode 20705006).
- Installed base APK: 831 MB, SHA-256
  `1ed4a5d77c2fb5a59febfbef35502c24454d30ced11180b7c4901c8ce5b801a1`.
- Source copy used for analysis: `/tmp` only; neither the APK nor extracted
  libraries are committed.
- Static evidence: decoded manifest, DEX class bodies, native symbol table and
  disassembly. The app was not executed for this note and no vendor traffic was
  captured.

## Layers

```text
Kotlin camera managers
  com.xiangtian.camera.CameraManager
  com.xiangtian.camera.WirelessCameraManager
        ↓
com.truesight.camerawirelesscontrol.TsCameraWirelessManager
  implementation: com.truesight.camerawirelesscontrol.a
        ↓ JNI
com.truesight.camerawirelesscontrol.ptpip.NativeCameraControl
        ↓
libcamerawirelesscontrol.so (C++, arm64)
```

The native library is not a thin shim. It contains vendor controllers for Sony,
Canon, Nikon, Fuji, Ricoh and TrueSight, plus camera discovery, PTP/IP packets,
PTP/MTP mode handling, HTTP/WebSocket, and object fetch code. The Java layer
owns threading, discovery results and UI callbacks; almost all camera protocol
work is native.

## Sony path

The Sony controller exposes both PTP/IP control and an HTTP live-view stream:

```text
SonyCameraControl::connect
SonyCameraControl::startLiveViewHTTPStream
HTTPLiveViewStream
SonyLiveViewFrameParser
SonyCameraControl::capture
SonyCameraControl::getStoragesInfo / getImageHandles / getObjectInfo / getImage
```

Static constants and control flow show two Sony PTP properties treated specially:

```text
0xD215  last captured object handle
0xD278  live-view URL
```

`startLiveView` waits for the `0xD278` string (retrying about every 500 ms), then
opens an HTTP stream and parses Sony's framed JPEG payload. PTP/IP remains the
channel for device properties, shutter, focus and object access.

`changeToPtpMtpMode` and `getCurrentConnectMode` expose the body's contents mode
(`kPtpMode`, `kPtpMtpMode`, `kMtpMode`, `kStorageMode`). Capture and photo import
use that mode switch before storage and object listing.

The library also contains strings for Sony's HTTP camera API
(`/v1/params/camera`, `/v1/camera/shoot`), but their presence does not prove that
the PTP/IP tether flow uses them. Treat them as a separate control mode until
captured on a real body.

## What this means for PhotoCraft

1. The current PTP/IP `GetObject 0xFFFFC002` live view is a legitimate fallback
   and now works on the Xiaomi Pad (S33).
2. `0xD278` HTTP live view is a strong candidate for the primary stream: one
   long-lived HTTP response avoids a PTP `GetObject` loop and may behave better
   when several UI operations share the control channel.
3. Capture fetch does **not** follow that shape over PTP/IP on the ZV-E10: a
   later probe sent `0x9212 [2,1,0]`, reopened the session and retried, and
   storage/handle listing still answered `0x2013` (S35). The working Wi-Fi path
   is `0xD222 = 0x0011` plus `GetObject 0xFFFFC003` while `0xD215` reports the
   RAM range. Pixel Cake's mode switch is a USB/contents-transfer idea, not a
   Wi-Fi one.
4. The Kotlin → JNI → native controller split matches PhotoCraft's
   SwiftUI/CrossSwift → C ABI → Rust engine direction. The important lesson is
   to keep protocol state and per-brand quirks below the UI boundary, not to
   introduce a second vendor SDK.
5. Do not copy or link the proprietary `libcamerawirelesscontrol.so`. Its
   licence, provenance and update path are unknown, and the same behavior can be
   implemented in `photocraft-tether` where we control tests and error handling.

## Open questions

- What exact value does the ZV-E10 return for `0xD278` in Wi-Fi PC Remote mode?
- Does the HTTP live-view connection coexist with an active PTP session, and
  what happens when capture or a property write runs during the stream?
- Which mode-switch operation does the ZV-E10 require before it publishes a new
  shot as an object over Wi-Fi?
- Does opening `0xD278` change the frame size, latency or cadence compared with
  the current PTP object stream?

## Evidence

- `NativeCameraControl` JNI method inventory: create/connect, live view,
  capture, PTP/MTP mode change, storages, handles, object info, image/thumb.
- Exported C++ symbols for each vendor and for Sony's HTTP live-view path.
- Disassembly near Sony's property update: `0xD215` and `0xD278` comparisons,
  the URL string stored in `SonyCameraControl`, and the HTTP stream starter.
- The APK's manifest declares `INTERNET`, Wi-Fi state and network state; the
  app uses a native socket stack rather than delegating camera control to
  Android's camera framework.
