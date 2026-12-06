# S20 — Pose keypoints and the shared skeleton

Status: DONE (iOS simulator mock + Android ML Kit; real-iPhone Vision recheck pending)
Owner: mobile spike
Timebox: 1 day
Gate: G7 mobile product shell (M7-08)

## Question

Can the AI pose job carry a usable skeleton from two different platform models
(Apple Vision and ML Kit) through one engine contract, and can one shared
SwiftUI view draw it over the canvas on both iOS and Android without the UI ever
touching a platform-specific joint type?

## Hypothesis

The job already returns normalized boxes. A pose result can return a list of
normalized joints instead: a stable label, a person index, `x`/`y` and a
confidence. Each host adapter maps its own model into that list, and the shared
panel and overlay only know the label table. CrossSwift paints `Capsule` and
`Circle` reliably but custom `Path`s are not dependable on Android (P-094), so
each bone is a rotated capsule between two joints.

## Method

- Rust contract: `mobile/spike/ffi/src/lib.rs` adds `AiPoint`, `AiJob.points`
  and `parse_points`; complete/complete_mask/cancel/fail all carry the list.
  Coordinates are normalized to the document with a top-left origin.
- iOS adapter: `mobile/spike/ios/Sources/AIVisionBackend.swift` maps
  `VNHumanBodyPoseObservation` recognized points to `nose`, `neck`,
  `left/right_shoulder`, elbow, wrist, hip, knee, ankle and `root`.
- Android adapter: `PhotoCraftActivity.kt` maps ML Kit `PoseLandmarker`
  landmarks and derives `neck` (shoulder midpoint) and `root` (hip midpoint),
  because ML Kit exposes neither.
- Shared UI: `AIPanel.swift` gains `AIPosePoint` and `AISnapshot.points`;
  `AIPoseSkeletonView.swift` draws one skeleton per `person`.
- Simulator path: iOS cannot run Vision body pose in the simulator (P-097), so
  `PC_SPIKE_ACTION=ai-pose-demo` starts the engine's deterministic mock pose
  (15 joints) and proves the overlay geometry.
- Real Android path: the emulator runs the actual ML Kit pose model on
  `portrait.pcraft` (private fixture, never committed).

## Result

Contract points:

```json
{"points": [{"label": "left_shoulder", "person": 0,
             "x": 0.42, "y": 0.45, "confidence": 0.94}]}
```

Rust tests: `cargo test --lib ai_job_tests` → 14 passed. New cases:
`mock_pose_carries_a_skeleton`, `platform_pose_points_are_stored`,
`complete_rejects_a_point_without_coordinates`.

iOS simulator (`ai-pose-demo`), iPad Pro 13-inch:

- Log: `ios spike: pose demo | done | 15 points`.
- Screenshot: 8,363 green and 63,176 yellow pixels, so bones and joints are
  actually painted, not only stored.
- XCUITest `testPoseSkeletonMockOverlay` asserts the `15 个姿态关键点` label.

Android emulator, real ML Kit on the ZV-E10 portrait sample:

- Panel: `系统模型 / 完成 / 15 个姿态关键点`.
- Log: `photocraft_mobile_ffi: ai job 1 completed with 1 region(s) and 15 point(s)`.
- Screenshot after closing the sheet: 8,182 green and 3,453 yellow pixels over
  the canvas.

XCUITest suites after adding the pose flow:

- iPad Pro 13-inch: `Executed 7 tests, with 0 failures`, `TEST SUCCEEDED`.
- iPhone SE: `Executed 7 tests, with 0 failures`, `TEST SUCCEEDED`.
- Both include `testPoseSkeletonMockOverlay`.

## Evidence

- Rust: `ai_job_tests` 14/14.
- iOS: `/tmp/ios-pose-demo.png` (mock skeleton) and the test log above.
- Android: `adb logcat` line above; `/tmp/android-pose-canvas.png`.
- XCUITest result bundles under
  `~/Library/Developer/Xcode/DerivedData/PhotoCraftUITest-*/Logs/Test/`.

## Decision

Pass. The pose job now carries a platform-neutral skeleton, and one shared
overlay draws it on both hosts. The label table is the contract: a missing
joint drops only its bones, so a partial ML Kit result still renders.

## Follow-ups

- Re-run the real-iPhone Vision pose path when the device is next attached;
  the simulator evidence is mock-only (P-097).
- HarmonyOS pose is still open and should map into the same `points` list.
- P-104 records the stale-dylib trap; `ios/build.sh` now rebuilds the FFI when
  a Rust source is newer than the linked dylib.
