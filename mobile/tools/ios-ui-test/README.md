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

To run a single case, use the full three-part identifier
(`-only-testing:PhotoCraftUITests/PhotoCraftUITests/testRectSelectionDrawsScopeAndOutline`);
the short `PhotoCraftUITests/testX` form silently executes **zero** tests.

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
- `testSelectionRangeRowRunsModifiers` — 选区范围 row: 扩大/收缩/平滑/描边/
  反选/全选 all run on the committed scope and leave it selectable.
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
- `testCropAppliesAndUndoRestoresDocumentSize` — crop applies and Undo restores them, without debug-output labels.
- `testExpandedRightRailOnLargeWindow` — iPad landscape: the four-region
  layout puts the tool rail in a vertical column on the trailing edge (all
  `editor.tool.*` tiles share one x and stack top-to-bottom), the parameter
  panel sits to its left, and the canvas keeps the majority of the width. The
  rail runs to the bottom edge with 图层/历史 pinned below the tool groups; the
  parameter switch sits below its slider; tapping 历史 opens its panel.
  Skipped on a phone window, where the rail stays at the foot.
- `testExpandedFilmstripIsCanvasFooter` — iPad landscape with several library
  photos: a horizontal filmstrip of `filmstrip.tile.*` thumbnails sits at the
  bottom of the canvas column (right edge stops before the rail), while the rail
  keeps running to the bottom edge beside it.
- `testCompactBottomRailOnSmallWindow` — portrait phone: the same rail items,
  same identifiers, turned sideways at the foot — 图层/历史 included — and
  tapping 调色 opens the drawer above the rail instead of replacing it.
- `testRailSwitchesPanelsWithoutKeepingTheLastOpen` — 图层 → 历史 → 编辑 →
  调色 → 选区: each tap leaves exactly one panel mounted. This is the guard
  against the two bugs that came from a second write path (`showHistory` living
  outside `selectInspector`, and a stale `cropMode` winning over the new pick).
- `testFilterPresetAppliesAndReverts` — 滤镜 is a rail item with a panel of its
  own: `editor.filter.*` tiles, ✕ reverts to the session baseline, ✓ keeps one
  Color Lookup layer. Layer counts are read from the 图层 header, never from a
  `滤镜` label — the rail carries a button with that same name.
- `testFilmstripSwitchesCleanDocumentWithoutAsking` — iPad landscape: a document
  with no edits switches photo on a filmstrip tap without a dialog; after one
  kept filter it asks, and cancelling keeps the edited photo current.

`adjust-photo`, `ai-photo` and `ai-region` all read `Documents/test-face.jpg`
from the app container. It is a local, uncommitted 20 MP test photo; seed it
once per simulator/install, or the large-photo flows fail with `import failed`
and the AI flow reports no face result. Reinstalling the app does not copy it
back — check the container after `simctl install`.

The app actions used by the tests live in
`mobile/ios/Sources/PhotoCraftIOSDemo.swift`: `adjust-photo`, `camera`,
`ai-photo`, `studio`, `library-fixture`, `library`, `batch-fixture`.
