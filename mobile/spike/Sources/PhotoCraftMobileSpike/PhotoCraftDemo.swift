import SwiftUI
import Dispatch

@_silgen_name("pc_spike_abi_version")
private func pc_spike_abi_version() -> UInt32

@_silgen_name("pc_spike_attach")
private func pc_spike_attach(_ window: UnsafeMutableRawPointer?, _ width: UInt32, _ height: UInt32) -> Int32

@_silgen_name("pc_spike_resize")
private func pc_spike_resize(_ width: UInt32, _ height: UInt32) -> Int32

@_silgen_name("pc_spike_render")
private func pc_spike_render() -> Int32

@_silgen_name("pc_spike_bump")
private func pc_spike_bump() -> Int32

@_silgen_name("pc_spike_reset")
private func pc_spike_reset() -> Int32

@_silgen_name("pc_spike_detach")
private func pc_spike_detach()

@_silgen_name("pc_engine_create")
private func pc_engine_create(_ width: UInt32, _ height: UInt32) -> Int32

@_silgen_name("pc_engine_execute")
private func pc_engine_execute(_ id: UnsafePointer<CChar>, _ params: UnsafePointer<CChar>) -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_engine_string_free")
private func pc_engine_string_free(_ text: UnsafeMutablePointer<CChar>?)

@_silgen_name("pc_engine_poll_event")
private func pc_engine_poll_event() -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_camera_live_frame")
private func pc_camera_live_frame(_ out: UnsafeMutablePointer<UInt8>?, _ capacity: Int) -> Int64

@_silgen_name("pc_engine_export_jpeg")
private func pc_engine_export_jpeg(_ path: UnsafePointer<CChar>?) -> Int64

@_silgen_name("pc_android_publish_image")
private func pc_android_publish_image(_ path: UnsafePointer<CChar>?) -> Int32

@_silgen_name("pc_engine_destroy")
private func pc_engine_destroy()

@_silgen_name("pc_engine_render_probe")
private func pc_engine_render_probe() -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_engine_render_rgba8")
private func pc_engine_render_rgba8(_ out: UnsafeMutablePointer<UInt8>?, _ capacity: Int) -> Int64

@_silgen_name("pc_spike_upload_image")
private func pc_spike_upload_image(_ pixels: UnsafePointer<UInt8>?, _ width: UInt32, _ height: UInt32) -> Int32

@_silgen_name("pc_engine_attach")
private func pc_engine_attach(_ window: UnsafeMutableRawPointer?, _ width: UInt32, _ height: UInt32) -> Int32

@_silgen_name("pc_engine_resize")
private func pc_engine_resize(_ width: UInt32, _ height: UInt32) -> Int32

@_silgen_name("pc_engine_backend")
private func pc_engine_backend() -> UInt32

@_silgen_name("pc_engine_clear")
private func pc_engine_clear(_ r: Float, _ g: Float, _ b: Float) -> Int32

@_silgen_name("pc_engine_present")
private func pc_engine_present() -> Int32

@_silgen_name("pc_engine_detach")
private func pc_engine_detach()

@_silgen_name("pc_engine_build_proxy")
private func pc_engine_build_proxy() -> Int32

@_silgen_name("pc_engine_build_proxy_sized")
private func pc_engine_build_proxy_sized(_ longEdge: UInt32) -> Int32

@_silgen_name("pc_engine_proxy_ready")
private func pc_engine_proxy_ready() -> Int32

@_silgen_name("pc_engine_invalidate_proxy")
private func pc_engine_invalidate_proxy() -> Int32

@_silgen_name("pc_engine_set_viewport")
private func pc_engine_set_viewport(_ zoom: Float, _ panX: Float, _ panY: Float) -> Int32

@_silgen_name("pc_engine_save_pcraft_fd")
private func pc_engine_save_pcraft_fd(_ fd: Int32) -> Int32

@_silgen_name("pc_engine_pcraft_roundtrip")
private func pc_engine_pcraft_roundtrip() -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_engine_open_pcraft_path")
private func pc_engine_open_pcraft_path(_ path: UnsafePointer<CChar>?) -> Int32

@_silgen_name("pc_engine_open_pcraft_fd")
private func pc_engine_open_pcraft_fd(_ fd: Int32) -> Int32
@_silgen_name("pc_engine_import_path")
private func pc_engine_import_path(_ path: UnsafePointer<CChar>?) -> Int32

@_silgen_name("pc_engine_import_fd")
private func pc_engine_import_fd(_ fd: Int32) -> Int32

@_silgen_name("pc_engine_import_fd_approved")
private func pc_engine_import_fd_approved(_ fd: Int32) -> Int32

@_silgen_name("pc_engine_import_approval")
private func pc_engine_import_approval() -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_engine_save_pcraft_path")
private func pc_engine_save_pcraft_path(_ path: UnsafePointer<CChar>?) -> Int32

@_silgen_name("pc_ai_job_start")
private func pc_ai_job_start(_ kind: UnsafePointer<CChar>?, _ params: UnsafePointer<CChar>?) -> Int64

@_silgen_name("pc_ai_job_poll")
private func pc_ai_job_poll(_ id: Int64) -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_ai_job_cancel")
private func pc_ai_job_cancel(_ id: Int64) -> UnsafeMutablePointer<CChar>?

/// Starts the platform half of a job: JNI asks Kotlin to run ML Kit on the
/// engine snapshot and report back through `pc_ai_job_complete`.
@_silgen_name("pc_ai_bridge_run")
private func pc_ai_bridge_run(_ job: Int64, _ kind: UnsafePointer<CChar>?) -> Int32

#if os(Android)
@_silgen_name("pc_ime_log")
private func pc_ime_log(_ text: UnsafePointer<CChar>?)
@_silgen_name("pc_ui_bridge_request")
private func pc_ui_bridge_request(_ what: UnsafePointer<CChar>?) -> Int32
#endif

@_silgen_name("pc_jni_ai_init")
private func pc_jni_ai_init(_ env: UnsafeMutableRawPointer?, _ activity: UnsafeMutableRawPointer?)

@_silgen_name("pc_jni_ai_snapshot_info")
private func pc_jni_ai_snapshot_info() -> Int64

@_silgen_name("pc_jni_ai_snapshot_into")
private func pc_jni_ai_snapshot_into(_ env: UnsafeMutableRawPointer?, _ out: UnsafeMutableRawPointer?) -> Int32

@_silgen_name("pc_jni_ai_complete")
private func pc_jni_ai_complete(_ env: UnsafeMutableRawPointer?, _ job: Int64, _ json: UnsafeMutableRawPointer?)

@_silgen_name("pc_jni_ai_complete_mask")
private func pc_jni_ai_complete_mask(_ env: UnsafeMutableRawPointer?, _ job: Int64, _ width: Int32, _ height: Int32, _ gray: UnsafeMutableRawPointer?) -> Int32

@_silgen_name("pc_jni_ai_apply_mask")
private func pc_jni_ai_apply_mask(_ job: Int64) -> Int32

@_silgen_name("pc_jni_ai_apply_selection")
private func pc_jni_ai_apply_selection(_ job: Int64) -> Int32

@_silgen_name("pc_jni_ai_apply_region_selection")
private func pc_jni_ai_apply_region_selection(_ job: Int64, _ index: Int32) -> Int32

@_silgen_name("pc_jni_ai_fail")
private func pc_jni_ai_fail(_ env: UnsafeMutableRawPointer?, _ job: Int64, _ message: UnsafeMutableRawPointer?)

@_silgen_name("pc_engine_view_transform")
private func pc_engine_view_transform() -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_engine_crash_probe")
private func pc_engine_crash_probe()

@_silgen_name("photocraft_jstring_utf8")
private func photocraft_jstring_utf8(_ env: UnsafeMutableRawPointer?, _ value: UnsafeMutableRawPointer?) -> UnsafePointer<CChar>?

@_silgen_name("photocraft_jstring_release")
private func photocraft_jstring_release(_ env: UnsafeMutableRawPointer?, _ value: UnsafeMutableRawPointer?, _ chars: UnsafePointer<CChar>?)
@_silgen_name("photocraft_jstring_new")
private func photocraft_jstring_new(_ env: UnsafeMutableRawPointer?, _ text: UnsafePointer<CChar>?) -> UnsafeMutableRawPointer?

@MainActor
final class CanvasController: ObservableObject, AndroidNativeSurfaceDelegate {
    /// Published so the product header follows an open/import even when no
    /// panel command has refreshed the layer list yet.
    @Published private(set) var documentSize = ""
    private(set) var token: Int = 0
    private var attached = false
    private var backend: UInt32 = 0
    private var surfacePointer: UnsafeMutableRawPointer?
    private var surfaceWidth: UInt32 = 0
    private var surfaceHeight: UInt32 = 0
    private var pendingResize: DispatchWorkItem?
    private var pendingSize: (UInt32, UInt32, Double)?
    private var docReady = false
    private var needsPresent = false
    private var proxyReady = false
    /// Long edge of the proxy currently on the device; 0 means unknown.
    private var proxyLongEdge: UInt32 = 0
    private var docLongEdge: UInt32 = 1024
    private var pendingViewportPresent: DispatchWorkItem?
    private(set) var lastStatus = "surface: idle"
    /// Display density: SwiftUI points to surface pixels.
    private(set) var pixelScale: Double = 1

