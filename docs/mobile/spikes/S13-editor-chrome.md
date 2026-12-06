# S13 — Editor chrome (M7-05 first pass)

Status: DONE. Both hosts have the full product chrome; open and save reach
real platform file pickers on each.

## Shape

`mobile/spike/Sources/PhotoCraftMobileSpike/EditorChrome.swift`, compiled into
both hosts:

- `EditorTopBar`: PhotoCraft, document size, 撤销 / 重做.
- `EditorToolBar`: 图层 · 移动 · 裁切 · 文字 · 调整 · AI · 相机; 移动 and 裁切
  show their mode. The bar scrolls on a phone.

Hosts:

- iOS: top bar replaces the spike title; the old New/45MP/Open/Fixture and
  Fit/2×/½× rows moved behind a 调试 disclosure. 打开… / 保存 stay in the
  product row; crop shows 应用裁切 / 取消 while drawing.
- Android: 打开 / 保存 in the product row call `pc_ui_bridge_request("open")`
  and `("save")`, which `PhotoCraftActivity.uiRequest` turns into the SAF Open
  and CreateDocument pickers. The SwiftUI debug rows moved behind a 调试
  disclosure; the Compose overlay (Crash Rust / Crash Swift / Panic Rust /
  Pick .pcraft / Studio project / Save .pcraft / SaveTest) only appears with
  the `pcDebug` intent extra. Scripted runs add `-e pcDebug true`.

## Evidence

OCR of the running app:

- iPad simulator: `PhotoCraft · 撤销 重做 … 图层 移动 裁切 文字 调整 AI 相机 · 调试`
- iPhone SE: same bar; 相机 scrolls off the right edge as intended.
- Android emulator (no extras): `PhotoCraft · 撤销 重做 · 图层 移动 裁切 文字
  调整 AI 相机`; no crash or fixture buttons.
- Android with `--ez pcDebug true`: `Crash Rust`, `Crash Swift`, `Studio`,
  `SaveTest` are back.

Screenshots: `assets/S13-chrome-ipad.png`, `assets/S13-chrome-phone.png`,
`assets/S13-chrome-android.png`.

## Open

- The document size is blank until the first `refreshLayers`; opening a file
  should refresh it.
- Fit/2×/½×/Pan are still the harness's zoom buttons until pinch lands.
