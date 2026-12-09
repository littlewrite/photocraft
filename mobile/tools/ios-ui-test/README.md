# iOS UI tests for the hand-built app

`PhotoCraft.app` is assembled by `mobile/ios/build.sh` without an
Xcode project. This directory supplies the missing UI-test runner: a tiny
`UITestHost` app plus a `PhotoCraftUITests` bundle that launches
`dev.photocraft.mobile` by bundle id.

## Run

```bash
cd /Users/admin/programer/cpp/photocraft
./mobile/ios/build.sh
xcrun simctl install <udid> mobile/ios/build/PhotoCraft.app
# Export flow: no permission alert; remove the grant to exercise the failure copy.
xcrun simctl privacy <udid> grant photos-add dev.photocraft.mobile

cd mobile/tools/ios-ui-test
ruby make_project.rb
TMPDIR=/tmp xcodebuild test \
  -project PhotoCraftUITest.xcodeproj \
  -scheme PhotoCraftUITests \
  -destination 'platform=iOS Simulator,id=<udid>' \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO
```

`TMPDIR=/tmp` is required on this Mac; without it ResultKit reports
`mkstemp: No such file or directory` after a passing run (P-101).

## Flows

- `testLargePhotoDragIsOneHistoryStep` — 24 MP photo, seven-to-twelve slider
  ticks, one `coalesce` key and one Undo (P-099).
- `testCameraPageControlsAndShutter` — shared camera page and the simulated
  capture event.
- `testCameraSourceSwitchShowsLocalSurface` — 本机/联机 switch; the simulator's
  missing device camera is reported, and the tether controls return on switch
  back.
- `testCameraLandscapeLayoutOnPhone` — 667×375 landscape: two columns,
  pinned shutter and a scrolling white-balance row (P-110).
- `testAIFaceRowBecomesSelection` — Vision face row (simulator CPU fallback)
  and `设为选区` → `已设为选区`.
- `testSelectionToolOwnsTheScope` — 选区 is a first-level tool: the region
  becomes the document scope, the canvas chip keeps it after a 调色 layer is
  created, and 清除选区 drops it.
- `testRectSelectionDrawsScopeAndOutline` — 矩形 arms the canvas, a drag
  becomes `select.rect`, the dashed outline marks it, and 保留选区 keeps the
  chip until 清除选区.
- `testLightFixAutoActionApplies` — 光线矫正 runs the desktop auto-tone
  command as one step and names it in the panel status.
- `testEditorChromeAndLayers` — all toolbar controls and the seven-layer
  `studio.pcraft` panel.
- `testExportWritesJPEGToPhotos` — studio fixture exports 1600×1200; the
  status names the JPEG size only after Photos succeeds.
- `testExportLargePhoto` — a 20 MP imported photo exports at 3376×6000.
- `testPhotoLibraryPickerImports` — the system photo grid → temp file →
  `pc_engine_import_fd`; `PXGGridLayout-Info` selects a photo.
- `testBackgroundForegroundKeepsDocument` — Home → activate keeps the layer
  count and the engine session.
- `testRotationKeepsEditorUsable` — landscape on the iPhone SE keeps the
  toolbar and the layer sheet reachable (P-115).
- `testLibrarySelectionBatchAndReturnToEditor` — select library images,
  create/open processed copies, preserve the session, cancel replacement,
  save and enter Projects.
- `testLibrarySurvivesRelaunchAndSupportsProjectEntry` — persisted imports,
  project creation and primary camera navigation.
- `testLibraryTilesStayInsideWindowWithoutOverlap` — landscape thumbnail
  cells and their hit areas stay inside the window without overlap.
- `testCropAppliesAndUndoRestoresDocumentSize` — crop changes the visible
  document dimensions and Undo restores them, without debug-output labels.

`adjust-photo` reads `Documents/test-face.jpg` from the app container. It is a
local, uncommitted 20 MP test photo; seed it once per install or the two large
photo flows fail with `import failed`.

The app actions used by the tests live in
`mobile/ios/Sources/PhotoCraftIOSDemo.swift`: `adjust-photo`, `camera`,
`ai-photo`, `studio`, `library-fixture`, `library`, `batch-fixture`.
