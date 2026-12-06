# S16 — AI sheet: detection results and the subject mask

Status: DONE (first version) for face/pose/torso detection presentation, the
explicit person-mask action, 用作选区 (the mask becomes the document
selection) and the masked adjustment layer that follows it.

## Shape

`mobile/spike/Sources/PhotoCraftMobileSpike/AIPanel.swift` is compiled into
both hosts:

- Title `AI 识别` with the backend (`系统模型`), and `关闭`.
- Chips `人脸 · 姿态 · 躯干 · 人物`; the running kind stays highlighted.
- One state line (`待识别 / 识别中 42% / 完成 / 已取消 / 失败`) and `取消`
  while running.
- Results list: `人脸 100%`, `人物 1 …` — label, confidence and a `设为选区`
  action on the same row; boxes stay on the canvas through `AIBoxOverlay`.
  Tapping the row turns that detection into the document selection and the row
  then reads `已设为选区`. A face becomes a soft-edged ellipse, a person/torso
  a soft-edged rectangle (4.5 % feather), both normalized to the document and
  applied as one undoable `Select AI Region` edit
  (`pc_ai_job_apply_region_selection`). The row sends its index; no pixels
  cross the ABI.
- A subject job that carries a mask shows `人物蒙版 825×1100` and two
  actions: `用作选区` and `生成蒙版`. After they run the buttons read
  `已设为选区` / `蒙版已添加`. Detection alone never changes pixels.
- `用作选区` writes the same GRAY8 mask into `doc.selection` through an
  undoable `Select Subject` edit (`pc_ai_job_apply_selection`); the layer's
  pixels stay untouched. A following adjustment layer then takes the
  selection as its layer mask, the engine's normal new-layer rule, so the
  edit stays non-destructive.
- Both actions are undoable: `生成蒙版` is an `Add Layer Mask` edit, so one
  Undo removes it (P-071 closed). Android: the masked composite was 95 %
  transparent, and after `edit.undo` the same snapshot was 0 % transparent.

Both hosts poll platform jobs without a manual refresh: iOS does it on the
model's completion, Android through three delayed polls in the sheet.

## Evidence

- iPad, face on `DSC02782.JPG` (imported 3376×6000): `人脸 90%`.
  Screenshot `assets/S16-ai-face-ipad.png`.
- iPhone SE, same photo: the chips and the result fit one screen;
  `assets/S16-ai-face-phone.png`.
- Android emulator, face: `完成 / 人脸 100%`
  (`assets/S16-ai-face-android.png`); the same sample also returned
  `人物 99%` for 姿态 and `躯干 100%`. Subject: `人物蒙版 825×1100`, then the
  mask button read `已添加` (now `蒙版已添加`) and the log says
  `ai job 2 mask applied to layer 2` (`assets/S16-ai-mask-android.png`).
- iPad, subject on the simulator: `模拟器不支持人物蒙版，请在真机上运行
  （E5RT is not supported）` (`assets/S16-ai-subject-sim-ipad.png`); the mask
  itself needs a device, as the earlier iPhone run recorded.
- iPad and iPhone SE, subject selection via a synthetic mask (see Notes):
  `人物蒙版已就绪 · 825×1100`, then `已设为选区`; the two buttons fit the phone
  sheet (`assets/S16-ai-selection-ipad.png`,
  `assets/S16-ai-selection-phone.png`).
- iPad, the same selection followed by the 调整 sheet's command
  (`layer.newAdjustmentLayer.brightnessContrast`) created layer 5. The
  before/after composites differ in 246,312 px (27.1 %); every changed pixel is
  inside the synthetic oval and both corners are unchanged, so the new layer
  is masked by the selection. `layer.list`: `Adjustment 亮度/对比度` over
  `Background`.
- Android emulator, real ML Kit subject mask: `用作选区` → `已设为选区`
  (`assets/S16-ai-selection-android.png`), and the engine log reads
  `ai job 2 mask applied as the document selection`. The debug hook then ran
  a direct (destructive) brightness +40: 36,959 pixels changed at the ≥2
  level (bbox 292,114–792,971; mean +16.5) and the rest of the canvas stayed
  byte-identical, so the adjustment followed the mask rather than the layer.
- iPad and iPhone SE, region selection on the Vision face box (90 %):
  `设为选区` → `Select AI Region`; the 调整 sheet's brightness layer then
  changed only the face box. Diff bbox normalized (0.499, 0.340, 0.099,
  0.055); face center 153,135,121 → 204,187,172; both corners byte-identical;
  `edit.undo` restored a composite identical to before (the region_before /
  region_after / region_undo snapshots stay in the simulator container; the
  sample photo is not committed). The updated sheets are
  `assets/S16-ai-face-ipad.png` and `assets/S16-ai-face-phone.png`.
