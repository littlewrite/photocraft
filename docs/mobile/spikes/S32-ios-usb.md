# S32 — iOS USB camera control

Status: DONE on iPhone 16 Pro (iOS 18.7.7)
Owner: Codex
Timebox: 2026-12-05
Gate: camera transport (iOS USB leg)

## Question

Can a third-party iOS app actually drive the Sony ZV-E10 over the Lightning/USB
tether — authorization, Sony's SDIO handshake, settings, live view and a real
press-and-fetch — using only ImageCaptureCore and PTP?

## Hypothesis

- iOS exposes USB PTP cameras through `ICDeviceBrowser` + `ICCameraDevice`, and
  vendor commands go through `requestSendPTPCommand`.
- Control is gated by a one-time `ICDeviceBrowser.requestControlAuthorization`
  alert; without it the system drops vendor commands.
- The command sequence is the same as the macOS ImageCaptureCore path (S6).

## Method

Probe at `mobile/spike/tools/iphone-camera-probe/` (`CameraProbe.swift`),
installed as `dev.photocraft.iosspike` on Paul's iPhone 16 Pro (iOS 18.7.7),
launched over the developer tunnel with `PC_PROBE_ACTION=props|live|capture|write`.
Sony ZV-E10, firmware 2.00, USB. The Mac probe's sequence was reproduced byte
for byte:

`0x1001` → SDIO 1 → SDIO 2 → `0x1001` → `0x9202 [0x12C,1]` → SDIO 3 →
`0xD26A=2` → `0xD222=0x11` → `0x9209`.

## Result

```text
control authorization: authorized
device: Sony Corporation ZV-E10 fw 2.00
SDIO 1/2/3: 0x2001 each
ExtendedDeviceInfo: 0x2001, 260 bytes
PC transfer 0xD26A=2: 0x2001
Store 0xD222=0x11: 0x2001
props 0x9209: 95 entries, 3274 bytes
live view: 55 frames, 9.2 fps, avg 146 KB per frame
EndLiveView, S1 0xD2C1=2, S2 0xD2C2=2, release: 0x2001 each
PTP event 0xc202 0xffffc001
capture: host package 4433734 bytes, 6000x3376
iso write 200 (was 125) -> read-back 200 -> restore -> read-back 125
```

The fetched file is a real JPEG (EXIF `SONY ZV-E10 v2.00`, 6000×3376), pulled
out of the app container with `devicectl copy from`.

## What went wrong before it worked

1. **First attempt ended at `Denied`.** The app had no `NSCameraUsageDescription`
   and the alert was missed; every PTP command after `GetDeviceInfo` simply
   never called back. Uninstalling (resets the one-shot TCC record), adding the
   usage string and granting the alert fixed it (P-118).
2. **Response parsing was swapped.** `requestSendPTPCommand` returns
   `(dataPhase, responseContainer)`; the code lives in the second argument at
   offset 6. Reading the first argument produced codes like `0x0064` (P-119).
3. **`0x9204 GetDevicePropValue` is not answered** on this body/channel — it
   returns two empty buffers. `0x9209 GetAllDevicePropertyInfo` is the working
   read (P-119).
4. **SDIO 3 answered `0xA101` and `0x9207` answered `0x2005`** until
   `0x9202 GetExtendedDeviceInfo [0x12C,1]` was inserted between SDIO 2 and 3.
   That call is what starts Sony's remote service; without it the session is
   read-only (P-120).
5. **The shutter is ignored for the first seconds after a session opens**, and a
   stuck previous press blocks new ones: release both buttons, poll properties
   for three seconds, then press — same as the Android probe.

## Not covered

- Product wiring: `camera.open` still has only `simulated` and `wifi/ptpip`;
  `usb` is not a mode yet. This spike proves the transport, not the UI path.
- Canon bodies (no hardware), HarmonyOS camera, iOS Wi-Fi regression.
- RAW transfer and >4 MB files over ImageCaptureCore.
