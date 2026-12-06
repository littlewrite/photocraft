# S24 — Camera worker and the Wi-Fi connection form

**Status:** DONE (simulator + loopback; live view and object fetch open)
**Owner:** mobile spike
**Timebox:** 2026-12-05
**Gate:** G4 / S4-07c

## Question

Can the product page connect to a Wi-Fi body without blocking its UI thread,
and can a failed connection stay a visible, retryable state instead of a frozen
page?

## Hypothesis

`camera.open` only needs to queue the connection. A dedicated worker thread can
own the `TetherCamera` and every blocking PTP/IP round trip; the UI thread reads
a whole snapshot and a bounded event queue from a mailbox. The simulator keeps
its synchronous path so every existing fixture stays deterministic.

## Method

Rust (`mobile/spike/ffi/src/lib.rs`):

- Each UI thread lazily spawns one `photocraft-camera` worker. The worker builds,
  owns and drops `TetherCamera`; the `!Send` session never crosses a thread.
- Wi-Fi requests (`Open`, `Set`, `Focus`, `Capture`, `Close`) travel over an
  `mpsc` channel. The worker publishes whole snapshots and coalesced status /
  discrete focus, capture and error events into an `Arc<Mutex<CameraMailbox>>`.
- `camera.open {mode:"wifi"}` answers immediately with `pending:true`,
  `connected:false` and clears the previous session's events. Completion arrives
  as `camera.status`; a refused or timed-out connect arrives as `camera.error`
  with a `连接失败：…` message.
- `camera.state` reads the worker's latest snapshot. `camera.set/focus/capture`
  reject while `connected` is false and otherwise queue; their confirmed value
  arrives through events.
- Empty `camera.open` still swaps to the synchronous simulated body and asks any
  live worker to close.
- A stale Wi-Fi error cannot leak into a simulated session: the UI drains the
  worker queue only while the current body is `Remote`.

Tether (`mobile/spike/tether/src/camera.rs`):

- `shutter_code` now picks `0x500D` only when that descriptor accepts a write,
  falls back to `0xD20D`, and uses the standard code only for display. A ZV-E10
  can describe `0x500D` read-only, so the old first-match rule could refuse
  every shutter change.

Swift (`CameraPanel.swift` and both hosts):

- `CameraSnapshot` carries `pending` and `error`; the header, status line and
  form render those instead of guessing.
- The settings block has a manual Wi-Fi form (host, port, connect, return to
  simulator). It is the lowest-risk connection surface; discovery is later.
- The page polls `pc_engine_poll_event` every 200 ms while visible and stops on
  disappear, so both hosts share one event path.
- A real body reports `已拍摄 N 张` until the object fetch exists; only the
  simulator claims `已传输`, which is true for its fake shots.
- The iOS app now declares `NSLocalNetworkUsageDescription` and
  `NSBonjourServices` (`_ptp._tcp`) and raises the grant at launch with one UDP
  connect plus a short Bonjour browse; a bare TCP connect never raised it
  (P-067). The Android manifest declares `INTERNET`. The simulator skips the
  launch browse, so the UI tests stay deterministic.

## Result

```text
cargo test --manifest-path mobile/spike/tether/Cargo.toml
16 passed; 0 failed

cargo test --manifest-path mobile/spike/ffi/Cargo.toml
24 passed; 0 failed

cargo check ... --target aarch64-apple-ios
cargo check ... --target aarch64-linux-android (NDK clang on PATH)
both pass
```

New evidence:

| Test | Evidence |
|---|---|
| `camera_open_returns_before_the_worker_connects` | A listener accepts and never answers; `camera.open` returns in <250 ms with `pending:true`, `camera.state` is still pending, and the failure arrives as `camera.error` |
| `camera_wifi_open_drives_the_tether_backend` | Loopback Sony body: pending reply → status event → ISO 12800 event → focus event → captured event, shots 1 |
| `a_read_only_standard_shutter_uses_the_vendor_property` | 0x500D read-only + 0xD20D writable: a shutter write goes to 0xD20D and confirms by read-back |
| `switching_to_wifi_drops_queued_simulated_events` | a simulated status left in the queue never answers for the new Wi-Fi body; the first outcome is `camera.error` with `simulated:false` |
| UI `testCameraWifiFormReportsFailureWithoutFreezing` | iPad and iPhone SE: form → connect to `127.0.0.1:15740` → `连接失败：… Connection refused`; the close control stays hittable |

Suite results:

- Full suite on the page build: `19 tests, 0 failures` on the iPad Pro 13-inch
  and on the iPhone SE 3rd generation (`/tmp/photocraft-ios-ipad-s24.log`,
  `/tmp/photocraft-ios-phone-s24.log`).
- After the final queue-isolation change, the five camera flows re-ran on both
  fixed simulators: `5 tests, 0 failures` each
  (`/tmp/photocraft-ios-ipad-camera-s24.log`,
  `/tmp/photocraft-ios-phone-camera-s24.log`).
- After adding the local-network declaration, the shutter and Wi-Fi-form flows
  re-ran `2 tests, 0 failures` on each fixed simulator
  (`/tmp/photocraft-ios-ipad-camera2-s24.log`,
  `/tmp/photocraft-ios-phone-camera2-s24.log`).
- Android arm64 debug APK: `BUILD SUCCESSFUL`; the shared Swift source rebuilt
  with the new page and form.

## Decision

Pass. The Wi-Fi form may stay visible: the session is off the UI thread and a
failed connect is an event, not a stall. Next:

- Live view: worker pulls `0xFFFFC002` and delivers JPEG/decoded frames off the
  SwiftUI state path.
- Captured-file fetch: `0xD215` wait and `0xFFFFC003` fetch; only then may a
  real body say `已传输`.
- Discovery (Bonjour/SSDP) after the manual form has a hardware pass.
