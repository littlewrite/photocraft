# Mobile engine contract

**Status:** v1 in progress — the header and version query exist; the event and
platform-service lists are still open (S4-02, S4-03).
**Header:** `mobile/spike/ffi/include/photocraft_mobile.h`
**Owner:** mobile engine (Rust), consumed by the iOS, Android and later HarmonyOS apps.

## Why a C ABI at all

SwiftUI is the UI on all three platforms, but none of the three toolchains can
consume Rust types. The engine therefore exposes one C surface: UTF-8 JSON in,
UTF-8 JSON out, plus a handful of pointer/length calls for pixels and surfaces.
The iOS app, the Android app (Kotlin surface, SwiftUI shell) and HarmonyOS all
call the same functions, so a command added once works everywhere.

## Versioning

`pc_engine_abi_version()` answers `PC_ENGINE_ABI_VERSION` (currently `2`).

- Adding a command, an event name or a JSON field is **not** a version bump;
  clients ignore fields they do not know.
- Removing or renaming a command, changing a parameter's meaning, or changing
  the shape of an existing field **is** a bump.
- A bump updates this file, the header and the plan row in the same change.

## Rules the ABI itself enforces

1. **Strings.** Every `char *` answer is owned by the engine and released with
   `pc_engine_string_free`. A NULL answer means allocation failed.
2. **Errors.** A command that cannot run answers `{"ok":false,"error":"…"}` with
   the same envelope as success; callers must read `ok`, never the transport.
3. **Threads.** `pc_engine_execute`, document and surface calls run on the UI
   thread. `pc_engine_present`, `pc_ai_job_*` and the `pc_camera_*` calls may
   run off it; the engine serialises them against the session.
4. **No Rust types cross the boundary.** No `Session`, `Document`, `Layer` or
   `Job` pointer is ever handed to Swift, Kotlin or ArkTS.
5. **The UI holds no document state.** Selection, panels and dialogs read the
   JSON the engine returns; every mutation is a command.

## Command envelope

```json
{"ok":true, "…command-specific fields…"}
{"ok":false,"error":"image.crop: no active layer"}
```

Command ids are dotted and stable (`image.crop`, `layer.list`, `type.create`,
`camera.set`). Unknown ids answer `{"ok":false,"error":"unknown command <id>"}`.

## Events

`pc_engine_poll_event()` returns the next queued event or NULL when the queue is
empty. The queue keeps the newest 16 and coalesces consecutive `camera.status`
snapshots so a slow reader never sees a backlog of stale states.

| Event | Fields | Meaning |
|---|---|---|
| `camera.status` | the camera state snapshot | connection and property change |
| `camera.focused` | the camera state snapshot | a focus request completed |
| `camera.captured` | the camera state snapshot plus the saved file | the shutter sequence completed; with a `path` the Wi-Fi body's object was fetched and written before this event |
| `camera.error` | the camera state snapshot plus `error` | a Wi-Fi connect, write, focus or capture failed; the last known body fields are kept |

The camera snapshot carries confirmed values, not the last request: `shutter`,
`aperture`, `iso`, `ev`, `wb`, `focus`, the normalized `values` used by the
dial and white-balance cycler, and `shots`. It also names the body and whether
the reply came from the simulator: `simulated`, `model`, `manufacturer`,
`serial` and `propertyCount`. `pending` is true while the worker is connecting;
`error` carries the user-facing failure sentence (empty on success). A capture
that saved a file also carries `file` (the absolute path), `name` (the body's
object name) and `bytes`. Those three are present only after the file was
written; a shutter that could not fetch its object still counts in `shots` and
reports `camera.error` instead.
`live` is true while the body is streaming live-view frames. `camera.liveView
{"on":bool}` starts or stops that stream; the worker fetches `0xFFFFC002` at up
to 10 fps and keeps only the newest JPEG, which the UI copies with
`pc_camera_live_frame(out, capacity)` (returns the byte count, `-(required)` for
a sizing query, 0 when no frame is ready). Frames never enter the event queue
(S26). A Wi-Fi body is not auto-started: the page asks once per connection.

`camera.set` accepts `shutter`, `aperture`, `iso`, `ev` and `wb`;
`camera.focus` is a discrete action, so it is its own command rather than a
property write (S21).

`camera.open {}` selects the deterministic simulated body. A real Wi-Fi body is
explicit:

```json
{"mode":"wifi","host":"192.168.31.50","port":15740,"timeoutMs":3000}
```

`name` is optional, and `guid` is an optional 32-hex initiator id; the default
is fixed because a body remembers the initiator (P-068). A Wi-Fi open queues
the connection to the camera worker and replies immediately with
`pending:true`; `camera.status` or `camera.error` follows as an event. The same
rule applies to Wi-Fi `set`/`focus`/`capture`: the command queues, the reply is
the current snapshot, and the confirmed value arrives as an event (S24).
`camera.capture` accepts an optional `path`; the worker presses the shutter,
polls `0xD215` for the new object handle, fetches it with `0x1009` and writes
the bytes there before publishing `camera.captured` (S25). Without a path the
command is shutter-only, which keeps the simulator fixtures deterministic. While
`pending` or after an error, commands answer `camera not connected`. An empty
`camera.open` remains synchronous and simulated.

