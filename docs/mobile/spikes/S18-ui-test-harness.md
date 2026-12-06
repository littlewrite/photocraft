# S18 — Headless UI regression for the simulators

Status: DONE
Date: 2026-12-05
Owner: mobile spike
Timebox: half a day

## Question

Can the hand-built `PhotoCraftDemo.app` be driven through real UI actions on
the iPad and iPhone SE simulators without adding an Xcode app target to the
spike, and can the 24 MP adjustment history be checked end to end?

## Method

`mobile/spike/tools/ios-ui-test/make_project.rb` uses the installed `xcodeproj`
gem to generate a tiny app (`UITestHost`) plus a UI-testing bundle. The test
bundle launches the separately built `dev.photocraft.iosspike` app with
`XCUIApplication(bundleIdentifier:)`; debug launch actions select the scene:
`adjust-photo`, `camera`, `ai-photo`, `ai-pose-demo`, `studio`.

The app is built first, then installed on both simulators:

```bash
cd /Users/admin/programer/cpp/photocraft
./mobile/spike/ios/build.sh
xcrun simctl install <udid> mobile/spike/ios/build/PhotoCraftDemo.app
```

Run the suite with an explicit `TMPDIR`, otherwise ResultKit fails to write the
`.xcresult` (P-101):

```bash
cd mobile/spike/tools/ios-ui-test
TMPDIR=/tmp xcodebuild test \
  -project PhotoCraftUITest.xcodeproj \
  -scheme PhotoCraftUITests \
  -destination 'platform=iOS Simulator,id=<udid>' \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO
```

## Result

Eighteen tests, identical on both fixed simulators:

| Test | iPad Pro 13-inch | iPhone SE 3rd generation |
|---|---|---|
| 24 MP adjust drag | `k1 t11–t12`, one Undo → `图层 1` | `k1 t7`, one Undo → `图层 1` |
| Camera page + shutter | `ZV-E10`, `LIVE`, timer modes, `已传输 1 张` | same |
| Camera dial | drag top → right → `光圈 · camera.set` | same |
| Camera focus + white balance | `对焦 · camera.focus`; `白平衡 AWB -> 日光` | same |
| Camera landscape | 1376×1032: shutter, dial and white balance reachable | 667×375: shutter pinned, dial hit, white balance scrolls into view |
| AI face row | `人脸 90%`, `设为选区` → `已设为选区` | same |
| Pose skeleton mock | `pose demo: 15 points` | same |
| Crop + undo | drag → `525×480`, top bar shows it, Undo → `1600×1200` | `547×670`, Undo → `1600×1200` |
| Text panel → layer | `Hello` typed, `type.create` layer 10, row `Hello, Type` | same |
| Save project | `saved 60908 bytes` | same |
| Layers edit | select `Scene`, `−10` → `90%`, `锁定` → `解锁`, rename → `Scene2, 锁, 90%, Group` | same |
| Layer structure | duplicate Scene → 13 rows, bring-to-front, delete → 7 rows | same |
| AI subject mask | synthetic mask → `人物蒙版`, `用作选区` → `已设为选区` | same |
| AI mask add | `生成蒙版` → `蒙版已添加` | same |
| AI subject → adjustment | close sheet, 调整 drag → `亮度/对比度 · 图层 5` | same |
| Editor chrome + layers | all ten controls, `图层 7` | same |
| Transform rotate | `已右转 90° · 图层 8`, one Undo | same |
| Transform scale slider | `已应用：188% · 0° · 图层 8`, one Undo | same |

`18 tests, 0 failures` on each device (`/tmp/photocraft-ios-ipad-final18.log`,
`/tmp/photocraft-ios-phone-final18.log`, both `TEST SUCCEEDED`). The landscape
flow first failed with the shutter below the fold; the two-column layout and a
pinned shutter fixed it (P-110). The adjust test is the P-099 regression:
seven to twelve value ticks under one coalesce key on the 3376×6000 photo, and
exactly one history state to remove the adjustment layer. The crop test also
caught two UI bugs: the top bar kept the old document size until the layers
panel refreshed, and the layers sheet on the iPhone SE captured the row list
from before the tap that opened it (P-105). Both hosts now update `docSize` at
crop time; the sheet reads the rows through bindings.

## Notes for the next test author

- SwiftUI chips are `Button`s, not static texts. Query `app.buttons["人脸"]`
  for a chip and `app.staticTexts["人脸"]` for a result row.
- Confidence is its own static text (`90%`), not part of the row title.
- CrossSwift's row labels can split (`Scene` / `Group`); do not match a whole
  concatenated string. Prefer a predicate on `CONTAINS`.
- The test runner needs the app already installed; the runner does not build
  the hand-made `.app`.
- Keep `TMPDIR=/tmp` in the command. P-101 recurred for the iPad result bundle during S19 even with it; the `Executed N tests, with 0 failures` line and `TEST SUCCEEDED` still confirm the run.
- Pose/torso are device-only on iOS (P-097); the simulator suite uses the
  deterministic `ai-pose-demo` mock, not Vision.
- A coordinate tap or drag on the brightness `Slider` did not change its value
  under XCUITest on iOS 18.5 (P-102); `adjust(toNormalizedSliderPosition:)`
  reaches the same binding and is what the suite uses. The coalesce-key logic
  is independent of the event source, but a real-finger 24 MP drag remains the
  final device check.
- A `.sheet` that renders rows refreshed in the same button action can capture
  the previous array on a compact screen (P-105). Present it one runloop later
  and pass the rows through a `Binding`, as `LayerSheet` does.
- A crop re-attaches the surface when the document size changes, and that
  attach overwrites the short status line. Assert the top-bar size and the
  `image.crop` reply, not `cropped …`.
- The camera preview is an accessibility container with `camera.preview`; the
  top-bar menu is `camera.menu` and the settings row is
  `camera.whiteBalance`. Two controls whose labels both contained 设置 made a
  text query ambiguous (P-106).
- Camera settings open directly below the preview. Below the shutter they were
  off-screen and not hittable on the iPhone SE (P-107).
- In landscape the page is two columns: the preview on the left and a scrolling
  control column on the right. The shutter is pinned below that column; putting
  it inside the scroll left it below the fold at 667×375 (P-110).

## Follow-ups

- Add a real-device pass for the AI subject mask when the iPhone is back; the
  simulator uses the synthetic mask.
- Add the transform panel flows to any host that gains a two-pointer gesture; S19 keeps the explicit apply path as the baseline.
- Run the suite before a simulator handoff, not after every edit.
- Real-iPhone coverage remains the evidence for Vision pose/torso and for the
  camera transport.
