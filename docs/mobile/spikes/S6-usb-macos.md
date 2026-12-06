# S6 — macOS USB camera control

Status: DONE on macOS
Owner: Codex
Timebox: 2026-12-04
Gate: S6 camera transport (USB leg)

## Question

Can the mobile work drive the Sony ZV-E10 over a wired USB connection on the
Mac, using the same PTP/Sony command sequence the mobile transport will need?

## Hypothesis

- On macOS the system `ptpcamerad` owns the camera's PTP interface, so a direct
  IOKit claim fails; ImageCaptureCore is the correct host path.
- The body needs the Sony SDIO handshake, and SDIO phase 3 only succeeds after
  the extended device-info request.

## Method

Probe at `mobile/spike/tools/macos-usb-probe/`:

- `icprobe.swift` — ImageCaptureCore (`ICDeviceBrowser` + `ICCameraDevice`),
  filtered by `usbVendorID 0x054C` / `usbProductID 0x0D97`, sends PTP containers
  through `requestSendPTPCommand`.
- `probe.cpp` — direct IOKit transport (Compositor's `SonyUSBTransport.mm`,
  read-only reference) kept as a diagnostic.

Sequence: `GetDeviceInfo` → SDIO 1 → SDIO 2 → `GetDeviceInfo` →
`ExtendedDeviceInfo 0x9202 [0x12C,1]` → SDIO 3 → PC transfer `0xD26A=2` →
store destination `0xD222=0x11` → `GetAllDevicePropertyInfo 0x9209`.

## Result

```text
found: ZV-E10
session opened
device: Sony Corporation ZV-E10 firmware 2.00 serial 00000000000000003285242505093392
caps: 32 operations; 0x9205, 0x9209, 0x1009 and 0x9207 present
SDIO 1: response 0x2001
SDIO 2: response 0x2001
ExtendedDeviceInfo: response 0x2001 data=254
SDIO 3: response 0x2001
PC transfer 0xD26A=2: response 0x2001
Store 0xD222=0x11: response 0x2001
GetAllDevicePropertyInfo: response 0x2001 data=3240
```

The 3240-byte property packet has a 93-descriptor header. Each descriptor
carries code, type, get/set and enabled flags, default and current values, then
a form. Form 2 contains **two** allowed-value lists; a parser must consume both
or every following descriptor shifts (P-076).

Writes were verified by reading `0x9209` back, not by trusting `0x2001`:

| Property | Write | Read-back |
|---|---|---|
| `0xD26A` file transfer mode | 2 → 1 | 1 immediately; restored 2 |
| `0xD21E` ISO | 400 → 800 | 800 after about 0.5 s; restored 400 |
| `0x5010` exposure compensation | 0 → +0.3 EV at ISO 400 (M) | stayed 0 for 3.5 s |
| `0x5010` exposure compensation | 0 → +0.3 EV at ISO Auto | 300 after about 0.5 s; restored 0 |

The second EV row is a body constraint, not a transport fault: in Manual with a
fixed ISO the body accepts the write and ignores it; putting ISO in Auto makes
the same write take effect (P-075).

Live view: `StartLiveView 0x1009 [0xFFFFC002]` returned the first JPEG in the
same 141 KB data phase. The saved frame is 1024×576, 136 KB. The body does not
advertise `0x9203 GetLiveViewImage`, so the response payload is the normal frame
path on this model (P-074). `EndLiveView 0x100C` returned `0x0000` and closed the
stream. The shutter was not pressed.

Direct IOKit instead reported `found 054C:0D97` then
`could not claim USB interface (-536870203)`, which is
`kIOReturnExclusiveAccess`: `ptpcamerad` had already claimed the interface.

## Evidence

- Probe output above, 2026-12-04, ZV-E10 firmware 2.00, serial
  `D01C904DB810` on the USB bus.
- Tools: `mobile/spike/tools/macos-usb-probe/` (`build/macos-usb-probe`,
  `build/icprobe`).

## Decision

Pass for control, settings and live view. macOS USB works through
ImageCaptureCore: property writes are real, ISO/EV settle asynchronously, and
live view delivers a 1024×576 JPEG directly in the StartLiveView response.
Capture is still unverified because the shutter was not pressed.

## Follow-ups

- P-072: direct IOKit claim is not the macOS production path (`ptpcamerad`).
- P-073: ExtendedDeviceInfo must precede SDIO 3.
- P-074: StartLiveView can carry the first JPEG; do not require `0x9203`.
- P-075: EV is ignored in M with fixed ISO and applies with Auto ISO.
- P-076: parse both form-2 allowed-value lists.
- Next device leg: camera on iPhone + ImageCaptureCore, iPhone debugged over
  Wi-Fi; Android USB host still has no implementation.
