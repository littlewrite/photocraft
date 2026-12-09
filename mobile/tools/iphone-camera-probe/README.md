# iPhone camera probe

Throwaway host app for the S6-04 camera transport check. It drives a Sony body
through ImageCaptureCore's PTP channel and reports:

1. Control authorization, then GetDeviceInfo and the Sony handshake exactly as
   the Mac probe runs it: `0x1001`, SDIO 1 (`0x9201`), SDIO 2, `0x1001`,
   `0x9202 [0x12C,1]`, SDIO 3, `0xD26A=2`, `0xD222=0x11`
2. The whole property packet (`0x9209`, ~95 descriptors) with the values the
   camera page's dial needs. `0x9204` is not answered on this channel
3. Six seconds of live view (`0x1009` on handle `0xFFFFC002`), with frames/s,
   bytes and decoded size
4. Optional capture: release both buttons, poll properties for three seconds,
   S1 half press, poll `0xD213` for focus, S2 full press, release, then fetch
   the shot from the host package `0xFFFFC003` named by event `0xC202`
5. Optional ISO write with read-back and restore (`PC_PROBE_ACTION=write`)

The probe never presses the shutter unless started with
`PC_PROBE_ACTION=capture` or the **Shutter** button is tapped.

`Info.plist` must carry `NSCameraUsageDescription`: without it the control
authorization request is denied without an alert. A denied install only clears
when the app is uninstalled (one-time TCC record).

Generate the Xcode project and build for a device:

```bash
gem install xcodeproj   # once
ruby make_project.rb
xcodebuild -project CameraProbe.xcodeproj -scheme CameraProbe \
  -configuration Debug -destination 'generic/platform=iOS' \
  -derivedDataPath build build
```

Install and run over the network with CoreDevice:

```bash
xcrun devicectl device install app --device <udid> \
  build/Build/Products/Debug-iphoneos/CameraProbe.app
xcrun devicectl device process launch --console --device <udid> \
  -e '{"PC_PROBE_ACTION":"props"}' dev.photocraft.cameraprobe
```

The protocol reference is `Compositor/IO/SonyRemoteControl.swift` and
`Compositor/IO/Drivers/SonyCameraDriver.swift`; those are read-only references,
not where the mobile work happens.

## Wi-Fi mode (PTP/IP, no Mac)

`WifiProbe.swift` adds a second probe that speaks PTP/IP over a TCP socket to
the body's `15740`, so the phone drives the camera on its own Wi-Fi. It runs the
same sequence as `../macos-ptpip-probe`: init handshake, event channel,
OpenSession, Sony SDIO 1–3, all properties, then five seconds of live view.

```bash
ruby make_project.rb
xcodebuild -project CameraProbe.xcodeproj -scheme CameraProbe \
  -configuration Debug -destination 'generic/platform=iOS' \
  -derivedDataPath build build

xcrun devicectl device install app --device <udid> \
  build/Build/Products/Debug-iphoneos/CameraProbe.app
xcrun devicectl device process launch --device <udid> \
  -e '{"PC_PROBE_MODE":"wifi","PC_PROBE_HOST":"192.168.31.32","PC_PROBE_ACTION":"props"}' \
  dev.photocraft.cameraprobe
```

Leave out `PC_PROBE_ACTION=props` to also pull live view. The log is written to
`Documents/wifi-probe.log` inside the app container:

```bash
xcrun devicectl device copy from --device <udid> --domain-type appDataContainer \
  --domain-identifier dev.photocraft.cameraprobe \
  --source Documents/wifi-probe.log --destination /tmp/wifi-probe.log
```

The phone must be on the camera's network and Local Network access must be
granted; without it `connect` fails with errno 65 (EHOSTUNREACH), which reads
like routing but is the permission (P-067).

`NSLocalNetworkUsageDescription` does not request anything by itself. Per
[TN3179](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy)
the system shows the alert on the first foreground local-network operation, and
denies that operation while it waits. The probe therefore does two things
before its first socket: a UDP `connect` to the body (no packet is sent) and an
`NWBrowser` for `_ptp._tcp`. In this test the browse is what reliably raised the
alert; a bare TCP `connect` never did. The browser is cancelled at `.ready`, so
its cost is one mDNS query, not a continuous scan. A refused grant is not asked
again — reinstall the app or reset the permission before retrying.
