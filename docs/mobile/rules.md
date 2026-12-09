# Mobile architecture rules

These rules exist because the mobile program crosses four runtimes (Swift,
Kotlin, ArkTS, Rust) and three GPU surfaces. A shortcut in one layer becomes a
debugging session in another.

The key words MUST, MUST NOT and SHOULD are used as in RFC 2119.

## Architecture

1. The Rust engine MUST stay UI-agnostic. No SwiftUI, Compose, ArkUI, UIKit or
   AppKit types in engine crates.
2. Every document mutation MUST go through a registered engine command. The UI
   MUST NOT mutate a `Session`, `Document` or layer directly.
3. The cross-language engine contract MUST be a narrow C ABI. A Swift protocol is
   a UI-side wrapper, not the wire contract.
4. The FFI layer MUST use opaque handles. Rust structs, enums, traits, generics
   and references MUST NOT cross the boundary.
5. The FFI crate MUST be the only new module with `unsafe`. Every `unsafe` block
   needs a `// SAFETY:` comment. The rest of the workspace keeps
   `unsafe_code = "forbid"`.
6. Every FFI entry point MUST contain panics. A Rust panic MUST NOT unwind into
   Swift, Kotlin or ArkTS.
7. The engine MUST run on one dedicated engine thread. The UI MUST NOT hold or
   borrow a `Session`. Rendering MUST use an immutable snapshot or a render-only
   viewport state.
8. The canvas MUST be a native surface. The engine SHOULD present directly to
   `CAMetalLayer`, `ANativeWindow` or `OH_NativeWindow`. A full-frame
   texture-to-SwiftUI-image path MUST NOT be the normal path.
9. Platform services MUST sit behind the C ABI with per-OS adapters. Shared UI
   code MUST NOT call AVFoundation, Android APIs or ArkUI APIs directly.
10. PTP, PTP/IP and CCAPI protocol logic MUST live in Rust. Platform adapters
    MUST limit themselves to enumeration, permission, USB fd, TCP socket or HTTP
    client.
11. AI MUST run as an engine job with progress and cancellation. The UI MUST
    receive result-level values, not model-specific types.
12. New mobile dependencies MUST be behind a `mobile` feature or in a separate
    crate. The default desktop build MUST NOT link them.
13. Any contract change MUST bump the ABI/schema version and update the contract
    doc in the same change.
14. iOS MUST build against Apple's SDK. CrossSwift's compatibility runtime MUST
    NOT be used on iOS.
15. Desktop MUST remain on egui/craft. Mobile work MUST NOT force a desktop UI
    migration.
16. Above the engine's mobile proxy threshold, navigation MUST composite a
    downscaled proxy. Full-resolution tiles are for viewports near 100% and for
    export, never for every pan frame.
17. The UI MUST NOT own document pixels, masks or the document model. It holds
    view state, opaque ids and small summaries; the engine owns everything else.
18. The frame path MUST NOT read pixels back to the CPU. A readback is a
    diagnostic or an export path, not a presentation path.

## Surfaces and packaging

19. A platform callback struct or function pointer that outlives the
    registration call MUST have static or explicit heap lifetime. A stack-local
    `OH_NativeXComponent_Callback` crashes on the first vsync (P-047).
20. A pass-through blit MUST use a plain `Bgra8Unorm`/`Rgba8Unorm` surface when
    the source pixels are already display-encoded. An sRGB surface format
    double-encodes the frame (P-044).
21. `CAMetalLayer` MUST get `contentsScale` (and the view
    `contentScaleFactor`) from `UIScreen.main.scale`; otherwise the drawable is
    1× and the frame is upscaled (P-045).
22. Compose/ArkUI overlays that touch a window edge MUST respect the system
    insets. A control drawn under the status bar can be visible, reported by
    automation, and still untappable (P-046).
23. A prebuilt native library MUST be linked by soname or a proper `-l`/`-L`
    pair, never by a CMake `IMPORTED` target's absolute host path; the package
    then has an unresolvable `DT_NEEDED` and the module fails to load silently
    (P-049).
