# S22 — Rust tether skeleton: PTP/IP session and replay tests

Status: DONE (skeleton; real-body replay and host adapters remain separate)
Owner: mobile spike
Timebox: 2026-12-05
Gate: G4 / S4-07

## Question

Can the PTP/IP work that S6-04 proved in Python and Swift become one Rust
session that iOS, Android and macOS share, with no platform camera API inside
it — and can its packet order be tested without a camera on the desk?

## Hypothesis

The protocol is the portable part. A `Link` that reads and writes whole PTP/IP
packets is enough for the core; the platform supplies TCP next, and a USB fd or
Network.framework channel later. A line-oriented transcript of client and camera
packets gives the session a regression test that names the exact byte that
changed, instead of a mock that re-implements the protocol.

## Method

New crate `mobile/spike/tether` (std only, no platform dependencies):

- `ptpip` — packet kinds, all six initiator formats, the init handshake with a
  fresh control connection per format, the event channel, the transaction loop,
  and Sony's data framing. `TcpLink` keeps partial bytes in a buffer and returns
  whole packets only (P-065).
- `ptp` — DeviceInfo, ExtendedDeviceInfo, property descriptors with forms 0/1/2,
  the `0xFFFFC003` captured-image package, and live-view JPEG extraction.
- `sony` — SDIO phases 1–3 with the `0x2003` OpenSession fallback, `0x9204` /
  `0x9205` property reads and writes, `0x9207` S1/S2 press and release, live
  view on `0xFFFFC002`, and the newest host image on `0xFFFFC003`.
- `transcript` — `pc-ptpip-replay 1` text format, a strict replay link that
  compares every client packet, and a recording link that can wrap a live
  session.

The handshake replay is written byte by byte from the sequence S6-04 measured:
init `standard` → ack → GetDeviceInfo → SDIO 1 (`0x2003`) → OpenSession →
SDIO 1 → SDIO 2 → GetDeviceInfo → GetExtendedDeviceInfo → SDIO 3.

## Result

```text
cargo test --manifest-path mobile/spike/tether/Cargo.toml
13 passed; 0 failed

cargo clippy --manifest-path mobile/spike/tether/Cargo.toml --all-targets -- -D warnings
Finished (no warnings)

cargo check --manifest-path mobile/spike/tether/Cargo.toml --target aarch64-apple-ios
cargo check --manifest-path mobile/spike/tether/Cargo.toml --target aarch64-linux-android
Finished (both)
```

The thirteen tests:

| Test | Proves |
|---|---|
| `init_payload_carries_guid_name_and_version` | GUID, UTF-16 name and version bytes |
| `recorded_handshake_replays_exactly` | The full handshake, including the `0x2003` fallback; the transcript is consumed exactly |
| `init_falls_back_after_a_refusal` | A refused `standard` init opens a fresh connection and succeeds with `noVersion` |
| `property_descriptors_parse_current_values_and_forms` | UINT16/UINT32 values, enum form 2 and read-only detection |
| `device_info_and_extended_info_parse` | `Sony Corporation ZV-E10 2.00` and the property/control code lists |
| `captured_image_package_names_the_file` | `0xFFFFC003` file offset/length, `DSC02782.JPG`, format `0x3801` |
| `live_view_jpeg_is_trimmed_to_the_end_marker` | Offset/length extraction and the `FF D9` trim |
| `event_payload_is_code_transaction_and_parameters` | `0xC20C` focus event parsing |
| `transcript_text_round_trips` | The replay file format |
| `tcp_link_keeps_packet_boundaries_across_short_reads` | A header split from its body, then two frames in one write, all return as three whole packets |
| `sony_framed_write_and_focus_follow_the_probe` | After a Sony data read, a property write goes whole in EndData; S1 press/release use `0x9207` |
| `capture_presses_s1_then_s2_and_releases_both` | Capture wakes with S1, fires S2, then releases S2 and S1 in that order |
| `live_view_handle_is_the_sony_object` | The handles and opcodes the page depends on |

## Decision

Pass for the skeleton. The portable protocol layer now exists in Rust, and its
session order is pinned by a replay that a real capture can replace without
changing the test shape.

This does not claim that the mobile product page is driving a real body yet.
Still separate:

- Wire `TcpLinkFactory` into the FFI camera backend, behind the existing
  `camera.*` commands, and replay one real recorded transcript through it.
- Add the host adapters the platform docs require: Network.framework/BSD on
  Apple, `java.net`/NDK on Android, and an fd-based link for USB.
- Map property descriptors to the page's normalized values (the dial currently
  uses the simulated snapshot).
- Present live-view frames on the surface instead of the stand-in gradient.

## Follow-ups

- Record one ZV-E10 session with `RecordingLink` when the body is connected;
  commit the transcript as a fixture if it contains no private data.
- Keep the event channel drained on a worker; the page must never block on
  `read_event`.
- Read back every property write and poll (P-066); the session's `set` only
  proves the body accepted the command.
- A real touch-AF coordinate is still not available: Sony exposes AF start, not
  a live-view coordinate.
