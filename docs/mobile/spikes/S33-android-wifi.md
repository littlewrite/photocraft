# S33 — Android Wi-Fi camera (PTP/IP against a real body)

Status: DONE — connect, properties, sustained live view and capture fetch pass
Owner: Codex
Timebox: 2026-12-05
Gate: camera transport (Android Wi-Fi leg)

## Question

Does the Android app's `camera.*` path reach a real Sony body over PTP/IP —
connect, read the settings the page draws, stream live view — and can it take
and retrieve a shot?

## Method

- Body: Sony ZV-E10 (firmware 2.00) in Wi-Fi PC Remote mode,
  `192.168.31.32:15740`; paired GUID
  `5160d22d3ab7499eac6c6adb5b534bd9`.
- Client: `dev.photocraft.mobile` on the Xiaomi Pad (`2410CRP4CC`) through its
  USB adb connection.
- Driver: the headless intent hook in `PhotoCraftActivity`
  (`-e pcCameraHost <ip> [-e pcCameraGuid <32 hex>] [--ez pcCameraLive true]
  [--ez pcCameraCapture true]`). It polls `camera.state` until the body
  connects instead of assuming a fixed four-second connect window.
- Cold launches use `am start -S --activity-clear-task --activity-multiple-task`.
  `am force-stop` alone leaves the old task and its base Intent; the next
  `am start` can bring that task forward without delivering the new extras.

## Result

### Xiaomi Pad connection and properties — pass

Two clean cold launches connected without another PTP/IP client running:

```text
camera open ok (192.168.31.32:15740)
connected=true, model=ZV-E10, manufacturer=Sony Corporation,
propertyCount=95, aperture=f/22, iso=125, shutter="5 s", wb=日光, aspect=16:9
```

The body took 3.1–4.2 seconds to finish the PTP/IP handshake. The first fixed
four-second probe had called `camera.liveView` while the session was still
`pending`; that was a probe timing bug, not a failed connection.

### Live view — pass twice

Both runs received changing frames from the body, not the fixture:

```text
run 1: 153,793  153,760  153,779  154,020  153,604  153,474  153,539  153,772  153,514 bytes
run 2: 148,965  149,208  148,765  148,776  148,637  148,994  149,074  149,383  148,967 bytes
```

The log never contained `camera open simulated`. The fixture is 6,269 bytes, so
the frame size alone rules it out; the two runs also differ because the scene
changed between them.

### One open reset next to another client — operational, not a protocol change

An earlier launch failed before live view with:

```text
camera open failed (192.168.31.32:15740): Software caused connection abort (os error 103)
```

That launch ran while the macOS PTP/IP probe had just used the same body and
GUID. After the desktop probe exited and the body settled, the same APK
connected twice. Treat the body as single-client: close desktop probes before
starting the mobile app, and retry a reset open after the old client drains
(P-126).

### The simulated frame that replaced a live session — fixed

One earlier run's samples changed from real ~155 KB frames to a constant 6,269
bytes. The bytes were exactly `fixtures/camera-sample.jpg`:

```text
affe9a77c48bf0463f3f04f7e9b6c197d3ff7d1310276d0922c70bf68c5c78a2  live-1.jpg
affe9a77c48bf0463f3f04f7e9b6c197d3ff7d1310276d0922c70bf68c5c78a2  camera-sample.jpg
```

The shared camera page called `open()` whenever it appeared. On the Android
host that means "open the simulated body", so a page remount silently replaced
the real Wi-Fi session. `CameraPanel` now has a separate `resume` callback:
both hosts query `camera.state`, preserve connected/pending/error sessions and
only fall back to simulation when no body exists (P-125).

### Wi-Fi live-view protocol

The current implementation uses the PTP/IP object stream:

```text
GetObject 0x1009 on 0xFFFFC002 → Sony package → JPEG
```

Do not copy USB's preparatory `GetObjectInfo 0x1008` into this path. Adding it
made the ZV-E10 reset before the first frame, while the direct Rust and Python
probes streamed without it (P-124, rule 71).

Pixel Cake's static Android stack shows a different, valid design: it reads the
body's live-view URL from property `0xD278` and consumes an HTTP stream while
PTP/IP remains the control channel (S34). That is a candidate robustness upgrade,
not a prerequisite: the `GetObject` fallback now passes on the Xiaomi Pad.

### Capture fetch — pass (S35)

The earlier "shutter ok, no file" result had two causes, both found in S35: the
body's `0xD222` store destination was still card-only, and the host package
`0xFFFFC003` only answers while `0xD215` reports the RAM range. With
`0xD222 = 0x0011`, an S1 wake, and a poll of `0xD215`, `GetObject 0xFFFFC003`
returned a 4,796,848-byte package — a 6000×3376 JPEG. Storage listing stays
denied (`0x2013`) over PTP/IP even after `0x9212 [2,1,0]`, so the catalog path
is USB-only (S35, P-127, rule 74).

## What this changed

- `camera.open` over Wi-Fi is asynchronous; the probe polls `camera.state` and
  opens live view only after `connected=true`.
- Wi-Fi live view goes straight to `GetObject 0x1009`; the USB-only
  `GetObjectInfo` preparation is not sent (P-124).
- `read_captured_handle` reads `0x9209`, with `0x9204` only as a fallback
  (P-121).
- The camera page resumes the engine's current body instead of replacing it
  with the simulator (P-125).
- `TetherCamera::open` now labels failures at `init`, `handshake` and
  `properties`, and the Sony handshake labels `GetDeviceInfo`, each SDIO phase,
  `OpenSession` and `GetExtendedDeviceInfo`, so a future reset names its stage.
- A simulated `camera.open` is logged, so fixture bytes can no longer be
  mistaken for a body frame.

## Evidence

- Two Xiaomi Pad cold launches: `propertyCount=95`, nine changing frames each,
  sizes above, no `camera open simulated`.
- Fixture comparison from the earlier overwrite: identical SHA-256 (P-125).
- Separate macOS Rust probe on the same body and GUID: 95 properties and 29
  consecutive ~153–154 KB frames.
- `cargo test --manifest-path mobile/spike/tether/Cargo.toml`: 19/19.
- `./gradlew :app:assembleDebug`: BUILD SUCCESSFUL.
- iOS camera-panel regression after the shared `resume` change: 3/3.

## Follow-ups

- Keep the plain-handle branch for bodies that publish a real handle; the RAM
  branch is selected from `0xD215` itself (S35).
- Consider `0xD278` HTTP live view as the primary stream, with the current PTP
  object stream as fallback, after measuring both on the same body (S34).
- Move `camera.set` read-back from `0x9204` to `0x9209` before claiming dial
  writes over Wi-Fi.
