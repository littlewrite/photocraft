# S19 — Transform panel (scale / rotate)

Status: DONE
Owner: mobile spike
Timebox: 1 day
Gate: G7 mobile product shell (M7-03)

## Question

Can the shared mobile UI apply layer scale and rotation through the existing
`edit.transform` command without making a large-photo drag resample the layer on
every tick, and can the same controls run on the iPad, iPhone SE and Android
emulator?

## Hypothesis

`edit.transform` already accepts `scaleX`, `scaleY`, `rotate`, `dx`, `dy` and a
matrix, and records one history step. A panel should preview the two numbers
and send one command only when the user applies them. CrossSwift's Android host
delivers a single-pointer drag stream, so a pinch/rotate gesture is not available
there; an explicit panel is the cross-platform control.

## Method

- Shared view: `mobile/spike/Sources/PhotoCraftMobileSpike/TransformPanel.swift`
- Hosts: `PhotoCraftIOSDemo.swift` (iPad Pro 13-inch and iPhone SE simulators)
  and the Android emulator (`sdk_gphone16k_arm64`, 1080×2424).
- Controls: `左转 90°`, `右转 90°`, `水平翻转`, `垂直翻转`, scale slider
  (10–300 %), rotation slider (−180–180°), `应用变换`, `重置`.
- Headless engine path: `PC_SPIKE_ACTION=transform-flow` opens `studio.pcraft`,
  reads the active layer's bounds, applies one 90° rotation and one 150 % scale,
  and undoes each.
- UI path: the XCUITest suite opens the sheet, taps `右转 90°`, checks the
  status, closes the sheet and undoes; a second test moves the scale slider to
  60 % of its range, taps `应用变换`, checks the status and undoes.

## Result

The panel writes only on apply. Quick actions are one command each. The sliders
do not touch the engine while moving, which avoids repeated pixel warps on a
large layer.

iPad engine flow (`studio.pcraft`, active `Scene`, group layer 8):

| Step | Bounds |
|---|---|
| before | `(150, 200, 1300, 830)` |
| rotate 90° | `(385, 0, 830, 1200)` |
| undo | `(150, 200, 1300, 830)` |
| scale 150 % | `(0, 0, 1600, 1200)` (clipped to the 1600×1200 document) |
| undo | `(150, 200, 1300, 830)` |

`edit.transform` took 7–10 ms and the following present 4–7 ms on the iPad
simulator for this group. One Undo restored the exact prior bounds in both
cases.

XCUITest results:

- iPad Pro 13-inch and iPhone SE: 6/6 tests pass, including
  `testTransformPanelRotatesLayer` and `testTransformScaleSliderApplies`.
- Rotation status: `已右转 90° · 图层 8`; after closing and one Undo the layer
  panel still reports `图层 7`.
- Scale status on the iPhone SE: `已应用：188% · 0° · 图层 8`.
- Android emulator: the panel shows all four quick actions, both sliders,
  `应用变换`, `重置`, `完成` and the active layer `Background`; tapping
  `右转 90°` reports `已右转 90° · 图层 2`.

## Evidence

- `PC_SPIKE_ACTION=transform-flow` log on the iPad simulator: before →
  rotate (`rect [150,200,1450,1030]`) → undo → scale → undo, with the bounds
  above.
- XCUITest: `Executed 6 tests, with 0 failures` on both fixed simulators.
- Android: `adb shell uiautomator dump` shows all controls with ~42 pt touch
  targets; tap at `450,1330` produced `已右转 90° · 图层 2`.
- Android build: `BUILD SUCCESSFUL in 11s` with `SKIP_ENGINE_FFI=1`.

## Decision

Pass for explicit scale/rotation. M7-03's scale/rotate item is complete as a
product control. Gesture-based pinch/rotate remains deferred: CrossSwift's
Android host sends only one pointer to SwiftUI, and `edit.transform` resamples
the full layer per call, so per-tick gestures would need a preview surface or a
new engine preview command first.

## Follow-ups

- Scale and rotation currently target the active layer only. Multi-layer
  selection can pass `layers` to `edit.transform` after `layer.list` carries a
  `selected` flag for every row.
- The transform box has no movable reference point yet; all scale/rotation is
  around the layer center.
- Add pinch/rotate on iOS only after the Android host gains a two-pointer
  gesture or the engine exposes a cheap preview transform.
- Pitfall P-101 recurred for the iPad result bundle during these runs; the
  tests themselves pass (see `pitfalls.md`).