    init() {
        token = AndroidNativeSurfaceRegistry.shared.register(self)
    }

    func surfaceDidCreate(rawWindow: UInt64, widthPoints: Double, heightPoints: Double, scale: Double) {
        pendingResize?.cancel()
        pendingResize = nil
        pendingSize = nil
        let width = UInt32(max(1, Int((widthPoints * scale).rounded())))
        let height = UInt32(max(1, Int((heightPoints * scale).rounded())))
        let pointer = UnsafeMutableRawPointer(bitPattern: UInt(rawWindow))
        surfacePointer = pointer
        pixelScale = scale
        surfaceWidth = width
        surfaceHeight = height
        let result = pc_engine_attach(pointer, width, height)
        attached = result == 0
        backend = attached ? pc_engine_backend() : 0
        // Re-attaching keeps the device and its navigation proxy; a fresh
        // attach has neither, so ask the engine rather than assuming.
        proxyReady = attached && pc_engine_proxy_ready() == 1
        proxyLongEdge = 0
        if attached {
            presentDocument()
            lastStatus = "surface: attached \(width)x\(height) backend \(backend)"
        } else {
            lastStatus = "surface attach failed: \(result)"
        }
    }

    func surfaceDidChange(widthPoints: Double, heightPoints: Double, scale: Double) {
        guard attached else { return }
        let width = UInt32(max(1, Int((widthPoints * scale).rounded())))
        let height = UInt32(max(1, Int((heightPoints * scale).rounded())))
        guard width != surfaceWidth || height != surfaceHeight else { return }
        // A keyboard or rotation animation reports a new size every frame.
        // Reconfiguring the swapchain on each tick blocks the UI; settle first,
        // then configure once. The platform stretches the previous frame during the animation.
        pendingResize?.cancel()
        pendingSize = (width, height, scale)
        let work = DispatchWorkItem { [weak self] in
            guard let self, let size = self.pendingSize else { return }
            self.pendingSize = nil
            self.applySurfaceResize(width: size.0, height: size.1, scale: size.2)
        }
        pendingResize = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
    }

    private func applySurfaceResize(width: UInt32, height: UInt32, scale: Double) {
        guard attached else { return }
        guard width != surfaceWidth || height != surfaceHeight else { return }
        pixelScale = scale
        // Resize keeps the device, pipelines and navigation image. The engine
        // replaces the window surface when its backend requires it; a failed
        // resize falls back to a full detach/attach.
        var result = pc_engine_resize(width, height)
        if result != 0 {
            pc_engine_detach()
            result = pc_engine_attach(surfacePointer, width, height)
            attached = result == 0
            backend = attached ? pc_engine_backend() : 0
            proxyReady = attached && pc_engine_proxy_ready() == 1
            proxyLongEdge = 0
        }
        if result == 0 {
            surfaceWidth = width
            surfaceHeight = height
            needsPresent = docReady
            lastStatus = "surface: resized \(width)x\(height)"
        } else {
            attached = false
            lastStatus = "resize failed: \(result)"
        }
    }

    func surfaceWillDestroy() {
        pendingResize?.cancel()
        pendingResize = nil
        pendingSize = nil
        pendingViewportPresent?.cancel()
        pendingViewportPresent = nil
        pc_engine_detach()
        attached = false
        needsPresent = false
    }

    func surfaceRenderFrame() -> Int32 {
        guard attached, needsPresent else { return 500 }
        needsPresent = false
        let result = pc_engine_present()
        lastStatus = result == 0 ? "present ok" : "present failed: \(result)"
        return 0
    }

    @discardableResult
    func ensureDocument() -> Bool {
        if docReady { return true }
        let result = pc_engine_create(1024, 768)
        docReady = result == 0
        if !docReady {
            lastStatus = "engine create failed: \(result)"
        }
        return docReady
    }

    @discardableResult
    func newDocument(width: UInt32, height: UInt32) -> Int32 {
        let started = Date()
        let result = pc_engine_create(width, height)
        docReady = result == 0
        needsPresent = docReady
        proxyReady = false
        proxyLongEdge = 0
        docLongEdge = max(width, height)
        lastStatus = "file.new \(width)x\(height) -> \(result) in \(Int(Date().timeIntervalSince(started) * 1000)) ms"
        return result
    }

    /// Build the bounded navigation proxy for a large document. A continuous
    /// edit passes a smaller long edge so a 45 MP document previews without a
    /// 100 ms main-thread composite per tick; the panel restores 2048 on close.
    @discardableResult
    func buildProxy(longEdge: UInt32 = 2048) -> Int32 {
        guard attached, docReady else { return -1 }
        let started = Date()
        let result = pc_engine_build_proxy_sized(longEdge)
        proxyReady = result == 0
        if proxyReady { proxyLongEdge = longEdge }
        lastStatus = "proxy \(result == 0 ? "built" : "failed") in \(Int(Date().timeIntervalSince(started) * 1000)) ms"
        return result
    }

    /// The engine invalidates its proxy on every mutating command; keep the
    /// Swift-side flag in sync so the next present rebuilds it.
    func noteDocumentChanged() {
        proxyReady = false
        proxyLongEdge = 0
    }

    /// A crop changes the canvas size the proxy threshold is keyed to.
    func noteDocumentSize(width: UInt32, height: UInt32) {
        docLongEdge = max(width, height)
        proxyReady = false
        proxyLongEdge = 0
    }

    func presentDocument(previewLongEdge: UInt32 = 2048) {
        guard ensureDocument() else { return }
        refreshDocumentSize()
        if attached, !proxyReady {
            _ = buildProxy(longEdge: previewLongEdge)
        }
        needsPresent = true
    }

    /// After a panel that previewed at a smaller proxy, rebuild at navigation
    /// resolution so the canvas does not stay soft.
    func restoreNavigationProxy() {
        guard attached, docReady, proxyLongEdge != 2048 else { return }
        _ = buildProxy(longEdge: 2048)
        needsPresent = true
    }

    /// Read the size from the engine after the active document changes.
    /// `docLongEdge` governs only the proxy; it is not the displayed size.
    func refreshDocumentSize() {
        guard let transform = ViewTransform.load() else { return }
        let next = "\(Int(transform.docWidth))×\(Int(transform.docHeight))"
        if next != documentSize { documentSize = next }
    }

    func clearSurface() {
        guard attached else { return }
        _ = pc_engine_clear(0.1, 0.1, 0.1)
    }

    /// `zoom` 1 fits the document; pan is in surface pixels.
    @discardableResult
    func setViewport(zoom: Float, panX: Float = 0, panY: Float = 0) -> Int32 {
        let result = pc_engine_set_viewport(zoom, panX, panY)
        guard result == 0 else {
            needsPresent = true
            return result
        }
        // Coalesce input into one pending frame. Never wait for the idle
        // loop's 500 ms timer or composite from each JNI input callback.
        needsPresent = true
        if pendingViewportPresent == nil {
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.pendingViewportPresent = nil
                guard self.attached, self.needsPresent else { return }
                _ = self.surfaceRenderFrame()
            }
            pendingViewportPresent = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.016, execute: work)
        }
        return result
    }
}

@MainActor
enum SpikeCanvas {
    static let shared = CanvasController()
}

@MainActor
var sharedCanvas: CanvasController { SpikeCanvas.shared }

/// The host's capture folder. Android's Foundation reports a documents
/// directory that does not exist and cannot be created (`/data/Documents`),
/// so a base is only used once its `Captures` folder can actually be made.
private func nextCapturePath() -> String? {
    var bases: [URL] = []
    if let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
        bases.append(documents)
    }
    bases.append(URL(fileURLWithPath: NSTemporaryDirectory()))
    for base in bases {
        let dir = base.appendingPathComponent("Captures", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            continue
        }
        return dir.appendingPathComponent("capture-\(Int(Date().timeIntervalSince1970 * 1000)).jpg").path
    }
    return nil
}

/// Android's host for the shared capture page. It owns only the `camera.*`
/// command traffic and the decoded snapshot; every control is in `CameraPanel`.
struct CameraPanelHost: View {
    var close: () -> Void

    @State private var snapshot = CameraSnapshot()
    @State private var note = ""
    @State private var requestedLive = false
    @State private var livePath: String?
    @State private var lastLiveData: Data?
    @State private var liveSlot = 0

