# S7 — Android USB host camera control

Status: DONE — PTP control, settings, live view and still capture pass on the Xiaomi Pad
Owner: Codex
Timebox: 2026-12-04
Gate: S6 camera transport (Android USB leg)

## Question

Can an Android phone or tablet drive the Sony ZV-E10 as a USB host, through the
same PTP/Sony sequence that passes on macOS and iOS?

## Hypothesis

- Android's `UsbManager` + `UsbDeviceConnection` can claim the camera's PTP
  interface and run bulk transactions; no third-party library is needed.
- The Sony semantics are already proven three ways (macOS IOKit diagnostics,
  macOS ImageCaptureCore, iOS ImageCaptureCore, and PTP/IP over Wi-Fi), so only
  the host transport is new.
- The risky parts are USB permission, the interface/endpoint choice, and the
  first bulk read (a full packet arrives even when 12 header bytes were asked
  for — P-070).

## Method

Code in `mobile/spike/android/app/src/main/kotlin/dev/photocraft/mobile/camera/`:

- `PtpUsb.kt` — USB host link: interface choice (class 6/1 preferred), bulk
  pair, 12-byte PTP containers, one transaction in flight, container-length
  reads, data phase in both directions.
- `SonyPtp.kt` — command builders and parsers: device info, `0x9209`
  descriptor scan, JPEG locate.
- `SonyUsbSession.kt` — the sequence: `GetDeviceInfo` → SDIO 1/2 →
  `GetDeviceInfo` → `ExtendedDeviceInfo 0x9202 [0x12C,1]` → SDIO 3 →
  live-view quality `0xD26A=2` → store `0xD222=0x11` → `0x9209` →
  write/read-back → `GetObjectInfo 0x1008` / `GetObject 0x1009` on
  `0xFFFFC002`, with the Sony warm-up codes kept as wait states.
- `CameraUsbProbeActivity.kt` — permission, run, log to Logcat tag `PCUsbProbe`
  and to `files/camera-usb-probe.log`.

Launch: `adb shell am start -n dev.photocraft.mobile/.camera.CameraUsbProbeActivity`
(`--es action props|live|all`). Build environment that works on this host:

```bash
export ANDROID_HOME=$HOME/Library/Android/sdk
export ANDROID_NDK_HOME=$HOME/Library/Android/sdk/ndk/27.3.13750724
export SWIFT_TOOLCHAIN_BIN=$HOME/Library/Developer/Toolchains/swift-6.4.2-RELEASE.xctoolchain/usr/bin
SKIP_ENGINE_FFI=1 ./gradlew :app:assembleDebug -PandroidAbis=arm64-v8a
```

## Result

Control and settings pass on the Xiaomi Pad (2410CRP4CC, Android 15), run over
adb TLS:

```text
23:10:00 ← OpenSession        0x2001
23:10:00 ← GetDeviceInfo      0x2001, 303 bytes
23:10:00 ← SDIO 1 / SDIO 2    0x2001
23:10:00 ← ExtendedDeviceInfo 0x2001, 254 bytes
23:10:00 ← SDIO 3             0x2001
23:10:00 device: Sony Corporation ZV-E10 firmware 2.00
23:10:00 operations: 32; 0x9205, 0x9209, 0x1009, 0x9207 all present
```

`0xD26A` (live-view quality) 2 → 1 → 2 and the ISO/EV writes were confirmed by
polled `0x9209` read-back, the same result as macOS.

Live view reached a frame but failed on the read side:

```text
23:10:00 ← GetObjectInfo(live view) 0x2009, 0 bytes
23:10:00 ← GetObject(live view) #1  0x200f, 16 bytes
...                                  #2–#6 the same
23:10:02 probe failed: IOException: bulk read failed (-1) at 512 of 112896
```

The 112,896-byte data container is the first live-view frame. After about a
second of `0x2009 InvalidObjectHandle` / `0x200F DataErrorAccessDenied` the body
starts publishing frames; libgphoto2 records the same warm-up for the ZV-1 and
polls that pair 50 times. The failure after the header is Android, not Sony:
usbfs refuses one bulk URB larger than 16 KB (`MAX_USBFS_BUFFER_SIZE`) and
`bulkTransfer` reports the refusal as -1. Every earlier PTP answer was below
4 KB, which is why control and properties passed and only live view exposed it.

