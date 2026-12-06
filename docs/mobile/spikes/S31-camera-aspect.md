# S31 — Aspect ratio is a body setting

Status: DONE (simulated body + loopback write/read-back; real ZV-E10 read-back
pending)
Owner: mobile spike
Timebox: 2026-12-05
Gate: G7 mobile product shell (M7-14)

## Question

The `画幅` control on the camera page only changed a local label and never
sent a `camera.*` command. Can it become a real setting whose preview follows
the body's confirmed value, without adding a second camera model?

## Hypothesis

Aspect is a persistent setting, so it belongs in `camera.set` beside exposure
and white balance. The body reports the value in every snapshot; the page
displays and crops to that confirmed value. The write is confirmed by
read-back exactly like the other properties.

## Method

- Tether: `sony.rs` gains `ASPECT_RATIO_PROPERTY = 0xD211`.
  `CameraValues.aspect` is a normalized position in the body's four choices;
  `camera.set("aspect", …)` writes `0xD211` and confirms by polling `0x9204`.
  Labels are `3:2`, `16:9`, `4:3`, `1:1`.
- FFI: the simulated body carries `aspect` in snapshots and `values`, and
  `camera.set` updates it. The existing simulated-camera test now also verifies
  `1:1`.
- Shared UI: the top `画幅` button advances the normalized position and calls
  `camera.set`; the visible label and the preview ratio come only from the
  confirmed `snapshot.aspect`. No local copy survives the request.
- Accessibility: the button keeps the name `画幅` and exposes the confirmed
  label as its value; `camera.preview` exposes the same value. The UI test
  waits for the value to change, because the snapshot arrives with the event
  that follows the command, not with the tap.

## Result

- Tether: 19/19, including a new `0xD211` write/read-back test against the
  loopback Sony server.
- FFI: 28/28.
- iOS: targeted camera flow passes on the iPad Pro 13-inch and iPhone SE;
  the log reads `aspect: 4:3 -> 1:1` and `camera.preview` reports the same
  confirmed value. Full suite: 24/24 on both fixed simulators.
- Android emulator: tapping `画幅` shows `画幅 · camera.set`; the preview
  grows ~250 px at ~1000 px width, which is 4:3 → 1:1. The shared control is
  the same Swift code on both hosts.

## Decision

Pass for the command contract and the simulator body. The tether mapping is
tested against the loopback server, not yet against a ZV-E10 in aspect mode.

## Follow-ups

- Read and write `0xD211` on the real ZV-E10, and confirm the captured JPEG's
  pixel dimensions change with the setting.
- Check whether live view is cropped by the body or keeps the full sensor
  frame; until then the preview follows the confirmed label.
- Pitfall P-117 records the accessibility-value lesson from the first test run.
