# S8 — How 像素蛋糕 drives a Sony body (reference, not a port)

Status: DONE (static analysis)
Owner: Codex
Timebox: 2026-12-04
Gate: input for S7 (Android USB live view)

## Question

像素蛋糕 (`/Applications/pixcake.app`, helper `pix-camera-link.app` 10.1.0)
tethers Sony and Canon bodies on macOS. Which parts of its camera stack explain
the ZV-E10 live-view behaviour, and what should PhotoCraft copy?

## What the bundle contains

`pix-camera-link.app/Contents/Frameworks` carries four independent camera
stacks, not one:

| Layer | Binary | Role |
| --- | --- | --- |
| Sony SDK wrapper | `TsCameraControlSDK.framework` (Swift, `TsCameraPtp.SonyB10Controller`, `CameraController.startLiveView`) + `libTsSonySdk.dylib` (`TsSonyEvfStart`, `cli::CameraDevice::EvfStart`) | high-level Sony control |
| Sony protocol stack | `libCr_Core.dylib` (`LjSDKDevice`, `PTPProxy3_0`) + `CrAdapter/libCr_PTP_USB.dylib`, `libCr_PTP_IP.dylib` | its own PTP/PTP-IP implementation for Sony |
| Canon | `EDSDK.framework`, `libTsCanoSdk.dylib` | Canon vendor SDK |
| Generic | `libgphoto2.6.dylib`, `libusb-1.0.0.dylib` | everything else |

The Swift layer's strings (`wait live view ready`, `start live view ignored,
operation 0x9003 is not supported`, `LiveViewStatus.starting/started/paused`)
show a state machine, but the PTP details live in `libCr_Core` / `CrAdapter`.

## PTP facts recovered from the binaries

All of these are instruction-level reads of the arm64 slices, not guesses:

- `PTPCamera::openCameraDevice` (in `libCr_PTP_USB`) chooses **`0x9210
  SDIO_OpenSession`** when the caller says "Sony" and falls back to standard
  `0x1002 OpenSession` otherwise. Its vendor opcode set also includes `0x9201`,
  `0x9202`, `0x9205`, `0x9207`, `0x9209`, `0x9211`, `0x9212`, `0x1008`,
  `0x1009`.
- `DeviceConnectionPTP::GetLiveViewImage` sends **`0x1009 GetObject` with
  parameter `0xFFFFC002`** (encoded as `mov w22, #-0x3ffe`). This is the same
  object handle Apple's ImageCaptureCore path and PhotoCraft use.
- `LjSDKDevice::LoadLiveViewImage` calls the connection, and when it answers
  `0x8710` ("not updated") retries up to four times 1 ms apart before giving
  up. A polling thread (`doGetLVImageTask`) calls it continuously and diffuses
  changed live-view properties (`OnLvPropertyChanged`).
- `PTPProxy3_0::SetLiveViewImageQuality` addresses `0xD26A`, confirming that
  `0xD26A` is live-view quality, not a file-transfer mode. `0xD221` never
  appears as an immediate; it is parsed from the `0x9209` blob as
  `ParseLiveViewStatus`.

## What PhotoCraft adopts

1. Keep `0x1009` / `0xFFFFC002` as the live-view frame path. Pixcake does not
   use `0x9203` for live view either; `0x9203` is `GetDevicePropdesc`.
2. Treat the first seconds after the session opens as a warm-up and retry
   (pixcake retries "not updated"; libgphoto2 retries `0x2009`/`0x200F` for 50
   tries). PhotoCraft's Android probe polls up to 120 times.
3. `0xD26A=2` (High, 1024×576) and `0xD222=0x11` are written before the first
   read, matching both pixcake and the macOS probe.
4. Nothing else is ported. Its Sony stack is ~1 MB of C++ plus a USB adapter;
   copying it would add a second protocol implementation, which rule 10
   forbids. The Android transport stays Kotlin over `UsbManager`.

## Unrelated to the port, worth knowing

- The wrapper also tries the Sony official CrSDK path (`libTsSonySdk` depends on
  `SCRSDK` types and `CrAdapter`), so the app may pick a different stack per
  body/firmware. That is their product decision, not evidence about the wire
  protocol.
- `EDSDK` and `libgphoto2` explain Canon tethering; they say nothing about
  Sony USB.

## Evidence

- Binaries: `/Applications/pixcake.app/Contents/MacOS/pix-camera-link.app/Contents/`
- Disassembly of `openCameraDevice` (`0x6f40`), `GetLiveViewImage`
  (`0xce84`), `LoadLiveViewImage` (`0x18ec0`) and `doGetLVImageTask`
  (`0x24f70`) from the arm64 slices.

## Confirmed on the device afterwards

The Android probe then passed with the same semantics: `GetObjectInfo 0x1008`
warmed up with 29 × `0x2009`, then `GetObject 0x1009 [0xFFFFC002]` returned a
103,668-byte answer whose 102,039-byte JPEG is 1024×576 (S7).
