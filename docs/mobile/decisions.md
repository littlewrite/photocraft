# Mobile decisions

Status values: `proposed`, `accepted`, `superseded`, `rejected`.
A decision is not a task; the task board in [plan.md](plan.md) says what to do
next.

## Decision log

| ID | Date | Status | Decision |
|---|---|---|---|
| ADR-001 | 2026-12-04 | accepted | iOS uses Apple-native SwiftUI; Android/Harmony use CrossSwift. |
| ADR-002 | 2026-12-04 | accepted | Desktop remains egui/craft; mobile work does not rewrite it. |
| ADR-003 | 2026-12-04 | accepted | The engine contract is a narrow C ABI: opaque handle, commands, events, jobs, surface attach. |
| ADR-004 | 2026-12-04 | accepted | The canvas is a native surface; the engine presents directly. |
| ADR-005 | 2026-12-04 | accepted | AI runs as engine jobs with result-level types; platform backends are optional. |
| ADR-006 | 2026-12-04 | accepted | PTP/CCAPI/PTP-IP protocol logic lives in Rust; platform code only provides transport and permissions. |
| ADR-007 | 2026-12-04 | accepted | Android vertical slice first, iOS second, Harmony last. |
| ADR-008 | 2026-12-04 | accepted | No mobile feature work before the Android vertical slice passes. |
| ADR-009 | 2026-12-04 | accepted | Ship the Rust engine and the Swift UI as two libraries, with the Swift library linking the Rust one. |
| ADR-010 | 2026-12-04 | accepted | Navigation uses a downscaled proxy above the mobile resolution threshold; full-resolution tiles are composited only near 100% and for export. |
| ADR-011 | 2026-12-04 | accepted | The document lives only in the engine. SwiftUI holds view state and opaque ids, never pixels, masks or the document model. |
| ADR-012 | 2026-12-04 | accepted | Transform commits once, not on every slider tick. |
| ADR-013 | 2026-12-09 | accepted | All three mobile platforms compile the same shared SwiftUI source; Harmony product UI moves onto CrossSwift, replacing the hand-written ArkUI. The probe/spike stays a test harness and never enters the product. |

## ADR-001: Native iOS, CrossSwift Android/Harmony

**Context.** CrossSwift compiles the same SwiftUI source against Apple's SDK on
Apple targets and against its compatibility runtime on Android/Harmony. Routing
iOS through the compatibility runtime would replace a complete system framework
with a partial one.

**Decision.** Share SwiftUI source and view models, but use Apple's SwiftUI on
iOS. Use CrossSwift only where Apple's SDK is absent.

**Consequences.** The shared code must stay inside the CrossSwift-supported
SwiftUI subset. Canvas, text input, file pickers and other platform leaves may
need `#if os(...)` or separate leaf views. iOS remains the reference
implementation for behavior and quality.

## ADR-002: Desktop stays on egui/craft

**Context.** The desktop product has a different interaction model: menus,
multi-window, printing, automation, plug-ins, keyboard shortcuts and batch
processing. egui/craft already carries that surface.

**Decision.** Do not migrate the desktop UI. Share the engine, command schema and
document model only.

**Consequences.** Mobile is a second UI stack, not a port of the desktop UI.
Design tokens and business rules can be shared; widget code is not forced to be
shared.

## ADR-003: C ABI engine contract

**Context.** Swift can import C on iOS and Android; C++ interop is more
complicated; ArkTS needs NAPI glue for some services. A narrow C ABI is the
common denominator.

**Decision.** Expose an opaque engine handle and a small set of C functions:
create/destroy, dispatch command, poll event, cancel job, attach/detach surface,
request redraw, version query. Use JSON or CBOR for commands/events; use raw
buffers for pixels and masks.

**Consequences.** Do not expose Rust structs, enums, traits, generics or
references across the boundary. Swift protocols are UI-side wrappers only.
Every contract change bumps the ABI/schema version.

## ADR-004: Direct native canvas

**Context.** A texture-to-SwiftUI-image path adds a copy, hurts latency and makes
ProMotion/120 Hz harder to use.

**Decision.** The engine owns a `wgpu` surface attached to a platform window:
`CAMetalLayer` on Apple, `ANativeWindow` on Android, `OH_NativeWindow` on
HarmonyOS. The UI places a native view; the engine presents directly.

**Consequences.** Surface lifecycle, resize, background/foreground, color space
and device loss are engine/platform responsibilities. Overlays that must be
pixel-locked to the canvas are drawn by the engine. Native text input/IME may sit
above the canvas.

