# S10 — Canvas move gesture

Status: DONE (Android emulator swipe; iOS gesture entry points)
Owner: Codex
Timebox: 1 day
Gate: G7 (mobile product shell)

## Question

Can a drag on the canvas move a layer like the desktop Move tool — pick the
layer under the finger, translate it live, and leave exactly one undo step —
with no new engine surface?

## Hypothesis

`layer.translate` already exists and takes `dx`/`dy` plus the session's
`coalesce` key, so a gesture needs only UI work: convert points to document
pixels through `pc_engine_view_transform` and send incremental deltas under one
key per gesture.

## Method

- Android and iOS canvas drags gained a Move mode (toolbar button 移动 / Move).
  The first drag event loads the view transform, hit-tests `layer.list` bounds
  (topmost visible row, document coordinates) and selects that layer; later
  events send `layer.translate` with `coalesce: "move:<start ms>"`.
- Android: adb swipe 300 pt horizontally over Studio after selecting the red
  triangle. iOS: `move-gesture` calls the same `moveBegan`/`moveDrag` entry
  points the DragGesture uses (no touch injection exists for the simulator),
  then `edit.undo`.

## Result

- Android emulator: red triangle bounds `[550,300,500,450]` →
  `[983,300,500,450]` (+433 px from a 300 pt swipe at scale 1.386 × density 2);
  a single `edit.undo` returned it to `550`, so the whole drag was one history
  step.
- iOS iPad simulator: hit test at the document centre selected `Scene`;
  +80×40 pt moved it to `277,263` from `150,200`; one undo restored it.
- iPhone SE simulator: the layers panel fits (rows, rename, order, opacity,
  chips all visible) and the tool row shows `Crop Move`.

Screens: `spikes/assets/S10-move-phone.png` (iPhone SE tool row `Crop Move`),
`spikes/assets/S9-layers-phone.png` (the panel on the same phone).

## Decision

Pass. Touch delivery is proven on Android; on iOS the gesture maths and command
path are proven, with stock SwiftUI DragGesture delivery untested in CI.

## Follow-ups

- Scale/rotate now use the existing `edit.transform` through the shared
  Transform panel (S19); a pinch/rotate gesture is still open because the
  Android CrossSwift host delivers one pointer.
- Lifting an outside tap into select-without-drag is still open; Move selects on
  drag start.
