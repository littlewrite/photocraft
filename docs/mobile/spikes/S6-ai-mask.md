# S6 — AI subject mask reaches the canvas

Status: DONE on Android and on a real iPhone
Owner: Codex
Timebox: 2026-12-04
Gate: G1 (Android) / G2 (iOS)

## Question

Can a platform segmentation model hand a mask to the Rust engine so that the
mask becomes canvas pixels — without the mask ever entering SwiftUI state?

## Hypothesis

- The job contract can carry a mask the same way it carries boxes: a handle in
  the job store, not pixels in the UI.
- A GRAY8 mask (0 = hide, 255 = reveal) at model resolution can scale to the
  document canvas inside the engine.
- Attaching the result as a normal layer mask makes the existing compositor
  draw the cutout, so no new render path is needed.

## Method

- ABI: `pc_ai_job_complete_mask(id, json, width, height, data, len)` stores the
  mask in the job; `pc_ai_job_apply_mask(id, layer_id)` scales it to the
  document canvas (layer id 0 = active layer) and attaches a `LayerMask`.
- Android: emulator, `segmentation-selfie:16.0.0-beta6` (bundled model, no
  Play services). Kotlin converts ML Kit's confidence buffer to GRAY8, calls the
  two C entry points through the JNI shim, then snapshots the composited
  document.
- iOS: `VNGeneratePersonSegmentationRequest` (`.accurate`) in
  `VisionBackend.personMask`; `PC_SPIKE_ACTION=ai-mask` runs the same contract on
  an iPhone 16 Pro (iOS 18.7.7), installed with `devicectl`.
- Test image: private `portrait.pcraft` fixture (825×1100), used temporarily on
  the emulator and not committed.

## Result

Android, `adb shell am start … -e pcOpenPath … -e pcAction ai-mask`:

```text
PhotoCraftAi: pcOpenPath …/portrait.pcraft -> 0
PhotoCraftAi: subject job 1
PhotoCraftAi: subject mask 825x1100 foreground=2% bins(>=.9,.7,.5,.3,.1)=11729, 3412, 5246, 5848, 7150
PhotoCraftAi: subject mask applied -> 0
PhotoCraftAi: mask snapshot 825x1100 transparent=95% -> …/files/ai_mask.png
```

iOS, `devicectl process launch … --environment-variables '{"PC_SPIKE_ACTION":"ai-mask"}'`:

```text
surface=surface: attached 1134x1711 | status=opened portrait.pcraft | ai=done mask=1512x2016
```

The iPhone masked composite is 825×1100, 95.0% transparent, foreground bbox
`387,570–653,901` — the same bbox macOS Vision produced on the Android snapshot.

Cross-check with macOS Vision on the same unmasked snapshot:

```text
mask 1512x2016 foreground 3.01% bbox 709,1044-1196,1652
face x=0.652 y=0.383 w=0.042 h=0.032
human x=0.463 y=0.219 w=0.314 h=0.481
```

The subject is genuinely small in this frame, so both models return a few
percent foreground. ML Kit adds one extra confident region that Vision does not
find, which lowers the overall IoU to 0.40; the main body region agrees. The
feasibility claim is the pixel path, not mask quality.

The Rust mask test also passes on macOS:
`mask_scales_to_the_canvas_and_renders_through_the_compositor` — an 8×6 mask
applied to a 64×48 document leaves alpha 255 on the left and 0 on the right.

## Evidence

- `pc_ai_job_complete_mask` / `pc_ai_job_apply_mask` in
  `mobile/spike/ffi/src/lib.rs`, plus the mask test.
- Android implementation: `PhotoCraftActivity.runAiJob("subject")`,
  `completeSubjectMask`, `nativeAiCompleteMask`, `nativeAiApplyMask`;
  JNI bridge in `mobile/spike/shim/ai_jni.cpp`.
- iOS implementation: `VisionBackend.personMask`, `AIModel.startMask`,
  `completeMask`.
- Screenshots: Android and iPhone composites are both 825×1100 and 95%
  transparent (`/tmp/ai_mask_android.png`, `/tmp/ai_mask_iphone.png`). Not
  committed.
- iPhone status file: `Documents/canvas_status.txt` on the device.

## Decision

Pass on both hosts: a real platform mask becomes a layer mask and composites
through the engine with no mask pixels in UI state. S1-14 closes; the real
iPhone Metal surface attachment is recorded in the same run.

The spike applies the mask outside the session command log, so undo does not
cover it (P-071). Production must expose this as a registered command.

## Follow-ups

- S1-14: closed after the real-iPhone Vision mask run.
- S6-07: mask handles recorded as done.
- P-071 opened: apply masks through a command before product use.