The transport now reads and writes every data phase in 16 KB windows, the
session writes `0xD26A=2` and `0xD222=0x11` before the first read, and the frame
comes from `0x1009` with its offset/length header parsed. `:usbprobe:assembleDebug`
passes and the APK is installed on the pad.

With the body attached again the same run passes in 2.0 s:

```text
23:25:59 ← LiveView quality 0xD26A=2        0x2001
23:25:59 ← Store 0xD222=0x11                0x2001
23:25:59 ← GetObjectInfo(live view) #1–#29  0x2009   (2.0 s warm-up)
23:26:00 ← GetObjectInfo(live view) #30     0x2001, 82 bytes
23:26:00 ← GetObject(live view) #30         0x200f, 16 bytes
23:26:00 ← GetObjectInfo(live view) #31     0x2001, 82 bytes
23:26:00   reading 103680 bytes in 7 chunks
23:26:00 ← GetObject(live view) #31         0x2001, 103668 bytes
23:26:00 live view: JPEG 102039 bytes, 1024×576
```

The saved `files/liveview.jpg` pulls to the Mac as 102,039 bytes, 1024×576.
A second `action all` run repeats it after the property round-trip: 93
descriptors / 3240 bytes from `0x9209`, live-view quality 2→1→2 confirmed by
read-back on the pad, then a 104,052-byte answer and a 102,450-byte JPEG at
1024×576 in 2.0 s. No shutter press.

## Still capture

With the shutter authorised, `action capture` takes a photo and fetches it. The
body refuses `0x100E InitiateCapture` (`0x100E=false` in the operation list, and
the request stalls the bulk pipe), so the shutter is the ControlDevice path only:
`0xD2C1` half press, `0xD2C2` full press, both with data `[2,0]`, released with
`[1,0]`, after libgphoto2's three-second wake-up.

```text
19:18:27 capture: polling for 3 s while the body wakes up
19:18:28 capture: 0xD215 = 1                    (body reports a shot is coming)
19:18:29 ← GetObjectInfo 0xFFFFC001             0x2001, 82 bytes
19:18:29 capture: RAM object DSC02868.JPG, 4060412 bytes, format 0x3801
19:18:29   reading 4060424 bytes in 248 chunks
19:18:30 ← GetObject 0xFFFFC001                 0x2001, 4060412 bytes
19:18:30 capture: saved .../capture/DSC02868.JPG (4060412 bytes, 6000×3376)
19:18:30 probe complete in 10549 ms
```

The pulled file is a complete JPEG (`FF D8 … FF D9`) at 6000×3376, the same
4,060,412 bytes the PTP answer reported. A second press repeats it with
`DSC02869.JPG` (4,155,865 bytes, same size, 10.5 s including the 3 s wait), so
the RAM clean-up and the wait on `0xD215` hold across runs.

`0xD215` reads 0 when RAM is empty, 1 while the body is writing, and `0x8001`
when the object is ready; the object is `0xFFFFC001`, never `0xFFFFC003`
(that handle answers `0x2009` on this session). Setting `0xD269=2` first makes
the RAM object a JPEG instead of the 24.9 MB ARW that RAW+JPEG produces.

## Decision

Pass. Android USB host now drives the ZV-E10 through the same session, property,
live-view and still-capture path as macOS: control and settings verified by
read-back, live view 1024×576 in 2.0 s including the warm-up, and a shutter
press that delivers a complete 6000×3376 JPEG in 10.5 s.

## Follow-ups

- P-079: 16 KB usbfs limit; every photo/RAW download uses the same chunked
  helper (rule 37).
- P-080: `0x2009`/`0x200F` are warm-up states; `0x9203` is not live view.
- P-081: `GetStorageIDs` is not needed and answers `0x2013` on this session.
- P-082: the shutter travels over `0x9207 ControlDevice`, and a host that dies
  mid-press leaves the body holding the button.
- P-083: `0x100E` is unsupported here; `0xD215` → `0xFFFFC001` is the shot.
- P-084: a 24 MP ARW is a 25 MB container; the container cap must allow it.
- P-085: the MIUI install gate and the restored activity intent both need the
  file-based action (P-077, P-085).
- Next: mode/settings panel, then the same shutter sequence on the iPhone USB
  leg.
