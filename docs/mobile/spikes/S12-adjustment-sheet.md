# S12 — Adjustments sheet (M7-04)

Status: DONE. Shared SwiftUI panel, verified by real touch on the Android
emulator and by the engine path plus screenshots on iOS.

## Shape

`mobile/spike/Sources/PhotoCraftMobileSpike/AdjustPanel.swift`, built into both
hosts (`ios/build.sh` compiles it into the iOS app; the Android package includes
it for Android).

- Rows: 亮度, 对比度 (one `brightnessContrast` layer), 曝光 (`exposure`),
  饱和度 (`hueSaturation.saturation`), 色温 (`colorBalance.midtones`
  yellow–blue, sign flipped so positive = warmer).
- A group's adjustment layer is created on the first tick of a drag, with the
  drag's `coalesce` key, above the active layer; later ticks are
  `layer.setAdjustment` on the same layer and key.
- Each row has a reset button; reset only edits an existing layer.
- `完成` closes the sheet. The sheet leaves no history when opened and nothing
  moved.

## One step per drag

`coalesce` is a universal engine param: consecutive recorded edits with the
same key fold into one history state. The panel keeps the key in a reference
box and starts a new one when the gap since the last tick exceeds 400 ms.
`onEditingChanged` is not used: CrossSwift's Slider reports an end after every
tick, which made one undo step per frame (P-089 — found and fixed during this
spike).

## Evidence

Android emulator (arm64):

- Engine script (`pcAction adjust`): create + brightness 40 → 60 → 80 under
  `adj:test`, then one `edit.undo`. `layer.list`: 8 rows with
  `Brightness/Contrast 1` → 7 rows after one undo. Render probe center
  `0.973,0.247,0.247` during, `0.851,0.149,0.149` after undo.
- Real touch: open Studio project → 调整… → drag the 亮度 slider → 完成 →
  Undo once. Screen pixel at the red triangle: before `217,38,38`, after
  `254,80,80`, after undo `217,38,38`.

iOS (iPad Pro 13" and iPhone SE simulators, iOS 18.5):

- `PC_SPIKE_ACTION=adjust`: base 7 layers → create (id 10) + set 60 + set 80
  → 8 layers → one `edit.undo` → 7 layers. Render probe center `0.851→0.973`
  during, back to `0.851` after. Report file: `Documents/adjust_result.txt`.
- `PC_SPIKE_ACTION=adjust-panel` screenshots: 调整 / 亮度/对比度 / 亮度 /
  对比度 / 曝光 / 饱和度 / 色温 / 完成 on both sizes. Touch injection into the
  iOS simulator is not available, so the slider gesture itself is proven on
  Android through the identical shared panel code.

## Follow-ups

- The real product should show which layer the sheet is adjusting (it edits
  the active layer's stack position; the layer panel shows the result).
- A future history panel can label the drag after the first change
  ("Modify Brightness/Contrast Layer").

## iOS host wiring

`adjustCommand` returns the command's own reply (the create reply carries
`{"layer":N}` the sheet stores); an early version returned `layer.list` instead
and the sheet could not parse the id. The `adjust` action now also runs
`AdjustPanel.layerID(from:)` on a real create reply — `{"layer":11}` parsed as
11 — so the iOS parse path is covered without touch injection.

Screenshots: `assets/S12-adjust-ipad.png`, `assets/S12-adjust-phone.png`,
`assets/S12-adjust-android.png`.