24. A NAPI module MUST tolerate `Init` being called by both an ArkTS `import`
    and the XComponent loader; only the latter carries the component on
    `exports` (P-050). For OHOS Rust code, use `cfg(target_env = "ohos")`, not
    `cfg(target_os = "ohos")`.
25. A delivered `.app`/`.apk`/`.hap` MUST be self-contained: every non-system
    library it loads lives inside the package and is referenced by `@rpath`,
    soname or a relative path, never by a build-directory path (P-051).
26. A PTP/IP reader MUST assemble whole packets: keep partial bytes in a buffer
    and resume on the packet boundary. Never drain raw bytes or take a header
    with a short read — either loses the header and shifts the stream by 8 bytes
    (P-065).
27. A camera property write is confirmed only by reading it back from the body,
    polled. The acknowledgement means "received", not "applied" (P-066).
28. A LAN connect that fails with errno 65 on a same-subnet address is the iOS
    Local Network grant, not a routing or protocol fault. Ask for the grant
    before changing transport code (P-067).
29. An iOS Local Network feature MUST raise the grant from the foreground
    before its first real socket. `NSLocalNetworkUsageDescription` is text, not
    a request: the alert appears on the first foreground local-network
    operation, and a refused grant is never asked again until reinstall or a
    Settings reset. Connecting a UDP socket to the peer (no traffic sent) or
    browsing the declared Bonjour type with `NWBrowser` raises it; cancel the
    browser at `.ready` (P-067, TN3179).
30. An AI result that changes the document MUST apply through a registered
    engine command. A job-completion entry point may store the result and
    attach a preview, but undo, redo, save versioning and proxy invalidation
    must come from the command log, never a direct document mutation (P-071).
31. A macOS USB camera session MUST go through ImageCaptureCore, and its Sony
    handshake MUST send `ExtendedDeviceInfo 0x9202 [0x12C, 1]` between SDIO 2
    and SDIO 3. A direct IOKit claim belongs to a diagnostic only, and skipping
    the extended-info step leaves every later vendor command at `0x2005`
    (P-072, P-073).
32. A Sony live-view reader MUST use `0x1009 GetObject` on handle
    `0xFFFFC002` as the frame path and keep `0x2009 InvalidObjectHandle` and
    `0x200F DataErrorAccessDenied` as warm-up states for up to a second after
    the session opens. `0x9203` is `GetDevicePropdesc`, never a live-view
    operation, and `0xD26A` is live-view quality (P-074, P-080).
33. A Sony settings UI MUST model the body's mode constraints. In Manual with
    fixed ISO, exposure compensation is accepted but ignored on the ZV-E10;
    Auto ISO makes it apply. Always confirm with a polled read-back (P-075,
    rule 27).
34. A Sony `0x9209` form-2 parser MUST consume both allowed-value lists and
    check the final offset against the packet length (P-076).
35. An Android build MUST export `ANDROID_HOME`, `ANDROID_NDK_HOME` and
    `SWIFT_TOOLCHAIN_BIN` (the 6.4.2 toolchain under
    `~/Library/Developer/Toolchains`) before `gradlew`; the wrapper discovers
    none of them and the Swift step fails at `jni.h` without the toolchain
    (P-078).
36. Sony USB command bytes on Android MUST live in `SonyPtp` and its sequence
    in `SonyUsbSession`. A second copy of the sequence in another Kotlin file
    is how the four host paths drift apart.
37. An Android bulk data phase MUST be transferred in windows of at most
    16 KB. One larger URB is refused with -1 from `bulkTransfer`, which looks
    like a dead camera but is the usbfs buffer limit; live view and every
    photo/RAW download go through `PtpUsbLink.readFully` (P-079).

38. A Sony USB still capture MUST use `0x9207 ControlDevice` with
    `0xD2C1`/`0xD2C2` and data `2` held / `1` released, after libgphoto2's
    three-second wake-up, releasing both buttons when the session opens and in
    a `finally` block. The shot is fetched from `0xFFFFC001` once `0xD215`
    reaches `0x8000`; `0x100E` is not supported on the ZV-E10 and
    `0xFFFFC003` is not its RAM handle (P-082, P-083).
39. An Android PTP container cap MUST allow a full-size RAW: a 24 MP ARW is a
    25 MB container. Keep the 16 KB transfer windows and raise the cap, or the
    download fails right after a successful capture (P-084).