    var body: some View {
        CameraPanel(
            snapshot: snapshot,
            status: $note,
            close: close,
            resume: { resumeCamera() },
            open: { apply(cameraCommand("camera.open")) },
            connect: { host, port in
                let params = "{\"mode\":\"wifi\",\"host\":\(cameraJSONString(host)),\"port\":\(port)}"
                apply(cameraCommand("camera.open", params))
            },
            set: { field, value in
                apply(cameraCommand("camera.set", "{\"name\":\"\(field)\",\"value\":\(value)}"))
            },
            focus: { apply(cameraCommand("camera.focus")) },
            capture: {
                let params = nextCapturePath().map { "{\"path\":\(cameraJSONString($0))}" } ?? "{}"
                apply(cameraCommand("camera.capture", params))
            },
            liveFrame: { pollLiveFrame() },
            liveLayer: { _ in
                // CrossSwift's Android host decodes a file path, and its
                // `remember(path)` cache reloads when the path changes. Each
                // new frame therefore lands in an alternating slot; the same
                // path never carries two different images while displayed.
                Image(livePath ?? "").resizable()
            },
            liveView: { on in
                apply(cameraCommand("camera.liveView", "{\"on\":\(on)}"))
            },
            importFile: { path in
                // Place as a layer: the camera page sits over an open project,
                // and opening the capture as a document would replace it.
                let params = "{\"path\":\(cameraJSONString(path))}"
                let reply = "file.placeEmbedded".withCString { id in
                    params.withCString { pc_engine_execute(id, $0) }
                }
                guard let reply else { return false }
                defer { pc_engine_string_free(reply) }
                let ok = String(cString: reply).contains("\"ok\":true")
                if ok {
                    sharedCanvas.noteDocumentChanged()
                    sharedCanvas.presentDocument()
                }
                return ok
            },
            pickPhoto: {
                // Kotlin owns the scoped picker and reports the result as a
                // Toast; the picked URI is copied to the cache because
                // file.placeEmbedded takes a path.
                _ = "photo-layer".withCString { pc_ui_bridge_request($0) }
            },
            poll: {
                drainEvents()
                if !snapshot.connected {
                    requestedLive = false
                } else if !snapshot.live && !snapshot.pending && !requestedLive {
                    requestedLive = true
                    apply(cameraCommand("camera.liveView", "{\"on\":true}"))
                }
            }
        )
    }

    /// The camera page can be shown again while the engine still owns a
    /// Wi-Fi body (or a pending connect). Starting every appearance with the
    /// simulated fixture silently replaced a real session in S33. Query the
    /// engine first: resume connected/pending/error states, and open the
    /// simulated body only when there is no session to preserve.
    private func resumeCamera() {
        if let reply = cameraCommand("camera.state") {
            let text = String(cString: reply)
            pc_engine_string_free(reply)
            if let current = CameraSnapshot(reply: text),
               current.connected || current.pending || !current.error.isEmpty {
                snapshot = current
                drainEvents()
                return
            }
        }
        apply(cameraCommand("camera.open"))
    }

    /// Copy the newest engine frame into an app-owned JPEG and return its
    /// bytes. The engine keeps only the newest frame, so a poll that arrives
    /// between captures sees the same bytes; those are returned without a
    /// second file write.
    private func pollLiveFrame() -> Data? {
        let needed = pc_camera_live_frame(nil, 0)
        guard needed < 0 else { return nil }
        let capacity = Int(-needed)
        var bytes = [UInt8](repeating: 0, count: capacity)
        let copied = bytes.withUnsafeMutableBufferPointer { buffer in
            pc_camera_live_frame(buffer.baseAddress, capacity)
        }
        guard copied > 0, Int(copied) <= capacity else { return nil }
        let data = Data(bytes[0..<Int(copied)])
        if data == lastLiveData { return data }
        lastLiveData = data

        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("LiveFrames", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let slot = (liveSlot + 1) % 2
        liveSlot = slot
        let url = dir.appendingPathComponent("live-\(slot).jpg")
        do {
            try data.write(to: url, options: .atomic)
            livePath = url.path
            print("PhotoCraftLive: frame \(data.count) bytes -> \(url.path)")
        } catch {
            return nil
        }
        return data
    }

    private func cameraCommand(_ id: String, _ params: String = "{}") -> UnsafeMutablePointer<CChar>? {
        id.withCString { name in params.withCString { pc_engine_execute(name, $0) } }
    }

    private func apply(_ reply: UnsafeMutablePointer<CChar>?) {
        if let reply {
            defer { pc_engine_string_free(reply) }
            if let next = CameraSnapshot(reply: String(cString: reply)) {
                snapshot = next
            }
        }
        drainEvents()
    }

    /// Commands reply synchronously and also queue an event. Draining after
    /// every command keeps the UI on the same path a real transport will use;
    /// Rust coalesces status bursts and bounds the queue.
    private func drainEvents() {
        while let event = pc_engine_poll_event() {
            defer { pc_engine_string_free(event) }
            if let next = CameraSnapshot(reply: String(cString: event)) {
                snapshot = next
            }
        }
    }
}

/// Text-input probe: a real platform text field (the system IME writes into
/// it) and a command that turns the committed string into a text layer. The
/// binding is shown live so composition and commit are observable in a UI dump.
struct TextPanel: View {
    var close: () -> Void

    @State private var text = ""
    @State private var status = "Add a caption or a title to your photo."

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Text("Text").font(.headline)
                Spacer()
                Button("Close") { close() }
            }

            TextField("Enter text", text: $text)
                .onChange(of: text) { value in
                    logIme("field: \(value) | \(scalars(value))")
                }

            Button("Create text layer") { createLayer() }
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            Text(status)
                .font(.caption2)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
    }

    private func createLayer() {
        let params = "{\"x\":120,\"y\":280,\"size\":96,\"text\":\(quoted(text))}"
        let reply = "type.create".withCString { id in
            params.withCString { pc_engine_execute(id, $0) }
        }
        guard let reply else { return }
        defer { pc_engine_string_free(reply) }
        let body = String(cString: reply)
        status = body.contains("\"ok\":true") ? "Text layer added" : "Unable to add text. Please try again."
        logIme("create: text=\(text) | \(scalars(text)) | \(body)")
        sharedCanvas.noteDocumentChanged()
    }

    /// Android's shared Text panel has no console; the shim forwards this to
    /// logcat. The iOS panel writes its own file instead.
    private func logIme(_ line: String) {
        #if os(Android)
        _ = line.withCString { pc_ime_log($0) }
        #endif
    }

    private func scalars(_ value: String) -> String {
        value.unicodeScalars
            .map { "U+" + String($0.value, radix: 16, uppercase: true) }
            .joined(separator: " ")
    }

    /// Minimal JSON string escaping; the text comes from a keyboard, so quotes,
    /// backslashes and newlines are the cases that matter.
    private func quoted(_ value: String) -> String {
        var out = "\""
        for scalar in value.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default: out.unicodeScalars.append(scalar)
            }
        }
        return out + "\""
    }
}

/// Viewport transform from the engine; the UI only places normalized boxes.
struct ViewTransform {
    let scale: Double
    let originX: Double
    let originY: Double
    let docWidth: Double
    let docHeight: Double
    let surfaceWidth: Double
    let surfaceHeight: Double

    init?(reply: String?) {
        guard let reply,
              let data = reply.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (root["ok"] as? Bool) == true,
              let result = root["result"] as? [String: Any] else { return nil }
        scale = result["scale"] as? Double ?? 0
        originX = result["originX"] as? Double ?? 0
        originY = result["originY"] as? Double ?? 0
        docWidth = result["docWidth"] as? Double ?? 0
        docHeight = result["docHeight"] as? Double ?? 0
        surfaceWidth = result["surfaceWidth"] as? Double ?? 0
        surfaceHeight = result["surfaceHeight"] as? Double ?? 0
    }

    /// Map a rectangle in canvas-view points to document pixels. The surface
    /// is `pixelScale` device pixels per point; `scale` is document pixels to
    /// surface pixels, so the view-point rectangle needs both.
    func documentRect(viewRect: CGRect, pointScale: Double) -> CGRect {
        guard scale > 0 else { return .zero }
        let x0 = (viewRect.minX * pointScale - originX) / scale
        let y0 = (viewRect.minY * pointScale - originY) / scale
        let x1 = (viewRect.maxX * pointScale - originX) / scale
        let y1 = (viewRect.maxY * pointScale - originY) / scale
        return CGRect(x: min(x0, x1), y: min(y0, y1),
                      width: abs(x1 - x0), height: abs(y1 - y0))
    }

    static var lastError = ""

    static func load() -> ViewTransform? {
        guard let reply = pc_engine_view_transform() else {
            lastError = "null reply"
            return nil
        }
        defer { pc_engine_string_free(reply) }
        let raw = String(cString: reply)
        guard let transform = ViewTransform(reply: raw) else {
            lastError = String(raw.prefix(140))
            return nil
        }
        lastError = ""
        return transform
    }
}