## ADR-005: AI as engine jobs

**Context.** Platform AI APIs use different languages and produce different
landmark counts and semantics. Calling them from the UI couples the UI framework
to every AI backend.

**Decision.** Put AI execution behind engine jobs. Normalize results to
`PoseReport`, `FaceLandmarks`, `SubjectMask`, `SkinMask`, `DepthMap` and similar
types. Use shared ONNX Runtime models by default; use Vision, ML Kit, MediaPipe,
HMS ML Kit or MindSpore as optional backends/accelerators.

**Consequences.** UI only sees result events and progress. AI work is cancellable
and does not block the UI thread. Large masks stay on the GPU; they do not travel
through SwiftUI state.

## ADR-006: Protocol logic in Rust

**Context.** PTP, PTP/IP and CCAPI behavior is mostly protocol and state-machine
work, with platform-specific transport underneath. Writing it once per OS would
fork the bugs.

**Decision.** Put `photocraft-tether` in Rust: PTP session, brand drivers and
transport traits. Platform code only enumerates devices, requests permission and
hands over a USB fd, TCP socket or HTTP client.

**Consequences.** One implementation of transaction IDs, event channels,
timeouts, reconnect and vendor quirks. Platform work is limited to permissions,
lifecycle and transport, but the QA matrix remains large.

**Mapping to the existing Compositor code (2026-12-04).** `SonyRemoteControl`
(opcodes, Sony `0x92xx` vendor calls, property codes such as `0xD269`, command
builders and parsers) is plain Swift and ports to Rust almost line for line.
`SonyCameraDriver` and `NikonCameraDriver` port to Rust drivers behind the
transport trait. `PtpIpTransport` is PTP/IP framing over TCP; its codec ports
directly, while the socket becomes a platform adapter (Network.framework on
Apple, `java.net`/NDK sockets on Android). `PtpIpDiscovery` mixes SSDP, UPnP
and Bonjour; the protocol parsing ports, discovery itself stays per platform.
`SonyUSBSession`/`SonyUSBTransport.mm` are macOS-only IOKit code and become the
reference for three adapters: IOKit on macOS, `UsbDeviceConnection` bulk
transfers on Android, and ImageCaptureCore PTP pass-through on iOS
(`ICCameraDevice.requestSendPTPCommand`, iOS 13+). `CameraLink`'s
ImageCaptureCore catalog is the macOS/iOS import path; Android imports through
SAF file descriptors instead. The ZV-E10 enumerates on the Mac as USB
`054C:0D97`, the vendor/product pair `SonyUSBSession` already defaults to.

## ADR-007: Android first, Harmony last

**Context.** Android is the best early test of CrossSwift because it already has
a native GPU surface and a working Compose host. HarmonyOS has the newest
toolchain and no native surface callback in CrossSwift yet.

**Decision.** Pass the Android vertical slice before investing in the iOS
surface and before the Harmony spike. Treat Harmony as a separate go/no-go.

**Consequences.** The engine contract is exercised early. Harmony cannot delay
the first mobile MVP. If Harmony fails, the engine and UI contract remain valid.

## ADR-008: No feature work before G1

**Context.** A cross-platform UI that cannot render a real document at an
acceptable frame rate is not a foundation for feature work.

**Decision.** Until G1 passes, work is limited to spikes, FFI, feature gates,
surface plumbing and measurement. Do not build full panels, filters, AI features
or camera UI.

**Consequences.** Early work looks infrastructural, but it prevents a large UI
investment on an unproven runtime.

## ADR-009: Two libraries, linked by name

**Context.** The first APK loaded `libphotocraft_mobile_spike.so` and
`libPhotoCraftMobile.so` from Kotlin and then failed with
`UnsatisfiedLinkError` for `pc_spike_*`: a library loaded later cannot resolve
symbols from a library loaded earlier through `System.loadLibrary`.