40. A panel MUST draw from one list query. `layer.list` carries every per-layer
    field a row shows (opacity, blend, lock) on the flat and nested shapes, and
    the UI keeps no second copy of that state; a control that needs a new field
    adds it here first (P-086).
41. A document-changing drag MUST send incremental deltas under one `coalesce`
    key per gesture, so the whole drag is one undo step. View pan/zoom is not a
    document edit and never takes a key.
42. A slider MUST keep one `coalesce` key per gesture. Begin opens the key,
    ticks reuse it, and the last binding write is flushed before the key
    closes. CrossSwift Android currently sends two end callbacks around that
    final write. Verify two consecutive drags, including a gap under 1.5 s,
    with two separate Undo steps. Native SwiftUI has one end callback.

43. A shutter MUST be a sibling of the timer-mode row, never an overlay
    across it. CrossSwift gives the topmost view the hit, so an overlaid shutter
    hides and swallows the middle timer option (P-093).
44. An Android ring MUST use primitives CrossSwift paints reliably: a full
    `Circle` plus offset `Capsule` ticks, not custom arcs or a trimmed circle
    (P-094). A drag MUST apply its location in `onEnded` as well as
    `onChanged`, because CrossSwift may deliver only the first point (P-095).
45. A simulator fixture MUST be copied into the app's container. The simulator
    sandbox cannot read a host path such as `/Users/...`; verify the import log
    before starting inference (P-096).
46. Vision face detection MUST run the CPU fallback when the request returns
    zero regions, not only when it throws (P-092). Body pose and person
    segmentation are device-only on iOS; never claim simulator coverage for
    them (P-097).

47. A detection row that becomes a selection MUST send its result index; the
    engine builds the region mask and applies it as one undoable edit. The UI
    never builds a mask or writes `doc.selection` itself. A row action with a
    multi-character CJK label MUST be a tappable `Text` row, not a native
    button title, which CrossSwift measures from already-truncated text
    (P-098).

48. A geometric edit that resamples pixels MUST commit once, on an explicit
    apply, not on every slider tick. `edit.transform` warps the whole layer each
    call; coalescing ticks into one history step does not undo the repeated
    resampling. Preview the numbers in the panel, then send one command
    (P-103). A pinch/rotate gesture needs a cheap engine preview first; the
    Android CrossSwift host currently delivers only one pointer.

49. An AI keypoint result MUST be a platform-neutral list: stable joint labels,
    one `person` index, normalized document coordinates and a confidence.
    Vision and ML Kit types stay inside the host adapter, and one shared bone
    table draws every platform. A joint the platform does not expose (ML Kit
    has no neck or root) is derived in the adapter, never in the UI (S20).

50. A compact camera page MUST put an opened settings block directly below the
    preview, and every automated target MUST have a stable identifier and a
    distinct accessibility label. Two controls whose labels both contain 设置
    are ambiguous to XCUITest, and a settings block below the shutter can stay
    outside the phone's reachable scroll region (P-106, P-107).

51. A PTP/IP operation request MUST carry its data phase in the first u32:
    1 for data-in, 2 for data-out, 0 otherwise. A data-in opcode sent
    with 0 gets no data and the transaction times out.

52. A Sony PTP/IP data chunk MUST be assembled by its 4-byte
    transaction prefix. The start-data length excludes those prefixes;
    comparing the raw chunk length to it shifts every value by four
    bytes.

53. A camera page in landscape MUST keep the shutter outside the
    scrolling controls and pin it to the bottom of its column. A shutter
    inside the scroll falls below the fold on a 667×375 phone.

54. A camera snapshot MUST name its source: `simulated`, `model` and
    `propertyCount` travel with the values. The shared page MUST render those
    fields rather than print `模拟` or a model name of its own; otherwise a
    real body looks simulated and an error names the wrong backend (P-111).

55. `camera.open` with empty parameters MUST stay on the deterministic
    simulated body used by UI fixtures. A real transport MUST be explicit
    (`{mode:"wifi",host,port}`) and MUST reuse a stable client GUID; a random
    GUID looks like a new client to the body (P-068). The Wi-Fi form may be
    shown only because the session runs on the camera worker (rule 56).

