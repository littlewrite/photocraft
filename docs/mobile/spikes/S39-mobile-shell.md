# S39 — Mobile visual shell and review baseline

Date: 2026-12-06
Status: PARTIAL — first shell pass implemented; v3 visual acceptance open.

## Changes

`MobileStyle.swift` supplies shared surface colors, dimensions and minimum
control sizes. The editor has neutral dark chrome, a compact document header,
and an icon/caption tool row with active states. The canvas fills the remaining
workspace. Library import, selection, resume and navigation use restrained
surfaces instead of platform-default accent buttons.

Android's Material theme now has a neutral palette. Removed Compose's outer
`safeDrawing` padding: CrossSwift already measures and offsets its root using
the same safe-area insets. Applying both reserved the status/navigation bars
twice. The host still receives system safe-area insets.

Real portrait and landscape sample review exposed overflowing iOS library
thumbnails. Each thumbnail now receives the cell's explicit width and height
before clipping. Its rectangular content shape also constrains interaction.
Only bounded thumbnail files are loaded; original images remain engine inputs.
Prototype sample photos are seeded into simulator private storage for review,
not bundled with the app.

The crop UI regression now checks the resulting document dimensions and Undo,
replacing a removed debug-JSON label dependency.

## Verification

- iOS simulator app, Android arm64 APK and native UI runner build.
- Android `SafeWindowRegionTest`: 5/5; no Rust engine changes in this batch.
- Before the thumbnail fix: iPhone editor/crop/rotation 3/3; iPad 11 successful
  regression flows plus the updated crop flow separately 1/1. An earlier iPad
  crop attempt used a stale installed runner and failed its old debug-label
  assertion; it is not counted as a passing twelve-test run.
- Android system Documents picker imports a real photo into app storage.
  Library selection processes two photos, creates separate copies, opens a
  copy in the editor and saves an app-owned project. SHA256 hashes of both
  source files are unchanged. Return to Library and Continue editing preserve
  the 1600×1066 document.
- Android landscape controls remain reachable and portrait orientation is
  restored after review. However, screenshot inspection found stretched and
  duplicated canvas pixels after rotation. Rotation image correctness has
  **not passed**; this must be investigated before foldable/resize acceptance.
- The thumbnail regression fails against the preceding iPhone app because a
  tile extends beyond the window. Geometry constraints fix the visual bounds;
  the first follow-up still detected overlapping accessibility hit areas.
  Adding an explicit rectangular content shape fixes the hit-area regression:
  final iPhone 1/1 and iPad 1/1 pass. Both hosts also passed library batch/resume
  and persistence/project navigation (2/2 each) after the geometry change.
- Final iOS/Android builds include both constraints. `git diff --check` passes.

## Remaining work

Detailed layer/adjust/transform panels still need a mobile visual pass.
Android's image bridge currently renders thumbnails with `ContentScale.Fit`
even when Swift asks for `scaledToFill`; bridge propagation needs a separate
fix. Files overlay accessibility, project covers/metadata, camera results and
session navigation, history jump and press-to-compare remain open.

Project metadata cards, the history jump, press-to-compare and the camera
connection's batch entry landed in [S41](S41-history-compare-projects.md);
project covers, the tether review layout and the remaining panel visuals stay
open.

Rotation/continuous-zoom latency is unprofiled and unresolved. The Android
rotation artifact is a separate observed correctness problem, not evidence of
its latency cause. Physical foldable transitions and process recreation still
need acceptance. Accurate batch white balance, preview and local operations
remain tracked in S36.