**Decision.** The Swift library records a DT_NEEDED entry for the Rust engine
library (`-lphotocraft_mobile_ffi` in the target's Android linker settings).
Kotlin loads only the Swift library; the loader brings in the engine. The Swift
6.4.2 Android stdlib's missing libc++ symbol is covered by a small shim linked
into the same library until an NDK provides it.

**Consequences.** The packaging step must keep the two `.so` files in the same
ABI directory and must not rename the engine library without updating the link.
Verify with `llvm-readelf -d`. The production FFI crate must export only the
`pc_*` surface and keep Rust symbols hidden.

## ADR-010: Proxy for navigation, full resolution on demand

**Context.** A 45 MP document (8192×5464) presented in a 2056×274 surface took
1362 ms for the first frame and 336–411 ms per cached frame on the emulator's
CPU GL driver. At fit-to-screen every document pixel must be sampled: the cost
follows the document, not the surface. Rendering the whole document for every
pan/zoom frame will not reach interactive rates on a tablet.

**Decision.** The engine keeps a downscaled proxy (long edge sized to the
device, typically 2048–4096 px) for navigation, and composites the visible
full-resolution region only at or near 100% zoom and for export. The threshold
is a shared rule in the engine, not a per-UI constant.

**Consequences.** Opening a document builds the proxy once; the first frame pays
for it. Measured on the emulator: 2048×1366 proxy builds in 1685–1936 ms, then
navigation frames present in 9–19 ms, versus 336–411 ms for a full 45 MP
composite. Edits invalidate only the affected proxy tiles; the spike currently
rebuilds the whole proxy after an edit, which is the next optimization. The UI
never decides which resolution to use; it asks for a view and the engine returns
the right tiles. Export always reads the full-resolution document.

## ADR-011: The engine owns the document

**Context.** S1-08 ran a brightness adjustment and undo/redo through the C ABI
while the SwiftUI view held nothing but a status string. That is the only shape
that survives large documents and keeps the Mac and mobile rules identical.

**Decision.** `Session` and `Document` never cross the ABI. Swift gets command
results, events, job handles and surface frames. Pixels and masks travel as GPU
handles or engine-owned buffers, never as SwiftUI state.

**Consequences.** Every UI action is a command; every visible change comes back
as an event or a redraw. Undo/redo, dirty state and selection live in the engine,
so the two mobile UIs and the desktop cannot drift. A screen that needs a value
for layout asks for a small summary, not the document.

## ADR-012: Transform commits once, not on every slider tick

**Context.** `edit.transform` is a pixel warp: every call resamples the whole
target layer. A slider that sent each tick would warp a 24 MP layer dozens of
times during one drag. A `coalesce` key would still leave only one history
step, but it would not undo the repeated resampling.

**Decision.** The mobile Transform panel keeps scale and rotation as UI values
and sends one `edit.transform` when the user taps `应用变换`. The 90° and flip
quick actions send one command each, which is already a single deliberate
gesture.

**Consequences.** There is no live canvas preview of the transform yet; the
panel shows the numeric values. A gesture implementation must first add an
engine-side cheap preview or render the layer transform in the compositor
without touching layer pixels. The same rule applies to any future crop,
perspective or warp control that resamples pixels (rule 48).

## ADR-013: One shared SwiftUI source on all three mobile platforms

**Context.** ADR-001 chose Apple SwiftUI on iOS and CrossSwift on Android/Harmony,
and shared the SwiftUI *source* across all three. Android follows that path. The
Harmony product was implemented instead as a separate hand-written ArkUI page
(`mobile/harmony/.../Index.ets`), because at the time the CrossSwift Harmony host
had no XComponent surface bridge (P-004). That made Harmony a third UI
implementation: behavior changes had to be applied twice and drifted (for
example the "fake clickable" adjustment regression). The XComponent/
`OH_NativeWindow` bridge, real engine pixels, the file bridge and migrated
panels are now proven in `crossswift/Examples/HarmonyRuntimeProbe`.

**Decision.** All three mobile platforms compile the same SwiftUI source in
`mobile/Sources/PhotoCraftMobile` (EditorDock / EditorChrome / PanelChrome /
DesktopToolPanel / DetailAdjustPanel and the shared views). iOS compiles it with
Apple's SwiftUI; Android and Harmony compile it with CrossSwift. The Harmony
product UI is migrated onto this path and the hand-written ArkUI page is
retired. The canvas stays a native surface owned by the engine, attached to the
SwiftUI tree through the `nativeSurface` semantic node — CrossSwift is never in
the per-frame render path. Platform services stay behind the C ABI with per-OS
adapters. `Examples/HarmonyRuntimeProbe` and all spikes remain test/demo
harnesses; no probe, spike or demo code is shipped in the product.

**Consequences.** The shared code must stay inside the CrossSwift-supported
SwiftUI subset (ADR-001). Platform leaves (picker, camera, canvas buffer) use
`#if os(...)` or a C-ABI-backed leaf view. Capability gaps found during the
migration are fixed in CrossSwift itself, not worked around with another
product-side UI copy. iOS remains the behavioral reference. This supersedes the
Harmony product portion of ADR-001 and closes P-004; iOS continuing on Apple's
SwiftUI is unchanged.