/// The live crop frame: a white rectangle and its document-pixel size. It is
/// presentation only; the engine does the crop.
struct CropOverlay: View {
    let rect: CGRect        // canvas-view points
    let sizeText: String

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                Rectangle()
                    .stroke(Color.white, lineWidth: 2)
                    .frame(width: max(rect.width, 1), height: max(rect.height, 1))
                    .offset(x: rect.minX, y: rect.minY)
                Text(sizeText)
                    .font(.caption)
                    .foregroundColor(.white)
                    .padding(3)
                    .background(Color.black.opacity(0.6))
                    .offset(x: rect.minX, y: max(rect.minY - 26, 0))
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .allowsHitTesting(false)
    }
}

struct AIBoxOverlay: View {
    let boxes: [AIBox]
    let transform: ViewTransform

    var body: some View {
        GeometryReader { geo in
            // Each box owns a full-size slot and is offset from the top-left.
            // Several `.position` siblings in one GeometryReader drifted on
            // CrossSwift (the second box landed a document-height too low).
            ZStack(alignment: .topLeading) {
                ForEach(boxes) { box in
                    let rect = self.rect(box, geo.size)
                    Rectangle()
                        .stroke(Color.green, lineWidth: 2)
                        .frame(width: rect.width, height: rect.height)
                        .offset(x: rect.minX, y: rect.minY)
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
    }

    private func rect(_ box: AIBox, _ size: CGSize) -> CGRect {
        guard transform.surfaceWidth > 0, transform.surfaceHeight > 0 else { return .zero }
        let x = (transform.originX + box.x * transform.docWidth * transform.scale) / transform.surfaceWidth
        let y = (transform.originY + box.y * transform.docHeight * transform.scale) / transform.surfaceHeight
        let w = box.width * transform.docWidth * transform.scale / transform.surfaceWidth
        let h = box.height * transform.docHeight * transform.scale / transform.surfaceHeight
        return CGRect(x: x * size.width, y: y * size.height,
                      width: w * size.width, height: h * size.height)
    }
}

struct AIPoseOverlay: View {
    let points: [AIPosePoint]
    let transform: ViewTransform

    var body: some View {
        GeometryReader { geo in
            AIPoseSkeletonView(
                joints: points.enumerated().map { index, point in
                    joint(index, point, geo.size)
                },
                size: geo.size
            )
        }
    }

    private func joint(_ id: Int, _ point: AIPosePoint, _ size: CGSize) -> AIPoseJoint {
        guard transform.surfaceWidth > 0, transform.surfaceHeight > 0 else {
            return AIPoseJoint(id: id, label: point.label, person: point.person, point: .zero)
        }
        let x = (transform.originX + point.x * transform.docWidth * transform.scale) / transform.surfaceWidth
        let y = (transform.originY + point.y * transform.docHeight * transform.scale) / transform.surfaceHeight
        return AIPoseJoint(
            id: id, label: point.label, person: point.person,
            point: CGPoint(x: x * size.width, y: y * size.height)
        )
    }
}

struct AIPanel: View {
    var close: () -> Void
    var onResult: ([AIBox], [AIPosePoint]) -> Void

    @State private var snapshot = AISnapshot()
    @State private var job: Int64 = 0
    @State private var maskApplied = false
    @State private var selectionApplied = false
    @State private var selectedRegion: Int?

    var body: some View {
        AIControlPanel(
            snapshot: snapshot,
            maskApplied: maskApplied,
            selectionApplied: selectionApplied,
            selectedRegion: selectedRegion,
            onDetect: { start($0) },
            onCancel: { apply(pc_ai_job_cancel(job)) },
            onApplyMask: { applyMask() },
            onApplySelection: { applySelection() },
            onSelectRegion: { applyRegion($0) },
            onClose: close
        )
    }

    private func start(_ kind: String) {
        job = kind.withCString { name in
            "{\"backend\":\"platform\"}".withCString { params in pc_ai_job_start(name, params) }
        }
        guard job > 0 else { return }
        maskApplied = false
        selectionApplied = false
        selectedRegion = nil
        #if os(Android)
        _ = kind.withCString { pc_ai_bridge_run(job, $0) }
        #endif
        apply(pc_ai_job_poll(job))
        // Platform jobs finish on the host's own thread; poll a few times so
        // the sheet shows the result without a manual refresh. Polls from an
        // older job are ignored by `apply` through the job id comparison.
        let id = job
        #if os(Android)
        for delay in [0.4, 1.0, 2.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                guard job == id else { return }
                apply(pc_ai_job_poll(id))
            }
        }
        #endif
    }

    private func applyMask() {
        guard job > 0 else { return }
        let result = pc_jni_ai_apply_mask(job)
        maskApplied = result == 0
        if result == 0 {
            _ = pc_engine_present()
            sharedCanvas.noteDocumentChanged()
        }
        apply(pc_ai_job_poll(job))
    }

    /// Turns the mask into the document selection: the next adjustment then
    /// touches only the person, while the layer's pixels stay unchanged.
    private func applySelection() {
        guard job > 0 else { return }
        let result = pc_jni_ai_apply_selection(job)
        selectionApplied = result == 0
        if result == 0 {
            _ = pc_engine_present()
            sharedCanvas.noteDocumentChanged()
        }
        apply(pc_ai_job_poll(job))
    }

    /// Turns one detected row into the document selection: a soft ellipse for
    /// a face and a soft rectangle for a person/torso. Pixels are untouched.
    private func applyRegion(_ index: Int) {
        guard job > 0 else { return }
        let result = pc_jni_ai_apply_region_selection(job, Int32(index))
        selectedRegion = result == 0 ? index : nil
        if result == 0 {
            _ = pc_engine_present()
            sharedCanvas.noteDocumentChanged()
        }
        apply(pc_ai_job_poll(job))
    }

    private func apply(_ reply: UnsafeMutablePointer<CChar>?) {
        guard let reply else { return }
        defer { pc_engine_string_free(reply) }
        if let next = AISnapshot(reply: String(cString: reply)) {
            snapshot = next
            if next.state == "done" && (!next.boxes.isEmpty || !next.points.isEmpty) {
                onResult(next.boxes, next.points)
            }
        }
    }
}

@MainActor
private let androidBatch = BatchController()
@MainActor private let androidNavigation = MobileNavigation()
@MainActor private var androidLibrary: MobileLibrary?
@MainActor private var androidBack: (() -> Bool)?

struct PhotoCraftDemoView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var library: MobileLibrary
    @ObservedObject private var navigation = androidNavigation
    @State private var showActions = false
    @State private var pendingOpen: MobileOpenRequest?
    @ObservedObject private var batch = androidBatch
    @State private var showBatch = false
    @ObservedObject private var canvas = SpikeCanvas.shared
    @State private var revision = 0
    @State private var engineStatus = "engine: idle"
    @State private var layers: [LayerRow] = []
    @State private var showLayers = false
    @State private var showAdjust = false
    @State private var showTransform = false
    @State private var showCamera = false
    @State private var showAI = false
    @State private var showText = false
    @State private var aiBoxes: [AIBox] = []
    @State private var aiPoints: [AIPosePoint] = []
    @State private var aiTransform: ViewTransform?
    @State private var layerStatus = ""
    @State private var zoom: Float = 1
    @State private var panX: Float = 0
    @State private var panY: Float = 0
    @State private var dragging = false
    @State private var dragBaseX: Float = 0
    @State private var dragBaseY: Float = 0
    @State private var cropMode = false
    @State private var cropViewRect: CGRect = .zero
    @State private var cropTransform: ViewTransform?
    @State private var moveMode = false
    @State private var moveTransform: ViewTransform?
    @State private var moveSentX = 0
    @State private var moveSentY = 0
    @State private var moveKey = ""
    @State private var moveReady = false

    var body: some View {
        productContent
            .alert("Open another document?", isPresented: Binding(
                get: { pendingOpen != nil }, set: { if !$0 { pendingOpen = nil } })) {
                Button("Cancel", role: .cancel) { pendingOpen = nil }
                Button("Discard and open", role: .destructive) {
                    if let request = pendingOpen { pendingOpen = nil; performOpen(request) }
                }
            } message: {
                Text("The current edit is still open. Save a project from the editor first if you want to keep its changes.")
            }
            .onAppear {
                androidBack = {
                    if showBatch {
                        if !batch.running && !batch.importing { showBatch = false }
                    } else if showCamera { showCamera = false }
                    else if showText { showText = false }
                    else if showAI { showAI = false }
                    else if showActions { showActions = false }
                    else if showLayers || showAdjust || showTransform { selectInspector(nil) }
                    else if navigation.editing { leaveEditor() }
                    else { return false }
                    return true
                }
            }
    }

    private var productContent: AnyView {
        AnyView(pageContent)
    }

    @ViewBuilder private var pageContent: some View {
        if showBatch {
            BatchPanel(batch: batch,
                       output: batch.outputRoot ?? NSTemporaryDirectory() + "/BatchResults",
                       pick: {
                           batch.importing = true
                           _ = "batch-select".withCString { pc_ui_bridge_request($0) }
                       }, open: { path in
                           library.add([path])
                           showBatch = false
                           requestOpen(path)
                       }, close: { showBatch = false })
        } else if showCamera {
            CameraPanelHost(close: { showCamera = false })
        } else if showText {
            TextPanel(close: { showText = false })
        } else if showAI {
            AIPanel(close: { showAI = false }, onResult: { boxes, points in
                // Keep the transform captured before the panel detached the
                // canvas; re-querying here would return "surface not attached".
                aiBoxes = boxes
                aiPoints = points
            })
        } else if !navigation.editing {
            MobileHome(library: library, hasSession: navigation.hasSession,
                resume: { navigation.editing = true }, importPhotos: {
                    library.importing = true
                    _ = "library-select".withCString { pc_ui_bridge_request($0) }
                }, openPhoto: { requestOpen($0) }, batch: {
                    batch.receive(library.selectedPaths)
                    showBatch = true
                }, camera: { showCamera = true }, openProject: { requestReplacement(.files) }, newProject: { requestOpen("") })
        } else {
            ZStack {
                mainContent
                    .allowsHitTesting(!showActions).accessibilityHidden(showActions)
                if showActions {
                    EditorFileActions(status: engineStatus,
                        open: { requestReplacement(.files) },
                        photo: { requestReplacement(.photo) },
                        batch: { showActions = false; showBatch = true },
                        save: { saveCurrentProject() }, export: { exportImage() },
                        close: { showActions = false }, fit: {
                            zoom = 1; panX = 0; panY = 0
                            sharedCanvas.setViewport(zoom: 1); showActions = false
                        }, zoomIn: {
                            zoom = min(zoom * 2, 8)
                            sharedCanvas.setViewport(zoom: zoom, panX: panX, panY: panY); showActions = false
                        }, zoomOut: {
                            zoom = max(zoom / 2, 0.2)
                            sharedCanvas.setViewport(zoom: zoom, panX: panX, panY: panY); showActions = false
                        })
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(colorScheme == .dark ? Color(white: 0.12) : Color(white: 0.98))
                }
            }.onAppear { navigation.hasSession = true }
        }
    }

    private func leaveEditor() {
        selectInspector(nil)
        cropMode = false
        moveMode = false
        navigation.editing = false
    }

    private func requestOpen(_ path: String) {
        requestReplacement(.document(path))
    }

    private func requestReplacement(_ request: MobileOpenRequest) {
        if navigation.hasSession { pendingOpen = request }
        else { performOpen(request) }
    }

    private func performOpen(_ request: MobileOpenRequest) {
        switch request {
        case .document(let path): openLibraryPhoto(path)
        case .files: _ = "open".withCString { pc_ui_bridge_request($0) }
        case .photo: _ = "photo".withCString { pc_ui_bridge_request($0) }
        }
    }

    private func openLibraryPhoto(_ path: String) {
        guard sharedCanvas.ensureDocument() else { library.error = "Cannot create an editing session."; return }
        let result: Int32
        if path.isEmpty { result = sharedCanvas.newDocument(width: 1600, height: 1200) }
        else if URL(fileURLWithPath: path).pathExtension.lowercased() == "pcraft" {
            result = path.withCString { pc_engine_open_pcraft_path($0) }
        } else { result = path.withCString { pc_engine_import_path($0) } }
        guard result == 0 else { library.error = "Cannot open this photo or project: \(result)"; return }
        navigation.projectPath = path.hasSuffix(".pcraft") ? path : nil
        showActions = false
        navigation.hasSession = true
        navigation.editing = true
        zoom = 1; panX = 0; panY = 0
        sharedCanvas.noteDocumentChanged()
        sharedCanvas.presentDocument()
        refreshLayers()
    }

    private func saveCurrentProject() {
        let path = navigation.projectPath ?? library.root.appendingPathComponent("Projects")
            .appendingPathComponent("Project-" + UUID().uuidString + ".pcraft").path
        do {
            try FileManager.default.createDirectory(at: URL(fileURLWithPath: path).deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            let result = path.withCString { pc_engine_save_pcraft_path($0) }
            if result == 0 {
                navigation.projectPath = path
                library.recordProject(path)
                engineStatus = "saved " + URL(fileURLWithPath: path).lastPathComponent
            } else { engineStatus = "save failed: \(result)" }
        } catch { engineStatus = "save failed: \(error.localizedDescription)" }
    }

    private func selectInspector(_ panel: EditorInspector?) {
        if panel != nil {
            // A panel changes the canvas viewport. End coordinate-based tools
            // before resizing so their pending frame cannot use stale pixels.
            cropMode = false
            cropViewRect = .zero
            cropTransform = nil
            moveMode = false
            moveReady = false
            dragging = false
        }
        showLayers = panel == .layers
        showAdjust = panel == .adjust
        showTransform = panel == .transform
        if panel == nil { sharedCanvas.restoreNavigationProxy() }
    }

    private var editorInspector: AnyView {
        if showLayers {
            return AnyView(LayersPanel(rows: layers, status: layerStatus,
                close: { selectInspector(nil) },
                run: { command, params in layerCommand(command, params) }))
        }
        if showAdjust {
            return AnyView(AdjustPanel(close: { selectInspector(nil) },
                run: { command, params in adjustCommand(command, params) }))
        }
        if showTransform {
            return AnyView(TransformPanel(
                layerID: layers.first(where: { $0.active })?.id,
                layerName: layers.first(where: { $0.active })?.name ?? "",
                unavailableReason: layers.first(where: { $0.active })?.transformUnavailableReason
                    ?? (layers.contains(where: { $0.active }) ? nil : "Select a layer first."),
                close: { selectInspector(nil) },
                run: { command, params in adjustCommand(command, params) }))
        }
        return AnyView(EmptyView())
    }

    private var mainContent: some View {
        VStack(spacing: 0) {
            EditorTopBar(documentSize: canvas.documentSize, undo: {
                engineStatus = runCommand("edit.undo", "{}")
                sharedCanvas.noteDocumentChanged()
                sharedCanvas.presentDocument()
                refreshLayers()
            }, redo: {
                engineStatus = runCommand("edit.redo", "{}")
                sharedCanvas.noteDocumentChanged()
                sharedCanvas.presentDocument()
                refreshLayers()
            }, back: { leaveEditor() }, files: { showActions = true })

            AdaptiveWorkspace(showsInspector: showLayers || showAdjust || showTransform) {
                ZStack {
                    AndroidNativeSurface(token: sharedCanvas.token, active: true, revision: revision)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .gesture(
                        DragGesture(minimumDistance: 2)
                            .onChanged { value in
                                if cropMode {
                                    let a = value.startLocation
                                    let b = value.location
                                    cropViewRect = CGRect(
                                        x: min(a.x, b.x), y: min(a.y, b.y),
                                        width: abs(b.x - a.x), height: abs(b.y - a.y)
                                    )
                                    return
                                }
                                if moveMode {
                                    if !dragging {
                                        dragging = true
                                        moveBegan(at: value.startLocation)
                                    }
                                    moveDrag(value.translation)
                                    return
                                }
                                if !dragging {
                                    dragging = true
                                    dragBaseX = panX
                                    dragBaseY = panY
                                }
                                let scale = Float(sharedCanvas.pixelScale)
                                panX = dragBaseX + Float(value.translation.width) * scale
                                panY = dragBaseY + Float(value.translation.height) * scale
                                sharedCanvas.setViewport(zoom: zoom, panX: panX, panY: panY)
                            }
                            .onEnded { _ in
                                dragging = false
                                if moveMode {
                                    moveReady = false
                                    refreshLayers()
                                }
                            }
                        )
                    if let transform = aiTransform, !aiBoxes.isEmpty {
                        AIBoxOverlay(boxes: aiBoxes, transform: transform)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .allowsHitTesting(false)
                    }
                    if let transform = aiTransform, !aiPoints.isEmpty {
                        AIPoseOverlay(points: aiPoints, transform: transform)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .allowsHitTesting(false)
                    }
                    if cropMode {
                        CropOverlay(rect: cropViewRect, sizeText: cropSizeText)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .allowsHitTesting(false)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } inspector: {
                editorInspector
            }
            if cropMode {
                HStack {
                    Button("Apply crop") { applyCrop() }.frame(minHeight: 48)
                    Button("Cancel") { cropMode = false; cropViewRect = .zero }.frame(minHeight: 48)
                    Text(cropSizeText).font(.caption).monospacedDigit()
                }
            }

            EditorToolBar(
                moving: moveMode,
                cropping: cropMode,
                inspector: showLayers ? .layers : (showAdjust ? .adjust : (showTransform ? .transform : nil)),
                layers: {
                    let opening = !showLayers
                    selectInspector(opening ? .layers : nil)
                    if opening { refreshLayers() }
                },
                move: {
                    moveMode.toggle()
                    if moveMode { cropMode = false; cropViewRect = .zero }
                    engineStatus = moveMode ? "移动：拖动画面里的图层" : "移动关闭"
                },
                transform: {
                    refreshLayers()
                    selectInspector(showTransform ? nil : .transform)
                },
                crop: {
                    if cropMode {
                        cropMode = false
                        cropViewRect = .zero
                    } else {
                        moveMode = false
                        beginCrop()
                    }
                },
                text: { showText = true },
                adjust: {
                    let opening = !showAdjust
                    selectInspector(opening ? .adjust : nil)
                    if opening { refreshLayers() }
                },
                ai: {
                    aiTransform = ViewTransform.load()
                    showAI = true
                }
            )

        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(MobileStyle.canvas)
    }

    private var statusLine: String {
        var text = engineStatus
        if !aiBoxes.isEmpty {
            text += " · AI \(aiBoxes.count) boxes"
        }
        if !aiPoints.isEmpty {
            text += " · \(aiPoints.count) points"
        }
        if aiTransform == nil && !aiBoxes.isEmpty {
            text += " · \(ViewTransform.lastError)"
        }
        return text
    }

    /// Document-pixel size of the frame the finger is drawing.
    @MainActor
    private var cropSizeText: String {
        guard let transform = cropTransform, cropViewRect.width >= 1 else { return "drag to crop" }
        let r = cropDocumentRect(transform)
        return "\(Int(r.width.rounded())) × \(Int(r.height.rounded())) px"
    }

    @MainActor
    private func cropDocumentRect(_ transform: ViewTransform) -> CGRect {
        let r = transform.documentRect(
            viewRect: cropViewRect,
            pointScale: sharedCanvas.pixelScale
        )
        let x0 = max(0, min(transform.docWidth, r.minX))
        let y0 = max(0, min(transform.docHeight, r.minY))
        let x1 = max(0, min(transform.docWidth, r.maxX))
        let y1 = max(0, min(transform.docHeight, r.maxY))
        return CGRect(x: min(x0, x1), y: min(y0, y1),
                      width: abs(x1 - x0), height: abs(y1 - y0))
    }

    @MainActor
    private func beginCrop() {
        // The transform must be read while the surface is attached; the demo
        // never detaches it for the crop frame.
        cropTransform = ViewTransform.load()
        cropViewRect = .zero
        cropMode = cropTransform != nil
        engineStatus = cropMode ? "crop: drag a frame on the canvas" : "crop: no view transform"
    }

    /// Start a move gesture: pick the topmost visible layer under the finger
    /// and make it the one the drag translates.
    @MainActor
    private func moveBegan(at start: CGPoint) {
        guard let transform = ViewTransform.load(), transform.scale > 0 else {
            engineStatus = "move: no view transform"
            moveReady = false
            return
        }
        moveTransform = transform
        moveSentX = 0
        moveSentY = 0
        moveKey = "move:\(Int(Date().timeIntervalSince1970 * 1000))"
        moveReady = true
        refreshLayers()
        let scale = sharedCanvas.pixelScale
        let x = (Double(start.x) * scale - transform.originX) / transform.scale
        let y = (Double(start.y) * scale - transform.originY) / transform.scale
        let hit = layers.first { row in
            guard row.visible, let bounds = row.bounds else { return false }
            return bounds.contains(CGPoint(x: x, y: y))
        }
        if let hit {
            _ = executeFull("layer.select", "{\"layer\":\(hit.id)}")
            engineStatus = "move: \(hit.name)"
        }
    }

    /// Translate the active layer by the part of the drag not sent yet, under
    /// one coalescing key so the whole gesture is a single undo step.
    @MainActor
    private func moveDrag(_ translation: CGSize) {
        guard moveReady, let transform = moveTransform, transform.scale > 0 else { return }
        let scale = sharedCanvas.pixelScale
        let totalX = Int((Double(translation.width) * scale / transform.scale).rounded())
        let totalY = Int((Double(translation.height) * scale / transform.scale).rounded())
        let dx = totalX - moveSentX
        let dy = totalY - moveSentY
        guard dx != 0 || dy != 0 else { return }
        moveSentX = totalX
        moveSentY = totalY
        _ = executeFull("layer.translate", "{\"dx\":\(dx),\"dy\":\(dy),\"coalesce\":\"\(moveKey)\"}")
        sharedCanvas.noteDocumentChanged()
        sharedCanvas.presentDocument()
    }

    @MainActor
    private func applyCrop() {
        guard let transform = cropTransform else {
            engineStatus = "crop: no view transform"
            return
        }
        let r = cropDocumentRect(transform)
        let x = Int(r.minX.rounded())
        let y = Int(r.minY.rounded())
        let w = Int(r.width.rounded())
        let h = Int(r.height.rounded())
        guard w > 0, h > 0 else {
            engineStatus = "crop: drag a frame first"
            return
        }
        let params = "{\"x\":\(x),\"y\":\(y),\"width\":\(w),\"height\":\(h)}"
        engineStatus = runCommand("image.crop", params)
        if engineStatus.contains("\"ok\":true") {
            sharedCanvas.noteDocumentSize(width: UInt32(w), height: UInt32(h))
        }
        sharedCanvas.noteDocumentChanged()
        zoom = 1
        panX = 0
        panY = 0
        sharedCanvas.setViewport(zoom: 1)
        sharedCanvas.presentDocument()
        cropMode = false
        cropViewRect = .zero
        sharedCanvas.refreshDocumentSize()
    }

    @MainActor
    private func refreshLayers() {
        sharedCanvas.refreshDocumentSize()
        guard let reply = executeFull("layer.list", "{\"flat\":true}") else {
            layerStatus = "layer.list returned nil"
            return
        }
        guard let data = reply.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (root["ok"] as? Bool) == true,
              let result = root["result"] as? [String: Any],
              let rows = result["layers"] as? [[String: Any]] else {
            layerStatus = String(reply.prefix(120))
            return
        }
        layers = rows.compactMap { row in
            guard let id = row["id"] as? Int else { return nil }
            return LayerRow(
                id: id,
                name: row["name"] as? String ?? "?",
                kind: row["kind"] as? String ?? "?",
                visible: row["visible"] as? Bool ?? true,
                active: row["active"] as? Bool ?? false,
                depth: row["depth"] as? Int ?? 0,
                opacity: row["opacity"] as? Double ?? 1,
                blend: row["blend"] as? String ?? "normal",
                locked: row["locked"] as? Bool ?? false,
                bounds: (row["bounds"] as? [Double]).flatMap { b in
                    b.count == 4 ? CGRect(x: b[0], y: b[1], width: b[2], height: b[3]) : nil
                }
            )
        }
        layerStatus = "\(layers.count) layers"
    }

    @MainActor
    private func adjustCommand(_ command: String, _ params: String) -> String? {
        let reply = executeFull(command, params)
        if let reply, !reply.contains("\"ok\":true") {
            layerStatus = String(reply.prefix(120))
        }
        if let reply, reply.contains("\"ok\":true") {
            sharedCanvas.noteDocumentChanged()
            sharedCanvas.presentDocument(previewLongEdge: 1024)
        }
        refreshLayers()
        return reply
    }

    private func layerCommand(_ command: String, _ params: String) {
        let reply = executeFull(command, params) ?? "nil"
        if !reply.contains("\"ok\":true") {
            layerStatus = String(reply.prefix(100))
        }
        sharedCanvas.noteDocumentChanged()
        sharedCanvas.presentDocument()
        refreshLayers()
        if reply.contains("\"ok\":true") {
            layerStatus = "\(command) · \(layers.count) layers"
        }
    }

    @MainActor
    private func executeFull(_ command: String, _ params: String) -> String? {
        guard sharedCanvas.ensureDocument() else { return nil }
        return command.withCString { command in
            params.withCString { params in
                guard let text = pc_engine_execute(command, params) else { return nil }
                defer { pc_engine_string_free(text) }
                return String(cString: text)
            }
        }
    }

    @MainActor
    /// Render the document to a JPEG in the app's cache and hand it to the
    /// activity, which inserts it into MediaStore. The engine session is
    /// thread-local, so the render runs on this main thread.
    private func exportImage() {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("Exports", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            engineStatus = "导出失败：\(error.localizedDescription)"
            return
        }
        let path = dir.appendingPathComponent("export-\(Int(Date().timeIntervalSince1970 * 1000)).jpg").path
        let bytes = path.withCString { pc_engine_export_jpeg($0) }
        guard bytes > 0 else {
            engineStatus = "导出失败：Jpeg \(bytes)"
            return
        }
        let published = path.withCString { pc_android_publish_image($0) }
        engineStatus = published == 0
            ? "已导出到相册 · \(bytes / 1024) KB"
            : "导出失败：相册 \(published) · \(path)"
    }

    private func runEngineSmoke(command: String) -> String {
        guard sharedCanvas.ensureDocument() else { return "engine create failed" }
        let result = command.withCString { command in
            "{}".withCString { params in
                guard let text = pc_engine_execute(command, params) else {
                    return "engine returned no result"
                }
                defer { pc_engine_string_free(text) }
                return String(cString: text)
            }
        }
        return result.count > 160 ? String(result.prefix(160)) + "…" : result
    }

    @MainActor
    private func runPcraftRoundtrip() -> String {
        guard sharedCanvas.ensureDocument() else { return "engine create failed" }
        guard let text = pc_engine_pcraft_roundtrip() else { return "roundtrip returned nil" }
        defer { pc_engine_string_free(text) }
        let result = String(cString: text)
        return result.count > 180 ? String(result.prefix(180)) + "…" : result
    }

    @MainActor
    private func runCommand(_ command: String, _ params: String) -> String {
        guard sharedCanvas.ensureDocument() else { return "engine create failed" }
        let result = command.withCString { command in
            params.withCString { params in
                guard let text = pc_engine_execute(command, params) else {
                    return "engine returned no result"
                }
                defer { pc_engine_string_free(text) }
                return String(cString: text)
            }
        }
        return result.count > 140 ? String(result.prefix(140)) + "…" : result
    }

    @MainActor
    private func runRenderProbe() -> String {
        guard sharedCanvas.ensureDocument() else { return "engine create failed" }
        guard let text = pc_engine_render_probe() else { return "render probe returned nil" }
        defer { pc_engine_string_free(text) }
        let result = String(cString: text)
        return result.count > 200 ? String(result.prefix(200)) + "…" : result
    }

    @MainActor
    private func showDocument() -> String {
        guard sharedCanvas.ensureDocument() else { return "engine create failed" }
        sharedCanvas.presentDocument()
        return "engine present queued (zero readback)"
    }
}

@MainActor @_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeCreate")
public func photocraftNativeCreate(_ env: UnsafeMutableRawPointer?, _ activity: UnsafeMutableRawPointer?,
                                  _ root: UnsafeMutableRawPointer?, _ editor: UInt8) -> Int64 {
    guard let chars = photocraft_jstring_utf8(env, root) else { return 0 }
    defer { photocraft_jstring_release(env, root, chars) }
    let library = MobileLibrary(root: URL(fileURLWithPath: String(cString: chars)))
    androidLibrary = library
    androidNavigation.editing = editor != 0
    androidNavigation.hasSession = false
    androidBatch.outputRoot = library.root.appendingPathComponent("BatchResults").path
    return AndroidHost.retain(root: AnyView(PhotoCraftDemoView(library: library)))
}

@MainActor @_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeNavigateBack")
public func photocraftNativeNavigateBack(_ env: UnsafeMutableRawPointer?, _ activity: UnsafeMutableRawPointer?) -> UInt8 {
    androidBack?() == true ? 1 : 0
}

// The JNI entries live in the C shim; Swift exports the Java_* names because
// the shim archive is linked with -exclude-libs and its symbols stay local.
@_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeAiBridgeInit")
public func photocraftAiBridgeInit(_ env: UnsafeMutableRawPointer?, _ activity: UnsafeMutableRawPointer?) {
    pc_jni_ai_init(env, activity)
}

@_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeAiSnapshotInfo")
public func photocraftAiSnapshotInfo(_ env: UnsafeMutableRawPointer?, _ self: UnsafeMutableRawPointer?) -> Int64 {
    pc_jni_ai_snapshot_info()
}

@_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeAiSnapshotInto")
public func photocraftAiSnapshotInto(_ env: UnsafeMutableRawPointer?, _ self: UnsafeMutableRawPointer?,
                                     _ handle: Int64, _ out: UnsafeMutableRawPointer?) -> Int32 {
    pc_jni_ai_snapshot_into(env, out)
}

@_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeAiComplete")
public func photocraftAiComplete(_ env: UnsafeMutableRawPointer?, _ self: UnsafeMutableRawPointer?,
                                 _ job: Int64, _ json: UnsafeMutableRawPointer?) {
    pc_jni_ai_complete(env, job, json)
}

@_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeAiCompleteMask")
public func photocraftAiCompleteMask(_ env: UnsafeMutableRawPointer?, _ self: UnsafeMutableRawPointer?,
                                     _ job: Int64, _ width: Int32, _ height: Int32,
                                     _ gray: UnsafeMutableRawPointer?) {
    pc_jni_ai_complete_mask(env, job, width, height, gray)
}

@MainActor @_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeAiApplyMask")
public func photocraftAiApplyMask(_ env: UnsafeMutableRawPointer?, _ self: UnsafeMutableRawPointer?,
                                  _ job: Int64) -> Int32 {
    let result = pc_jni_ai_apply_mask(job)
    if result == 0 {
        sharedCanvas.presentDocument()
    }
    return result
}

@MainActor @_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeAiApplySelection")
public func photocraftAiApplySelection(_ env: UnsafeMutableRawPointer?, _ self: UnsafeMutableRawPointer?,
                                       _ job: Int64) -> Int32 {
    let result = pc_jni_ai_apply_selection(job)
    if result == 0 {
        sharedCanvas.presentDocument()
    }
    return result
}

/// Starts the subject job from a Kotlin test hook; the panel's Subject button
/// uses the same C ABI path.
@MainActor @_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeStartSubject")
public func photocraftNativeStartSubject(_ env: UnsafeMutableRawPointer?,
                                         _ self: UnsafeMutableRawPointer?) -> Int64 {
    let job = "subject".withCString { name in
        "{\"backend\":\"platform\"}".withCString { params in pc_ai_job_start(name, params) }
    }
    guard job > 0 else { return job }
    _ = "subject".withCString { pc_ai_bridge_run(job, $0) }
    return job
}

@_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeAiFail")
public func photocraftAiFail(_ env: UnsafeMutableRawPointer?, _ self: UnsafeMutableRawPointer?,
                             _ job: Int64, _ message: UnsafeMutableRawPointer?) {
    pc_jni_ai_fail(env, job, message)
}

/// Kotlin hands over the SAF document's file descriptor; the engine reads it
/// through a duplicate, with no cache copy and no invented path.
@MainActor @_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativePickedDocumentFd")
public func photocraftNativePickedDocumentFd(
    _ env: UnsafeMutableRawPointer?,
    _ activity: UnsafeMutableRawPointer?,
    _ fd: Int32
) -> Int32 {
    guard sharedCanvas.ensureDocument() else { return -1 }
    let result = pc_engine_open_pcraft_fd(fd)
    if result == 0 {
        androidNavigation.projectPath = nil
        androidNavigation.editing = true
        androidNavigation.hasSession = true
        sharedCanvas.noteDocumentChanged()
        sharedCanvas.presentDocument()
    }
    return result
}

/// Kotlin hands over a SAF descriptor for a foreign file (PSD/PSB/photo) and
/// the shared importer makes it the active document.
@MainActor @_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeImportFd")
public func photocraftNativeImportFd(
    _ env: UnsafeMutableRawPointer?,
    _ activity: UnsafeMutableRawPointer?,
    _ fd: Int32
) -> Int32 {
    guard sharedCanvas.ensureDocument() else { return -1 }
    let result = pc_engine_import_fd(fd)
    if result == 0 {
        androidNavigation.projectPath = nil
        androidNavigation.editing = true
        androidNavigation.hasSession = true
        sharedCanvas.noteDocumentChanged()
        sharedCanvas.presentDocument()
    }
    return result
}

/// The same descriptor import after the person approved the pixel estimate.
@MainActor @_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeImportFdApproved")
public func photocraftNativeImportFdApproved(
    _ env: UnsafeMutableRawPointer?,
    _ activity: UnsafeMutableRawPointer?,
    _ fd: Int32
) -> Int32 {
    guard sharedCanvas.ensureDocument() else { return -1 }
    let result = pc_engine_import_fd_approved(fd)
    if result == 0 {
        androidNavigation.projectPath = nil
        androidNavigation.editing = true
        androidNavigation.hasSession = true
        sharedCanvas.noteDocumentChanged()
        sharedCanvas.presentDocument()
    }
    return result
}

/// The estimate behind the last refused import, or 0. Returning a number keeps
/// the JNI boundary free of jstring handling; Kotlin builds the dialog copy.
@_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeImportApprovalRequired")
public func photocraftNativeImportApprovalRequired(_ env: UnsafeMutableRawPointer?,
                                                   _ self: UnsafeMutableRawPointer?) -> Int64 {
    guard let text = pc_engine_import_approval() else { return 0 }
    defer { pc_engine_string_free(text) }
    let raw = String(cString: text)
    guard let data = raw.data(using: .utf8),
          let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          object["pending"] as? Bool == true,
          let required = object["required"] as? NSNumber else { return 0 }
    return required.int64Value
}

/// The capacity probe's two halves: save the active document to a scratch
/// bundle, then reopen that same bundle. No path crosses the JNI boundary.
private var capacityScratchPath: String {
    (NSTemporaryDirectory() as NSString).appendingPathComponent("capacity-out.pcraft")
}

@MainActor @_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeCapacitySave")
public func photocraftNativeCapacitySave(_ env: UnsafeMutableRawPointer?,
                                         _ self: UnsafeMutableRawPointer?) -> Int64 {
    let path = capacityScratchPath
    try? FileManager.default.removeItem(atPath: path)
    let result = path.withCString { pc_engine_save_pcraft_path($0) }
    guard result == 0 else { return -1 }
    let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int) ?? 0
    return Int64(size)
}

@MainActor @_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeCapacityReopen")
public func photocraftNativeCapacityReopen(_ env: UnsafeMutableRawPointer?,
                                           _ self: UnsafeMutableRawPointer?) -> Int32 {
    let result = capacityScratchPath.withCString { pc_engine_open_pcraft_path($0) }
    if result == 0 { sharedCanvas.presentDocument() }
    return result
}

/// Kotlin hands over the SAF `CreateDocument` descriptor; Rust writes the
/// `.pcraft` bytes through a duplicate of it.
@MainActor @_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeSavePcraftFd")
public func photocraftNativeSavePcraftFd(
    _ env: UnsafeMutableRawPointer?,
    _ activity: UnsafeMutableRawPointer?,
    _ fd: Int32
) -> Int32 {
    let result = pc_engine_save_pcraft_fd(fd)
    if result == 0 {
        print("PhotoCraftSpike save ok")
    }
    return result
}

/// Deliberate native crash inside the Rust library (S1-12).
@MainActor @_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeCrashRust")
public func photocraftNativeCrashRust(
    _ env: UnsafeMutableRawPointer?,
    _ activity: UnsafeMutableRawPointer?
) -> Int32 {
    pc_engine_crash_probe()
    return 0
}

/// Run a deliberate panic inside the command path and report whether the
/// FFI containment turned it into a JSON error (S1-04).
@MainActor @_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativePanicRust")
public func photocraftNativePanicRust(
    _ env: UnsafeMutableRawPointer?,
    _ activity: UnsafeMutableRawPointer?
) -> Int32 {
    let text = "debug.panic".withCString { id in
        "{}".withCString { params in pc_engine_execute(id, params) }
    }
    guard let text else { return -1 }
    defer { pc_engine_string_free(text) }
    let reply = String(cString: text)
    print("PhotoCraftSpike panic probe: \(reply)")
    return reply.contains("engine panicked") ? 1 : 0
}

/// Test hook: run one engine command from the JVM and log the reply. The
/// layers-panel script uses it so a device run leaves evidence in logcat.
@MainActor @_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeExecute")
public func photocraftNativeExecute(
    _ env: UnsafeMutableRawPointer?,
    _ activity: UnsafeMutableRawPointer?,
    _ command: UnsafeMutableRawPointer?,
    _ params: UnsafeMutableRawPointer?
) -> Int32 {
    guard let cmd = photocraft_jstring_utf8(env, command),
          let par = photocraft_jstring_utf8(env, params) else { return -2 }
    defer {
        photocraft_jstring_release(env, command, cmd)
        photocraft_jstring_release(env, params, par)
    }
    guard let reply = pc_engine_execute(cmd, par) else { return -1 }
    defer { pc_engine_string_free(reply) }
    let text = String(cString: reply)
    _ = text.withCString { pc_ime_log($0) }
    print("PhotoCraftExecute \(cmd): \(text.prefix(400))")
    sharedCanvas.noteDocumentChanged()
    sharedCanvas.presentDocument()
    return text.contains("\"ok\":true") ? 0 : 1
}

/// Deliberate Swift trap for the symbolication test (S1-12).
@MainActor @_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeCrashSwift")
public func photocraftNativeCrashSwift(
    _ env: UnsafeMutableRawPointer?,
    _ activity: UnsafeMutableRawPointer?
) -> Int32 {
    let missing: Int32? = nil
    return missing!
}

/// Camera-page album import: place a file copied from the picked URI into
/// the open project as a layer. Same journaled path as a capture, so the
/// project is never replaced by the picked photo.
@MainActor @_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativePlaceEmbedded")
public func photocraftNativePlaceEmbedded(
    _ env: UnsafeMutableRawPointer?,
    _ activity: UnsafeMutableRawPointer?,
    _ path: UnsafeMutableRawPointer?
) -> UInt8 {
    guard let chars = photocraft_jstring_utf8(env, path) else { return 0 }
    defer { photocraft_jstring_release(env, path, chars) }
    let params = "{\"path\":\(cameraJSONString(String(cString: chars)))}"
    let reply = "file.placeEmbedded".withCString { id in
        params.withCString { pc_engine_execute(id, $0) }
    }
    guard let reply else { return 0 }
    defer { pc_engine_string_free(reply) }
    let ok = String(cString: reply).contains("\"ok\":true")
    if ok {
        sharedCanvas.noteDocumentChanged()
        sharedCanvas.presentDocument()
    }
    return ok ? 1 : 0
}

/// Test hook: import a PSD/PSB or photo from a path and present it.
@MainActor @_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeImportPath")
public func photocraftNativeImportPath(
    _ env: UnsafeMutableRawPointer?,
    _ activity: UnsafeMutableRawPointer?,
    _ path: UnsafeMutableRawPointer?
) -> Int32 {
    guard let chars = photocraft_jstring_utf8(env, path) else { return -2 }
    defer { photocraft_jstring_release(env, path, chars) }
    let result = pc_engine_import_path(chars)
    if result == 0 {
        sharedCanvas.noteDocumentChanged()
        sharedCanvas.presentDocument()
    }
    return result
}

/// Test hook: composited pixels of the active document, as the render probe
/// reports them. Lets a device script prove a slider changed the canvas.
@MainActor @_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeRenderProbe")
public func photocraftNativeRenderProbe(
    _ env: UnsafeMutableRawPointer?,
    _ activity: UnsafeMutableRawPointer?
) -> UnsafeMutableRawPointer? {
    guard let text = pc_engine_render_probe() else { return nil }
    defer { pc_engine_string_free(text) }
    return photocraft_jstring_new(env, text)
}

/// Length of the newest live-view JPEG, or 0 before the first frame. A headless
/// Wi-Fi check reads this twice to prove the stream is delivering, not just on.
@MainActor @_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeLiveFrameBytes")
public func photocraftNativeLiveFrameBytes(
    _ env: UnsafeMutableRawPointer?,
    _ activity: UnsafeMutableRawPointer?
) -> Int32 {
    let needed = pc_camera_live_frame(nil, 0)
    let bytes = needed < 0 ? -needed : needed
    return Int32(min(bytes, Int64(Int32.max)))
}

/// Same dispatch as `nativeExecute`, but hands the reply back so a headless
/// harness can log the JSON (camera state, layer rows) without the UI.
@MainActor @_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeExecuteText")
public func photocraftNativeExecuteText(
    _ env: UnsafeMutableRawPointer?,
    _ activity: UnsafeMutableRawPointer?,
    _ command: UnsafeMutableRawPointer?,
    _ params: UnsafeMutableRawPointer?
) -> UnsafeMutableRawPointer? {
    guard let cmd = photocraft_jstring_utf8(env, command),
          let par = photocraft_jstring_utf8(env, params) else { return nil }
    defer {
        photocraft_jstring_release(env, command, cmd)
        photocraft_jstring_release(env, params, par)
    }
    guard let reply = pc_engine_execute(cmd, par) else { return nil }
    defer { pc_engine_string_free(reply) }
    return photocraft_jstring_new(env, reply)
}

/// Kept for regression: opens a real path (tests and host tools).
@MainActor @_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativePickedDocument")
public func photocraftNativePickedDocument(
    _ env: UnsafeMutableRawPointer?,
    _ activity: UnsafeMutableRawPointer?,
    _ path: UnsafeMutableRawPointer?
) -> Int32 {
    guard let chars = photocraft_jstring_utf8(env, path) else { return -2 }
    defer { photocraft_jstring_release(env, path, chars) }
    let result = pc_engine_open_pcraft_path(chars)
    if result == 0 {
        sharedCanvas.presentDocument()
    }
    return result
}

/// Receives app-owned paths after the scoped Android picker finishes copying.
@MainActor @_cdecl("Java_dev_photocraft_mobile_PhotoCraftActivity_nativeBatchPicked")
public func photocraftNativeBatchPicked(
    _ env: UnsafeMutableRawPointer?, _ activity: UnsafeMutableRawPointer?,
    _ payload: UnsafeMutableRawPointer?
) {
    guard let chars = photocraft_jstring_utf8(env, payload) else { return }
    defer { photocraft_jstring_release(env, payload, chars) }
    guard let data = String(cString: chars).data(using: .utf8),
          let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let paths = value["paths"] as? [String] else {
        androidBatch.receive([], error: "Cannot read the selected photo list.")
        return
    }
    if value["library"] as? Bool == true {
        androidLibrary?.importing = false
        androidLibrary?.add(paths)
        if let error = value["error"] as? String, !error.isEmpty { androidLibrary?.error = error }
    } else {
        androidBatch.outputRoot = value["output"] as? String ?? androidBatch.outputRoot
        androidBatch.receive(paths, error: value["error"] as? String ?? "")
    }
}