56. A Wi-Fi camera session MUST run on its own worker thread. `camera.open`
    MUST queue the connection and answer a `pending` snapshot; the result MUST
    arrive as a `camera.status` or `camera.error` event. Property reads,
    read-back polls and the shutter sequence belong on that worker too. A
    connect or PTP round trip on the UI thread is a defect (P-112).

57. The iOS product app MUST declare `NSLocalNetworkUsageDescription` and
    `NSBonjourServices` (`_ptp._tcp`) and raise the grant from the foreground
    before the first LAN socket. A bare BSD TCP `connect` does not raise the
    alert; use the UDP `connect` plus a short `NWBrowser`, then cancel it at
    `.ready`. Android MUST declare `INTERNET`. A same-subnet errno 65 means the
    permission, not routing (P-067, S24).

58. A capture MUST NOT be reported as saved until the body's object has been
    fetched and written. The simulator may write its fixture synchronously, but
    a real body's press is only `shots` until the file, name and byte count are
    present; a fetch or write failure MUST be `camera.error` with the press
    still counted (S25). Importing the saved file into the canvas MUST be an
    explicit action, never a side effect of the shutter.

59. Live-view frames MUST NOT travel through the event queue or a whole
    snapshot. The worker keeps only the newest JPEG in its mailbox and the UI
    copies it through `pc_camera_live_frame`; the queue stays a control
    channel (S26).
60. A self-rescheduling timer inside a SwiftUI view MUST NOT decide from
    snapshot properties captured when the loop started; that view value is
    stale for every later tick. Read storage-backed state (host model or
    `@State`) or ask the host on each tick (P-114).
61. A panel with fixed-height sections MUST size those sections from the
    height it is actually given. A 190-point list plus the details block
    overflowed a 375-point landscape sheet and moved 收起 above the top edge;
    the compact branch uses a 96-point list (P-115).
62. A platform directory MUST be probed by creating the target folder, not by
    checking that a URL exists. Android's Foundation returned
    `/data/Documents`, which cannot be created; the host now tries each base
    until `Captures` is writable (P-113).
63. Export MUST end at the platform photo service, never with a file the
    engine dropped somewhere. iOS adds a `PHAssetChangeRequest`; Android
    inserts a pending MediaStore row and clears it only after the copy. The
    engine returns bytes and the host publishes them (S27).
64. A photo import MUST start in the platform's scoped picker: iOS
    `PhotosPicker`, Android 13+ `PickVisualMedia`, and `GetContent` only on
    older Android. The selected URI or bytes go straight into the shared
    importer; do not request library-wide photo or storage permission merely
    to browse for one file (S29).
65. Opening or importing a document MUST refresh every visible document
    identity field, including the size header, from the engine. Do not make a
    panel refresh a prerequisite; `presentDocument` publishes the new size so
    the header cannot keep the previous project's dimensions (P-116).
66. A control whose state changes MUST expose that state as its accessibility
    value; the accessibility label stays the control's stable name. A test
    that reads the label to prove state is reading the name, not the value
    (P-117).
67. On iOS, camera control MUST follow `ICDeviceBrowser.requestControlAuthorization`
    before `browser.start()`: declare `NSCameraUsageDescription`, keep the app
    in the foreground for the one-time alert, and treat `denied` as a stopped
    state with a visible message. PTP commands queued behind a denial never
    complete, so a timeout there means authorization, not a dead camera (P-118).
68. On iOS, read `requestSendPTPCommand` results as `(dataPhase, responseContainer)`
    and take the response code from the second argument at offset 6. Read
    properties with `0x9209`, not `0x9204`, which this body does not answer
    (P-119).
69. The Sony USB order is fixed: `0x1001`, SDIO 1, SDIO 2, `0x1001`,
    `0x9202 [0x12C,1]`, SDIO 3, `0xD26A=2`, `0xD222=0x11`, `0x9209`. Skipping
    the extended device-info call leaves the session read-only. Release both
    shutter buttons, poll for three seconds, then press; fetch the shot from
    the host package `0xFFFFC003` named by event `0xC202` (P-120).
