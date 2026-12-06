# S35 — Wi-Fi capture fetch (host package)

Status: DONE (Xiaomi Pad + real ZV-E10)
Owner: Codex
Timebox: 2026-12-05
Gate: camera capture fetch (Android Wi-Fi leg)

## Question

Why did a Wi-Fi shutter answer `0x2001` but never produce a file, and what
exact sequence retrieves the shot?

## Method

- Body: Sony ZV-E10 (firmware 2.00), Wi-Fi PC Remote,
  `192.168.31.32:15740`, paired GUID
  `5160d22d3ab7499eac6c6adb5b534bd9`.
- Probe: `mobile/spike/tools/macos-ptpip-probe/ptpip_probe.py --contents`
  and ad-hoc variants, then the tether crate and the Xiaomi Pad app.
- Commands tried after the shutter: `GetObject 0x1009` on the plain handle,
  `0xFFFFC001` (RAM slot), `0xFFFFC003` (host package), `0x9211` chunked
  content body, `GetStorageIDs`/`GetObjectHandles`, and `0x9212 [2,1,0]`.

## Result

### Two properties decide whether a shot exists at all

`0xD222` (still image store destination) must say host and card (`0x0011`).
With the body's default the shutter writes the card only, and no host package
is ever built. After the probe set `0xD222 = 0x0011` and woke the body with a
three-second S1 hold, a capture produced this `0xD215` sequence:

```text
0  →  1 (processing)  →  0x8001 (package ready)  →  0 (after the read)
```

### The shot is the host package, not the handle it reports

`GetObject 0x1009` on `0xFFFFC003` returned a 4,796,848-byte Sony package;
its offset/length header yields a 4,796,750-byte JPEG, 6000×3376 — a real
frame, not the fixture. The same read answer for every other candidate:

```text
GetObject(0x8001)       0x2009
GetObject(0xFFFFC001)   0x2009   (RAM slot: USB only)
GetContentBody(0x...)   0x2009
GetObject(0xFFFFC003)   0x2001   only while 0xD215 reports 0x8000–0x8FFF
```

Timing matters: the package answers `0x2009` before the RAM range appears and
again after it is consumed. Poll `0xD215`, then read immediately.

### Storage listing does not work over this Wi-Fi mode

`GetStorageIDs` and `GetObjectHandles(0xFFFFFFFF)` answered `0x2013`
(AccessDenied) in every state, including after `0x9212 [2,1,0]`, after
`CloseSession`/`OpenSession`, and after off/on (`[2,0,1]` then `[2,1,0]`).
Sony's contents-transfer switch unlocks the card over USB; over PTP/IP on this
body it does not. The catalog path is therefore not the Wi-Fi answer, and the
earlier plan to copy Compositor's `0x9212` fallback was wrong for PTP/IP
(P-127).

## Evidence

- Package bytes: 4,796,848; JPEG 4,796,750, `sips` reports 6000×3376.
- `0xD215` trace above, three runs; capture without the S1 wake never fired.
- `0x2013` for every storage/handle request in five mode variants.
- Fixture `camera-sample.jpg` is 6,269 bytes; the fetched frame is 765× larger.
- The app path, after the tether change was rebuilt into the APK: a Xiaomi Pad
  cold launch (`pcCameraHost … --ez pcCameraLive true --ez pcCameraCapture
  true`) connected as `ZV-E10` with 95 properties, streamed nine changing
  88,553–88,820-byte frames, and `camera.capture` saved `DSC02888.JPG`
  (4,684,715 bytes) to `files/wifi-capture.jpg`. The pulled file is a real
  6000×3376 Sony JPEG whose EXIF names the ZV-E10 (firmware 2.00) and the shot
  time; the probe package above and the app path agree on the sequence.

## Decision

Pass. Wi-Fi capture fetch is `0xD222=0x0011` at open, S1 wake, shutter, poll
`0xD215` for `0x8000–0x8FFF`, then `GetObject 0xFFFFC003`. The tether crate now
does this, and the Xiaomi Pad saved the JPEG through `camera.capture` — the
app run above is the run that proves the rebuilt tether path, not only the
standalone probe.

## Follow-ups

- Keep the plain-handle path for bodies that publish one; the RAM branch is
  chosen from `0xD215` itself.
- Set `0xD222` best-effort at open: a body without the property still streams
  live view.
