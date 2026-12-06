# S37 — Adaptive mobile editor workspace

Date: 2026-12-06
Status: IMPLEMENTED — editor integration; real foldable hardware acceptance open.

## Product decision

Use responsive layout with explicit content-fit rules. The v3 phone and pad
screens describe arrangements rather than device-specific implementations.
Current usable workspace bounds choose the arrangement after system insets,
application chrome and physical hinge avoidance. No device name or orientation
chooses a Swift workspace branch.

This slice integrates layers, adjustment and transform panels into the existing
native editor. It does not finish the full v3 gallery/camera/history product shell.

## Implementation

`WorkspaceLayout.swift` is a pure shared Swift value type:

| Available workspace | Arrangement |
|---|---|
| Width ≥ 832 and height ≥ 320 logical points | Trailing inspector: 340 points, 12-point gap, canvas width ≥ 480 |
| Otherwise height ≥ 400 | Bottom inspector: half the height, capped at 360; 12-point gap |
| Smaller height | Inspector covers the canvas; canvas remains mounted with interaction/accessibility disabled |
| No inspector | Canvas uses the whole workspace |

`AdaptiveWorkspace` keeps native canvas and inspector identity stable while
changing their frames and offsets. Hosts erase the selected panel to `AnyView`
at one boundary to avoid deeply nested SwiftUI types. Transform parameter state
survives geometry changes. Existing iOS/Android surface resize paths keep the
document and GPU device; a failed surface resize retains the existing reattach
fallback. No Rust command or ABI changes are required.

Layers and transform controls scroll within constrained panels; quick actions
and file actions scroll horizontally. Close actions stay outside scrolling
content. Opening an inspector ends pending crop/move tools without applying
them, so a newly resized viewport cannot reuse that crop rectangle.

The iOS plist no longer requires fullscreen and declares all iPad orientations,
allowing the system to offer split view. Android explicitly allows activity
resizing. `FoldSafeHost` observes AndroidX WindowManager separating folds and
fully occluding hinges, adjusts window coordinates to the host, and measures the
existing Swift host inside the largest unobstructed region. It handles vertical
book folds, horizontal tabletop folds and zero-thickness separating folds.

This is a conservative single-pane fallback. Canvas and inspector are not yet
placed on opposite sides of a hinge.

## Verification

- Pure layout model executable passed the threshold checks, invalid-size
  handling and resize sweep (width 280–1600, height 180–1200).
- iOS simulator app build passed; Android arm64 debug APK and all five
  `SafeWindowRegionTest` cases passed.
- Fixed iPad: **10/10 UI tests passed** — narrow/wide host breakpoint, transform
  draft preservation, rotation, crop cancellation on inspector open, crop/apply/
  undo, editor chrome, layer edit/duplicate/reorder/delete, transform rotate/
  scale and general batch copy flow.
- Fixed iPhone SE: **10/10 same UI tests passed**.
- A separate focused iPad crop-to-inspector transition regression passed **1/1**.
- `git diff --check` and iOS `Info.plist` lint passed.
- Android hardware was unavailable; these results do not verify fold/unfold,
  actual hinge posture or rotation on a physical Android tablet.

![Adaptive transform inspector beside the canvas on iPad](assets/S37-ipad-transform.png)

![Adaptive transform inspector below the canvas on iPhone SE](assets/S37-phone-transform.png)

The layout UI fixture constrains the actual editor host to a narrow width, then
expands it on the fixed iPad. It tests real SwiftUI geometry and hit targets; it
does not drive the system split-view divider. The fixture is enabled only by the
test launch environment and is not part of the normal product interface.

## Limits and next work

- Real Android rotation, fold/unfold, posture changes, external keyboard and
  split-screen behavior still need hardware acceptance. No connected Android
  device is available for this slice; build/unit evidence is not hardware proof.
- Rotation/pinch frame time and the original Android interaction stalls remain
  unmeasured by these functional tests. This record claims no performance fix.
- Transform drafts and the open document survive tested geometry changes.
  In-progress crop and AI overlays still store viewport coordinates; rotation
  remapping for those overlays is open. Opening an inspector safely ends crop
  and move tools; that does not provide universal transient-tool restoration.
- Activity/process recreation restoration is separate. Common Android window
  configuration changes use the existing activity's config-change handling.
- Full gallery/project navigation, camera capture-results/list selection,
  history jump/press-to-compare, batch preview and accurate batch white balance
  remain product work in the v3 rollout. This change does not mark them done.

P-129 records the offscreen-inspector defect found by native tests: an offset
child does not enlarge its ZStack. The outer full-size frame must explicitly
align top-leading. Bounds assertions and tappable controls guard this failure.

## Code

- Shared layout: `mobile/spike/Sources/PhotoCraftMobileSpike/WorkspaceLayout.swift`
  and `AdaptiveWorkspace.swift`.
- Hosts: `mobile/spike/ios/Sources/PhotoCraftIOSDemo.swift` and shared
  `PhotoCraftDemo.swift`.
- Android region adapter: `FoldSafeHost.kt`, `SafeWindowRegion.kt` and
  `SafeWindowRegionTest.kt` under the Android app.
- Checks: `mobile/spike/tools/workspace-layout-tests.swift` and adaptive/tool
  flows in `mobile/spike/tools/ios-ui-test/Tests/PhotoCraftUITests.swift`.

Desktop UI and engine behavior are unchanged by this slice. Existing unrelated
staged and unstaged work is preserved; this task does not stage or commit.
