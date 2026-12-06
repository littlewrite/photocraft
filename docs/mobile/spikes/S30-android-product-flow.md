# S30 — Android product flow

Status: DONE (Android emulator; real camera transports separate).

## Question

Can the Android host carry a real project from the system file picker through
editing, AI and camera capture to the system gallery, rather than only passing
individual FFI probes?

## Shape

The flow uses only product controls on the emulator:

1. `打开` → Android DocumentsUI → `studio.pcraft`.
2. `打开` → the same picker → the 20 MP `DSC02782.jpg` portrait.
3. `AI` → `人脸`, `姿态`, `躯干` (bundled ML Kit models).
4. `相机` → simulated body → shutter → `导入到画布`.
5. `图层` confirms the captured Smart Object is a second layer.
6. `导出` publishes the full 3376×6000 document through MediaStore.

The portrait is a local test fixture from Downloads. It is not part of the
repository.

## Evidence

- `studio.pcraft`: `open pcraft ok 1600x1200 name="Studio" in 19 ms`; first
  present 218 ms; the layers sheet reports `图层 7` and seven named rows.
- Portrait: `import ok 3376x6000 ... in 117 ms`; full present 837 ms. The
  header now reports `3376×6000` immediately, before any panel is opened.
- ML Kit: face completed with 1 region and the row says `人脸 100%`; pose
  completed with 1 region and 15 points (`人物 99%`, `15 个姿态关键点`);
  torso completed with 1 region (`躯干 100%`). The bundled models load from
  the APK (`Selected local version`), with no Play Services download.
- Camera page shows `ZV-E10 模拟`, Live View, `1/250 f/4 ISO 1600`, the
  circular parameter dial, timer row and shutter. The simulated capture wrote
  `capture-1796433299718.jpg` (6.1 KB), reported `已保存 1 张`, then
  `file.placeEmbedded` created layer 8 and the page reported
  `已导入到画布 · simulated-capture.jpg`.
- After returning to the editor, `图层` reports two layers: the captured
  `Smart Object` above `Background`.
- Export published MediaStore row `_id=212`:
  `export-1796433336897.jpg`, `3376×6000`, `Pictures/PhotoCraft/`; the product
  status was `已导出到相册 · 3711 KB`.

## Pitfall

P-116: the header kept the previous project's `1600×1200` after importing the
portrait. `CanvasController` now publishes the size and refreshes it from the
engine in `presentDocument`; the import path no longer depends on opening the
layers panel to update the header.

## Not done

- This is an emulator run with the simulated camera. Sony Wi-Fi/USB hardware
  evidence remains in S7/S23/S24/S25.
- There is no Android instrumented UI suite yet; this flow was driven through
  the product UI with `adb` and `uiautomator`.
- 45 MP export and long-session memory remain open measurements.
