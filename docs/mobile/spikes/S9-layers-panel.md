# S9 — Layers panel v2

Status: DONE (Android emulator + iOS simulator; Xiaomi Pad pending)
Owner: Codex
Timebox: 1 day
Gate: G7 (mobile product shell)

## Question

Can the demo's read-only layer list become a panel a phone user actually edits
with — select, rename, opacity, blend, lock, arrange, undo/redo — through
`layer.*` commands only, with no document state held in SwiftUI?

## Hypothesis

Yes. `layer.setProps`, `layer.renameLayer` and `layer.arrange.*` already exist
on both hosts through the same `pc_engine_execute`. The gap is that
`layer.list` rows do not carry opacity, blend or lock, so a panel would need a
second query (or would show stale controls).

## Method

- `layer.list` rows now include `opacity`, `blend` (stable key) and `locked`
  (`crates/engine-core/src/cmd/layer_list_cmds.rs`); test extended in
  `crates/engine/tests/it/paint_in_layer_list_cmds.rs`.
- New `mobile/spike/Sources/PhotoCraftMobileSpike/LayersPanel.swift` replaces
  the demo's read-only panel: per-row eye, selection, lock and state; a detail
  block with rename field, order buttons, opacity −10/+10, lock toggle and
  blend chips.
- Test hook: `nativeExecute(command, params)` (JNI → `pc_engine_execute`, reply
  to logcat) plus `pcAction layers`, which runs the panel's command set on the
  opened document.
- Devices: Pixel emulator `sdk_gphone16k_arm64` (Android 17/API 37, arm64)
  and the `Compositor iPad Tests` simulator (iOS 18.5). Xiaomi Pad
  2410CRP4CC was busy with another foreground app, so the install prompt was
  dismissed (P-077); the pad run is the next check.
- The panel file is shared: `ios/build.sh` compiles the same
  `LayersPanel.swift`, and both demos parse rows into the same `LayerRow`.

## Result

Command script on `/data/local/tmp/studio.pcraft` (7 layers): every step
returned `ok` — `layer.new.layer` (id 10), `layer.renameLayer` 测试层,
`layer.setProps` opacity 0.4 + multiply, lock on, `layer.arrange.sendBackward`,
`edit.undo`, `edit.redo`, unlock, `layer.list`. The final list row:
`{"id":10,"name":"测试层","blend":"multiply","opacity":0.4000000059604645,"locked":false,...}`.

UI taps on the panel: ＋10 three times → 40 % → 70 %, 滤色 chip → row shows
`锁 70% 滤色 Pixel`, 锁定 → button becomes 解锁, 上移 accepted. OCR of the panel:
`图层 8`, `+ 新建 / 成组 / 复制 / 删除`, `撤销 / 重做 / 收起`, rows
`Scene / Green dot / 测试层 / Yellow bar / Shapes`, `图层名 / 改名`,
`顺序 上移 下移 置顶 置底`, `透明度 -10 70% +10`, `锁定`, blend chips
`正常 正片叠底 滤色 叠加 柔光`.

**iOS simulator:** `PC_SPIKE_ACTION=project` opens Studio and shows the same
panel — OCR `图层 7`, `撤销 重做 收起`, `+新建 成组 复制 删除`, rows with
`◎`, `图层名 / 改名`, `顺序 上移 下移 置顶 置底`, `透明度 -10 100% +10`,
`锁定`, chips `正常 正片叠底 滤色 叠加`. The `layers` action drove
1 → 2 → hide → show → 3 → 2 layers through the shared `layerCommand`.

## Evidence

- logcat `PhotoCraftLayers` + `PhotoCraftText` (2026-12-05 00:48): the full
  script above, replies `0`.
- `spikes/assets/S9-layers-panel.png` (panel opened, 40 % multiply layer).
- `spikes/assets/S9-layers-edit.png` (after taps: 70 %, screen mode, locked).
- `spikes/assets/S9-layers-ios.png` (same panel on the iPad simulator).

## Decision

Pass on the Android emulator and the iOS simulator. The panel is the first real surface of the mobile
product shell; Xiaomi Pad confirmation is M7-01's remaining check.

## Follow-ups

- M7-02 PSD import channel in the mobile FFI.
- M7-03 canvas direct manipulation (move/scale/rotate the active layer).
- M7-04 adjustment sheet for the common photo controls.
