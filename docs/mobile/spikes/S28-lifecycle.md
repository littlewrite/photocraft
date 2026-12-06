# S28 — Background/foreground and rotation keep the editor alive

Status: DONE (iOS simulators; drawable-leak check open).

## Question

The mobile engine session and its surface are process resources. Does an open
project survive the app going to the background, and does a rotation re-attach
the surface without losing layers or the toolbar?

## Method

Two XCUITest flows on the fixed iPad Pro 13-inch and iPhone SE:

- `testBackgroundForegroundKeepsDocument` opens `studio.pcraft`, records the
  layer-sheet title, presses Home, waits two seconds, activates the app, and
  reopens the sheet. The title is read from the engine through `layer.list`,
  so an unchanged count means the session survived the surface detach.
- `testRotationKeepsEditorUsable` rotates to landscape before launch, checks
  that 图层 is hittable, opens the sheet, and records the window frame.

## Result

- iPad: `图层 7 -> 图层 7` after background/foreground; landscape frame
  `1376×1032`, sheet opens.
- iPhone SE: `图层 7 -> 图层 7`; landscape frame `667×375`.
- The first iPhone SE landscape run failed: 收起 was at y = −4 because the
  panel's fixed 190-point list plus details exceeded the 375-point sheet
  (P-115). `LayersPanel` now reads the proposed height with `GeometryReader`
  and uses a 96-point list below 500 points. The rerun passes.

## Evidence

- `/tmp/pc-lifecycle.log` (iPad), `/tmp/pc-lifecycle-se.log` (first phone
  run, P-115), `/tmp/pc-rotation-se2.log` (fixed phone run).
- Both flows are in the headless suite: flows 22–23.

## Not done

- Drawable/surface leak over many rotations and background cycles is not
  measured; the functional check only proves the session and layout survive.
- Android lifecycle (activity recreation, surface loss) is unchanged by this
  pass.
