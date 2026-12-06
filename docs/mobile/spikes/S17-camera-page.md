# S17 — Shared camera capture page

Status: DONE (simulator UI; real transport remains separate)
Owner: Codex
Timebox: 2026-12-05
Gate: G6 / G7

## Question

Can one shared SwiftUI page present the camera capture surface on iOS and
Android — preview, exposure readings, a circular parameter control, timer
modes, shutter and settings — while all values come from the `camera.*`
contract and the controls remain tappable in CrossSwift?

## Hypothesis

The page can use only primitives CrossSwift supports. A four-segment ring made
from a full circle plus offset tick capsules is more portable than custom arcs,
and the shutter must stay outside the mode row.

## Method

- Shared host: `mobile/spike/Sources/PhotoCraftMobileSpike/CameraPanel.swift`.
- iOS: iPad simulator and iPhone SE simulator, clean launch with
  `PC_SPIKE_ACTION=camera-flow`.
- Android: `emulator-5554`, clean launch, tap 相机, drag the dial, choose 3 秒,
  press the central shutter.
- Values and events go through `camera.open/state/set/capture` and
  `pc_engine_poll_event`; the capture page does not call platform camera APIs.

## Result

iOS, both simulators:

```text
camera capture 1 (simulated)
```

OCR showed `ZV-E10 模拟`, `4:3`, `LIVE`, `1/250 f/4 ISO 6400`, all four
parameter chips, the four circular bands, `照片 / 3 秒 / 10 秒`, a separate
shutter row, `1 张`, and `已传输 1 张 · 相机已连接 · 模拟机身`. No mode option
was covered on either screen size.

Android, clean launch:

```text
input swipe 717 1603 667 1699 1200
```

The preview readout changed from `f/4` to `f/5.6` and the dial centre switched
to 光圈. Selecting `3 秒` and pressing the shutter showed a countdown, then
`1 张` and `已传输 1 张 · 已拍摄 · 模拟机身`.

The Android ring is drawn as a grey backing circle, four groups of seven
capsules, and one nearly transparent full-size hit disk. Only the selected
group turns red. This avoids the custom arc and trimmed-circle paths that
CrossSwift does not paint reliably (P-094).

Landscape is a two-column layout: the preview sits on the left and the
parameter chips, dial, timer row and settings scroll on the right, with the
shutter pinned below that column. On the iPhone SE at 667×375 the shutter and
dial are hittable without scrolling and the white-balance row scrolls into
view; the portrait page is unchanged. S18 drives this on both simulators.
Android rebuilds the shared source with `:app:assembleDebug -PandroidAbis=arm64-v8a`
(`BUILD SUCCESSFUL`).

Focus and white balance are no longer placeholders: the preview sends
`camera.focus`, the settings block cycles `wb` through `camera.set`, and the
snapshot shows the confirmed focus state and white-balance label. The settings
block opens directly below the preview so it remains reachable on the iPhone SE
(S21). The badge still reads 模拟 until the real transport is wired in.

## Evidence

- `spikes/assets/S17-camera-ios-ipad.png`
- `spikes/assets/S17-camera-ios-phone.png`
- `spikes/assets/S17-camera-android.png`
- Engine logs: `camera capture 1 (simulated)`; OCR captures the values above.
- XCUITest now drives the ring on both simulators: the dial carries the
  `camera.dial` accessibility identifier, a drag from the top quadrant to the
  right one lands in 光圈 and shows `光圈 · camera.set` (S18).
- Pitfalls: P-093 (shutter covered the timer row), P-094 (arcs/trim), P-095
  (Android drag delivered only the first point), P-106/P-107 (camera
  accessibility targets and compact settings placement), P-110 (landscape
  shutter below the fold).

## Decision

Pass for presentation and FFI. Keep the four-segment tick ring, the mode row
above the shutter row, and the shutter as a sibling control.

This does not claim a real camera transport in the product page: the badge
still reads 模拟. USB and Wi-Fi transports are proven separately in S6/S7, and
wiring them into this page is the next camera task.

## Follow-ups

- Replace the simulated live-view stand-in and `camera.*` state with the
  verified Sony transport.
- Wire the verified focus and white-balance commands to the real Sony transport;
  the simulated contract and both host controls are covered by S21.
- Check landscape and safe-area layout on a phone.
