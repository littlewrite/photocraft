# S11 — PSD import through the mobile FFI (M7-02)

Status: iOS verified on both simulators; Android compiled and wired, device run
pending an unlocked pad.

## What was added

- `pc_engine_import_path(path)` and `pc_engine_import_fd(fd)` in
  `mobile/spike/ffi/src/lib.rs`, reusing `photocraft_io::import_with` — the same
  channel `file.open` uses on the desktop, so PSD/PSB and ordinary photos go
  through one decoder.
- Declarations in `mobile/spike/ffi/include/photocraft_mobile.h`.
- Android: `nativeImportPath` on the activity, `pcAction=import` +
  `pcImportPath=<path>` intent extras, retries until the session answers
  (up to 5 × 1 s), then `layer.list`.
- iOS: `PC_SPIKE_ACTION=import` + `PC_IMPORT_PATH` in the demo app; calls the
  same FFI entry after the surface has created the document.

## Measured

Test file: `~/Downloads/IMG_7738.psd`, 13,988,961 bytes, 1200×1800, 6
top-level layers. (User-owned photo, not committed.)

| Device | Import | First present | Layers |
| --- | --- | --- | --- |
| iPad Pro 13" simulator (iOS 18.5) | 670 ms | 801 ms | 6 top-level |
| iPhone SE 3rd gen simulator | 485 ms | — | 6 top-level |

Screen check: the poster renders full-frame on the iPad canvas and the status
line reads `imported IMG_7738.psd`.

Android pad (Xiaomi Pad, arm64): APK builds with the new symbol, the intent
path logs `engine not created` while the device is locked — the SwiftUI
surface never runs, so no session exists. Retry is bounded; this is the known
startup-order issue (P-088), not a decoder failure. Re-run once the pad is
unlocked, then try the 705 MB PSD.

## Commands

```bash
# iOS simulator
SIMCTL_CHILD_PC_SPIKE_ACTION=import \
SIMCTL_CHILD_PC_IMPORT_PATH=$HOME/Downloads/IMG_7738.psd \
xcrun simctl launch --console <udid> dev.photocraft.iosspike

# Android pad (after unlock)
adb -s <serial> shell am start -n dev.photocraft.mobile/.PhotoCraftActivity \
  -e pcAction import -e pcImportPath /data/local/tmp/IMG_7738.psd
```

## 705 MB PSD (approved import)

`pc_engine_import_path_approved` passes `ImportOptions.psd_high_memory_approved`.
Without it the engine refuses with the 2.88 GB estimate (P-090).

`~/Downloads/wtt 下载/IMG_0827.psd`, 704,705,148 bytes, McDonald's poster:

| Device | Import | First frame | Document | Layers | Peak RSS | Steady RSS |
| --- | --- | --- | --- | --- | --- | --- |
| iPad Pro 13" simulator | 1.46 s warm / 2.28 s cold | 72–91 ms | 4667×10000 | 15 top-level | 1.9 GB | 754 MB |

The poster renders full-frame and the status line reads `imported IMG_0827.psd`.
The file is read whole today; streaming is still S1-17 / M7-06.
