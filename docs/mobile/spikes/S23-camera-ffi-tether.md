# S23 — Route `camera.*` into the tether

**Status:** DONE (device-independent host wiring; live view and object fetch open)
**Owner:** mobile spike
**Timebox:** 2026-12-05
**Gate:** G4 / S4-07b

## Question

Can the product camera commands open and drive the shared Rust tether without
changing their JSON contract, and can that path be proved without a body on the
desk?

## Hypothesis

The protocol layer is already portable. A small neutral camera layer can map
Sony property descriptors to the page's shutter/aperture/ISO/EV/white-balance
values, write a real descriptor choice and confirm it by read-back. The FFI can
then choose between the simulated body and a Wi-Fi body while both answer the
same `camera.*` snapshots.

## Method

New `mobile/spike/tether/src/camera.rs`:

- `TetherCamera::open` runs PTP/IP init, the Sony SDIO 1–3 handshake and
  `0x9209` property discovery on any `LinkFactory`.
- The state maps `0x500D`/`0xD20D`, `0x5007`, `0xD21E`/`0x500F`, `0x5010` and
  `0x5005` into the page's five controls.
- The dial's normalized position selects a value from the body's own
  descriptor list or range. ISO, aperture and white balance are never invented
  from the simulator's ladder.
- `camera.set` writes with the descriptor's data type, then polls
  `0x9204` until the body reads the target (rule 27, P-066).
- `camera.focus` and `camera.capture` use the already-proven S1/S2 sequence.

FFI changes:

- `camera.open {}` keeps the simulated backend used by every UI fixture.
- `camera.open {"mode":"wifi","host":"127.0.0.1","port":15740}` opens a
  `TcpLinkFactory` and replaces the thread-local body with `TetherCamera`.
- The Wi-Fi request also accepts `timeoutMs` (500–15000, default 3000),
  `name`, and a stable 32-hex `guid`. The default GUID is fixed, not random,
  because a body remembers the initiator (P-068).
- Snapshots now carry `simulated`, `model`, `manufacturer`, `serial` and
  `propertyCount`; the shared page no longer prints `模拟` unconditionally.

## Result

```text
cargo test --manifest-path mobile/spike/tether/Cargo.toml
15 passed; 0 failed

cargo clippy --manifest-path mobile/spike/tether/Cargo.toml --all-targets -- -D warnings
Finished (no warnings)

cargo check --manifest-path mobile/spike/tether/Cargo.toml --target aarch64-apple-ios
cargo check --manifest-path mobile/spike/tether/Cargo.toml --target aarch64-linux-android
Finished (both)

cargo test --manifest-path mobile/spike/ffi/Cargo.toml
22 passed; 0 failed
```

The new tether tests prove:

| Test | Evidence |
|---|---|
| `tether_camera_maps_the_body_and_confirms_a_property_write` | `ZV-E10`, 5 properties, `1/8`, `f/4`, ISO 800, AWB; ISO write → 12800; WB write → 5600K; focus → `AF-S 已合焦`; capture → 1 shot |
| `tether_camera_rejects_a_read_only_property` | A descriptor with `get/set = 0` refuses before any write |

The FFI test `camera_wifi_open_drives_the_tether_backend` starts a loopback
Sony-shaped PTP/IP server. The product JSON path reports:

```text
camera open ok (127.0.0.1:<port>)
{"simulated":false,"model":"ZV-E10","propertyCount":5,
 "shutter":"1/8","aperture":"f/4","iso":"800"}
ISO write -> "12800"
focus -> "AF-S 已合焦"
capture -> "shots": 1
```

UI and host regression:

- iPad Pro 13-inch: `Executed 18 tests, with 0 failures`, `TEST SUCCEEDED`
  (`/tmp/photocraft-ios-ipad-s23.log`).
- iPhone SE 3rd generation: `Executed 18 tests, with 0 failures`,
  `TEST SUCCEEDED` (`/tmp/photocraft-ios-phone-s23.log`).
- After clearing the event queue on `camera.open`, the four camera flows were
  rerun on the rebuilt FFI: `Executed 4 tests, with 0 failures` on each fixed
  simulator.
- Android shared Swift + arm64 APK: `:app:assembleDebug`, `BUILD SUCCESSFUL`.

## Decision

Pass for device-independent host wiring. `camera.*` now has one contract and two
bodies: an explicit Wi-Fi tether and the simulator that all current UI fixtures
use. No live camera was available in this session; the loopback test fixes the
client protocol and state mapping, but a real-body pass remains required.

Still open:

- Live view is not yet presented in `CameraPanel`; the preview remains a
  labelled stand-in.
- `camera.capture` presses the shutter but does not fetch the `0xFFFFC003`
  object into a mobile file or photo library.
- There is no product connection surface yet. The next safe step is a manual
  address form first (lowest risk), then Bonjour/SSDP discovery once the manual
  path passes on hardware.
- `camera.open` is still a synchronous call on the owner thread. Before a
  connection form is shown, move the tether to a camera worker so a three-second
  timeout cannot freeze the UI (P-112).
