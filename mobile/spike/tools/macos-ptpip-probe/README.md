# macOS PTP/IP probe

Connects to a Sony body in Wi-Fi **PC Remote** mode over TCP 15740 and proves
the whole path the Rust engine has to own on both iOS and Android:

1. PTP/IP init handshake (six init formats tried, standard first) and the event
   channel
2. GetDeviceInfo, then Sony's three-phase SDIO handshake (`0x9201`), with
   `GetExtendedDeviceInfo` between phases 2 and 3
3. Every device property (`0x9209`), printing battery, aperture, focal length,
   shutter, ISO, exposure compensation, white balance, focus mode, shooting
   mode, live view quality, file format and the last captured handle
4. Live view: `GetObject` on `0xFFFFC002`, JPEG extracted by its offset/length
   header, frames per second reported
5. Optional shutter: S1 half press, S2 full press, then both releases

The shutter is only pressed with `--capture`.

```bash
python3 ptpip_probe.py --host 192.168.31.32                    # handshake, properties, 5 s live view
python3 ptpip_probe.py --host 192.168.31.32 --live-view 0      # no live view
python3 ptpip_probe.py --host 192.168.31.32 --live-view 10 --save-dir /tmp/lv
python3 ptpip_probe.py --host 192.168.31.32 --capture           # one test shot
```

`~/.photocraft-ptpip-guid` keeps the client GUID stable: a body remembers one
client per GUID, and a random GUID per run leaves stale records behind.

The body answers `init refused (0x00000001)` while it still holds a pairing for
another client. Reopen the camera's PC Remote pairing screen (or wait for the
body to drop the old connection) and retry.

Reference implementation: `Compositor/IO/PtpIpTransport.swift` and
`Compositor/IO/SonyRemoteControl.swift` — read-only, the mobile work stays in
`photocraft`.

Measured on the ZV-E10 (firmware 2.00) on 2026-12-04: init `standard` with a
stable GUID, 95 properties, `0xD218` battery 94 %, `0x5007` aperture, `0xD20D`
shutter, `0xD21E` ISO written 400→800 and read back after five polls, live view
1024×576 at 6–9 fps (~150 KB per frame), and an S1 half press answered `0x2001`
with `0xC20C` focus events.
