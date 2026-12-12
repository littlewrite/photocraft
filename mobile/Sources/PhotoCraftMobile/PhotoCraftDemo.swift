import SwiftUI
import Dispatch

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

@_silgen_name("pc_engine_document_id")
private func pc_engine_document_id() -> UInt64

@_silgen_name("pc_engine_history")
private func pc_engine_history() -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_engine_start_transform")
private func pc_engine_start_transform(_ params: UnsafePointer<CChar>) -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_engine_poll_transform")
private func pc_engine_poll_transform(_ job: UInt64) -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_engine_start_import_path")
private func pc_engine_start_import_path(_ path: UnsafePointer<CChar>) -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_engine_poll_import")
private func pc_engine_poll_import(_ job: UInt64) -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_engine_cancel_job")
private func pc_engine_cancel_job(_ job: UInt64) -> Int32

@_silgen_name("pc_engine_execute_preserving_frame")
private func pc_engine_execute_preserving_frame(_ command: UnsafePointer<CChar>, _ params: UnsafePointer<CChar>) -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_engine_request_adjustment_preview")
private func pc_engine_request_adjustment_preview(_ longEdge: UInt32) -> Int32

@_silgen_name("pc_engine_poll_adjustment_preview")
private func pc_engine_poll_adjustment_preview() -> Int32

@_silgen_name("pc_engine_request_compare_preview")
private func pc_engine_request_compare_preview(_ longEdge: UInt32) -> Int32

@_silgen_name("pc_engine_poll_compare_preview")
private func pc_engine_poll_compare_preview() -> Int32

@_silgen_name("pc_engine_cancel_compare_preview")
private func pc_engine_cancel_compare_preview()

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

// Platform service bridge C ABIs. Declared on every platform; the concrete
// implementation is supplied by each host's native module (Android: ai_jni.cpp,
// Harmony: the product NAPI module). Keeping the declaration unconditional lets
// the one shared SwiftUI source compile for Android and Harmony alike.
@_silgen_name("pc_ime_log")
private func pc_ime_log(_ text: UnsafePointer<CChar>?)
@_silgen_name("pc_ui_bridge_request")
private func pc_ui_bridge_request(_ what: UnsafePointer<CChar>?) -> Int32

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

/// AI result handoff. Turning a finished ML Kit job into a mask or a selection
/// lives in Android's `ai_jni.cpp`, so the shared panel reaches it through one
/// seam per platform instead of calling the JNI helper directly. A platform with
/// no AI bridge answers -1, and the panel keeps its buttons disabled through
/// `aiAvailable` rather than reporting a success it did not have.
#if os(Android)
@inline(__always) private func platformApplyMask(_ job: Int64) -> Int32 { pc_jni_ai_apply_mask(job) }
@inline(__always) private func platformApplySelection(_ job: Int64) -> Int32 { pc_jni_ai_apply_selection(job) }
@inline(__always) private func platformApplyRegionSelection(_ job: Int64, _ index: Int32) -> Int32 {
    pc_jni_ai_apply_region_selection(job, index)
}
#else
@inline(__always) private func platformApplyMask(_ job: Int64) -> Int32 { -1 }
@inline(__always) private func platformApplySelection(_ job: Int64) -> Int32 { -1 }
@inline(__always) private func platformApplyRegionSelection(_ job: Int64, _ index: Int32) -> Int32 { -1 }
#endif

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
    @Published private(set) var editorCommandBusy = false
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
    private var scheduledPresent: DispatchWorkItem?
    private var pendingAdjustmentEdge: UInt32?
    private var comparePending = false
    private var comparing = false
    private var transformQueue: [(String, String, UInt64, UInt64, (String?) -> Void)] = []
    private var activeTransform: UInt64?
    private var importGeneration = 0
    private var activeImport: UInt64?
    private(set) var usesAdjustmentPreview = false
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
        if !proxyReady { proxyLongEdge = 0 }
        if attached {
            presentDocument()
            if pendingAdjustmentEdge != nil { schedulePresent() }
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
            if attached { presentDocument() }
        }
        if result == 0 {
            surfaceWidth = width
            surfaceHeight = height
            needsPresent = docReady
            // A resize replaces the swapchain, whose contents are undefined
            // until the next draw. Hosts without a permanent vsync pump
            // (Harmony) need that frame scheduled here.
            schedulePresent()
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
        scheduledPresent?.cancel()
        scheduledPresent = nil
        comparePending = false
        comparing = false
        pc_engine_detach()
        attached = false
        needsPresent = false
    }

    func surfaceRenderFrame() -> Int32 {
        guard attached else { return 500 }
        if comparePending {
            switch pc_engine_poll_compare_preview() {
            case 0:
                comparePending = false
                comparing = true
                needsPresent = false
                lastStatus = "compare shown"
                return 0
            case 1:
                schedulePresent()
                return 500
            default:
                comparePending = false
            }
        }
        if let edge = pendingAdjustmentEdge {
            switch pc_engine_poll_adjustment_preview() {
            case 0:
                pendingAdjustmentEdge = nil
                proxyReady = true
                proxyLongEdge = edge
                needsPresent = true
            case 1:
                schedulePresent()
                if !needsPresent { return 500 }
            case 2:
                pendingAdjustmentEdge = nil
                proxyReady = pc_engine_proxy_ready() == 1
                if !proxyReady {
                    presentDocument(previewLongEdge: edge)
                }
            default:
                _ = buildProxy(longEdge: edge)
                needsPresent = true
            }
        }
        guard needsPresent else { return 500 }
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
        cancelImport()
        let started = Date()
        let result = pc_engine_create(width, height)
        pendingAdjustmentEdge = nil
        usesAdjustmentPreview = false
        docReady = result == 0
        needsPresent = docReady
        proxyReady = false
        proxyLongEdge = 0
        docLongEdge = max(width, height)
        lastStatus = "file.new \(width)x\(height) -> \(result) in \(Int(Date().timeIntervalSince(started) * 1000)) ms"
        return result
    }

    /// Decode `path` on the engine worker and make it the active document.
    /// `completion` runs on the main thread with the engine reply.
    func importDocument(path: String, completion: @escaping (String?) -> Void) {
        cancelImport()
        importGeneration &+= 1
        let generation = importGeneration
        let reply = path.withCString { pc_engine_start_import_path($0) }
        guard let reply else {
            completion("{\"ok\":false,\"error\":\"The import could not be started.\"}")
            return
        }
        let text = String(cString: reply)
        pc_engine_string_free(reply)
        guard let data = text.data(using: .utf8),
              let envelope = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            completion("{\"ok\":false,\"error\":\"Invalid import response.\"}")
            return
        }
        if let job = envelope["job"] as? UInt64 {
            activeImport = job
            pollImport(job, generation: generation, completion: completion)
        } else {
            finishImport(text, completion: completion)
        }
    }

    private func pollImport(_ job: UInt64, generation: Int, completion: @escaping (String?) -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.016) { [weak self] in
            guard let self, self.importGeneration == generation else { return }
            guard let reply = pc_engine_poll_import(job) else {
                self.pollImport(job, generation: generation, completion: completion)
                return
            }
            let text = String(cString: reply)
            pc_engine_string_free(reply)
            self.activeImport = nil
            self.finishImport(text, completion: completion)
        }
    }

    private func finishImport(_ reply: String?, completion: (String?) -> Void) {
        // The engine drops the old navigation proxy when the open lands.
        noteDocumentChanged()
        completion(reply)
    }

    func cancelImport() {
        importGeneration &+= 1
        if let activeImport {
            _ = pc_engine_cancel_job(activeImport)
            self.activeImport = nil
        }
    }

    /// Build the bounded navigation proxy for a large document. A continuous
    /// edit passes a smaller long edge so a 45 MP document previews without a
    /// 100 ms main-thread composite per tick; the panel restores 2048 on close.
    @discardableResult
    func buildProxy(longEdge: UInt32 = 2048) -> Int32 {
        guard attached, docReady else { return -1 }
        let started = Date()
        pendingAdjustmentEdge = nil
        usesAdjustmentPreview = false
        let result = pc_engine_build_proxy_sized(longEdge)
        proxyReady = result == 0
        if proxyReady { proxyLongEdge = longEdge }
        lastStatus = "proxy \(result == 0 ? "built" : "failed") in \(Int(Date().timeIntervalSince(started) * 1000)) ms"
        return result
    }

    /// Keep the canvas state in sync after an edit using the regular compositor.
    func noteDocumentChanged() {
        pendingAdjustmentEdge = nil
        usesAdjustmentPreview = false
        proxyReady = false
        proxyLongEdge = 0
    }

    func presentEngineChange() {
        proxyReady = false
        presentDocument()
    }

    /// A crop changes the canvas size the proxy threshold is keyed to.
    func noteDocumentSize(width: UInt32, height: UInt32) {
        docLongEdge = max(width, height)
        noteDocumentChanged()
    }

    func presentDocument(previewLongEdge: UInt32 = 2048) {
        guard ensureDocument() else { return }
        refreshDocumentSize()
        if attached, !proxyReady, pendingAdjustmentEdge == nil {
            if !requestAdjustmentPreview(longEdge: previewLongEdge) {
                // The synchronous proxy branch does not schedule a frame on
                // its own. Hosts without a permanent vsync pump (Harmony)
                // would leave needsPresent unconsumed and show a black canvas
                // after opening a document. requestAdjustmentPreview already
                // schedules for the async branch; schedulePresent de-dupes.
                _ = buildProxy(longEdge: previewLongEdge)
            }
        }
        needsPresent = true
        // Guarantee the first present is consumed on every host. Android/iOS
        // also run an external frame pump, but schedulePresent() is idempotent
        // and only advances this frame by ~16 ms, so there is no double draw.
        schedulePresent()
    }

    /// Keep edits serialized on the session thread while transform pixels are
    /// computed from an immutable document snapshot on the engine worker.
    func enqueueTransform(params: String, completion: @escaping (String?) -> Void) {
        enqueueEditorCommand("edit.transform", params: params, completion: completion)
    }

    func enqueueHistoryChange(_ command: String, completion: @escaping (String?) -> Void) {
        enqueueEditorCommand(command, params: "{}", completion: completion)
    }

    private func enqueueEditorCommand(_ command: String, params: String, completion: @escaping (String?) -> Void) {
        guard transformQueue.count < 8 else {
            completion("{\"ok\":false,\"error\":\"Too many edit actions are queued.\"}")
            return
        }
        transformQueue.append((command, params, pc_engine_document_id(), DispatchTime.now().uptimeNanoseconds, completion))
        if !editorCommandBusy { editorCommandBusy = true }
        startNextEditorCommand()
    }

    private func startNextEditorCommand() {
        guard activeTransform == nil else { return }
        guard !transformQueue.isEmpty else {
            editorCommandBusy = false
            return
        }
        let (command, params, documentID, startedAt, completion) = transformQueue.removeFirst()
        guard pc_engine_document_id() == documentID else {
            completion("{\"ok\":false,\"error\":\"The active document changed before the edit started.\"}")
            startNextEditorCommand()
            return
        }
        if command == "edit.transform" {
            let reply = params.withCString { pc_engine_start_transform($0) }
            guard let reply else {
                completion("{\"ok\":false,\"error\":\"The transform could not be started.\"}")
                startNextEditorCommand()
                return
            }
            let text = String(cString: reply)
            pc_engine_string_free(reply)
            guard let data = text.data(using: .utf8),
                  let envelope = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                completion("{\"ok\":false,\"error\":\"Invalid transform response.\"}")
                startNextEditorCommand()
                return
            }
            if let job = envelope["job"] as? UInt64 {
                activeTransform = job
                pollTransform(job, documentID: documentID, startedAt: startedAt, completion: completion)
            } else {
                finishEditorCommand(text, command: command, documentID: documentID, startedAt: startedAt, completion: completion)
                startNextEditorCommand()
            }
            return
        }
        let reply = command.withCString { command in
            params.withCString { pc_engine_execute(command, $0) }
        }
        let text = reply.map { String(cString: $0) }
        if let reply { pc_engine_string_free(reply) }
        finishEditorCommand(text, command: command, documentID: documentID, startedAt: startedAt, completion: completion)
        startNextEditorCommand()
    }

    private func pollTransform(_ job: UInt64, documentID: UInt64, startedAt: UInt64, completion: @escaping (String?) -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.016) { [weak self] in
            guard let self, self.activeTransform == job else { return }
            guard let reply = pc_engine_poll_transform(job) else {
                self.pollTransform(job, documentID: documentID, startedAt: startedAt, completion: completion)
                return
            }
            let text = String(cString: reply)
            pc_engine_string_free(reply)
            self.activeTransform = nil
            self.finishEditorCommand(text, command: "edit.transform", documentID: documentID, startedAt: startedAt, completion: completion)
            self.startNextEditorCommand()
        }
    }

    private func finishEditorCommand(_ reply: String?, command: String, documentID: UInt64, startedAt: UInt64,
                                    completion: (String?) -> Void) {
        guard pc_engine_document_id() == documentID else {
            completion(reply)
            return
        }
        if reply?.contains("\"ok\":true") == true {
            if command == "edit.undo" || command == "edit.redo" {
                presentHistoryChange()
            } else if command == "edit.transform" {
                if !requestAdjustmentPreview(longEdge: 1024) {
                    noteDocumentChanged()
                    presentDocument(previewLongEdge: 1024)
                }
            }
        }
        let elapsed = (DispatchTime.now().uptimeNanoseconds - startedAt) / 1_000_000
        #if os(Android)
        "ui \(command) completion in \(elapsed) ms".withCString { pc_ime_log($0) }
        #endif
        completion(reply)
    }

    @discardableResult
    func requestAdjustmentPreview(longEdge: UInt32) -> Bool {
        guard attached, docReady, pc_engine_request_adjustment_preview(longEdge) == 0 else { return false }
        usesAdjustmentPreview = true
        pendingAdjustmentEdge = longEdge
        schedulePresent()
        return true
    }

    /// Show the opening snapshot while the control is held.
    @discardableResult
    func beginCompare() -> Bool {
        guard attached, docReady, !comparePending, !comparing else { return false }
        guard pc_engine_request_compare_preview(2048) == 0 else { return false }
        comparePending = true
        schedulePresent()
        return true
    }

    func endCompare() {
        guard comparePending || comparing else { return }
        pc_engine_cancel_compare_preview()
        comparePending = false
        needsPresent = needsPresent || comparing
        comparing = false
        schedulePresent()
    }

    func presentHistoryChange() {
        // Undo and redo are discrete actions, not a drag: show the navigation
        // resolution again instead of leaving the smaller edit preview up.
        if usesAdjustmentPreview, requestAdjustmentPreview(longEdge: 2048) { return }
        noteDocumentChanged()
        presentDocument()
    }

    /// After a panel that previewed at a smaller proxy, rebuild at navigation
    /// resolution so the canvas does not stay soft. Always asks for one frame:
    /// the panel covered the window surface on some hosts, and a host without a
    /// permanent vsync pump (Harmony) would otherwise leave it black until the
    /// next edit scheduled a frame.
    func restoreNavigationProxy() {
        guard attached, docReady else { return }
        if (pendingAdjustmentEdge ?? proxyLongEdge) != 2048 {
            if usesAdjustmentPreview, requestAdjustmentPreview(longEdge: 2048) { return }
            _ = buildProxy(longEdge: 2048)
        }
        needsPresent = true
        schedulePresent()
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
        schedulePresent()
        return result
    }

    private func schedulePresent() {
        guard scheduledPresent == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.scheduledPresent = nil
            _ = self.surfaceRenderFrame()
        }
        scheduledPresent = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.016, execute: work)
    }
}

