# S41 — History panel, hold-to-compare and project cards

Date: 2026-12-07
Status: IMPLEMENTED — Android emulator verified; iOS wiring compiles and links, device run pending.

## Decision

The v3 prototype's remaining editor-level surfaces were the history list, the
hold-to-compare gesture and project metadata. The engine already owned the
history states (`history.selectState`) and the reduced preview worker, so the
mobile work is a query, a presentation mode and list rendering rather than new
editing behaviour. History jumps and compare neither write the document nor
add an undo step.

## Implemented

- **History rows.** `pc_engine_history` returns the engine's labels (undo and
  current, then the redo steps) and the current index. The shared
  `HistoryPanel.swift` lists past rows, marks the current row and shows the
  redo steps as `可前进`; a row sends `history.selectState` and the canvas
  re-presents the reached state. Undo and redo stay in the panel header and in
  the editor top bar. Android shows the panel over the mounted canvas; iOS
  presents the same panel as a sheet.
- **Hold-to-compare.** The engine composites the document as opened — history
  state 0, or the current document before the first edit — into the navigation
  proxy through the reduced preview worker. Press presents that image framed
  with the compared document's own bounds, so a crop or rotation cannot skew
  the mapping; release requests the live 2048 preview again. Complex documents
  outside the reduced renderer do not enter compare and keep their frame. The
  button sits at the canvas bottom left on both hosts.
- **Project cards.** Saving records width, height, layer count and save time
  beside the path in `library.json`. The Projects list shows a card per project
  with a document cover, the size and layer count, and the save date; earlier
  path-only entries still load and show their file date. Auto-saved names
  (`Project-<uuid>`) display as `项目 · <date>` instead of repeating a bare
  label.
- **Shell copy.** Library, Projects and Camera tabs, headings, import,
  selection and batch entry use the prototype's Chinese copy. The batch panel
  is localized (批量处理, 已选, 应用并生成副本) and its state labels are Chinese.
- **Session batch entry.** Each camera connection collects the files the body
  saved. The camera page shows `本次拍摄 N 张` with `选择`, which hands the
  connection's captures to the shared batch panel; a new connection starts an
  empty list, and the camera page stays a capture surface.

## Verification (Android emulator, host GPU)

- Library tap on the 24 MP JPEG: `import dispatch` 0 ms on the UI thread, the
  engine worker installed the document after about 130 ms, reduced preview
  29 ms, upload 2 ms, present 14 ms.
- History: after open and two transforms the panel showed `Open`,
  `Free Transform`, `Free Transform 当前`, 3 / 3. Tapping `Open` ran
  `history.selectState` in 1 ms, rebuilt the 2048 preview in 35 ms, uploaded in
  6 ms, presented in 7 ms, and the panel moved to 1 / 3 with both transforms
  marked `可前进`.
- Compare: after a 90° rotate, holding `按住看原图` uploaded the opened
  document at revision 0 (37 ms since request) and presented it in 11 ms; the
  held frame is the full unrotated photo. Release uploaded the live revision
  (36 ms) and presented in 7 ms; the rotated edit returned.
- Projects: a save recorded `{width 6000, height 4000, layers 1, savedAt}` and
  the card showed `项目 · 今天 1:14 PM / 1 个图层 · 6000 × 4000`; legacy
  entries showed their file dates.
- Camera session: two simulated captures produced `本次拍摄 2 张`; `选择`
  opened the batch panel with both files selected (`已选 2 / 2`) and
  `应用并生成副本` created one copy per capture with an `打开处理后的副本`
  button each.

Screenshots: [history](assets/S41-history.png),
[jump](assets/S41-history-jump.png), [held compare](assets/S41-compare-holding.png),
[released](assets/S41-compare-released.png), [projects](assets/S41-projects.png),
[library copy](assets/S41-library.png),
[camera session](assets/S41-camera-session.png),
[session batch](assets/S41-session-batch.png).

## Limits

- Compare needs the reduced renderer: brightness/contrast adjustments, raster
  layers, cached text and imported photos qualify; documents with masks,
  groups, effects or geometry-dependent layers do not compare yet and keep the
  current frame.
- History rows show the engine's step names, which are not yet translated by
  the mobile shell.
- Project covers are a document placeholder; the list does not render a
  project thumbnail yet.
- The session entry counts the files this connection saved; it does not yet
  show thumbnail rows or per-file metadata, and the camera page is not the
  tether review layout of the prototype.
- The iOS host compiles and links the same C ABI and panels; its device run is
  still to do.