- Android emulator, region selection on the ML Kit face box (100 %): row tap
  → `已设为选区`, engine log `ai job 1 region 0 (face) applied as the document
  selection`. The following brightness drag (+121) changed pixels only inside
  the box — bbox normalized (0.494, 0.325, 0.100, 0.075), center
  145,123,102 → 239,225,205, corners unchanged. On this 3376×6000 document the
  synthetic swipe was split into several history steps by the UI's old key
  rotation; five undos returned the composite byte-identical to before the
  adjustment (P-099, now closed — see the last Evidence bullet). Applied state:
  `assets/S16-ai-region-android.png`.
- Android, same selection: 调整 → 亮度 drag created `亮度/对比度 · 图层 5`
  (`layer.newAdjustmentLayer.brightnessContrast`); with an active selection
  the engine gives that layer the selection as its mask and clears the
  selection (`mask_new_layer`, covered by
  `new_adjustment_and_fill_layers_are_masked_by_the_selection`). That is the
  non-destructive local-adjustment path.

- P-099 resolution, 2026-12-05: `startKey` now stamps `lastTick`, ticks never
  rotate an open gesture's key, and only a 10 s quiet spell starts the next
  gesture. The headless XCUITest drag on the same 3376×6000 photo keeps one
  key (`k1 t7` on iPhone SE, `k1 t12` on iPad) and one Undo removes the
  adjustment layer (`图层 1`). The same suite also rechecks the camera page,
  the AI face row → selection, and the seven-layer panel on both simulators
  (S18).

## Notes

- The region row is a tappable `Text` row, not a `Button`. CrossSwift measures
  a native button from its (already ellipsized) title, so `设为选区` rendered as
  `设为选...` at every width tried, including a fixed frame and a one-button
  HStack; a Text row keeps all four characters on both hosts (P-098).
- Region selection and the subject mask are different actions: the mask is a
  model segmentation, the region is a soft geometric shape from the detection
  box. Neither changes pixels on its own; both only write `doc.selection`,
  and the next adjustment layer consumes it.

- iOS face detection falls back to Core Image when Vision returns an empty
  result, not only when it throws (P-092), so the simulator can exercise the
  face path. On the iPad and iPhone SE the same `DSC02782.JPG` produced one
  face at 90 %.
- A simulator launch cannot read a fixture at a host path such as
  `/Users/admin/Downloads/...`: the app sandbox sees a different filesystem.
  Copy the file into the app's `Documents` container first, then pass that
  container path to `PC_IMPORT_PATH` (P-096). With the host path, import failed
  silently and the AI correctly found nothing on the blank 1024×768 document.
- `VNDetectHumanBodyPoseRequest` cannot build an inference context on the iOS
  simulator. 姿态 and 躯干 therefore fail there with the now-explicit message
  `模拟器无法运行…识别，请改用真机`; face/pose/torso all returned one region on
  the real iPhone recorded in S2-03.
- The legacy `pcAction ai-mask` Android probe still applies its mask
  automatically; the product path leaves the mask in the job and waits for the
  button.
- Vision person segmentation still needs a device (E5RT), so the iOS selection
  UI is exercised by `PC_SPIKE_ACTION=ai-selection`, which completes the job
  with a synthetic oval mask. That action is a debug harness only: the mask is
  not a model result and is never used by the product path.
- ML Kit scored this portrait fixture at 2.2 % foreground above the 0.5
  confidence threshold. The wiring works, but the model is trained on closer
  selfies; a person filling more of the frame, or a newer segmentation model,
  is the follow-up for real retouching.
- Pose results now carry normalized joints, not only a region: Vision and
  ML Kit each map their own landmarks into the same `points` list and the
  shared `AIPoseSkeletonView` draws one skeleton per person. Android ML Kit
  returns 15 points on the portrait fixture; the iOS simulator uses the
  deterministic mock path because Vision pose is device-only. Detail:
  [S20-pose-keypoints.md](S20-pose-keypoints.md).
- The simulator sheet path is now driven by XCUITest: `PC_SPIKE_ACTION=ai-subject-ui`
  completes the synthetic subject mask, the test checks `人物蒙版` and both
  actions, then taps `用作选区` and asserts `已设为选区` (S18).
- XCUITest now runs the whole simulator loop: synthetic subject mask →
  `用作选区` → close the sheet → 调整 drag → `亮度/对比度 · 图层 5`. This proves
  the selection survives the panel boundary and masks the new layer (S18).