@MainActor
enum CanvasSession {
    static let shared = CanvasController()
}

@MainActor
var sharedCanvas: CanvasController { CanvasSession.shared }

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
    var batch: ([String]) -> Void
    var openLibrary: () -> Void = {}
    var openProjects: () -> Void = {}

    @State private var snapshot = CameraSnapshot()
    @State private var note = ""
    @State private var requestedLive = false
    @State private var livePath: String?
    @State private var lastLiveData: Data?
    @State private var liveSlot = 0
    @State private var captures: [String] = []
    /// Which body the page drives. The device camera publishes through a
    /// mailbox folder under the app root; the Kotlin side owns CameraX.
    @State private var source: CameraSource = .tether
    @State private var localState = LocalCameraState()
    @State private var localFramePath: String?
    @State private var localFrameSeq = -1
    @State private var localCaptures: [String] = []
    @State private var phase: Phase = .discovery
    @State private var startedFromDiscovery = false

    private enum Phase { case discovery, monitor }

    var body: some View {
        Group {
            if phase == .discovery { discovery } else { monitor }
        }
    }

    private var discovery: some View {
        // The camera is a root tab: 图库/相机/项目 switch the page, so the
        // discovery page has no close button of its own.
        CameraDiscoveryView(
            connect: { host, port in
                let params = "{\"mode\":\"wifi\",\"host\":\(cameraJSONString(host)),\"port\":\(port)}"
                source = .tether
                startedFromDiscovery = true
                captures.removeAll()
                apply(cameraCommand("camera.open", params))
                phase = .monitor
            },
            useLocal: {
                source = .local
                phase = .monitor
            },
            simulate: {
                source = .tether
                startedFromDiscovery = true
                captures.removeAll()
                apply(cameraCommand("camera.open"))
                phase = .monitor
            },
            resume: { phase = .monitor },
            connectedName: snapshot.connected ? snapshot.model : "",
            error: snapshot.error,
            openLibrary: openLibrary,
            openProjects: openProjects
        )
    }

    private var monitor: some View {
        CameraPanel(
            snapshot: snapshot,
            status: $note,
            close: { phase = .discovery },
            discover: { phase = .discovery },
            resume: {
                guard source == .tether else { return }
                if startedFromDiscovery { startedFromDiscovery = false }
                else { resumeCamera() }
            },
            open: { captures.removeAll(); apply(cameraCommand("camera.open")) },
            connect: { host, port in
                let params = "{\"mode\":\"wifi\",\"host\":\(cameraJSONString(host)),\"port\":\(port)}"
                captures.removeAll()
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
                if source == .local {
                    pollLocalCamera()
                    return
                }
                drainEvents()
                if !snapshot.connected {
                    requestedLive = false
                } else if !snapshot.live && !snapshot.pending && !requestedLive {
                    requestedLive = true
                    apply(cameraCommand("camera.liveView", "{\"on\":true}"))
                }
            },
            sessionCount: source == .local ? localCaptures.count : captures.count,
            batchSession: { batch(source == .local ? localCaptures : captures) },
            source: source,
            showsSourceSwitch: false,
            setSource: { switchCameraSource($0) },
            local: localState,
            localPreview: { _, _ in
                if let localFramePath {
                    return AnyView(Image(localFramePath).resizable())
                }
                return AnyView(Color.black)
            },
            captureLocal: { _ = localCameraCommand("{\"op\":\"capture\"}") },
            switchLocalLens: { _ = localCameraCommand("{\"op\":\"lens\"}") },
            cycleLocalFlash: { _ = localCameraCommand("{\"op\":\"flash\"}") },
            setLocalEV: { value in
                _ = localCameraCommand(String(format: "{\"op\":\"ev\",\"value\":%.2f}", value))
            },
            focusLocal: { point in
                _ = localCameraCommand(String(format: "{\"op\":\"focus\",\"x\":%.4f,\"y\":%.4f}",
                                              point.x, point.y))
            }
        )
        .onChange(of: snapshot.file) { _, file in
            if !file.isEmpty, !captures.contains(file) { captures.append(file) }
        }
        .onAppear {
            if source == .local {
                localFrameSeq = -1
                _ = localCameraCommand("{\"op\":\"start\"}")
            }
        }
        .onDisappear {
            if source == .local {
                _ = localCameraCommand("{\"op\":\"stop\"}")
            }
        }
    }

    /// One body at a time. Leaving 本机 stops CameraX so the sensor is not held
    /// while the page shows the tether.
    private func switchCameraSource(_ next: CameraSource) {
        guard next != source else { return }
        source = next
        if next == .local {
            localFrameSeq = -1
            _ = localCameraCommand("{\"op\":\"start\"}")
        } else {
            _ = localCameraCommand("{\"op\":\"stop\"}")
        }
    }

    private func localCameraCommand(_ json: String) -> Int32 {
        json.withCString { pc_ui_bridge_request($0) }
    }

    /// Kotlin publishes `state.json` and alternating frame files; the shared
    /// page reads them on its own poll tick. The frame is copied to the app's
    /// own slots because CrossSwift's `Image(path)` cache reloads per path.
    private func pollLocalCamera() {
        guard let dir = androidLibrary?.root.appendingPathComponent("LocalCamera", isDirectory: true),
              let data = try? Data(contentsOf: dir.appendingPathComponent("state.json")),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }
        var next = LocalCameraState()
        next.available = root["available"] as? Bool ?? false
        next.running = root["running"] as? Bool ?? false
        next.error = root["error"] as? String ?? ""
        next.lens = root["lens"] as? String ?? "后置"
        next.flash = root["flash"] as? String ?? "关"
        next.ev = root["ev"] as? Double ?? 0
        next.shots = root["shots"] as? Int ?? 0
        next.file = root["file"] as? String ?? ""
        next.name = root["name"] as? String ?? ""
        next.bytes = root["bytes"] as? Int ?? 0
        if next != localState { localState = next }
        if !next.file.isEmpty, !localCaptures.contains(next.file) {
            localCaptures.append(next.file)
        }

        let seq = root["frame"] as? Int ?? 0
        guard seq > 0, seq != localFrameSeq,
              let name = root["framePath"] as? String,
              let frame = try? Data(contentsOf: dir.appendingPathComponent(name)) else { return }
        localFrameSeq = seq
        let frames = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("LocalFrames", isDirectory: true)
        try? FileManager.default.createDirectory(at: frames, withIntermediateDirectories: true)
        let slot = (liveSlot + 1) % 2
        liveSlot = slot
        let url = frames.appendingPathComponent("local-\(slot).jpg")
        do {
            try frame.write(to: url, options: .atomic)
            localFramePath = url.path
        } catch {
            // The next frame retries; the previous one keeps showing.
        }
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
        captures.removeAll()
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

    /// A document pixel in canvas-view points, by the same surface ratio the
    /// AI overlays use. Used to draw a committed selection outline.
    func viewPoint(_ point: CGPoint, in size: CGSize) -> CGPoint {
        guard surfaceWidth > 0, surfaceHeight > 0 else { return .zero }
        let x = (originX + Double(point.x) * scale) / surfaceWidth * Double(size.width)
        let y = (originY + Double(point.y) * scale) / surfaceHeight * Double(size.height)
        return CGPoint(x: x, y: y)
    }

    func viewRect(_ rect: CGRect, in size: CGSize) -> CGRect {
        let a = viewPoint(CGPoint(x: rect.minX, y: rect.minY), in: size)
        let b = viewPoint(CGPoint(x: rect.maxX, y: rect.maxY), in: size)
        return CGRect(x: min(a.x, b.x), y: min(a.y, b.y),
                      width: abs(b.x - a.x), height: abs(b.y - a.y))
    }

    /// A canvas-view point in document pixels (the inverse of `viewPoint`).
    func documentPoint(_ point: CGPoint, pointScale: Double) -> CGPoint {
        guard scale > 0 else { return .zero }
        return CGPoint(x: (Double(point.x) * pointScale - originX) / scale,
                       y: (Double(point.y) * pointScale - originY) / scale)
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

/// A selection's shape in document pixels: a drawn rect/polygon, or a detected
/// region. Kept here so the shared source draws the same marching-ants outline
/// as the iOS reference for rect/lasso selections.
enum DrawnSelectionShape {
    case rect(CGRect)
    case ellipse(CGRect)
    case polygon([CGPoint])
}

/// Marching-ants outline: a black dashed casing under a white one, so the
/// selection stays visible on light and dark photos. Committed shapes map
/// through the live viewport; the in-progress drag is already in view points.
struct SelectionOutlineView: View {
    var shape: DrawnSelectionShape?
    var bounds: CGRect?
    var dragRect: CGRect?
    var dragPoints: [CGPoint]
    var revision: Int = 0

    @State private var transform: ViewTransform?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Both strokes are siblings of the canvas-side ZStack rather
                // than a ZStack of their own: a container whose only children
                // are vector paths collapses to zero size in the non-Apple
                // hosts, so the casing plus core has to stay flat.
                if let path = outlinePath(in: geo.size) {
                    path.stroke(Color.black.opacity(0.65),
                                style: StrokeStyle(lineWidth: 3, dash: [6, 4]))
                    path.stroke(Color.white,
                                style: StrokeStyle(lineWidth: 1.4, dash: [6, 4]))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("选区轮廓")
        .accessibilityIdentifier("editor.selection.outline")
        .onAppear(perform: load)
        .onChange(of: revision) { _, _ in load() }
    }

    /// The shape to stroke: the in-progress drag in view points, else the
    /// committed selection mapped through the live viewport.
    private func outlinePath(in size: CGSize) -> Path? {
        if let dragRect { return Path(dragRect) }
        if dragPoints.count > 1 { return polygonPath(dragPoints) }
        guard let transform else { return nil }
        return committedPath(transform, size)
    }

    private func load() {
        guard let transform = ViewTransform.load() else { return }
        self.transform = transform
    }

    private func polygonPath(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for point in points.dropFirst() { path.addLine(to: point) }
        path.closeSubpath()
        return path
    }

    private func committedPath(_ transform: ViewTransform, _ size: CGSize) -> Path {
        switch shape {
        case .rect(let rect):
            return Path(transform.viewRect(rect, in: size))
        case .ellipse(let rect):
            var path = Path()
            path.addEllipse(in: transform.viewRect(rect, in: size))
            return path
        case .polygon(let points):
            return polygonPath(points.map { transform.viewPoint($0, in: size) })
        case nil:
            guard let bounds, !bounds.isEmpty else { return Path() }
            return Path(transform.viewRect(bounds, in: size))
        }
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
                if rect.width >= 1 {
                    handle(at: CGPoint(x: rect.minX, y: rect.minY))
                    handle(at: CGPoint(x: rect.maxX, y: rect.minY))
                    handle(at: CGPoint(x: rect.minX, y: rect.maxY))
                    handle(at: CGPoint(x: rect.maxX, y: rect.maxY))
                    Text(sizeText)
                        .font(.caption)
                        .foregroundColor(.white)
                        .padding(3)
                        .background(Color.black.opacity(0.6))
                        .offset(x: rect.minX, y: max(rect.minY - 26, 0))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .allowsHitTesting(false)
    }

    private func handle(at point: CGPoint) -> some View {
        Rectangle()
            .fill(Color.white)
            .frame(width: 10, height: 10)
            .offset(x: point.x - 5, y: point.y - 5)
    }
}

struct AIBoxOverlay: View {
    let boxes: [AIBox]
    /// Read once the overlay is on screen: the panel previews at 1024 px and
    /// restores the navigation size on close, so a transform captured earlier
    /// would be a document-height out.
    @State private var transform: ViewTransform?

    var body: some View {
        GeometryReader { geo in
            // Each box owns a full-size slot and is offset from the top-left.
            // Several `.position` siblings in one GeometryReader drifted on
            // CrossSwift (the second box landed a document-height too low).
            if let transform {
                ZStack(alignment: .topLeading) {
                    ForEach(boxes) { box in
                        let rect = self.rect(box, transform, geo.size)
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
        .allowsHitTesting(false)
        .onAppear(perform: load)
    }

    private func load() {
        transform = ViewTransform.load()
    }

    private func rect(_ box: AIBox, _ transform: ViewTransform, _ size: CGSize) -> CGRect {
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
    @State private var transform: ViewTransform?

    var body: some View {
        GeometryReader { geo in
            if let transform {
                AIPoseSkeletonView(
                    joints: points.enumerated().map { index, point in
                        joint(index, point, transform, geo.size)
                    },
                    size: geo.size
                )
            }
        }
        .allowsHitTesting(false)
        .onAppear(perform: load)
    }

    private func load() {
        transform = ViewTransform.load()
    }

    private func joint(_ id: Int, _ point: AIPosePoint, _ transform: ViewTransform,
                       _ size: CGSize) -> AIPoseJoint {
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
    var onResult: ([AIBox], [AIPosePoint]) -> Void
    /// True while the document selection is the active scope; false when the
    /// panel cleared it. The host shows the scope chip from this.
    var onSelectionChanged: (Bool) -> Void = { _ in }
    /// The method arming the canvas and the drawn feather come from the host so
    /// the sheet and the canvas gesture stay on one state. Defaults keep the
    /// detection-only call sites working.
    var method: String = "ai"
    var feather: Double = 0
    var hasSelection: Bool = false
    var onFeather: (Double) -> Void = { _ in }
    var onApplyFeather: () -> Void = {}
    var onInvert: () -> Void = {}
    var onSelectAll: () -> Void = {}
    var modifyRadius: Double = 8
    var onModifyRadius: (Double) -> Void = { _ in }
    var onModify: (String) -> Void = { _ in }

    @State private var snapshot = AISnapshot()
    @State private var job: Int64 = 0
    @State private var maskApplied = false
    @State private var selectionApplied = false
    @State private var selectedRegion: Int?

    var body: some View {
        SelectionPanel(
            snapshot: snapshot,
            maskApplied: maskApplied,
            selectionApplied: selectionApplied,
            selectedRegion: selectedRegion,
            method: method,
            feather: feather,
            hasSelection: hasSelection,
            onDetect: { start($0) },
            onCancel: { apply(pc_ai_job_cancel(job)) },
            onApplyMask: { applyMask() },
            onApplySelection: { applySelection() },
            onSelectRegion: { applyRegion($0) },
            onClearSelection: { clearSelection() },
            onFeather: onFeather,
            onApplyFeather: onApplyFeather,
            onInvert: onInvert,
            onSelectAll: onSelectAll,
            modifyRadius: modifyRadius,
            onModifyRadius: onModifyRadius,
            onModify: onModify
        )
    }

    /// Drops the document selection; later edits go back to the whole image.
    private func clearSelection() {
        if let reply = "select.deselect".withCString({ id in "{}".withCString { pc_engine_execute(id, $0) } }) {
            pc_engine_string_free(reply)
        }
        selectionApplied = false
        selectedRegion = nil
        onSelectionChanged(false)
        sharedCanvas.noteDocumentChanged()
        sharedCanvas.presentDocument(previewLongEdge: 1024)
    }

    private func start(_ kind: String) {
        // A new detection replaces the scope instead of editing inside the old
        // one by accident.
        if selectionApplied || selectedRegion != nil { clearSelection() }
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
        let result = platformApplyMask(job)
        maskApplied = result == 0
        if result == 0 {
            sharedCanvas.noteDocumentChanged()
            sharedCanvas.presentDocument(previewLongEdge: 1024)
        }
        apply(pc_ai_job_poll(job))
    }

    /// Turns the mask into the document selection: the next adjustment then
    /// touches only the person, while the layer's pixels stay unchanged.
    private func applySelection() {
        guard job > 0 else { return }
        let result = platformApplySelection(job)
        selectionApplied = result == 0
        onSelectionChanged(result == 0)
        if result == 0 {
            sharedCanvas.noteDocumentChanged()
            sharedCanvas.presentDocument(previewLongEdge: 1024)
        }
        apply(pc_ai_job_poll(job))
    }

    /// Turns one detected row into the document selection: a soft ellipse for
    /// a face and a soft rectangle for a person/torso. Pixels are untouched.
    private func applyRegion(_ index: Int) {
        guard job > 0 else { return }
        let result = platformApplyRegionSelection(job, Int32(index))
        selectedRegion = result == 0 ? index : nil
        onSelectionChanged(result == 0)
        if result == 0 {
            sharedCanvas.noteDocumentChanged()
            sharedCanvas.presentDocument(previewLongEdge: 1024)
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
    @ObservedObject var library: MobileLibrary
    @ObservedObject private var navigation = androidNavigation
    @State private var showActions = false
    /// A tap that dismisses a panel must not reach the control underneath it.
    /// CrossSwift can deliver the same tap again after the panel is removed.
    @State private var panelTapGuard = false
    @State private var pendingOpen: MobileOpenRequest?
    @ObservedObject private var batch = androidBatch
    @State private var showBatch = false
    @ObservedObject private var canvas = CanvasSession.shared
    @State private var revision = 0
    @State private var engineStatus = ""
    @State private var layers: [LayerRow] = []
    @State private var showLayers = false
    @State private var showAdjust = false
    @State private var adjustCategory: AdjCategory = .light
    @State private var adjustBaseline: Int?
    @State private var showTransform = false
    @State private var transformBaseline: Int?
    @State private var transformCommander = TransformCommander()
    @State private var showCamera = false
    @State private var showsProjects = false
    @State private var showAI = false
    @State private var selectionActive = false
    /// Which selection method the AI sheet is arming the canvas with: "ai"
    /// detection, or a drawn "rect"/"lasso". Mirrors the iOS reference so the
    /// shared source shows the same method row and behaves the same on release.
    @State private var selectionMethod = "ai"
    @State private var selectionFeather: Double = 0
    /// Radius in document pixels for `select.modify.*` on the live selection.
    @State private var selectionModifyRadius: Double = 8
    @State private var selectionShape: DrawnSelectionShape?
    @State private var selectionBounds: CGRect?
    @State private var selectionRevision = 0
    @State private var selectionDragStart: CGPoint?
    @State private var selectionDragRect: CGRect = .zero
    @State private var selectionDragPoints: [CGPoint] = []
    @State private var showText = false
    /// The 文字 draft lives here, not in the panel: the foot's ✓ commits it and
    /// stays disabled until there is text.
    @State private var textDraft = ""
    @State private var textSize: Double = 72
    @State private var textColorIndex = 0
    @State private var textAlignIndex = 1
    @State private var textCommitTick = 0
    /// 滤镜 carries its nine presets in the foot, like the iOS reference; each
    /// preset is one Color Lookup layer, so switching presets edits that layer
    /// and the session is one undo step from the baseline it opened on.
    @State private var filterMode = false
    @State private var filterBaseline: Int?
    @State private var filterChoice = 0
    @State private var filterLayer: Int?
    @State private var showHistory = false
    /// The desktop-tool panel (smart filters / corrections / content-aware / perspective).
    @State private var showDesktopTool = false
    @State private var desktopTool: DesktopTool = .smartFilter
    @State private var desktopFocusFamily: String? = nil
    @State private var historyRows: [HistoryRow] = []
    @State private var aiBoxes: [AIBox] = []
    @State private var aiPoints: [AIPosePoint] = []
    @State private var layerStatus = ""
    @State private var openingPhoto = false
    @State private var zoom: Float = 1
    @State private var panX: Float = 0
    @State private var panY: Float = 0
    @State private var dragging = false
    @State private var dragBaseX: Float = 0
    @State private var dragBaseY: Float = 0
    @State private var cropMode = false
    @State private var cropViewRect: CGRect = .zero
    @State private var cropInteraction = CropInteraction()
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
                    if canvas.editorCommandBusy { return true }
                    if showBatch {
                        if !batch.running && !batch.importing { showBatch = false }
                    } else if showCamera { showCamera = false }
                    else if showText { selectInspector(nil) }
                    else if showAI { showAI = false }
                    else if showHistory { closeHistory() }
                    else if showActions { closeActions() }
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
                .environment(\.colorScheme, .light)
        } else if showCamera {
            CameraPanelHost(close: { showCamera = false }, batch: { paths in
                showCamera = false
                batch.receive(paths)
                showBatch = true
            }, openLibrary: {
                showsProjects = false
                showCamera = false
            }, openProjects: {
                showsProjects = true
                showCamera = false
            })
        } else if !navigation.editing {
            MobileHome(library: library, hasSession: navigation.hasSession,
                resume: { navigation.editing = true }, importPhotos: {
                    library.importing = true
                    _ = "library-select".withCString { pc_ui_bridge_request($0) }
                }, openPhoto: { requestOpen($0) }, batch: {
                    batch.receive(library.selectedPaths)
                    showBatch = true
                }, camera: { showCamera = true }, openProject: { requestReplacement(.files) }, newProject: { requestOpen("") },
                showsProjects: $showsProjects)
        } else {
            ZStack {
                mainContent
                    // A drawn selection (rect/lasso) is made by dragging on the
                    // canvas while the AI sheet is open, so the canvas keeps its
                    // hits in those methods only. Detection mode stays inert, the
                    // way it was before the draw methods existed.
                    //
                    // `allowsHitTesting` has to stay *true* here: both non-Apple
                    // hosts fold it into the node's `enabled` flag, so a false
                    // value turns the whole canvas — including the drag area the
                    // rect/lasso drawing rides on — into a dead node.
                    .allowsHitTesting(!showActions && !(showAI && selectionMethod == "ai")
                                      && !showHistory && !panelTapGuard)
                    .accessibilityHidden(showActions || showAI || showHistory)
                // Tool panels cover the canvas instead of replacing it, so the
                // native surface, its viewport and its navigation proxy stay
                // mounted while a panel is open. 文字 is one of them: it sits in
                // the same inspector slot as 滤镜/校正, not in a card of its own.
                if showAI {
                    // Pinned to the bottom instead of a Spacer-filled
                    // full-screen sheet: on CrossSwift/Android a full-screen
                    // container hit-tests and swallows the canvas drag that
                    // rect/lasso need. It is a flush drawer ending on the foot,
                    // like the other tool panels, not a floating dialog.
                    EditorPanelSurface {
                        AIPanel(onResult: { boxes, points in
                            aiBoxes = boxes
                            aiPoints = points
                        }, onSelectionChanged: { active in
                            selectionActive = active
                        }, method: selectionMethod,
                           feather: selectionFeather,
                           hasSelection: selectionActive,
                           onFeather: { selectionFeather = $0 },
                           onApplyFeather: { applyFeatherToSelection() },
                           onInvert: { runSelectionOp("select.inverse") },
                           onSelectAll: { runSelectionOp("select.all") },
                           modifyRadius: selectionModifyRadius,
                           onModifyRadius: { selectionModifyRadius = $0 },
                           onModify: { applySelectionModify($0) })
                    }
                    .padding(.bottom, EditorDock.height)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
                if showHistory {
                    HistoryPanel(rows: historyRows,
                                 undo: { undoDocument() },
                                 redo: { redoDocument() },
                                 select: { jumpHistory(to: $0) },
                                 close: { closeHistory() })
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                if showActions {
                    EditorFileActions(status: engineStatus,
                        open: { requestReplacement(.files) },
                        photo: { requestReplacement(.photo) },
                        batch: { showActions = false; showBatch = true },
                        save: { saveCurrentProject() }, export: { exportImage() },
                        close: { closeActions() }, fit: {
                            zoom = 1; panX = 0; panY = 0
                            sharedCanvas.setViewport(zoom: 1); closeActions()
                        }, zoomIn: {
                            zoom = min(zoom * 2, 8)
                            sharedCanvas.setViewport(zoom: zoom, panX: panX, panY: panY); closeActions()
                        }, zoomOut: {
                            zoom = max(zoom / 2, 0.2)
                            sharedCanvas.setViewport(zoom: zoom, panX: panX, panY: panY); closeActions()
                        })
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(MobileStyle.warm)
                }
            }.onAppear { navigation.hasSession = true }
        }
    }

    private func leaveEditor() {
        selectInspector(nil)
        cropMode = false
        moveMode = false
        showHistory = false
        filterMode = false
        filterBaseline = nil
        filterLayer = nil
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
        guard !openingPhoto else { return }
        guard sharedCanvas.ensureDocument() else { library.error = "Cannot create an editing session."; return }
        if path.isEmpty {
            _ = sharedCanvas.newDocument(width: 1600, height: 1200)
            applyOpenedDocument(path)
            return
        }
        if URL(fileURLWithPath: path).pathExtension.lowercased() == "pcraft" {
            sharedCanvas.cancelImport()
            let result = path.withCString { pc_engine_open_pcraft_path($0) }
            guard result == 0 else { library.error = "Cannot open this photo or project: \(result)"; return }
            applyOpenedDocument(path)
            return
        }
        // Decoding runs on the engine worker; the library stays interactive
        // and the editor opens when the document is ready.
        openingPhoto = true
        sharedCanvas.importDocument(path: path) { reply in
            openingPhoto = false
            guard let reply, reply.contains("\"ok\":true") else {
                library.error = "Cannot open this photo: \(importError(reply))"
                return
            }
            applyOpenedDocument(path)
        }
    }

    private func applyOpenedDocument(_ path: String) {
        navigation.projectPath = path.hasSuffix(".pcraft") ? path : nil
        showActions = false
        navigation.hasSession = true
        navigation.editing = true
        zoom = 1; panX = 0; panY = 0
        sharedCanvas.noteDocumentChanged()
        sharedCanvas.presentDocument()
        refreshLayers()
    }

    private func importError(_ reply: String?) -> String {
        guard let reply,
              let data = reply.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = root["error"] as? String else { return "Please try again." }
        return error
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
                refreshLayers()
                let size = sharedCanvas.documentSize.split(separator: "×").compactMap { Int($0) }
                library.recordProject(path,
                                      width: size.first,
                                      height: size.count > 1 ? size[1] : nil,
                                      layers: layers.count)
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
            cropInteraction = CropInteraction()
            cropTransform = nil
            moveMode = false
            moveReady = false
            dragging = false
        }
        showLayers = panel == .layers
        showAdjust = panel == .adjust
        showTransform = panel == .transform
        showDesktopTool = panel == .desktopTool
        showText = panel == .text
        if panel == .text { resetTextDraft() }
        if panel == nil { sharedCanvas.restoreNavigationProxy() }
    }

    private func resetTextDraft() {
        textDraft = ""
        textSize = 72
        textColorIndex = 0
        textAlignIndex = 1
    }

    private func undoDocument() {
        sharedCanvas.enqueueHistoryChange("edit.undo") { reply in
            engineStatus = reply ?? "undo failed"
            refreshLayers()
            if showHistory { refreshHistory() }
        }
    }

    private func redoDocument() {
        sharedCanvas.enqueueHistoryChange("edit.redo") { reply in
            engineStatus = reply ?? "redo failed"
            refreshLayers()
            if showHistory { refreshHistory() }
        }
    }

    /// Temporary panels replace one another. Two of them open at once leave
    /// the lower one revealed when the upper one closes, and let a tap reach a
    /// control the user cannot see.
    private func guardPanelTap() {
        panelTapGuard = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { panelTapGuard = false }
    }

    private func closeActions() {
        guardPanelTap()
        showActions = false
    }

    private func dismissPanels() {
        cropMode = false
        cropViewRect = .zero
        if showText {
            showText = false
            sharedCanvas.restoreNavigationProxy()
        }
        if showAI {
            showAI = false
            sharedCanvas.restoreNavigationProxy()
        }
        if showHistory { closeHistory() }
        if filterMode {
            // Leaving the filter tool keeps the layer it created; only the
            // preset session ends.
            filterMode = false
            filterBaseline = nil
            filterLayer = nil
        }
        showActions = false
        selectInspector(nil)
    }

    private func toggleHistory() {
        if showHistory { closeHistory(); return }
        dismissPanels()
        refreshHistory()
        showHistory = true
    }

    private func closeHistory() {
        guardPanelTap()
        showHistory = false
        sharedCanvas.restoreNavigationProxy()
    }

    private func refreshHistory() {
        guard let reply = pc_engine_history() else { return }
        defer { pc_engine_string_free(reply) }
        if let snapshot = HistorySnapshot(reply: String(cString: reply)) {
            historyRows = snapshot.rows
        }
    }

    private func jumpHistory(to index: Int) {
        guard !canvas.editorCommandBusy else { return }
        let reply = "history.selectState".withCString { id in
            "{\"state\":\(index)}".withCString { params in pc_engine_execute(id, params) }
        }
        guard let reply else { return }
        defer { pc_engine_string_free(reply) }
        let text = String(cString: reply)
        if text.contains("\"ok\":true") {
            engineStatus = "历史 · 第 \(index + 1) 步"
            sharedCanvas.presentHistoryChange()
            refreshLayers()
        } else {
            engineStatus = "历史跳转失败"
        }
        refreshHistory()
    }

    private func currentHistoryIndex() -> Int? {
        guard let reply = pc_engine_history() else { return nil }
        defer { pc_engine_string_free(reply) }
        return HistorySnapshot(reply: String(cString: reply))?.current
    }

    /// ✕ puts the document back where it was when the panel opened.
    private func closeAdjust(revert: Bool) {
        defer {
            adjustBaseline = nil
            selectInspector(nil)
        }
        guard revert, let baseline = adjustBaseline,
              let now = currentHistoryIndex(), now > baseline else { return }
        jumpHistory(to: baseline)
    }

    /// A filter preview is one Color Lookup adjustment layer. Choosing another
    /// preset edits that layer; 原图 puts the document back to the session's
    /// baseline. ✕ reverts the session, ✓ keeps the chosen look.
    private func applyFilter(_ index: Int) {
        guard let baseline = filterBaseline else { return }
        guard index > 0 else {
            if let now = currentHistoryIndex(), now > baseline {
                jumpHistory(to: baseline)
            }
            filterLayer = nil
            filterChoice = 0
            refreshLayers()
            return
        }
        let key = "filter:\(UUID().uuidString)"
        let lut = pcFilterPresets[index].lut ?? "none"
        if let id = filterLayer {
            let reply = adjustCommand("layer.setAdjustment",
                                      "{\"layer\":\(id),\"lut\":\"\(lut)\",\"coalesce\":\"\(key)\"}")
            if reply?.contains("\"ok\":true") == true {
                filterChoice = index
            } else {
                engineStatus = "切换滤镜失败"
            }
        } else {
            let reply = adjustCommand(
                "layer.newAdjustmentLayer.colorLookup",
                "{\"lut\":\"\(lut)\",\"name\":\"滤镜\",\"coalesce\":\"\(key)\",\"keepSelection\":true}")
            if let id = AdjustPanel.layerID(from: reply ?? "") {
                filterLayer = id
                filterChoice = index
            } else {
                engineStatus = "无法创建滤镜图层"
            }
        }
        refreshLayers()
    }

    private func closeFilter(revert: Bool) {
        defer {
            filterBaseline = nil
            filterLayer = nil
            filterMode = false
            refreshLayers()
        }
        guard revert, let baseline = filterBaseline,
              let now = currentHistoryIndex(), now > baseline else { return }
        jumpHistory(to: baseline)
    }

    private func closeTransform(revert: Bool) {
        defer {
            transformBaseline = nil
            selectInspector(nil)
        }
        guard revert, let baseline = transformBaseline,
              let now = currentHistoryIndex(), now > baseline else { return }
        jumpHistory(to: baseline)
    }

    private var editorInspector: AnyView {
        if cropMode {
            return AnyView(EmptyView())
        }
        if showText {
            return AnyView(TextPanel(
                documentSize: canvas.documentSize,
                text: $textDraft,
                size: $textSize,
                colorIndex: $textColorIndex,
                alignIndex: $textAlignIndex,
                commitTick: textCommitTick,
                run: { command, params in adjustCommand(command, params) },
                present: {
                    sharedCanvas.noteDocumentChanged()
                    sharedCanvas.presentDocument()
                },
                close: { selectInspector(nil) }))
        }
        if showLayers {
            return AnyView(LayersPanel(rows: layers, status: layerStatus,
                run: { command, params in layerCommand(command, params) },
                move: {
                    selectInspector(nil)
                    moveMode = true
                    engineStatus = "移动：拖动画面里的图层"
                },
                maxHeight: 280))
        }
        if showDesktopTool {
            return AnyView(DesktopToolPanel(
                tool: desktopTool,
                run: { command, params in adjustCommand(command, params) },
                hasSelection: selectionActive,
                activeLayerKind: layers.first(where: { $0.active })?.kind ?? "",
                documentSize: canvas.documentSize,
                focusFamily: desktopFocusFamily)
                .id("desktop-\(desktopTool.rawValue)-\(desktopFocusFamily ?? "")"))
        }
        if showAdjust && adjustCategory == .detail {
            return AnyView(DetailAdjustPanel(
                run: { command, params in adjustCommand(command, params) },
                appliesToSelection: selectionActive))
        }
        if showAdjust {
            return AnyView(AdjustPanel(
                run: { command, params in adjustCommand(command, params) },
                hasFastPreview: { sharedCanvas.usesAdjustmentPreview },
                shownCategory: adjustCategory,
                appliesToSelection: selectionActive))
        }
        if showTransform {
            return AnyView(TransformPanel(
                layerID: layers.first(where: { $0.active })?.id,
                unavailableReason: layers.first(where: { $0.active })?.transformUnavailableReason
                    ?? (layers.contains(where: { $0.active }) ? nil : "Select a layer first."),
                run: { command, params in adjustCommand(command, params) },
                runTransform: { params, completion in
                    sharedCanvas.enqueueTransform(params: params) { reply in
                        if reply?.contains("\"ok\":true") == true { refreshLayers() }
                        completion(reply)
                    }
                },
                commander: transformCommander))
        }
        return AnyView(EmptyView())
    }

    private var mainContent: some View {
        VStack(spacing: 0) {
            EditorTopBar(title: navigation.projectPath.map {
                    URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent
                } ?? "PhotoCraft",
                documentSize: canvas.documentSize,
                undo: { undoDocument() },
                redo: { redoDocument() },
                history: { toggleHistory() },
                back: { if !canvas.editorCommandBusy { leaveEditor() } },
                files: {
                    if !canvas.editorCommandBusy {
                        dismissPanels()
                        showActions = true
                    }
                },
                layers: {
                    if !canvas.editorCommandBusy { openLayersFromTopBar() }
                })

            AdaptiveWorkspace(showsInspector: showLayers || showAdjust || showTransform
                              || showDesktopTool || showText,
                              overlaysCanvas: true,
                              // 文字 needs room for the field, the size slider, the
                              // colour and alignment strips and the create button.
                              // 细节 and the smart filter library keep their own
                              // scroll area, so the slot only bounds them; a short
                              // panel is placed on the foot instead of the top.
                              inspectorHeight: showLayers ? 360
                                  : (showText ? 340
                                     : (showAdjust ? (adjustCategory == .detail ? 360 : 180)
                                        : (showDesktopTool ? 340
                                           : (showTransform ? 320 : 200))))) {
                ZStack {
                    AndroidNativeSurface(token: sharedCanvas.token, active: true, revision: revision)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        // With an inspector open the panel sits over the canvas,
                        // but on the ArkUI host every node is HitTestMode.Transparent
                        // so a drag on a slider or the layer list also reaches this
                        // gesture and pans the document. Unmount the drag action
                        // for those states; rect/lasso drawing, crop and move are
                        // not inspectors and keep their canvas gesture.
                        .gesture(
                        DragGesture(minimumDistance: 2)
                            .onChanged { value in
                                if showAI, selectionMethod != "ai" {
                                    if selectionDragStart == nil {
                                        selectionDragStart = value.startLocation
                                        selectionDragRect = .zero
                                        selectionDragPoints = [value.startLocation]
                                    }
                                    if selectionMethod == "rect" {
                                        selectionDragRect = CGRect(
                                            x: min(value.startLocation.x, value.location.x),
                                            y: min(value.startLocation.y, value.location.y),
                                            width: abs(value.location.x - value.startLocation.x),
                                            height: abs(value.location.y - value.startLocation.y))
                                    } else {
                                        let last = selectionDragPoints.last ?? value.startLocation
                                        if hypot(value.location.x - last.x,
                                                 value.location.y - last.y) >= 3 {
                                            selectionDragPoints.append(value.location)
                                        }
                                    }
                                    return
                                }
                                if cropMode {
                                    let bounds = cropBounds
                                    if cropInteraction.isIdle {
                                        cropInteraction.begin(at: value.startLocation,
                                                              rect: cropViewRect,
                                                              within: bounds)
                                    }
                                    cropViewRect = cropInteraction.update(to: value.location, within: bounds)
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
                                if showAI, selectionMethod != "ai" {
                                    commitDrawnSelection()
                                    return
                                }
                                if moveMode {
                                    moveReady = false
                                    refreshLayers()
                                }
                                if cropMode {
                                    cropInteraction.end()
                                    if cropViewRect.width < CropInteraction.minimumCreatedSize
                                        || cropViewRect.height < CropInteraction.minimumCreatedSize {
                                        cropViewRect = .zero
                                    }
                                }
                            }
                        , isEnabled: !inspectorTakesCanvas)
                    // Detection results stay on the canvas while the panel is
                    // shut, the way the iOS reference shows them: the panel is
                    // for choosing a region, the boxes are the chosen answer.
                    if !aiBoxes.isEmpty && !showAI && !selectionActive && !cropMode {
                        AIBoxOverlay(boxes: aiBoxes)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    if !aiPoints.isEmpty && !showAI && !cropMode {
                        AIPoseOverlay(points: aiPoints)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    // The outline belongs to the selection, not to the panel:
                    // once a scope exists it has to stay visible while 滤镜/调色
                    // edit inside it, which is what the iOS reference does.
                    if (selectionActive || selectionDragStart != nil), !cropMode {
                        SelectionOutlineView(shape: selectionShape,
                                             bounds: selectionBounds,
                                             dragRect: selectionDragStart != nil && selectionMethod == "rect"
                                                 ? selectionDragRect : nil,
                                             dragPoints: selectionDragStart != nil && selectionMethod == "lasso"
                                                 ? selectionDragPoints : [],
                                             revision: selectionRevision)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    if cropMode {
                        CropOverlay(rect: cropViewRect, sizeText: cropSizeText)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .allowsHitTesting(false)
                    }
                    CompareButton(press: { _ = sharedCanvas.beginCompare() },
                                  release: { sharedCanvas.endCompare() })
                        .padding(12)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    if selectionActive && !showAI {
                        SelectionScopeChip(clear: { clearSelection() })
                            .padding(.top, 12)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } inspector: {
                editorInspector
            }

            if isEditSession {
                EditorEditHead(model: footModel)
                    .disabled(canvas.editorCommandBusy)
            } else {
                EditorToolBar(active: nil, select: selectGroup, extraAvailable: [.filter])
                    .disabled(canvas.editorCommandBusy)
            }

        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(MobileStyle.canvas)
    }

    private var isEditSession: Bool {
        showAdjust || cropMode || showLayers || showTransform || moveMode || showDesktopTool || showText || showAI
            || filterMode
    }

    /// True while a panel covers the canvas and the canvas must not pan. Kept
    /// separate from `isEditSession`: AI (rect/lasso), crop and move are edits
    /// that deliberately work by dragging on the canvas, so they keep it.
    private var inspectorTakesCanvas: Bool {
        showLayers || showAdjust || showTransform || showDesktopTool || showText
    }

    private var cropCanApply: Bool {
        cropViewRect.width >= CropInteraction.minimumCreatedSize
            && cropViewRect.height >= CropInteraction.minimumCreatedSize
    }

    private func selectFootEntry(_ index: Int) {
        if showDesktopTool {
            if index < DesktopTool.allCases.count { desktopTool = DesktopTool.allCases[index] }
            return
        }
        if filterMode {
            applyFilter(index)
            return
        }
        if showAI {
            let methods = ["ai", "rect", "lasso"]
            if index < methods.count { selectionMethod = methods[index] }
            return
        }
        if cropMode || showTransform {
            if index == 0, !cropMode {
                if showTransform {
                    transformCommander.apply?()
                    closeTransform(revert: false)
                }
                DispatchQueue.main.async { beginCrop() }
            } else if index == 1, !showTransform {
                if cropMode { cancelCrop() }
                refreshLayers()
                transformBaseline = currentHistoryIndex()
                DispatchQueue.main.async { selectInspector(.transform) }
            }
            return
        }
        if showAdjust {
            if index == 0 { adjustCategory = .light }
            if index == 1 { adjustCategory = .color }
            if index == 2 { adjustCategory = .detail }
            if index == 3 { adjustCategory = .lightFix }
        }
    }

    private func selectGroup(_ group: EditorGroup) {
        switch group {
        case .edit:
            moveMode = false
            beginCrop()
        case .filter:
            dismissPanels()
            refreshLayers()
            filterBaseline = currentHistoryIndex()
            filterChoice = 0
            filterLayer = nil
            filterMode = true
        case .mosaic:
            dismissPanels()
            desktopTool = .smartFilter
            desktopFocusFamily = "pixelate"
            DispatchQueue.main.async { selectInspector(.desktopTool) }
        case .remove:
            dismissPanels()
            desktopTool = .contentAware
            desktopFocusFamily = nil
            DispatchQueue.main.async { selectInspector(.desktopTool) }
        case .selection:
            dismissPanels()
            refreshLayers()
            selectionMethod = "ai"
            showAI = true
        case .color:
            refreshLayers()
            adjustBaseline = currentHistoryIndex()
            adjustCategory = .light
            DispatchQueue.main.async { selectInspector(.adjust) }
        case .text:
            dismissPanels()
            DispatchQueue.main.async { selectInspector(.text) }
        default:
            break
        }
    }

    /// Drops the scope from outside the selection panel (the canvas chip).
    private func clearSelection() {
        if let reply = "select.deselect".withCString({ id in "{}".withCString { pc_engine_execute(id, $0) } }) {
            pc_engine_string_free(reply)
        }
        selectionActive = false
        selectionShape = nil
        selectionBounds = nil
        selectionRevision += 1
        sharedCanvas.noteDocumentChanged()
        sharedCanvas.presentDocument(previewLongEdge: 1024)
    }

    /// Commits the in-progress rect or lasso drag as one engine selection, in
    /// document pixels with the panel's feather, then reads the state back.
    @MainActor
    private func commitDrawnSelection() {
        defer {
            selectionDragStart = nil
            selectionDragRect = .zero
            selectionDragPoints = []
        }
        guard let transform = ViewTransform.load() else { return }
        let pointScale = sharedCanvas.pixelScale
        let docBounds = CGRect(x: 0, y: 0, width: transform.docWidth, height: transform.docHeight)
        if selectionMethod == "rect" {
            guard selectionDragRect.width >= 8, selectionDragRect.height >= 8 else { return }
            let doc = transform.documentRect(viewRect: selectionDragRect, pointScale: pointScale)
                .intersection(docBounds)
            guard doc.width >= 2, doc.height >= 2 else { return }
            let params = String(
                format: "{\"x\":%.2f,\"y\":%.2f,\"width\":%.2f,\"height\":%.2f,\"feather\":%.2f}",
                doc.minX, doc.minY, doc.width, doc.height, selectionFeather)
            guard runSelectionCommand("select.rect", params) else { return }
            selectionShape = .rect(doc)
            selectionBounds = doc
        } else {
            let points = selectionDragPoints.map {
                transform.documentPoint($0, pointScale: pointScale)
            }
            guard points.count >= 3 else { return }
            let list = points.map { String(format: "[%.2f,%.2f]", $0.x, $0.y) }
                .joined(separator: ",")
            let params = "{\"points\":[\(list)],\"feather\":\(String(format: "%.2f", selectionFeather))}"
            guard runSelectionCommand("select.lasso", params) else { return }
            selectionShape = .polygon(points)
            let xs = points.map(\.x)
            let ys = points.map(\.y)
            selectionBounds = CGRect(x: xs.min() ?? 0, y: ys.min() ?? 0,
                                     width: (xs.max() ?? 0) - (xs.min() ?? 0),
                                     height: (ys.max() ?? 0) - (ys.min() ?? 0))
        }
        selectionRevision += 1
        selectionActive = true
        refreshSelectionState()
    }

    private func runSelectionCommand(_ id: String, _ params: String) -> Bool {
        (executeFull(id, params) ?? "").contains("\"ok\":true")
    }

    /// Whole-selection ops change the shape beyond what the outline knows, so
    /// it falls back to the bounds the engine reports.
    private func runSelectionOp(_ id: String) {
        _ = executeFull(id, "{}")
        selectionShape = nil
        refreshSelectionState()
    }

    private func applyFeatherToSelection() {
        guard selectionActive else { return }
        let radius = max(0.1, selectionFeather)
        _ = executeFull("select.modify.feather",
                        String(format: "{\"radius\":%.2f}", radius))
        selectionShape = nil
        refreshSelectionState()
    }

    /// The reference editor's "选区范围" step: expand / contract / smooth /
    /// border all run the engine's `select.modify.*` family on the live scope.
    /// One tap is one undoable step; the outline falls back to the bounds the
    /// engine reports because the shape is no longer one we drew ourselves.
    private func applySelectionModify(_ op: String) {
        guard selectionActive else { return }
        let radius = max(1, selectionModifyRadius.rounded())
        _ = executeFull("select.modify.\(op)",
                        String(format: "{\"radius\":%.0f}", radius))
        selectionShape = nil
        refreshSelectionState()
    }

    /// Reads `hasSelection` back from the engine after a commit/op so the
    /// scope chip and the method row follow the real document state.
    private func refreshSelectionState() {
        guard let reply = executeFull("document.inspect", "{}"),
              let data = reply.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = root["result"] as? [String: Any] else { return }
        let has = result["hasSelection"] as? Bool ?? false
        selectionActive = has
        if has, let box = result["selectionBounds"] as? [NSNumber], box.count == 4 {
            selectionBounds = CGRect(x: box[0].doubleValue, y: box[1].doubleValue,
                                     width: box[2].doubleValue, height: box[3].doubleValue)
        } else if !has {
            selectionBounds = nil
            selectionShape = nil
        }
        selectionRevision += 1
    }

    private func openLayersFromTopBar() {
        if cropMode { cancelCrop() }
        if showAdjust { closeAdjust(revert: false) }
        if showTransform {
            transformCommander.apply?()
            closeTransform(revert: false)
        }
        if filterMode { closeFilter(revert: false) }
        moveMode = false
        refreshLayers()
        DispatchQueue.main.async { selectInspector(.layers) }
    }

    /// The foot owns both ways out of the selection panel, so the panel needs
    /// no close button of its own: ✓ keeps the scope, ✕ drops it, and both
    /// put the navigation preview back.
    private func closeSelectionPanel(clearScope: Bool) {
        guardPanelTap()
        if clearScope { clearSelection() }
        showAI = false
        sharedCanvas.restoreNavigationProxy()
    }

    private func footClose() {
        if showAI {
            // ✕ ends the scope, not just the panel: a selection that stayed
            // after a panel closed would still mask the next edit.
            closeSelectionPanel(clearScope: true)
        } else if moveMode {
            moveMode = false
            engineStatus = "移动关闭"
        } else if cropMode {
            cancelCrop()
        } else if showAdjust {
            closeAdjust(revert: true)
        } else if showTransform {
            closeTransform(revert: true)
        } else if filterMode {
            closeFilter(revert: true)
        } else if showText {
            resetTextDraft()
            selectInspector(nil)
        } else {
            selectInspector(nil)
        }
    }

    /// One resolved foot state. Layer and history panels keep their own
    /// semantics; this only describes the bar that replaces the tool rail.
    private var footModel: EditorFootModel {
        let mode = EditorFootMode.resolve(
            showAI: showAI, scopeActive: selectionActive,
            moveMode: moveMode, cropMode: cropMode,
            showAdjust: showAdjust, showLayers: showLayers,
            filterMode: filterMode, showText: showText,
            showDesktopTool: showDesktopTool, showTransform: showTransform) ?? .transform
        let entries: [EditorGroupEntry]
        let selected: Int?
        let caption: String?
        let doneEnabled: Bool
        switch mode {
        case .selection:
            entries = EditorGroup.selection.entries
            selected = ["ai", "rect", "lasso"].firstIndex(of: selectionMethod)
            caption = nil
            doneEnabled = selectionActive
        case .move:
            entries = []
            selected = nil
            caption = "拖动画面里的图层"
            doneEnabled = true
        case .crop:
            entries = EditorGroup.edit.entries
            selected = 0
            caption = cropSizeText
            doneEnabled = cropCanApply
        case .adjust:
            entries = EditorGroup.color.entries
            switch adjustCategory {
            case .light: selected = 0
            case .color: selected = 1
            case .detail: selected = 2
            case .lightFix: selected = 3
            }
            caption = nil
            doneEnabled = true
        case .layers:
            entries = []
            selected = nil
            caption = "图层 \(layers.count)"
            doneEnabled = true
        case .filter:
            entries = EditorGroup.filter.entries
            selected = filterChoice
            caption = nil
            doneEnabled = true
        case .text:
            entries = []
            selected = nil
            caption = nil
            doneEnabled = !textDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .desktopTool:
            entries = DesktopTool.allCases.map { EditorGroupEntry(title: $0.shortTitle) }
            selected = DesktopTool.allCases.firstIndex(of: desktopTool)
            caption = desktopTool.title
            doneEnabled = true
        case .transform:
            entries = EditorGroup.edit.entries
            selected = 1
            caption = nil
            doneEnabled = true
        }
        return EditorFootModel(mode: mode,
                               close: footClose,
                               done: footDone,
                               doneEnabled: doneEnabled,
                               caption: caption,
                               entries: entries,
                               selectedEntry: selected,
                               onSelectEntry: selectFootEntry)
    }

    private var footDone: (() -> Void)? {
        if showAI { return { closeSelectionPanel(clearScope: false) } }
        if cropMode { return { applyCrop() } }
        if showAdjust { return { closeAdjust(revert: false) } }
        if showTransform {
            return {
                transformCommander.apply?()
                closeTransform(revert: false)
            }
        }
        if filterMode { return { closeFilter(revert: false) } }
        if showText { return { textCommitTick += 1 } }
        return nil
    }

    private var statusLine: String {
        var text = engineStatus
        if !aiBoxes.isEmpty {
            text += " · AI \(aiBoxes.count) boxes"
        }
        if !aiPoints.isEmpty {
            text += " · \(aiPoints.count) points"
        }
        return text
    }

    /// Document-pixel size of the frame the finger is drawing.
    @MainActor
    private var cropSizeText: String {
        guard let transform = cropTransform, cropViewRect.width >= 1 else { return "拖出裁切范围" }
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
        cropInteraction = CropInteraction()
        cropMode = cropTransform != nil
        if cropMode {
            showLayers = false
            showTransform = false
            showAdjust = false
        }
        engineStatus = cropMode ? "裁切：在画面上拖出范围" : "裁切：未取得视图变换"
    }

    @MainActor
    private func cancelCrop() {
        cropMode = false
        cropViewRect = .zero
        cropInteraction = CropInteraction()
        cropTransform = nil
        engineStatus = "裁切已取消"
    }

    /// Canvas points the crop rectangle is clamped to. The engine reports the
    /// surface in device pixels; gestures arrive in points.
    @MainActor
    private var cropBounds: CGRect {
        guard let transform = cropTransform, sharedCanvas.pixelScale > 0 else { return .zero }
        return CGRect(x: 0, y: 0,
                      width: transform.surfaceWidth / sharedCanvas.pixelScale,
                      height: transform.surfaceHeight / sharedCanvas.pixelScale)
    }

    /// Start a move gesture: pick the topmost visible layer under the finger
    /// and make it the one the drag translates.
    @MainActor
    private func moveBegan(at start: CGPoint) {
        guard let transform = ViewTransform.load(), transform.scale > 0 else {
            engineStatus = "移动：未取得视图变换"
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
            engineStatus = "移动：\(hit.name)"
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
            engineStatus = "裁切：未取得视图变换"
            return
        }
        let r = cropDocumentRect(transform)
        let x = Int(r.minX.rounded())
        let y = Int(r.minY.rounded())
        let w = Int(r.width.rounded())
        let h = Int(r.height.rounded())
        guard w > 0, h > 0 else {
            engineStatus = "裁切：先拖出范围"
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
        cropInteraction = CropInteraction()
        cropTransform = nil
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
        let brightnessContrast = command == "layer.newAdjustmentLayer.brightnessContrast"
            || (command == "layer.setAdjustment" && params.contains("\"brightness\":"))
        let reducedPreview = brightnessContrast || command == "edit.transform"
        let reply = executeFull(command, params, keepFrame: reducedPreview)
        if let reply, !reply.contains("\"ok\":true") {
            layerStatus = String(reply.prefix(120))
        }
        if let reply, reply.contains("\"ok\":true") {
            if reducedPreview, sharedCanvas.requestAdjustmentPreview(longEdge: 1024) {
                if command != "layer.setAdjustment" { refreshLayers() }
                return reply
            }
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
    private func executeFull(_ command: String, _ params: String, keepFrame: Bool = false) -> String? {
        guard sharedCanvas.ensureDocument() else { return nil }
        return command.withCString { command in
            params.withCString { params in
                let reply = keepFrame ? pc_engine_execute_preserving_frame(command, params) : pc_engine_execute(command, params)
                guard let text = reply else { return nil }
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
        if published == 0 {
            engineStatus = "已导出到相册 · \(bytes / 1024) KB"
        } else if published == -2 {
            // The host handed the file to a system save dialog and cannot
            // know yet whether the person confirms, so it does not claim the
            // photo is in the library.
            engineStatus = "已交给系统相册保存 · \(bytes / 1024) KB"
        } else {
            engineStatus = "导出失败：相册 \(published) · \(path)"
        }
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

// Android's JNI entry points, the half of the shared file that is platform
// code by nature. They are exported definitions, so on any other platform they
// are not only uncallable, they make the object files reference the Android-only
// helpers below (`pc_jni_ai_*`, `photocraft_jstring_*`), which no Harmony native
// module provides. Guarding them keeps the shared source one file while leaving
// the Harmony objects with nothing undefined but the engine ABI and the platform
// services both hosts implement.
#if os(Android)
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
        print("PhotoCraft save ok")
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
    print("PhotoCraft panic probe: \(reply)")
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
    if pc_engine_proxy_ready() == 0 {
        sharedCanvas.presentEngineChange()
    }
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
#endif

#if PHOTOCRAFT_HARMONY
/// Product-side Harmony mount entry. Constructs the *same* shared view tree the
/// iOS and Android hosts use and hands it to the CrossSwift Harmony host. The
/// canvas stays a native XComponent: the SwiftUI tree only positions the
/// `nativeSurface` node, and the product native module attaches engine pixels.
///
/// `rootPath` is a plain C string (Harmony has no JNI `jstring`), so this lives
/// outside the Android `#if os(Android)` block as a sibling entry point. Guarded
/// by `PHOTOCRAFT_HARMONY`, defined only when the Harmony Swift build sets
/// `CROSS_SWIFTUI_HARMONY=1`; iOS/Android builds compile it away unchanged.
@MainActor
@_cdecl("photocraftHarmonyCreate")
public func photocraftHarmonyCreate(_ rootPath: UnsafePointer<CChar>?) -> Int64 {
    guard let rootPath else { return 0 }
    let library = MobileLibrary(root: URL(fileURLWithPath: String(cString: rootPath)))
    androidLibrary = library
    androidNavigation.editing = false
    androidNavigation.hasSession = false
    androidBatch.outputRoot = library.root.appendingPathComponent("BatchResults").path
    return HarmonySurfaceHost.retain(root: AnyView(PhotoCraftDemoView(library: library)))
}

/// Shared session transition for host-owned fd pickers. Mirrors the Android
/// `nativePickedDocumentFd` path: the file-level cdecl cannot reach the view's
/// instance method, but both hosts drive the same global navigation state.
@MainActor
private func finishHostPickedDocument(_ result: Int32) -> Int32 {
    guard result == 0 else { return result }
    androidNavigation.projectPath = nil
    androidNavigation.editing = true
    androidNavigation.hasSession = true
    sharedCanvas.noteDocumentChanged()
    sharedCanvas.presentDocument()
    return 0
}

/// Harmony's picker hands over a readable descriptor for a `.pcraft` project.
/// The engine duplicates the fd, so ArkUI closes its own immediately after
/// this returns.
@MainActor
@_cdecl("photocraftHarmonyPickedDocument")
public func photocraftHarmonyPickedDocument(_ fd: Int32) -> Int32 {
    guard fd >= 0, sharedCanvas.ensureDocument() else { return -1 }
    return finishHostPickedDocument(pc_engine_open_pcraft_fd(fd))
}

/// Harmony's picker hands over a readable descriptor for a photo or PSD. The
/// engine imports synchronously through a duplicate; no invented filesystem
/// path is passed to the shared UI.
@MainActor
@_cdecl("photocraftHarmonyPickedImage")
public func photocraftHarmonyPickedImage(_ fd: Int32) -> Int32 {
    guard fd >= 0, sharedCanvas.ensureDocument() else { return -1 }
    return finishHostPickedDocument(pc_engine_import_fd(fd))
}

/// Harmony's multi-select picker hands over app-owned copies as a JSON list.
/// This is the same result shape Kotlin delivers to `nativeBatchPicked`, so the
/// library and batch panels keep one code path on every host.
@MainActor
@_cdecl("photocraftHarmonyPickedBatch")
public func photocraftHarmonyPickedBatch(_ payload: UnsafePointer<CChar>?) -> Int32 {
    guard let payload else { return -1 }
    guard let data = String(cString: payload).data(using: .utf8),
          let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let paths = value["paths"] as? [String] else {
        androidBatch.receive([], error: "Cannot read the selected photo list.")
        return -1
    }
    if value["library"] as? Bool == true {
        androidLibrary?.importing = false
        androidLibrary?.add(paths)
        if let error = value["error"] as? String, !error.isEmpty { androidLibrary?.error = error }
    } else {
        androidBatch.outputRoot = value["output"] as? String ?? androidBatch.outputRoot
        androidBatch.receive(paths, error: value["error"] as? String ?? "")
    }
    return 0
}

/// A picked camera-roll photo becomes a layer on the open document, never a
/// replacement document: the camera panel sits over an edited project.
@MainActor
@_cdecl("photocraftHarmonyPickedPhotoLayer")
public func photocraftHarmonyPickedPhotoLayer(_ path: UnsafePointer<CChar>?) -> Int32 {
    guard let path else { return -1 }
    let value = ["path": String(cString: path)]
    guard let data = try? JSONSerialization.data(withJSONObject: value),
          let params = String(data: data, encoding: .utf8) else { return -1 }
    guard let reply = params.withCString({ json in
        "file.placeEmbedded".withCString { id in pc_engine_execute(id, json) }
    }) else { return -1 }
    defer { pc_engine_string_free(reply) }
    guard String(cString: reply).contains("\"ok\":true") else { return -1 }
    sharedCanvas.noteDocumentChanged()
    sharedCanvas.presentDocument()
    return 0
}
#endif