70. Over PTP/IP read device properties from the `0x9209` packet, not `0x9204`:
    the ZV-E10 does not answer `0x9204` on that channel, and a socket timeout is
    what a missing answer looks like. A shutter answering `0x2001` is not a
    fetched file; PC-Remote mode needs contents-transfer mode (`0x9212 [2,1,0]`)
    before the shot can be listed (P-121, P-122).
71. A Sony PTP/IP live-view stream MUST go straight to `GetObject 0x1009` on
    `0xFFFFC002`. Do not copy the USB path's preparatory `GetObjectInfo
    0x1008` into the Wi-Fi path: it is not required, and on the ZV-E10 it makes
    the body reset before the first frame (P-124).
72. A camera page appearing MUST resume the engine's current body. It MUST NOT
    call the simulated `camera.open` over a connected, pending or failed Wi-Fi
    session; doing so silently replaces a real frame with the fixture (P-125).

73. Only one PTP/IP client may own a Sony body at a time. Close desktop
    probes before opening the mobile app; after a failed or reset open, wait
    for the previous client to drain before retrying (P-126).

74. Wi-Fi capture fetch MUST set `0xD222` to host-and-card (`0x0011`) and
    read the host package `0xFFFFC003` while `0xD215` reports 0x8000–0x8FFF.
    `0xFFFFC001`, the value 0x8001 and the storage catalog (`0x2013`) are not
    readable over PTP/IP on this body, whatever `0x9212` says (P-127).

## Interactive rendering performance

75. Schedule expensive decode and compositing outside the UI thread. For
    supported interactive adjustments, cache reduced-resolution inputs and
    composite those directly. Keep full-resolution pixels and edit parameters
    in the document for export. Define the fallback for unsupported layers,
    masks, color modes and bit depths.
76. Bound interactive preview work to one running request and one pending
    request, replacing pending work with the latest state. Keep the previous
    frame of the same document while a new preview is pending. Before uploading,
    verify the document identity, revision and requested preview size.
77. Keep the Android canvas mounted at the same bounds and viewport when a
    tool panel opens, closes or changes. Lay the panel over it and let it
    receive input within its own bounds. Reconfigure the native surface for a
    window or inset change. Verify that the exposed canvas pixels stay in place
    when toggling panels. When a surface must be recreated, reuse a valid proxy
    for the same document revision and measure first presentation separately.
78. Test editor changes with the same large photo, build configuration and
    graphics backend before and after. Use taps and drags through the app to
    cover adjustment, 90° raster rotation, text creation and return, and opening
    a photo from the library. Record decode or edit, composite, upload and
    present times separately. Capture Android frame timing on a physical device
    before making performance claims beyond the emulator. See the
    [Android baseline](spikes/android-interactive-performance.md).
79. Give mobile raster history a byte budget. A single rotation or flip can
    replace a full raster, so counting history steps alone cannot bound
    memory. During a large-photo transform test, record retained document and
    History bytes, process PSS and swap, and confirm the most recent edit still
    undoes and redoes. Check `dumpsys activity exit-info` and `logcat -b all`
    for a process exit without an exception.

## Do not

- Do not add `photocraft-ipp` or CUPS printing to mobile builds.
- Do not expose `Session` or `Document` as a public FFI type.
- Do not let Kotlin or ArkTS implement a Swift protocol directly; use the C ABI
  plus an adapter.
- Do not run AI, file pickers or long jobs on the UI thread.
- Do not send large masks or full frames through SwiftUI state.
- Do not treat an Android SAF URI or an iOS security-scoped URL as a POSIX path.
  Use the engine VFS.
- Do not write PTP parsing or brand quirks once per platform.
- Do not treat a PTP/IP socket as a byte stream; a lost packet boundary cannot
  be recovered without reconnecting (rule 26).
- Do not copy the desktop tool state machine into three mobile UIs.
- Do not use GMS-dependent ML Kit for a China build; use bundled MediaPipe,
  LiteRT or ONNX Runtime where needed.
- Do not promise HarmonyOS before G3 passes.
- Do not start full panels, filters, AI features or camera UI before G1 passes.
- Do not use `unwrap`, `expect`, `panic!` or `unreachable!` in FFI code.
- Do not block on a job completion while holding a UI lock.
- Do not silently fall back from a failed GPU surface to a CPU path without
  telling the user and recording the event.
- Do not register a stack-local platform callback struct or link a native
  library by absolute host path (P-047, P-049).

## Adaptive workspace

- Choose the editor arrangement from the current usable workspace bounds after
  chrome, system insets and physical hinge avoidance. Device names, phone/pad
  identity and orientation MUST NOT choose the arrangement.
- Keep content-fit rules in `WorkspaceLayout`, a pure Swift value type. Use the
  same rules on iOS and Android; prototype phone/pad frames are design examples,
  not device-specific runtime branches.
- Preserve the native canvas and inspector identity across size breakpoints.
  Resize the existing surface; do not recreate the document or reset panel
  drafts because a window changes size. A short-window inspector may cover the
  still-mounted canvas and MUST disable its interaction/accessibility.
- Keep the close action reachable and scroll controls when space is limited.
  Verify actual hit targets after resizing and rotation, not only rectangle math.
  When a tool overlay owns text input, keep the canvas fixed and move the
  overlay above the keyboard. Verify both the submit hit target and the
  exposed canvas pixels while the keyboard opens and closes.
- Android folding posture belongs to the platform host. Separating folds and
  occluding hinges currently constrain the whole editor to the largest safe
  region; shared Swift receives that region's size. Cross-hinge dual-pane
  placement is not implemented by this fallback.
- Opening an inspector ends coordinate-based crop/move tools before the viewport
  changes. Preserve transform parameter drafts through geometry changes. Crop
  and AI overlay coordinate remapping during rotation is a separate outstanding
  requirement; do not claim all transient tool state is resize-safe (S37).

## Do

- Do use JSON or CBOR for commands and events in v1; use raw buffers for pixels.
- Do coalesce high-frequency slider and gesture updates before crossing FFI.
- Do measure startup, frame time, peak memory, APK/HAP size and crash-free rate.
- Do keep platform leaf views small: canvas, text input, picker, camera, share.
- Do share view models, validation, design tokens and command ids.
- Do test Chinese IME, background/foreground and surface loss early.
- Do record every new pitfall with a symptom, root cause, fix and rule.
- Do drive a gesture-plus-button surface by tapping it in automation; calling the
  FFI directly hides a swallowed button (P-052, P-057).
- Do capture document→surface view state before a panel replaces the canvas;
  removing the native surface detaches it (P-059).
- Do use the same model and preprocessing across platforms when output must be
  consistent; use platform APIs as accelerators or zero-model fallbacks.
- Do keep the desktop build and tests green after every mobile change.
- Do export `SWIFT_TOOLCHAIN_BIN` before an Android Swift build; Gradle does not
  inherit the shell's toolchain selection (P-035).
- Do re-measure frame times on a physical device. Software GPU emulator
  timings describe the measured configuration.

## Pull-request checklist

- [ ] Does this change desktop behavior? If yes, why is it necessary?
- [ ] Does this add a mobile-only dependency to the default build?
- [ ] Does this cross the C ABI? Are ownership, lifetime, thread and panic rules
      respected?
- [ ] Does this add a command? Is it registered, versioned and reachable without
      the GUI?
- [ ] Does this add a platform service? Is it behind the C ABI with an adapter?
- [ ] Does this touch a surface? Are create, resize, destroy and background
      paths covered?
- [ ] Does this add AI? Is it a cancellable job with normalized results?
- [ ] Does this change a contract? Is the version bumped and the schema updated?
- [ ] For preview or navigation changes, were the large-photo flows in rule 78
      checked and any fallback path identified?
- [ ] Is there evidence (measurement, log, screenshot or test), not just a claim?
- [ ] Is a new pitfall recorded?

## Exception process

An exception is allowed only when the rule cannot be met and the cost of the
exception is understood. Record it in [decisions.md](decisions.md) with:

- the rule being bent;
- why the normal path is not possible;
- the blast radius;
- the condition that removes the exception;
- the test or monitoring that catches a regression.

No exception may violate rule 6 (panic containment) or rule 3 (C ABI as the
cross-language contract).
