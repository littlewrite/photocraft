# photocraft-tether (spike)

The portable half of camera tethering: PTP/IP framing, the Sony SDIO handshake,
property reads/writes, S1/S2, live-view/object fetches and the neutral camera
state used by the product `camera.*` commands. It is std-only and calls no
platform camera API, so the same code is the intended core for iOS, Android and
macOS (ADR-006).

```bash
cargo test --manifest-path mobile/spike/tether/Cargo.toml
```

## The seam

The platform supplies two `Link`s: a control connection and an event connection.
Each `Link` reads and writes whole packets; partial bytes never leave the
adapter. `TcpLinkFactory` is the std adapter used on the Mac and the emulator.
A host that must use Network.framework, `java.net` or a USB fd implements the
same two methods.

## Transcripts

`transcript` reads and writes a line-oriented record of a session:

```text
pc-ptpip-replay 1
C control 0006 000000000100000001000000
S control 0007 012001000000
```

`C` is a packet the session writes; `S` is one it reads. `control` and `events`
are the two channels. Payloads are lowercase hex without the 8-byte packet
header. `RecordingLink` wraps a live session; `TranscriptLink` replays one and
fails at the first byte that differs.

## Camera state

`camera::TetherCamera` runs the handshake, reads `0x9209`, maps Sony properties
to the page's shutter/aperture/ISO/EV/white balance and writes a value from the
body's own descriptor. It confirms every write with a polled `0x9204` read-back
(P-066). The FFI's explicit Wi-Fi `camera.open` routes it to a dedicated
worker thread; empty `camera.open` remains deterministic and simulated for UI
fixtures. The shutter property uses `0x500D` only when writable and otherwise
Sony's `0xD20D`.

## What is not here

- No USB link yet; USB stays a platform adapter that hands over a fd.
- No live-view presentation: the frame parser exists, but the page does not yet
  display the JPEG.
- No captured-object handoff to a file or photo library yet.