The high-level mapping lives in `tether::TetherCamera`: it selects a value from
the body's descriptor list or range and confirms a write with `0x9204`
read-back. The shutter property is `0x500D` only when writable, otherwise
`0xD20D` (S23/S24).

S4-02 still has to add the rest of the model the plan names: progress, error,
document-changed and surface-lost, and to give every event a stable `event`
field and a sequence number.

The portable session behind these commands is `mobile/spike/tether` (S22). The
platform service supplies two whole-packet `Link`s, control and events, through
a `LinkFactory`; the crate owns PTP/IP init, the Sony SDIO 1–3 handshake,
`0x9204`/`0x9205` properties, `0x9207` S1/S2 and the live-view/object fetches.
`TcpLinkFactory` is the std adapter and is now wired behind the explicit Wi-Fi
`camera.open`. USB and Network.framework adapters implement the same two
methods, so the FFI backend can switch transport without a second protocol
implementation. The USB `0xFFFFC003` transfer is not yet part of the page
contract; the Wi-Fi capture fetch (`0xD215` → `0x1009`, S25) and live-view
display (`0xFFFFC002`, S26) are.

## General batch processing

The mobile adapter adds `batch.start`, `batch.state`, `batch.cancel` and
`batch.release` over `pc_engine_execute`; these additive command names keep ABI
version 2. This is ordinary image processing and has no model dependency.

`batch.start` accepts `inputs` (1–256 unique absolute app-owned file paths),
`output` (an absolute output parent), `format` (`jpg` or `png`, default `png`)
and `steps` (`[[command, params], ...]`, at most 16). The first slice accepts
exposure, hue/saturation, brightness/contrast and color-balance adjustment-layer
creation commands, plus `image.imageSize`. Color balance is **not** presented
as accurate white balance. File-writing commands and action playback are
rejected. The adapter calls the registered `file.automate.batch` on a private
worker session, one photo at a time; it never touches the open editor session.

The reply is `{ok:true,result:{id,state,completed,total,cancelRequested,output,
error,items}}`. Each item carries `source`, `state`, `files` and `error`.
Poll `batch.state {id}`; terminal states are `done`, `completedWithErrors`,
`cancelled` and `failed`. A per-photo error does not stop the other photos.
`batch.cancel {id}` requests cancellation **after the current photo**. Completed
outputs remain available. `batch.release {id}` forgets a terminal snapshot;
it does not delete files. At most one job runs and eight snapshots are retained.

Every run reserves a fresh `batch-*` folder, with a separate numbered folder
per input so repeated source names cannot collide. Sources remain untouched;
this first slice creates exported copies rather than editing multiple open
projects. Opening a processed copy uses the normal editor importer. Existing
project undo/history, a before-apply preview, accurate white balance and per-photo
local operations are subsequent slices, not advertised by this implementation.

The host copies scoped picker results off the main thread into `BatchSources`
under the app's document/files directory before passing paths to Rust. It must
retain them while the job runs. UI calls to these adapter commands remain on the
host thread; decoding, adjustment and export happen on `photocraft-batch`.

## AI job calls

`pc_ai_job_start`, `pc_ai_job_poll`, `pc_ai_job_cancel` and `pc_ai_job_fail`
move one job through `queued → running → done / failed / cancelled`; results
are normalized boxes (`label`, `x`, `y`, `width`, `height`, `confidence`, all
0–1 from the top-left). A pose reply also carries `points`: `label`, `person`,
`x`, `y`, `confidence`, all 0–1 from the top-left; a point without coordinates
is rejected (S20). The platform fills a job through `pc_ai_job_complete`
(regions, optional points) or `pc_ai_job_complete_mask` (regions, optional
points plus one GRAY8 mask). Nothing here mutates the document.

Document changes are separate, explicit calls, each an undoable engine edit:

| Call | Edit | Effect |
|---|---|---|
| `pc_ai_job_apply_mask(id, layer)` | `Add Layer Mask` | attaches the job's mask to a layer |
| `pc_ai_job_apply_selection(id)` | `Select Subject` | writes the job's mask into `doc.selection` |
| `pc_ai_job_apply_region_selection(id, index)` | `Select AI Region` | builds a soft mask from result row `index` — ellipse for a face, 4.5 %-feather rectangle for person/torso — and writes it into `doc.selection` |

A selection is consumed by the next adjustment/fill layer the engine creates,
which takes it as the layer mask. Adding `pc_ai_job_apply_region_selection` is
an additive ABI change: no version bump (see Versioning).

## Platform services

S4-03 has not been written yet. The intended shape (from `decisions.md`) is a
Swift protocol per service — files, photos, camera, USB transport, share,
lifecycle — with a thin ObjC/Kotlin/ArkTS plugin per OS behind it. The engine
never calls a platform API directly; the app calls the engine and the engine
answers with what it needs.

## Surface calls

`pc_engine_attach(window, width, height)` takes the platform's native surface
handle — `CAMetalLayer` on Apple, `ANativeWindow` on Android, `OH_NativeWindow`
on HarmonyOS — and `pc_engine_present` draws through wgpu. A NULL or failed
attach answers non-zero and the caller keeps the CPU fallback.

## What is deliberately not in v1

- Printing, desktop preferences and anything the desktop app owns.
- Streaming a very large `.pcraft` through the VFS (S1-17 stays partial).
- More than one document per session.
