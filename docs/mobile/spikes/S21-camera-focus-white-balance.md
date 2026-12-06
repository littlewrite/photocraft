# S21 — Camera focus and white balance from the shared page

Status: DONE (simulated body; real transport wiring remains separate)
Owner: mobile spike
Timebox: 2026-12-05
Gate: G7 mobile product shell (M7-07)

## Question

Can the shared camera page expose the two controls that were still marked
待接 — tap-to-focus and white balance — without creating a second camera model
or a platform-specific settings screen?

## Hypothesis

The existing `camera.*` command family is the right seam. Focus is a command
because it is an action; white balance is another `camera.set` field because it
is a persistent setting. The snapshot carries the confirmed values, so both
hosts can show what the body reports rather than what a control last sent.

## Method

- Rust contract: `camera.focus` requires a connection, marks the simulated body
  focused and emits `camera.focused`. `camera.set` gains `wb` (normalized
  0..1), mapped to `AWB / 日光 / 阴天 / 白炽灯 / 荧光 / 5600K` in the snapshot.
  The snapshot now carries `focus`, `wb`, and `values.wb`.
- Shared UI: tapping the preview calls the `focus` closure and moves the AF
  reticle. The settings block shows the confirmed focus state and cycles white
  balance through `camera.set`. The block opens directly below the preview.
- Hosts: iOS and Android pass the same `camera.focus` / `camera.set` calls
  through the C ABI; the panel owns no transport.
- Tests: Rust camera tests cover focus, white balance, bad params and event
  delivery. XCUITest drives `camera.preview`, `camera.menu` and
  `camera.whiteBalance` on both fixed simulators. Android was driven through
  `adb` / UIAutomator on `emulator-5554`.

## Result

Rust: `cargo test --manifest-path mobile/spike/ffi/Cargo.toml --lib camera_`
→ 6 passed. The focus path returns `AF-S 已合焦`; `wb = 0.4` returns `阴天`.

iOS XCUITest:

- `focus status: 对焦 · camera.focus`
- `white balance: 白平衡 AWB -> 白平衡 日光`
- Full suite: `Executed 17 tests, with 0 failures` and `TEST SUCCEEDED` on the
  iPad Pro 13-inch and iPhone SE 3rd generation.

Android emulator, real UIAutomator nodes:

- `拍摄菜单` and `拍摄设置` are distinct controls; the preview reports
  `对焦 · camera.focus` after a tap.
- Opening the menu shows `白平衡 AWB`; tapping it changes the confirmed row to
  `白平衡 日光`, and the focus row reads `轻点预览 · AF-S 已合焦`.
- Screenshot: `spikes/assets/S21-camera-settings-android.png`.
- Shared-code build: `BUILD SUCCESSFUL` (`:app:assembleDebug`, arm64-v8a).

## Decision

Pass for the shared UI and command contract. The page now offers focus and
white balance with the same simulated-body evidence as shutter and the radial
dial. This does not claim that the Sony transport is wired into the product
page: the badge still reads 模拟, and real PTP/IP and USB live view remain
separate tasks.

## Follow-ups

- Map `camera.focus` to the real Sony half-press and `camera.set wb` to the
  body's `0x5005` property when the transport moves behind the product page.
- A real touch-AF point is not implied: Sony PTP exposes AF start, not an
  arbitrary live-view coordinate. The reticle is a preview affordance until a
  transport reports coordinate AF.
- Add timer/interval and file-format controls only when their command fields
  have the same read-back semantics.
- Pitfalls: P-106 (ambiguous/unextractable camera accessibility targets) and
  P-107 (compact settings below the shutter were unreachable).
