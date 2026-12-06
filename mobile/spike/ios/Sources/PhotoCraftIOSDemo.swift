import SwiftUI
import Network
import Vision
import UIKit
import UniformTypeIdentifiers
import CoreVideo
import Photos
import PhotosUI

// The same C ABI the Android slice uses; only the surface handle differs.
@_silgen_name("pc_engine_create")
private func pc_engine_create(_ width: UInt32, _ height: UInt32) -> Int32

@_silgen_name("pc_engine_attach")
private func pc_engine_attach(_ view: UnsafeMutableRawPointer?, _ width: UInt32, _ height: UInt32) -> Int32

@_silgen_name("pc_engine_resize")
private func pc_engine_resize(_ width: UInt32, _ height: UInt32) -> Int32

@_silgen_name("pc_engine_present")
private func pc_engine_present() -> Int32

@_silgen_name("pc_engine_detach")
private func pc_engine_detach()

@_silgen_name("pc_engine_execute")
private func pc_engine_execute(_ id: UnsafePointer<CChar>, _ params: UnsafePointer<CChar>) -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_engine_string_free")
private func pc_engine_string_free(_ text: UnsafeMutablePointer<CChar>?)

@_silgen_name("pc_engine_open_pcraft_path")
private func pc_engine_open_pcraft_path(_ path: UnsafePointer<CChar>?) -> Int32

@_silgen_name("pc_engine_open_pcraft_fd")
private func pc_engine_open_pcraft_fd(_ fd: Int32) -> Int32
@_silgen_name("pc_engine_import_path")
private func pc_engine_import_path(_ path: UnsafePointer<CChar>?) -> Int32
@_silgen_name("pc_engine_import_path_approved")
private func pc_engine_import_path_approved(_ path: UnsafePointer<CChar>?) -> Int32
@_silgen_name("pc_engine_render_probe")
private func pc_engine_render_probe() -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_engine_import_fd")
private func pc_engine_import_fd(_ fd: Int32) -> Int32

@_silgen_name("pc_engine_import_fd_approved")
private func pc_engine_import_fd_approved(_ fd: Int32) -> Int32

@_silgen_name("pc_engine_import_approval")
private func pc_engine_import_approval() -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_engine_build_proxy")
private func pc_engine_build_proxy() -> Int32

@_silgen_name("pc_engine_set_viewport")
private func pc_engine_set_viewport(_ zoom: Float, _ panX: Float, _ panY: Float) -> Int32

@_silgen_name("pc_engine_save_pcraft_path")
private func pc_engine_save_pcraft_path(_ path: UnsafePointer<CChar>?) -> Int32

@_silgen_name("pc_engine_save_pcraft_fd")
private func pc_engine_save_pcraft_fd(_ fd: Int32) -> Int32

@_silgen_name("pc_ai_job_start")
private func pc_ai_job_start(_ kind: UnsafePointer<CChar>?, _ params: UnsafePointer<CChar>?) -> Int64

@_silgen_name("pc_ai_job_poll")
private func pc_ai_job_poll(_ id: Int64) -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_ai_job_cancel")
private func pc_ai_job_cancel(_ id: Int64) -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_ai_snapshot_size")
private func pc_ai_snapshot_size(_ outWidth: UnsafeMutablePointer<UInt32>?, _ outHeight: UnsafeMutablePointer<UInt32>?) -> Int64

@_silgen_name("pc_ai_snapshot")
private func pc_ai_snapshot(_ out: UnsafeMutablePointer<UInt8>?, _ capacity: Int, _ outWidth: UnsafeMutablePointer<UInt32>?, _ outHeight: UnsafeMutablePointer<UInt32>?) -> Int64

@_silgen_name("pc_ai_job_complete")
private func pc_ai_job_complete(_ id: Int64, _ json: UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_ai_job_fail")
private func pc_ai_job_fail(_ id: Int64, _ message: UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_ai_job_complete_mask")
private func pc_ai_job_complete_mask(
    _ id: Int64,
    _ json: UnsafePointer<CChar>?,
    _ width: UInt32,
    _ height: UInt32,
    _ data: UnsafePointer<UInt8>?,
    _ len: Int
) -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_ai_job_apply_mask")
private func pc_ai_job_apply_mask(_ id: Int64, _ layer: UInt64) -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_ai_job_apply_selection")
private func pc_ai_job_apply_selection(_ id: Int64) -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_ai_job_apply_region_selection")
private func pc_ai_job_apply_region_selection(_ id: Int64, _ index: UInt32) -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_engine_view_transform")
private func pc_engine_view_transform() -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_engine_poll_event")
private func pc_engine_poll_event() -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_camera_live_frame")
private func pc_camera_live_frame(_ out: UnsafeMutablePointer<UInt8>?, _ capacity: Int) -> Int64

/// A UIView whose layer is the CAMetalLayer wgpu draws into.
final class MetalSurfaceView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }
    var onLayout: ((CGSize, CGFloat) -> Void)?

    override func layoutSubviews() {
        super.layoutSubviews()
        onLayout?(bounds.size, contentScaleFactor)
    }
}

@MainActor
final class IOSCanvas: ObservableObject {
    static let shared = IOSCanvas()

    @Published var status = "engine: idle"
    /// Last surface result, kept separately because `open` overwrites `status`.
    private(set) var surfaceText = "surface: idle"
    private var attached = false
    private var surfaceWidth: UInt32 = 0
    private var surfaceHeight: UInt32 = 0
    private weak var attachedView: MetalSurfaceView?
    @Published private(set) var surfaceRevision = 0
    private var docReady = false

    func attach(view: MetalSurfaceView, size: CGSize, scale: CGFloat) {
        guard size.width >= 1, size.height >= 1 else { return }
        let width = UInt32(max(1, (size.width * scale).rounded()))
        let height = UInt32(max(1, (size.height * scale).rounded()))
        if attached && attachedView !== view {
            pc_engine_detach()
            attached = false
        }
        if attached {
            guard width != surfaceWidth || height != surfaceHeight else { return }
            // Metal reconfigures its drawable in place; rebuilding the device
            // here turns every keyboard frame into a fresh compositor.
            if pc_engine_resize(width, height) == 0 {
                surfaceWidth = width
                surfaceHeight = height
                present()
                return
            }
            pc_engine_detach()
            attached = false
        }
        let result = pc_engine_attach(Unmanaged.passUnretained(view).toOpaque(), width, height)
        attached = result == 0
        if attached {
            attachedView = view
            surfaceWidth = width
            surfaceHeight = height
            // Publish after UIKit finishes layout; consumers can then query
            // the engine's document transform with valid surface metrics.
            DispatchQueue.main.async { self.surfaceRevision += 1 }
        }
        status = attached ? "surface: attached \(width)x\(height)" : "attach failed: \(result)"
        surfaceText = status
        guard attached else { return }
        ensureDocument()
        present()
    }

    func detach(view: MetalSurfaceView) {
        guard attachedView === view else { return }
        pc_engine_detach()
        attached = false
        attachedView = nil
        surfaceWidth = 0
        surfaceHeight = 0
    }

    func ensureDocument() {
        guard !docReady else { return }
        let result = pc_engine_create(1024, 768)
        docReady = result == 0
        if !docReady { status = "engine create failed: \(result)" }
    }

    func newDocument(width: UInt32, height: UInt32) {
        let started = Date()
        let result = pc_engine_create(width, height)
        docReady = result == 0
        let ms = Int(Date().timeIntervalSince(started) * 1000)
        status = result == 0 ? "file.new \(width)x\(height) in \(ms) ms" : "file.new failed: \(result)"
        present()
    }

    func present() {
        ensureDocument()
        guard attached, docReady else { return }
        let result = pc_engine_present()
        if result != 0 { status = "present failed: \(result)" }
    }

    /// `zoom` 1 fits the document; pan is in surface pixels.
    func setViewport(zoom: CGFloat, panX: CGFloat = 0, panY: CGFloat = 0) {
        let result = pc_engine_set_viewport(Float(zoom), Float(panX), Float(panY))
        if result != 0 { status = "viewport failed: \(result)" }
        present()
    }

    @discardableResult
    func run(_ command: String, _ params: String = "{}", rebuildProxy: Bool = false) -> String {
        ensureDocument()
        let text = command.withCString { command in
            params.withCString { params in
                pc_engine_execute(command, params)
            }
        }
        guard let text else { return "no result" }
        defer { pc_engine_string_free(text) }
        let reply = String(cString: text)
        if rebuildProxy { _ = pc_engine_build_proxy() }
        present()
        return reply.count > 150 ? String(reply.prefix(150)) + "…" : reply
    }

    /// Full, untruncated reply for structured queries such as `layer.list`.
    @discardableResult
    func runRaw(_ command: String, _ params: String = "{}") -> String? {
        ensureDocument()
        let text = command.withCString { command in
            params.withCString { params in
                pc_engine_execute(command, params)
            }
        }
        guard let text else { return nil }
        defer { pc_engine_string_free(text) }
        return String(cString: text)
    }

    func open(_ path: String) {
        let result = path.withCString { pc_engine_open_pcraft_path($0) }
        docReady = result == 0
        status = result == 0 ? "opened \(path.split(separator: "/").last ?? "")" : "open failed: \(result)"
        present()
    }

    /// Import a PSD/PSB or photo through the shared importer. The engine must
    /// exist first, so this waits for the document like every other command.
    @discardableResult
    func importFile(_ path: String, approveHighMemory: Bool = false) -> Int32 {
        ensureDocument()
        let result = path.withCString { approveHighMemory ? pc_engine_import_path_approved($0) : pc_engine_import_path($0) }
        if result == 0 {
            status = "imported \(path.split(separator: "/").last ?? "")"
            present()
        } else {
            status = "import failed: \(result)"
        }
        return result
    }
}

struct CanvasHost: UIViewRepresentable {
    func makeUIView(context: Context) -> MetalSurfaceView {
        let view = MetalSurfaceView()
        view.isAccessibilityElement = true
        view.accessibilityLabel = NSLocalizedString("Photo canvas", comment: "Editor canvas")
        view.accessibilityIdentifier = "editor.canvas"
        view.accessibilityTraits = .image
        view.isOpaque = true
        view.backgroundColor = .black
        view.contentScaleFactor = UIScreen.main.scale
        (view.layer as? CAMetalLayer)?.contentsScale = UIScreen.main.scale
        view.onLayout = { size, scale in
            IOSCanvas.shared.attach(view: view, size: size, scale: scale)
        }
        return view
    }

    func updateUIView(_ uiView: MetalSurfaceView, context: Context) {}

    static func dismantleUIView(_ uiView: MetalSurfaceView, coordinator: ()) {
        uiView.onLayout = nil
        IOSCanvas.shared.detach(view: uiView)
    }
}

struct ImportApprovalPrompt: Identifiable {
    let id = UUID()
    let url: URL
    let required: UInt64
}

/// Bind the layer summaries so command results reach the active inspector.
private struct LayerSheet: View {
    @Binding var rows: [LayerRow]
    @Binding var status: String
    var close: () -> Void
    var run: (String, String) -> Void

    var body: some View {
        LayersPanel(rows: rows, status: status, close: close, run: run)
            .padding()
    }
}

struct ContentView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var canvas = IOSCanvas.shared
    @StateObject private var library = MobileLibrary(root:
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0])
    @StateObject private var navigation = MobileNavigation(editing:
        ProcessInfo.processInfo.environment["PC_SPIKE_ACTION"].map { !$0.hasPrefix("library") } ?? false)
    @State private var showActions = false
    @State private var showLibraryPicker = false
    @State private var pendingOpen: MobileOpenRequest?
    @State private var currentProject: String?

    /// What the Open dialog accepts: the native bundle plus the document kinds
    /// the importer understands. Missing system types fall back to `.data`.
    private var openFileTypes: [UTType] {
        let extensions = ["pcraft", "psd", "psb", "tif", "tiff", "png", "jpg", "jpeg", "heic"]
        let types = extensions.compactMap { UTType(filenameExtension: $0) }
        return types.isEmpty ? [.data] : types
    }
    @ObservedObject private var ai = AIModel.shared
    @State private var lastReply = ""
    @State private var layers: [LayerRow] = []
    @State private var showLayers = false
    @State private var showAdjust = false
    @State private var showTransform = false
    @State private var layoutProbeCompact = false
    @State private var docSize = ""
    @State private var layerStatus = ""
    @State private var zoom: CGFloat = 1
    @State private var panX: CGFloat = 0
    @State private var panY: CGFloat = 0
    @State private var showCamera = false
    @State private var showAI = false
    @State private var showText = false
    @State private var showPicker = false
    @StateObject private var batch = BatchController()
    @State private var showBatch = false
    @State private var pendingBatchPhoto: String?
    @State private var showBatchPicker = false
    @State private var showPhotoPicker = false
    @State private var photoItem: PhotosPickerItem?
    @State private var pickedURL: URL?
    @State private var importPrompt: ImportApprovalPrompt?
    @State private var dragging = false
    @State private var dragBaseX: CGFloat = 0
    @State private var dragBaseY: CGFloat = 0
    @State private var cropMode = false
    @State private var moveMode = false
    @State private var moveTransform: AITransform?
    @State private var moveSentX = 0
    @State private var moveSentY = 0
    @State private var moveKey = ""
    @State private var moveReady = false
    @State private var cropViewRect: CGRect = .zero
    @State private var cropTransform: AITransform?
    @State private var exporting = false

    private var batchOutput: String {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("BatchResults").path
    }

    private func importBatch(_ result: Result<[URL], Error>, intoLibrary: Bool = false) {
        switch result {
        case .failure(let error):
            if intoLibrary { library.importing = false; library.error = error.localizedDescription }
            else { batch.receive([], error: error.localizedDescription) }
        case .success(let urls):
            guard !urls.isEmpty else { batch.importing = false; library.importing = false; return }
            guard urls.count <= 256 else {
                if intoLibrary { library.error = "Select at most 256 photos."; library.importing = false }
                else { batch.receive([], error: "Select at most 256 photos.") }
                return
            }
            if intoLibrary { library.importing = true; library.error = "" }
            else { batch.importing = true }
            let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("BatchSources").appendingPathComponent(UUID().uuidString)
            let controller = batch
            let photoLibrary = library
            DispatchQueue.global(qos: .userInitiated).async {
                var paths: [String] = []
                var failures: [String] = []
                for (index, url) in urls.enumerated() {
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    do {
                        let folder = root.appendingPathComponent(String(index))
                        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                        let target = folder.appendingPathComponent(url.lastPathComponent)
                        try FileManager.default.copyItem(at: url, to: target)
                        makeLibraryThumbnail(target)
                        paths.append(target.path)
                    } catch { failures.append("\(url.lastPathComponent): \(error.localizedDescription)") }
                }
                let imported = paths
                let message = failures.joined(separator: "\n")
                DispatchQueue.main.async {
                    if intoLibrary {
                        photoLibrary.add(imported)
                        photoLibrary.importing = false
                        if !message.isEmpty { photoLibrary.error = message }
                    } else { controller.receive(imported, error: message) }
                }
            }
        }
    }

    private var fixturePath: String? {
        Bundle.main.path(forResource: "triangle", ofType: "pcraft")
    }

    private var redPath: String? {
        Bundle.main.path(forResource: "red", ofType: "pcraft")
    }

    /// Open a picked `.pcraft` through a duplicated file descriptor, never a
    /// security-scoped path: the engine cannot keep the sandbox extension.
    private func openPicked(_ result: Result<[URL], Error>) {
        canvas.ensureDocument()
        switch result {
        case .failure(let error):
            canvas.status = "picker: \(error.localizedDescription)"
        case .success(let urls):
            guard let url = urls.first else { return }
            openOrImport(url)
        }
    }

    /// A picked file is either a PhotoCraft bundle or a foreign document to
    /// import (PSD/PSB, photo, TIFF). `.pcraft` opens in place; everything
    /// else goes through the importer so the picker matches the desktop's
    /// Open dialog.
    private func openOrImport(_ url: URL) {
        if url.pathExtension.lowercased() == "pcraft" {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            guard let handle = try? FileHandle(forReadingFrom: url) else {
                canvas.status = "picker: cannot read \(url.lastPathComponent)"
                return
            }
            let opened = pc_engine_open_pcraft_fd(Int32(handle.fileDescriptor))
            handle.closeFile()
            if opened == 0 {
                pickedURL = url
                finishOpen(label: url.lastPathComponent)
            } else {
                canvas.status = "open failed: \(opened)"
            }
            return
        }
        importPicked(url, approved: false)
    }

    /// A photo chosen in the system photo picker has no file URL; its bytes
    /// are copied to an app-owned temporary file and then take the same
    /// importer path as a Files pick. The picker itself needs no photo-library
    /// read permission.
    private func loadPickedPhoto(_ item: PhotosPickerItem) {
        canvas.status = "读取照片…"
        Task { @MainActor in
            defer { photoItem = nil }
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    canvas.status = "相册：无法读取所选照片"
                    return
                }
                let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
                let url = FileManager.default.temporaryDirectory
                    .appendingPathComponent("picked-\(Int(Date().timeIntervalSince1970 * 1000)).\(ext)")
                try data.write(to: url, options: .atomic)
                importPicked(url, approved: false)
                canvas.status = "从相册载入 \(data.count / 1024) KB · " + canvas.status
            } catch {
                canvas.status = "相册读取失败：\(error.localizedDescription)"
            }
        }
    }

    private func importPicked(_ url: URL, approved: Bool) {
        canvas.ensureDocument()
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let handle = try? FileHandle(forReadingFrom: url) else {
            canvas.status = "picker: cannot read \(url.lastPathComponent)"
            return
        }
        let result = approved
            ? pc_engine_import_fd_approved(Int32(handle.fileDescriptor))
            : pc_engine_import_fd(Int32(handle.fileDescriptor))
        handle.closeFile()
        if result == 0 {
            pickedURL = nil
            currentProject = nil
            refreshLayers()
            finishOpen(label: "导入 \(url.lastPathComponent)")
            canvas.status = "imported \(url.lastPathComponent)"
            return
        }
        if let approval = importApproval() {
            importPrompt = ImportApprovalPrompt(url: url, required: approval)
        } else {
            canvas.status = "import failed: \(result)"
        }
    }

    private func importApproval() -> UInt64? {
        guard let text = pc_engine_import_approval() else { return nil }
        defer { pc_engine_string_free(text) }
        let raw = String(cString: text)
        guard let data = raw.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["pending"] as? Bool == true,
              let required = object["required"] as? NSNumber else { return nil }
        return required.uint64Value
    }

    private func finishOpen(label: String) {
        navigation.hasSession = true
        navigation.editing = true
        zoom = 1
        panX = 0
        panY = 0
        canvas.setViewport(zoom: 1)
        canvas.present()
        refreshLayers()
        if let t = AITransform.load() { docSize = "\(Int(t.docWidth))×\(Int(t.docHeight))" }
        canvas.status = "opened \(label)"
    }

    /// Write the session back to the file the user picked. The engine gets a
    /// duplicated descriptor; the security scope is held only for this call.
    private func saveBack() {
        guard let url = pickedURL else {
            canvas.status = "no picked file"
            return
        }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let handle = try? FileHandle(forWritingTo: url) else {
            canvas.status = "save: cannot write \(url.lastPathComponent)"
            return
        }
        do {
            try handle.truncate(atOffset: 0)
        } catch {
            handle.closeFile()
            canvas.status = "save: truncate failed"
            return
        }
        let result = pc_engine_save_pcraft_fd(Int32(handle.fileDescriptor))
        handle.closeFile()
        canvas.status = result == 0 ? "saved \(url.lastPathComponent)" : "save failed: \(result)"
    }

    /// Composite the document at full size and write a JPEG both to the app's
    /// Exports folder and to Photos. The engine session is thread-local, so the
    /// snapshot runs on the main actor where the document was opened; encoding
    /// and the Photos write then continue asynchronously.
    private func exportToPhotos() {
        guard !exporting else { return }
        exporting = true
        canvas.status = "导出中…"
        // One runloop hop so the 导出中… label paints before the readback.
        DispatchQueue.main.async {
            guard let image = AIModel.captureImage() else {
                exporting = false
                canvas.status = "导出失败：无法读取画布"
                return
            }
            guard let jpeg = UIImage(cgImage: image).jpegData(compressionQuality: 0.92) else {
                exporting = false
                canvas.status = "导出失败：JPEG 编码失败"
                return
            }
            let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Exports", isDirectory: true)
            let stamp = Int(Date().timeIntervalSince1970 * 1000)
            let url = directory.appendingPathComponent("export-\(stamp).jpg")
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try jpeg.write(to: url)
            } catch {
                exporting = false
                canvas.status = "导出失败：\(error.localizedDescription)"
                return
            }
            let size = "已渲染 \(image.width)×\(image.height) · \(jpeg.count / 1024) KB"
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: UIImage(cgImage: image))
            } completionHandler: { ok, error in
                DispatchQueue.main.async {
                    exporting = false
                    if ok {
                        canvas.status = "已导出到相册 · \(size)"
                    } else {
                        canvas.status = "相册写入失败：\(error?.localizedDescription ?? "无权限") · 已存 \(url.lastPathComponent)"
                    }
                    print("ios spike: export \(url.path) \(jpeg.count) bytes ok=\(ok)")
                }
            }
        }
    }

    private var studioPath: String? {
        Bundle.main.path(forResource: "studio", ofType: "pcraft")
    }

    private var savePath: String {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("studio-out.pcraft").path
    }

    var body: some View {
        productContent
        .onChange(of: canvas.surfaceRevision) { _, _ in
            if navigation.editing { refreshLayers() }
        }
        .fileImporter(isPresented: $showLibraryPicker, allowedContentTypes: [.image],
                      allowsMultipleSelection: true) { importBatch($0, intoLibrary: true) }
        .alert("Open another document?", isPresented: Binding(
            get: { pendingOpen != nil }, set: { if !$0 { pendingOpen = nil } })) {
            Button("Cancel", role: .cancel) { pendingOpen = nil }
            Button("Discard and open", role: .destructive) {
                if let request = pendingOpen { pendingOpen = nil; performOpen(request) }
            }
        } message: {
            Text("The current edit is still open. Save a project from the editor first if you want to keep its changes.")
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { _, item in
            if let item { loadPickedPhoto(item) }
        }
        .fileImporter(
            isPresented: $showPicker,
            allowedContentTypes: openFileTypes,
            allowsMultipleSelection: false
        ) { result in
            openPicked(result)
        }
        .alert(item: $importPrompt) { prompt in
            Alert(
                title: Text("需要更多内存"),
                message: Text("这个文件预计需要约 \(String(format: "%.1f", Double(prompt.required) / 1_000_000_000)) GB 像素内存。继续可能让系统因内存不足结束应用。"),
                primaryButton: .destructive(Text("仍然打开")) {
                    importPicked(prompt.url, approved: true)
                },
                secondaryButton: .cancel(Text("取消"))
            )
        }
        .sheet(isPresented: $showBatch, onDismiss: {
            if let path = pendingBatchPhoto {
                pendingBatchPhoto = nil
                requestOpen(path)
            }
        }) {
            BatchPanel(batch: batch, output: batchOutput,
                       pick: { showBatchPicker = true },
                       open: { path in
                           library.add([path])
                           pendingBatchPhoto = path
                           showBatch = false
                       }, close: { showBatch = false })
                .interactiveDismissDisabled(batch.running || batch.importing)
                .fileImporter(isPresented: $showBatchPicker, allowedContentTypes: [.image],
                              allowsMultipleSelection: true) { importBatch($0) }
        }
        .fullScreenCover(isPresented: $showCamera) { CameraControlView() }
        .sheet(isPresented: $showAI) {
            AIControlPanel(
                snapshot: ai.snapshot,
                maskApplied: ai.maskApplied,
                selectionApplied: ai.selectionApplied,
                selectedRegion: ai.selectedRegion,
                onDetect: { kind in
                    if kind == "subject" { ai.startMask() } else { ai.start(kind) }
                },
                onCancel: { ai.cancel() },
                onApplyMask: { ai.applyMask() },
                onApplySelection: { ai.applySelection() },
                onSelectRegion: { ai.selectRegion($0) },
                onClose: { showAI = false }
            )
        }
        .sheet(isPresented: $showText) {
            TextPanel().presentationDetents([.height(260)]).presentationDragIndicator(.visible)
        }
        .task {
            guard let action = ProcessInfo.processInfo.environment["PC_SPIKE_ACTION"] else { return }
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            switch action {
            case "open":
                if let path = fixturePath { canvas.open(path) }
                else { canvas.status = "fixture missing" }
            case "open-psd":
                guard let path = ProcessInfo.processInfo.environment["PC_IMPORT_PATH"] else {
                    print("ios spike: open-psd | no PC_IMPORT_PATH")
                    break
                }
                let url = URL(fileURLWithPath: path)
                if ProcessInfo.processInfo.environment["PC_APPROVE"] == "1" {
                    importPicked(url, approved: true)
                    print("ios spike: open-psd approved | \(canvas.status)")
                } else {
                    openOrImport(url)
                    print("ios spike: open-psd | \(canvas.status) prompt=\(importPrompt != nil)")
                }
                try? await Task.sleep(nanoseconds: 300_000_000)
                if let prompt = importPrompt {
                    print("ios spike: approval prompt required=\(prompt.required)")
                }
            case "openpath":
                guard let path = ProcessInfo.processInfo.environment["PC_OPEN_PATH"] else {
                    print("ios spike: openpath | no PC_OPEN_PATH")
                    break
                }
                let started = Date()
                let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int) ?? 0
                canvas.open(path)
                refreshLayers()
                let elapsed = Int(Date().timeIntervalSince(started) * 1000)
                print("ios spike: openpath \(path) \(size) bytes -> \(canvas.status) in \(elapsed) ms | layers \(layers.count)")
                if let t = AITransform.load() {
                    print("ios spike: openpath doc \(Int(t.docWidth))x\(Int(t.docHeight))")
                }
                canvas.present()
            case "flow":
                if let path = redPath { canvas.open(path) }
                print("ios spike: open | \(canvas.status)")
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                lastReply = canvas.run("image.adjustments.brightnessContrast", "{\"brightness\":-40}")
                print("ios spike: adjust | \(canvas.status) | \(lastReply)")
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                lastReply = canvas.run("edit.undo")
                print("ios spike: undo | \(canvas.status) | \(lastReply)")
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                lastReply = canvas.run("edit.redo")
                print("ios spike: redo | \(canvas.status) | \(lastReply)")
            case "move-gesture":
                // Drives the real gesture entry points (hit test + coalesced
                // translate) without touch injection; only DragGesture delivery
                // itself is stock SwiftUI.
                if let path = studioPath { canvas.open(path) }
                try? await Task.sleep(nanoseconds: 700_000_000)
                if let t = AITransform.load() {
                    let ps = Double(UIScreen.main.scale)
                    let centre = CGPoint(
                        x: (t.originX + t.docWidth * t.scale / 2) / ps,
                        y: (t.originY + t.docHeight * t.scale / 2) / ps
                    )
                    moveBegan(at: centre)
                    print("ios spike: move-gesture begin | \(canvas.status)")
                    moveDrag(CGSize(width: 40, height: 20))
                    moveDrag(CGSize(width: 80, height: 40))
                    moveReady = false
                    refreshLayers()
                    print("ios spike: move-gesture | \(layers.first { $0.active }?.name ?? "none") | \(layers.first { $0.active }?.bounds.map { "\($0.minX),\($0.minY)" } ?? "nil")")
                    canvas.present()
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    _ = canvas.run("edit.undo")
                    refreshLayers()
                    print("ios spike: move-gesture undo | \(layers.first { $0.active }?.bounds.map { "\($0.minX),\($0.minY)" } ?? "nil")")
                } else {
                    print("ios spike: move-gesture | no transform")
                }
            case "move-flow":
                if let path = studioPath { canvas.open(path) }
                try? await Task.sleep(nanoseconds: 700_000_000)
                refreshLayers()
                if let row = layers.first(where: { $0.name == "Red triangle" }) {
                    _ = canvas.run("layer.select", "{\"layer\":\(row.id)}")
                    _ = canvas.run("layer.translate", "{\"dx\":30,\"dy\":0,\"coalesce\":\"move:test\"}", rebuildProxy: true)
                    _ = canvas.run("layer.translate", "{\"dx\":30,\"dy\":0,\"coalesce\":\"move:test\"}", rebuildProxy: true)
                    refreshLayers()
                    print("ios spike: move | \(layers.first { $0.name == "Red triangle" }?.bounds.map { "\($0.minX),\($0.minY),\($0.width),\($0.height)" } ?? "nil")")
                    canvas.present()
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    _ = canvas.run("edit.undo")
                    refreshLayers()
                    print("ios spike: move undo | \(layers.first { $0.name == "Red triangle" }?.bounds.map { "\($0.minX),\($0.minY),\($0.width),\($0.height)" } ?? "nil")")
                } else {
                    print("ios spike: move | no triangle")
                }
            case "import":
                guard let path = ProcessInfo.processInfo.environment["PC_IMPORT_PATH"] else {
                    print("ios spike: import | no PC_IMPORT_PATH")
                    break
                }
                let started = Date()
                let approve = ProcessInfo.processInfo.environment["PC_IMPORT_APPROVED"] == "1"
                let imported = canvas.importFile(path, approveHighMemory: approve)
                let elapsed = Int(Date().timeIntervalSince(started) * 1000)
                refreshLayers()
                print("ios spike: import \(path) -> \(imported) in \(elapsed) ms | layers \(layers.count) | \(canvas.status)")
                if let t = AITransform.load() {
                    print("ios spike: import doc \(Int(t.docWidth))x\(Int(t.docHeight))")
                }
                canvas.present()
            case "project":
                if let path = studioPath { canvas.open(path) }
                refreshLayers()
                showLayers = true
                print("ios spike: project | \(layerStatus)")
            case "projectview":
                if let path = studioPath { canvas.open(path) }
            case "camera":
                showCamera = true
                print("ios spike: camera")
            case "pick-flow":
                let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                    .appendingPathComponent("enterprise.pcraft")
                if !FileManager.default.fileExists(atPath: docs.path), let source = studioPath {
                    try? FileManager.default.copyItem(atPath: source, toPath: docs.path)
                }
                openPicked(.success([docs]))
                try? await Task.sleep(nanoseconds: 700_000_000)
                _ = canvas.run("image.adjustments.brightnessContrast", "{\"brightness\":-20}")
                try? await Task.sleep(nanoseconds: 300_000_000)
                saveBack()
                try? await Task.sleep(nanoseconds: 700_000_000)
                let size = (try? FileManager.default.attributesOfItem(atPath: docs.path)[.size] as? Int) ?? 0
                canvas.open(docs.path)
                canvas.status = "pick-flow: saved \(size) bytes, reopened"
                print("ios spike: pick-flow done")
            case "picker":
                showPicker = true
            case "ai":
                showAI = true
            case "vision-raw":
                if let path = Bundle.main.path(forResource: "portrait_src", ofType: "jpg"),
                   let ui = UIImage(contentsOfFile: path),
                   let cg = ui.cgImage {
                    let request = VNDetectFaceRectanglesRequest()
                    let handler = VNImageRequestHandler(cgImage: cg, options: [:])
                    do {
                        try handler.perform([request])
                        print("ios spike: vision jpeg faces \((request.results ?? []).count)")
                    } catch {
                        print("ios spike: vision jpeg error \(error.localizedDescription)")
                    }
                    let detector = CIDetector(ofType: CIDetectorTypeFace, context: CIContext(),
                                              options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
                    let faces = detector?.features(in: CIImage(cgImage: cg)) ?? []
                    print("ios spike: ci jpeg faces \(faces.count)")
                } else {
                    print("ios spike: portrait jpeg missing")
                }
            case "ai-dump":
                guard let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { break }
                let path = dir.appendingPathComponent("portrait.pcraft").path
                if !FileManager.default.fileExists(atPath: path),
                   let bundled = Bundle.main.path(forResource: "portrait", ofType: "pcraft") {
                    try? FileManager.default.copyItem(atPath: bundled, toPath: path)
                }
                canvas.open(path)
                try? await Task.sleep(nanoseconds: 900_000_000)
                if let image = AIModel.captureImage() {
                    let url = dir.appendingPathComponent("ai_snapshot.png")
                    try? UIImage(cgImage: image).pngData()?.write(to: url)
                    print("ios spike: snapshot \(image.width)x\(image.height) -> \(url.path)")
                } else {
                    print("ios spike: snapshot failed")
                }
            case "ai-pose-demo":
                if let path = studioPath { canvas.open(path) }
                try? await Task.sleep(nanoseconds: 700_000_000)
                AIModel.shared.startSyntheticPose()
                let count = AIModel.shared.snapshot.points.count
                canvas.status = "pose demo: \(count) points"
                if let t = AITransform.load() { docSize = "\(Int(t.docWidth))×\(Int(t.docHeight))" }
                print("ios spike: pose demo | \(AIModel.shared.snapshot.state) | \(count) points")
            case "ai-portrait":
                guard let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { break }
                let path = dir.appendingPathComponent("portrait.pcraft").path
                if !FileManager.default.fileExists(atPath: path),
                   let bundled = Bundle.main.path(forResource: "portrait", ofType: "pcraft") {
                    try? FileManager.default.copyItem(atPath: bundled, toPath: path)
                }
                canvas.open(path)
                try? await Task.sleep(nanoseconds: 900_000_000)
                showAI = true
                try? await Task.sleep(nanoseconds: 600_000_000)
                AIModel.shared.start("face")
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                print("ios spike: ai face | \(AIModel.shared.snapshot.state) \(AIModel.shared.snapshot.boxes.count) boxes")
                AIModel.shared.start("pose")
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                print("ios spike: ai pose | \(AIModel.shared.snapshot.state) \(AIModel.shared.snapshot.boxes.count) boxes")
                AIModel.shared.start("torso")
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                print("ios spike: ai torso | \(AIModel.shared.snapshot.state) \(AIModel.shared.snapshot.boxes.count) boxes")
                showAI = false
            case "ai-mask":
                guard let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { break }
                let path = dir.appendingPathComponent("portrait.pcraft").path
                if !FileManager.default.fileExists(atPath: path),
                   let bundled = Bundle.main.path(forResource: "portrait", ofType: "pcraft") {
                    try? FileManager.default.copyItem(atPath: bundled, toPath: path)
                }
                canvas.open(path)
                try? await Task.sleep(nanoseconds: 900_000_000)
                AIModel.shared.startMask()
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                print("ios spike: ai mask | \(AIModel.shared.snapshot.state) mask=\(AIModel.shared.snapshot.mask ?? "none")")
                if let image = AIModel.captureImage() {
                    let url = dir.appendingPathComponent("ai_mask.png")
                    try? UIImage(cgImage: image).pngData()?.write(to: url)
                    print("ios spike: mask snapshot \(image.width)x\(image.height) -> \(url.path)")
                }
                let ai = AIModel.shared.snapshot
                let line = "surface=\(IOSCanvas.shared.surfaceText) | status=\(IOSCanvas.shared.status) | ai=\(ai.state) mask=\(ai.mask ?? "none")\n"
                try? line.write(to: dir.appendingPathComponent("canvas_status.txt"),
                                atomically: true, encoding: .utf8)
                print("ios spike: canvas | \(line)")
                showAI = false
            case "ai-photo":
                let path = ProcessInfo.processInfo.environment["PC_IMPORT_PATH"]
                    ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                        .appendingPathComponent("test-face.jpg").path
                importPicked(URL(fileURLWithPath: path), approved: false)
                showAI = true
                try? await Task.sleep(nanoseconds: 1_600_000_000)
                let kind = ProcessInfo.processInfo.environment["PC_AI_KIND"] ?? "face"
                if kind == "subject" { ai.startMask() } else { ai.start(kind) }
                print("ios spike: ai-photo \(kind) | \(ai.snapshot.state) boxes=\(ai.snapshot.boxes.count)")
            case "ai-region":
                // Region-to-selection spike: detect on a real photo, turn one
                // row into the document selection, then let the adjustment
                // layer consume that selection. Snapshots land in Documents.
                let path = ProcessInfo.processInfo.environment["PC_IMPORT_PATH"]
                    ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                        .appendingPathComponent("test-face.jpg").path
                importPicked(URL(fileURLWithPath: path), approved: false)
                try? await Task.sleep(nanoseconds: 1_600_000_000)
                let regionKind = ProcessInfo.processInfo.environment["PC_AI_KIND"] ?? "face"
                ai.start(regionKind)
                try? await Task.sleep(nanoseconds: 2_600_000_000)
                print("ios spike: ai-region \(regionKind) | \(ai.snapshot.state) boxes=\(ai.snapshot.boxes.count)")
                let index = Int(ProcessInfo.processInfo.environment["PC_AI_INDEX"] ?? "0") ?? 0
                guard index < ai.snapshot.boxes.count else {
                    print("ios spike: ai-region | no box \(index)")
                    break
                }
                ai.selectRegion(index)
                try? await Task.sleep(nanoseconds: 300_000_000)
                print("ios spike: ai-region selection | \(ai.selectedRegion.map(String.init) ?? "none") status=\(canvas.status)")
                if let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                    if let image = AIModel.captureImage() {
                        try? UIImage(cgImage: image).pngData()?.write(to: dir.appendingPathComponent("region_before.png"))
                    }
                    let created = canvas.runRaw(
                        "layer.newAdjustmentLayer.brightnessContrast",
                        "{\"brightness\":60,\"contrast\":0,\"name\":\"亮度/对比度\"}"
                    )
                    print("ios spike: ai-region adjust | \(created ?? "nil")")
                    try? await Task.sleep(nanoseconds: 600_000_000)
                    if let image = AIModel.captureImage() {
                        try? UIImage(cgImage: image).pngData()?.write(to: dir.appendingPathComponent("region_after.png"))
                        print("ios spike: ai-region snapshot \(image.width)x\(image.height)")
                    }
                    lastReply = canvas.run("edit.undo")
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    if let image = AIModel.captureImage() {
                        try? UIImage(cgImage: image).pngData()?.write(to: dir.appendingPathComponent("region_undo.png"))
                    }
                    print("ios spike: ai-region undo | \(lastReply)")
                }
                canvas.present()
            case "ai-sheet":
                if let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                    let path = dir.appendingPathComponent("portrait.pcraft").path
                    if !FileManager.default.fileExists(atPath: path),
                       let bundled = Bundle.main.path(forResource: "portrait", ofType: "pcraft") {
                        try? FileManager.default.copyItem(atPath: bundled, toPath: path)
                    }
                    canvas.open(path)
                }
                showAI = true
                try? await Task.sleep(nanoseconds: 1_400_000_000)
                ai.start("face")
                print("ios spike: ai-sheet | \(ai.snapshot.state) boxes=\(ai.snapshot.boxes.count)")
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                print("ios spike: ai-sheet done | \(ai.snapshot.state) boxes=\(ai.snapshot.boxes.count)")
            case "ai-subject-ui":
                // UI-test scene: a synthetic subject mask is ready in the
                // sheet and the actions are left for the test to tap.
                if let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                    let path = dir.appendingPathComponent("portrait.pcraft").path
                    if !FileManager.default.fileExists(atPath: path),
                       let bundled = Bundle.main.path(forResource: "portrait", ofType: "pcraft") {
                        try? FileManager.default.copyItem(atPath: bundled, toPath: path)
                    }
                    canvas.open(path)
                }
                try? await Task.sleep(nanoseconds: 900_000_000)
                showAI = true
                try? await Task.sleep(nanoseconds: 400_000_000)
                ai.startSyntheticSubject()
                try? await Task.sleep(nanoseconds: 600_000_000)
                print("ios spike: subject ui | \(ai.snapshot.state) mask=\(ai.snapshot.mask ?? "none")")
            case "ai-selection":
                if let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                    let path = dir.appendingPathComponent("portrait.pcraft").path
                    if !FileManager.default.fileExists(atPath: path),
                       let bundled = Bundle.main.path(forResource: "portrait", ofType: "pcraft") {
                        try? FileManager.default.copyItem(atPath: bundled, toPath: path)
                    }
                    canvas.open(path)
                }
                try? await Task.sleep(nanoseconds: 900_000_000)
                showAI = true
                try? await Task.sleep(nanoseconds: 400_000_000)
                ai.startSyntheticSubject()
                try? await Task.sleep(nanoseconds: 400_000_000)
                print("ios spike: synthetic subject | \(ai.snapshot.state) mask=\(ai.snapshot.mask ?? "none")")
                ai.applySelection()
                try? await Task.sleep(nanoseconds: 200_000_000)
                print("ios spike: selection | applied=\(ai.selectionApplied) status=\(canvas.status)")
                if let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                    if let image = AIModel.captureImage() {
                        try? UIImage(cgImage: image).pngData()?.write(to: dir.appendingPathComponent("sel_before.png"))
                    }
                    // The same command the 调整 sheet sends. With a selection
                    // active the engine gives the new layer that selection as
                    // its mask and clears the selection.
                    let created = canvas.runRaw(
                        "layer.newAdjustmentLayer.brightnessContrast",
                        "{\"brightness\":60,\"contrast\":0,\"name\":\"亮度/对比度\"}"
                    )
                    try? (created ?? "nil").write(to: dir.appendingPathComponent("sel_layer.txt"),
                                                  atomically: true, encoding: .utf8)
                    try? await Task.sleep(nanoseconds: 600_000_000)
                    if let image = AIModel.captureImage() {
                        try? UIImage(cgImage: image).pngData()?.write(to: dir.appendingPathComponent("sel_after.png"))
                    }
                    let list = canvas.runRaw("layer.list", "{\"flat\":true}")
                    try? (list ?? "nil").write(to: dir.appendingPathComponent("sel_layers.txt"),
                                               atomically: true, encoding: .utf8)
                }
                canvas.present()
            case "ai-flow":
                if let path = studioPath { canvas.open(path) }
                showAI = true
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                AIModel.shared.start("face")
                try? await Task.sleep(nanoseconds: 200_000_000)
                AIModel.shared.poll()
                AIModel.shared.poll()
                try? await Task.sleep(nanoseconds: 200_000_000)
                showAI = false
                print("ios spike: ai face done")
            case "crop-flow":
                if let path = studioPath { canvas.open(path) }
                try? await Task.sleep(nanoseconds: 800_000_000)
                beginCrop()
                if let t = cropTransform {
                    // A 700x500 doc frame at (100, 80), mapped to view points.
                    let ps = UIScreen.main.scale
                    let x0 = (100.0 * t.scale + t.originX) / ps
                    let y0 = (80.0 * t.scale + t.originY) / ps
                    let x1 = (800.0 * t.scale + t.originX) / ps
                    let y1 = (580.0 * t.scale + t.originY) / ps
                    cropViewRect = CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
                }
                print("ios spike: crop frame | \(cropSizeText)")
                try? await Task.sleep(nanoseconds: 300_000_000)
                applyCrop()
                print("ios spike: crop | \(canvas.status) | \(lastReply)")
                try? await Task.sleep(nanoseconds: 300_000_000)
                if let t = AITransform.load() {
                    print("ios spike: crop doc \(Int(t.docWidth))x\(Int(t.docHeight))")
                }
                lastReply = canvas.run("edit.undo")
                if let t = AITransform.load() {
                    print("ios spike: crop undo doc \(Int(t.docWidth))x\(Int(t.docHeight))")
                }
                lastReply = canvas.run("edit.redo")
                if let t = AITransform.load() {
                    print("ios spike: crop redo doc \(Int(t.docWidth))x\(Int(t.docHeight))")
                }
            case "text-panel":
                if let path = studioPath { canvas.open(path) }
                try? await Task.sleep(nanoseconds: 500_000_000)
                showText = true
            case "text-flow":
                if let path = studioPath { canvas.open(path) }
                try? await Task.sleep(nanoseconds: 900_000_000)
                let reply = canvas.run("type.create", "{\"x\":120,\"y\":300,\"size\":96,\"text\":\"你好 PhotoCraft\"}")
                print("ios spike: text | \(reply)")
                try? await Task.sleep(nanoseconds: 600_000_000)
                print("ios spike: text layers | \(canvas.runRaw("layer.list", "{\"flat\":true}") ?? "nil")")
            case "camera-flow":
                showCamera = true
                try? await Task.sleep(nanoseconds: 900_000_000)
                CameraModel.shared.set("iso", 0.9)
                CameraModel.shared.capture()
                print("ios spike: camera iso + capture")
            case "enterprise-flow":
                guard let input = ProcessInfo.processInfo.environment["PC_IMPORT_PATH"],
                      let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
                    print("ios spike: enterprise-flow | missing path")
                    break
                }
                let report = dir.appendingPathComponent("enterprise_flow.txt")
                func note(_ line: String) {
                    try? (line + "\n").write(to: report, atomically: true, encoding: .utf8)
                }
                let t0 = Date()
                let imported = canvas.importFile(input, approveHighMemory: true)
                let importMs = Int(Date().timeIntervalSince(t0) * 1000)
                note("import \(imported) in \(importMs) ms | \(canvas.status)")
                refreshLayers()
                let out = dir.appendingPathComponent("enterprise-out.pcraft")
                try? FileManager.default.removeItem(at: out)
                let t1 = Date()
                let saved = out.path.withCString { pc_engine_save_pcraft_path($0) }
                let saveMs = Int(Date().timeIntervalSince(t1) * 1000)
                let size = (try? FileManager.default.attributesOfItem(atPath: out.path)[.size] as? Int) ?? 0
                note("import \(imported) in \(importMs) ms\nsave \(saved) \(size) bytes in \(saveMs) ms")
                let t2 = Date()
                canvas.open(out.path)
                let openMs = Int(Date().timeIntervalSince(t2) * 1000)
                refreshLayers()
                note("import \(imported) in \(importMs) ms\nsave \(saved) \(size) bytes in \(saveMs) ms\nreopen in \(openMs) ms | layers \(layers.count) | \(canvas.status)")
                canvas.present()
            case "save":
                if let path = studioPath { canvas.open(path) }
                try? await Task.sleep(nanoseconds: 600_000_000)
                let saved = savePath.withCString { pc_engine_save_pcraft_path($0) }
                let size = (try? FileManager.default.attributesOfItem(atPath: savePath)[.size] as? Int) ?? 0
                print("ios spike: save \(saved) \(size) bytes")
                try? await Task.sleep(nanoseconds: 600_000_000)
                canvas.open(savePath)
            case "viewport":
                if let path = studioPath { canvas.open(path) }
                try? await Task.sleep(nanoseconds: 600_000_000)
                canvas.setViewport(zoom: 2)
                try? await Task.sleep(nanoseconds: 800_000_000)
                canvas.setViewport(zoom: 2, panX: 480)
                print("ios spike: viewport 2x + pan")
            case "library-fixture":
                let folder = library.root.appendingPathComponent("LibraryTestSources")
                do {
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    var paths: [String] = []
                    for (index, name) in ["library-a.png", "library-b.png", "library-c.png"].enumerated() {
                        let format = UIGraphicsImageRendererFormat()
                        format.scale = 1
                        let image = UIGraphicsImageRenderer(size: CGSize(width: 320, height: 240), format: format)
                            .image { context in
                                UIColor(red: CGFloat(index + 1) * 0.2, green: 0.35, blue: 0.5, alpha: 1).setFill()
                                context.fill(CGRect(x: 0, y: 0, width: 320, height: 240))
                            }
                        let url = folder.appendingPathComponent(name)
                        try image.pngData()?.write(to: url)
                        makeLibraryThumbnail(url)
                        paths.append(url.path)
                    }
                    library.add(paths)
                } catch { library.error = error.localizedDescription }
            case "batch-fixture":
                // Deterministic image inputs for the native batch flow test.
                let folder = FileManager.default.temporaryDirectory
                    .appendingPathComponent("batch-ui-" + UUID().uuidString)
                do {
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    var paths: [String] = []
                    for name in ["batch-a.png", "batch-b.png"] {
                        let image = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 24), format: {
                            let format = UIGraphicsImageRendererFormat()
                            format.scale = 1
                            return format
                        }()).image { context in
                            UIColor(white: 0.3, alpha: 1).setFill()
                            context.fill(CGRect(x: 0, y: 0, width: 32, height: 24))
                        }
                        let url = folder.appendingPathComponent(name)
                        guard let data = image.pngData() else { break }
                        try data.write(to: url)
                        paths.append(url.path)
                    }
                    batch.receive(paths)
                    batch.adjustments.exposure = 1
                    batch.adjustments.sizePercent = 50
                    showBatch = true
                } catch { canvas.status = "batch fixture: \(error.localizedDescription)" }
            case "studio", "layout-fixture":
                if let path = studioPath { canvas.open(path) }
                refreshLayers()
                print("ios spike: studio | \(canvas.status) | layers \(layers.count)")
            case "transform-panel":
                if let path = studioPath { canvas.open(path) }
                try? await Task.sleep(nanoseconds: 700_000_000)
                refreshLayers()
                showTransform = true
            case "transform-flow":
                // The panel's two paths through the real engine: one 90°
                // rotation and one scale, each one history step, each undone
                // back to the same bounds.
                if let path = studioPath { canvas.open(path) }
                try? await Task.sleep(nanoseconds: 700_000_000)
                refreshLayers()
                guard let before = layers.first(where: { $0.active }), let b0 = before.bounds else {
                    print("ios spike: transform-flow | no active layer")
                    break
                }
                print("ios spike: transform-flow before | \(before.name) | \(b0)")
                let rotateReply = adjustCommand("edit.transform", "{\"layer\":\(before.id),\"scaleX\":100,\"scaleY\":100,\"rotate\":90}")
                let b1 = layers.first(where: { $0.id == before.id })?.bounds
                print("ios spike: transform-flow rotate | \(rotateReply ?? "nil") | \(b1.map { "\($0)" } ?? "nil")")
                _ = canvas.run("edit.undo")
                refreshLayers()
                let b2 = layers.first(where: { $0.id == before.id })?.bounds
                print("ios spike: transform-flow undo-rotate | \(b2.map { "\($0)" } ?? "nil")")
                let scaleReply = adjustCommand("edit.transform", "{\"layer\":\(before.id),\"scaleX\":150,\"scaleY\":150,\"rotate\":0}")
                let b3 = layers.first(where: { $0.id == before.id })?.bounds
                print("ios spike: transform-flow scale | \(scaleReply ?? "nil") | \(b3.map { "\($0)" } ?? "nil")")
                _ = canvas.run("edit.undo")
                refreshLayers()
                let b4 = layers.first(where: { $0.id == before.id })?.bounds
                print("ios spike: transform-flow undo-scale | \(b4.map { "\($0)" } ?? "nil")")
            case "adjust-panel":
                if let path = studioPath { canvas.open(path) }
                try? await Task.sleep(nanoseconds: 700_000_000)
                refreshLayers()
                showAdjust = true
            case "adjust-photo":
                // Opens a real, large photo in the adjustments sheet. The
                // optional PC_UNDO_AFTER delay lets a UI drag land first,
                // then drains Undo and records how many steps the drag took.
                let path = ProcessInfo.processInfo.environment["PC_IMPORT_PATH"]
                    ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                        .appendingPathComponent("test-face.jpg").path
                importPicked(URL(fileURLWithPath: path), approved: false)
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                refreshLayers()
                showAdjust = true
                print("ios spike: adjust-photo | \(canvas.status) | layers \(layers.count) \(layers.map(\.name))")
                if let delayText = ProcessInfo.processInfo.environment["PC_UNDO_AFTER"],
                   let delay = Double(delayText) {
                    try? await Task.sleep(nanoseconds: UInt64(max(0, delay) * 1_000_000_000))
                    var report: [String] = []
                    func probeLine() -> String {
                        guard let text = pc_engine_render_probe() else { return "probe nil" }
                        defer { pc_engine_string_free(text) }
                        return String(cString: text)
                    }
                    report.append("before undo | layers \(layers.count) \(layers.map(\.name)) | \(probeLine())")
                    let count = Int(ProcessInfo.processInfo.environment["PC_UNDO_COUNT"] ?? "5") ?? 5
                    for step in 1...max(1, count) {
                        let reply = canvas.run("edit.undo")
                        try? await Task.sleep(nanoseconds: 250_000_000)
                        refreshLayers()
                        report.append("undo \(step) | \(reply) | layers \(layers.count) \(layers.map(\.name)) | \(probeLine())")
                    }
                    if let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                        try? report.joined(separator: "\n").write(
                            to: dir.appendingPathComponent("adjust_history.txt"),
                            atomically: true, encoding: .utf8)
                    }
                    print("ios spike: adjust-photo undo | " + report.joined(separator: " || "))
                }
            case "adjust":
                if let path = studioPath { canvas.open(path) }
                try? await Task.sleep(nanoseconds: 700_000_000)
                refreshLayers()
                var report: [String] = ["base layers \(layers.count)"]
                // Three ticks of one drag: same coalesce key, one undo step.
                report.append("create | " + canvas.run("layer.newAdjustmentLayer.brightnessContrast",
                                                       "{\"brightness\":40,\"coalesce\":\"adj:test\"}"))
                report.append("set 60 | " + canvas.run("layer.setAdjustment", "{\"brightness\":60,\"coalesce\":\"adj:test\"}"))
                report.append("set 80 | " + canvas.run("layer.setAdjustment", "{\"brightness\":80,\"coalesce\":\"adj:test\"}"))
                refreshLayers()
                report.append("after drag layers \(layers.count): " + layers.map { "\($0.id):\($0.name)" }.joined(separator: ", "))
                if let text = pc_engine_render_probe() {
                    defer { pc_engine_string_free(text) }
                    report.append("probe during | " + String(cString: text))
                }
                report.append("undo | " + canvas.run("edit.undo"))
                refreshLayers()
                report.append("after undo layers \(layers.count): " + layers.map { "\($0.id):\($0.name)" }.joined(separator: ", "))
                // The probe reads the composited pixels, so a changed center
                // proves the adjustment actually reached the canvas.
                if let text = pc_engine_render_probe() {
                    defer { pc_engine_string_free(text) }
                    report.append("probe | " + String(cString: text))
                }
                // The panel parses the create reply for the new layer's id;
                // run the same path so the parse is covered by this action.
                let parseProbe = adjustCommand("layer.newAdjustmentLayer.exposure", "{\"exposure\":2,\"coalesce\":\"adj:parse\"}")
                report.append("parse | \(parseProbe ?? "nil")")
                report.append("parse id | \(AdjustPanel.layerID(from: parseProbe ?? "") ?? -1)")
                if let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                    try? report.joined(separator: "\n").write(to: dir.appendingPathComponent("adjust_result.txt"),
                                                              atomically: true, encoding: .utf8)
                }
                print("ios spike: adjust | \(report.joined(separator: " | "))")
            case "layers":
                refreshLayers()
                print("ios spike: layers | \(layerStatus)")
                showLayers = true
                try? await Task.sleep(nanoseconds: 800_000_000)
                layerCommand("layer.new.layer", "{}")
                print("ios spike: new | \(layerStatus)")
                try? await Task.sleep(nanoseconds: 500_000_000)
                if let added = layers.first(where: { $0.active }) {
                    layerCommand("layer.hideLayers", "{\"layer\":\(added.id)}")
                    print("ios spike: hide | \(layerStatus)")
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    layerCommand("layer.showLayers", "{\"layer\":\(added.id)}")
                    print("ios spike: show | \(layerStatus)")
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    layerCommand("layer.duplicate", "{}")
                    print("ios spike: duplicate | \(layerStatus)")
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    layerCommand("layer.delete", "{}")
                    print("ios spike: delete | \(layerStatus)")
                }
            default:
                canvas.status = "unknown action \(action)"
            }
        }
    }

    private var editorContent: some View {
        VStack(spacing: 0) {
            if ProcessInfo.processInfo.environment["PC_SPIKE_ACTION"] == "layout-fixture" {
                HStack {
                    Button("Narrow window") { layoutProbeCompact = true }
                    Button("Wide window") { layoutProbeCompact = false }
                }
            }
            EditorTopBar(documentSize: docSize, undo: {
                lastReply = canvas.run("edit.undo")
                refreshLayers()
            }, redo: {
                lastReply = canvas.run("edit.redo")
                refreshLayers()
            }, back: { leaveEditor() }, files: { showActions = true })
            AdaptiveWorkspace(showsInspector: showLayers || showAdjust || showTransform) {
                ZStack {
                    CanvasHost()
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
                                let scale = UIScreen.main.scale
                                panX = dragBaseX + value.translation.width * scale
                                panY = dragBaseY + value.translation.height * scale
                                canvas.setViewport(zoom: zoom, panX: panX, panY: panY)
                            }
                            .onEnded { _ in
                                dragging = false
                                if moveMode {
                                    moveReady = false
                                    refreshLayers()
                                }
                            }
                        )
                    if !ai.snapshot.boxes.isEmpty && !showAI {
                        AIBoxOverlay(boxes: ai.snapshot.boxes)
                            .allowsHitTesting(false)
                    }
                    if !ai.snapshot.points.isEmpty && !showAI {
                        AIPoseOverlay(points: ai.snapshot.points)
                            .allowsHitTesting(false)
                    }
                    if cropMode {
                        CropOverlayView(rect: cropViewRect, sizeText: cropSizeText)
                            .allowsHitTesting(false)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } inspector: {
                editorInspector
            }
            if cropMode {
                HStack {
                    Button("应用裁切") { applyCrop() }.frame(minHeight: 48)
                    Button("取消") { cropMode = false; cropViewRect = .zero }.frame(minHeight: 48)
                    Text(cropSizeText).font(.caption).monospacedDigit()
                }
            }

            EditorToolBar(
                moving: moveMode,
                cropping: cropMode,
                inspector: showLayers ? .layers : (showAdjust ? .adjust : (showTransform ? .transform : nil)),
                layers: {
                    refreshLayers()
                    // Present after the refreshed layer summaries have published.
                    DispatchQueue.main.async { selectInspector(.layers) }
                },
                move: {
                    moveMode.toggle()
                    if moveMode { cropMode = false; cropViewRect = .zero }
                    canvas.status = moveMode ? "移动：拖动画面里的图层" : "移动关闭"
                },
                transform: {
                    refreshLayers()
                    DispatchQueue.main.async { selectInspector(.transform) }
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
                    refreshLayers()
                    DispatchQueue.main.async { selectInspector(.adjust) }
                },
                ai: { showAI = true }
            )

        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(MobileStyle.canvas)
        .frame(maxWidth: layoutProbeCompact ? 600 : .infinity)
    }

    private var productContent: some View {
        Group {
            if navigation.editing {
                ZStack {
                    editorContent
                        .allowsHitTesting(!showActions).accessibilityHidden(showActions)
                    if showActions {
                        EditorFileActions(status: canvas.status, open: { requestReplacement(.files) },
                            photo: { requestReplacement(.photo) },
                            batch: { showActions = false; showBatch = true },
                            save: { saveCurrentProject() }, export: { exportToPhotos() },
                            close: { showActions = false }, fit: {
                                zoom = 1; panX = 0; panY = 0
                                canvas.setViewport(zoom: 1); showActions = false
                            }, zoomIn: {
                                zoom = min(zoom * 2, 8)
                                canvas.setViewport(zoom: zoom, panX: panX, panY: panY); showActions = false
                            }, zoomOut: {
                                zoom = max(zoom / 2, 0.2)
                                canvas.setViewport(zoom: zoom, panX: panX, panY: panY); showActions = false
                            })
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(colorScheme == .dark ? Color(white: 0.12) : Color(white: 0.98))
                    }
                }.onAppear { navigation.hasSession = true }
            } else {
                MobileHome(library: library, hasSession: navigation.hasSession,
                    resume: { navigation.editing = true },
                    importPhotos: { showLibraryPicker = true },
                    openPhoto: { requestOpen($0) }, batch: {
                        batch.receive(library.selectedPaths)
                        showBatch = true
                    }, camera: { showCamera = true },
                    openProject: { requestReplacement(.files) }, newProject: { requestOpen("") })
            }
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
        case .files: showPicker = true
        case .photo: showPhotoPicker = true
        }
    }

    private func openLibraryPhoto(_ path: String) {
        showActions = false
        if path.isEmpty {
            canvas.newDocument(width: 1600, height: 1200)
            currentProject = nil
            pickedURL = nil
            finishOpen(label: "New project")
        } else if URL(fileURLWithPath: path).pathExtension.lowercased() == "pcraft" {
            currentProject = path
            openOrImport(URL(fileURLWithPath: path))
        } else {
            currentProject = nil
            openOrImport(URL(fileURLWithPath: path))
        }
        zoom = 1; panX = 0; panY = 0
        canvas.setViewport(zoom: 1)
    }

    private func saveCurrentProject() {
        if pickedURL != nil { saveBack(); return }
        let path = currentProject ?? library.root.appendingPathComponent("Projects")
            .appendingPathComponent("Project-" + UUID().uuidString + ".pcraft").path
        do {
            try FileManager.default.createDirectory(at: URL(fileURLWithPath: path).deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            let result = path.withCString { pc_engine_save_pcraft_path($0) }
            if result == 0 {
                currentProject = path
                library.recordProject(path)
                canvas.status = "saved " + URL(fileURLWithPath: path).lastPathComponent
            } else { canvas.status = "save failed: \(result)" }
        } catch { canvas.status = "save failed: \(error.localizedDescription)" }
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
    }

    private var editorInspector: AnyView {
        if showLayers { return AnyView(layerSheet) }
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

    private var layerSheet: some View {
        LayerSheet(
            rows: $layers,
            status: $layerStatus,
            close: { showLayers = false },
            run: { command, params in layerCommand(command, params) }
        )
    }

    /// Document-pixel size of the frame the finger is drawing.
    @MainActor
    private var cropSizeText: String {
        guard let transform = cropTransform, cropViewRect.width >= 1 else { return "drag to crop" }
        let r = cropDocumentRect(transform)
        return "\(Int(r.width.rounded())) × \(Int(r.height.rounded())) px"
    }

    @MainActor
    private func cropDocumentRect(_ transform: AITransform) -> CGRect {
        let r = transform.documentRect(
            viewRect: cropViewRect,
            pointScale: UIScreen.main.scale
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
        cropTransform = AITransform.load()
        cropViewRect = .zero
        cropMode = cropTransform != nil
        canvas.status = cropMode ? "crop: drag a frame on the canvas" : "crop: no view transform"
    }

    /// Start a move gesture: pick the topmost visible layer under the finger.
    @MainActor
    private func moveBegan(at start: CGPoint) {
        guard let transform = AITransform.load(), transform.scale > 0 else {
            canvas.status = "move: no view transform"
            moveReady = false
            return
        }
        moveTransform = transform
        moveSentX = 0
        moveSentY = 0
        moveKey = "move:\(Int(Date().timeIntervalSince1970 * 1000))"
        moveReady = true
        refreshLayers()
        let scale = UIScreen.main.scale
        let x = (Double(start.x) * scale - transform.originX) / transform.scale
        let y = (Double(start.y) * scale - transform.originY) / transform.scale
        let hit = layers.first { row in
            guard row.visible, let bounds = row.bounds else { return false }
            return bounds.contains(CGPoint(x: x, y: y))
        }
        if let hit {
            _ = canvas.run("layer.select", "{\"layer\":\(hit.id)}")
            canvas.status = "move: \(hit.name)"
        }
    }

    /// Translate the active layer by the unsent part of the drag, coalesced
    /// into one undo step for the whole gesture.
    @MainActor
    private func moveDrag(_ translation: CGSize) {
        guard moveReady, let transform = moveTransform, transform.scale > 0 else { return }
        let scale = UIScreen.main.scale
        let totalX = Int((Double(translation.width) * scale / transform.scale).rounded())
        let totalY = Int((Double(translation.height) * scale / transform.scale).rounded())
        let dx = totalX - moveSentX
        let dy = totalY - moveSentY
        guard dx != 0 || dy != 0 else { return }
        moveSentX = totalX
        moveSentY = totalY
        _ = canvas.run("layer.translate", "{\"dx\":\(dx),\"dy\":\(dy),\"coalesce\":\"\(moveKey)\"}", rebuildProxy: true)
        canvas.present()
    }

    @MainActor
    private func applyCrop() {
        guard let transform = cropTransform else {
            canvas.status = "crop: no view transform"
            return
        }
        let r = cropDocumentRect(transform)
        let x = Int(r.minX.rounded())
        let y = Int(r.minY.rounded())
        let w = Int(r.width.rounded())
        let h = Int(r.height.rounded())
        guard w > 0, h > 0 else {
            canvas.status = "crop: drag a frame first"
            return
        }
        let params = "{\"x\":\(x),\"y\":\(y),\"width\":\(w),\"height\":\(h)}"
        lastReply = canvas.run("image.crop", params)
        canvas.status = lastReply.contains("\"ok\":true")
            ? "cropped \(w)×\(h) at \(x),\(y)"
            : "crop failed"
        zoom = 1
        panX = 0
        panY = 0
        canvas.setViewport(zoom: 1)
        cropMode = false
        cropViewRect = .zero
        // The top bar must show the cropped size without waiting for a
        // layer-panel refresh.
        if let t = AITransform.load() { docSize = "\(Int(t.docWidth))×\(Int(t.docHeight))" }
    }

    private func refreshLayers() {
        if let t = AITransform.load() {
            docSize = "\(Int(t.docWidth))×\(Int(t.docHeight))"
        }
        guard let reply = canvas.runRaw("layer.list", "{\"flat\":true}"),
              let data = reply.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (root["ok"] as? Bool) == true,
              let result = root["result"] as? [String: Any],
              let rows = result["layers"] as? [[String: Any]] else {
            layerStatus = "layer.list failed"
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

    private func layerCommand(_ command: String, _ params: String) {
        _ = canvas.run(command, params)
        refreshLayers()
        layerStatus = "\(command) · \(layers.count) layers"
    }

    /// Feeds the adjustments sheet: full reply for the new layer's id, a
    /// fresh proxy when the document is large, then present and re-list.
    private func adjustCommand(_ command: String, _ params: String) -> String? {
        // The create reply carries the new layer's id, so this returns the
        // command result, not layer.list.
        let reply = canvas.runRaw(command, params)
        if let t = AITransform.load(), max(t.docWidth, t.docHeight) > 2048 {
            _ = pc_engine_build_proxy()
        }
        canvas.present()
        refreshLayers()
        return reply
    }
}

/// Native text field plus `type.create`: the iOS counterpart of the Android
/// A short text composer; the committed string becomes a real engine layer.
struct TextPanel: View {
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var status = "Add a caption or a title to your photo."

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Text("Text").font(.headline)
                Spacer()
                Button("Close") { dismiss() }
            }

            TextField("Enter text", text: $text)
                .textFieldStyle(.roundedBorder)
                .onChange(of: text) { _, value in
                    let scalars = value.unicodeScalars
                        .map { String(format: "U+%04X", $0.value) }
                        .joined(separator: " ")
                    record("field: \(value) | \(scalars)")
                }

            Button("Create text layer") { createLayer() }
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            Text(status)
                .font(.caption2)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)

            Spacer()
        }
        .padding(16)
    }

    private func createLayer() {
        let params = "{\"x\":120,\"y\":280,\"size\":96,\"text\":\(quoted(text))}"
        let reply = IOSCanvas.shared.run("type.create", params)
        status = reply.contains("\"ok\":true") ? "Text layer added" : "Unable to add text. Please try again."
        record("create: text=\(text) | \(reply)")
        if let image = AIModel.captureImage(),
           let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first,
           let data = UIImage(cgImage: image).pngData() {
            try? data.write(to: dir.appendingPathComponent("text_layer.png"))
            record("snapshot: \(image.width)x\(image.height)")
        }
    }

    /// Appends IME evidence to Documents/ime_log.txt. `print` is buffered away
    /// from the device console (P-053), so the file is the durable record.
    private func record(_ line: String) {
        guard let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first,
              let data = (line + "\n").data(using: .utf8) else { return }
        let url = dir.appendingPathComponent("ime_log.txt")
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: url)
        }
    }

    /// Minimal JSON string escaping for keyboard input.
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

/// Presentation prototype for camera control: one circular exposure dial with
/// shutter, aperture, ISO and exposure compensation, and a round shutter. The
/// values come from the engine `camera.*` command family; no body is attached.
/// TN3179: the Local Network alert appears on the first foreground local
/// network operation, not on a bare TCP connect (P-067). Declare the usage
/// string and `_ptp._tcp` in Info.plist, then raise the grant at launch with one
/// UDP `connect` (no packet) and one short Bonjour browse. The browser is
/// cancelled at `.ready` or after three seconds.
enum LocalNetworkPermission {
    private static let queue = DispatchQueue(label: "photocraft.local-network")
    private static var started = false

    static func requestAtLaunch() {
        #if targetEnvironment(simulator)
        return
        #else
        guard !started else { return }
        started = true
        raiseUDP(to: "192.168.31.1")
        let browser = NWBrowser(for: .bonjour(type: "_ptp._tcp", domain: nil), using: .tcp)
        browser.stateUpdateHandler = { state in
            switch state {
            case .ready, .failed, .cancelled:
                browser.cancel()
            default:
                break
            }
        }
        browser.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 3) { browser.cancel() }
        #endif
    }

    /// A UDP `connect` classifies the operation as local without sending any
    /// traffic. The typed address is used here so a launch browse answered
    /// before the user chose a body cannot mask the real session.
    static func raiseUDP(to host: String) {
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = UInt16(15740).bigEndian
        guard inet_pton(AF_INET, host, &address.sin_addr) == 1 else { return }
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else { return }
        defer { Darwin.close(fd) }
        var mutable = address
        _ = withUnsafePointer(to: &mutable) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
    }
}

/// One folder for camera captures. A new name per press keeps a second shot
/// in the same millisecond from overwriting the first.
private enum CaptureStore {
    static func nextPath() -> String? {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        let dir = docs.appendingPathComponent("Captures", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            print("ios spike: capture folder failed: \(error)")
            return nil
        }
        return dir.appendingPathComponent("capture-\(Int(Date().timeIntervalSince1970 * 1000)).jpg").path
    }
}

@MainActor
final class CameraModel: ObservableObject {
    static let shared = CameraModel()
    @Published var snapshot = CameraSnapshot()
    /// One live-view request per connection; a body that refuses the stream
    /// is not retried every poll.
    private var requestedLive = false

    func open() {
        requestedLive = false
        apply(cameraCommand("camera.open"))
    }

    /// A page appearance must not replace a live Wi-Fi session with the
    /// simulated fixture. Resume the engine's current body first, then fall
    /// back to simulation only when no session exists.
    func resume() {
        apply(cameraCommand("camera.state"))
        guard !snapshot.connected, !snapshot.pending, snapshot.error.isEmpty else { return }
        open()
    }

    func connect(host: String, port: UInt16) {
        requestedLive = false
        LocalNetworkPermission.raiseUDP(to: host)
        let params = "{\"mode\":\"wifi\",\"host\":\(cameraJSONString(host)),\"port\":\(port)}"
        apply(cameraCommand("camera.open", params))
    }

    func pollEvents() {
        drainEvents()
        if !snapshot.connected {
            requestedLive = false
        } else if !snapshot.live && !snapshot.pending && !requestedLive {
            requestedLive = true
            setLive(true)
        }
    }

    func set(_ field: String, _ value: Double) {
        apply(cameraCommand("camera.set", "{\"name\":\"\(field)\",\"value\":\(value)}"))
    }

    func focus() {
        apply(cameraCommand("camera.focus"))
    }

    /// The path makes the worker fetch the object the body named and write it
    /// before `camera.captured` is published; no path means shutter only.
    func capture() {
        let params = CaptureStore.nextPath().map { "{\"path\":\(cameraJSONString($0))}" } ?? "{}"
        apply(cameraCommand("camera.capture", params))
    }

    /// Place the saved capture as a layer in the open document. Opening it as
    /// a document would throw away the project the page was launched from;
    /// `file.placeEmbedded` is the native, journaled way onto the canvas. The
    /// engine sniffs the content, so the `.jpg` name also works for RAW.
    func importCapture() -> Bool {
        guard !snapshot.file.isEmpty else { return false }
        return importPhoto(at: snapshot.file)
    }

    /// A photo chosen while the camera page is open takes the same placement
    /// path as a capture: it joins the project instead of replacing it.
    func importPhoto(at path: String) -> Bool {
        let reply = IOSCanvas.shared.run("file.placeEmbedded",
                                         "{\"path\":\(cameraJSONString(path))}")
        return reply.contains("\"ok\":true")
    }

    func refresh() {
        apply(cameraCommand("camera.state"))
    }

    /// Copy the newest live-view JPEG out of the engine. The first call sizes
    /// the buffer (a negative count); the second fills it.
    func liveFrame() -> Data? {
        let required = pc_camera_live_frame(nil, 0)
        guard required < 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: Int(-required))
        let written = bytes.withUnsafeMutableBufferPointer { buffer in
            pc_camera_live_frame(buffer.baseAddress, buffer.count)
        }
        guard written > 0 else { return nil }
        return Data(bytes.prefix(Int(written)))
    }

    func setLive(_ on: Bool) {
        apply(cameraCommand("camera.liveView", "{\"on\":\(on)}"))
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

    /// Commands reply synchronously and also queue an event. The queue is what a
    /// real transport will fill from the body, so the client polls it instead of
    /// trusting only the reply. Status bursts are coalesced in Rust (P-062).
    private func drainEvents() {
        while let event = pc_engine_poll_event() {
            defer { pc_engine_string_free(event) }
            let text = String(cString: event)
            if text.contains("\"event\":\"camera.captured\"") {
                print("ios spike: camera event captured")
            }
            if let next = CameraSnapshot(reply: text) {
                snapshot = next
            }
        }
    }
}

struct CameraControlView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var camera = CameraModel.shared
    @State private var status = ""
    @State private var showsPhotoPicker = false
    @State private var photoItem: PhotosPickerItem?

    var body: some View {
        CameraPanel(
            snapshot: camera.snapshot,
            status: $status,
            close: { dismiss() },
            resume: { camera.resume() },
            open: { camera.open() },
            connect: { host, port in camera.connect(host: host, port: port) },
            set: { field, value in camera.set(field, value) },
            focus: { camera.focus() },
            capture: { camera.capture() },
            liveFrame: { camera.liveFrame() },
            liveLayer: { data in
                Image(uiImage: UIImage(data: data) ?? UIImage())
                    .resizable()
                    .scaledToFill()
            },
            liveView: { camera.setLive($0) },
            importFile: { _ in camera.importCapture() },
            pickPhoto: { showsPhotoPicker = true },
            poll: { camera.pollEvents() }
        )
        .photosPicker(isPresented: $showsPhotoPicker, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            loadAlbumPhoto(item)
        }
    }

    /// The picked bytes become an app-owned temporary file, then join the
    /// project through the same `file.placeEmbedded` path as a capture. The
    /// system picker runs out of process and needs no library-wide access.
    private func loadAlbumPhoto(_ item: PhotosPickerItem) {
        Task { @MainActor in
            defer { photoItem = nil }
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    status = "相册：无法读取所选照片"
                    return
                }
                let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
                let url = FileManager.default.temporaryDirectory
                    .appendingPathComponent("album-\(Int(Date().timeIntervalSince1970 * 1000)).\(ext)")
                try data.write(to: url, options: .atomic)
                status = camera.importPhoto(at: url.path)
                    ? "已从相册导入 · \(data.count / 1024) KB"
                    : "相册导入失败"
            } catch {
                status = "相册读取失败：\(error.localizedDescription)"
            }
        }
    }
}

/// Contract spike for AI jobs: start / poll / cancel over normalized,
/// result-level boxes. The body is deterministic mock data, not inference.
typealias AIJobSnapshot = AISnapshot

@MainActor
final class AIModel: ObservableObject {
    static let shared = AIModel()
    @Published var snapshot = AIJobSnapshot()
    @Published var maskApplied = false
    @Published var selectionApplied = false
    /// The row whose detected box became the document selection.
    @Published var selectedRegion: Int?
    private(set) var job: Int64 = 0
    private let queue = DispatchQueue(label: "photocraft.ai", qos: .userInitiated)

    /// Start a platform-backed job: the engine owns the job record, Vision
    /// runs here on the engine's RGBA snapshot, and the result returns through
    /// `pc_ai_job_complete` on the thread that started the job (the job store
    /// is thread-local).
    func start(_ kind: String) {
        job = kind.withCString { name in
            "{\"backend\":\"platform\"}".withCString { params in pc_ai_job_start(name, params) }
        }
        guard job > 0 else {
            snapshot = AIJobSnapshot()
            return
        }
        maskApplied = false
        selectionApplied = false
        selectedRegion = nil
        poll()
        guard let image = Self.captureImage() else {
            fail(job, "no engine snapshot")
            return
        }
        let id = job
        queue.async {
            let outcome = Result { try VisionBackend.detect(kind: kind, image: image) }
            DispatchQueue.main.async {
                switch outcome {
                case .success(let json):
                    self.complete(id, json)
                case .failure(let error):
                    #if targetEnvironment(simulator)
                    let label = kind == "pose" ? "姿态" : (kind == "torso" ? "躯干" : "人脸")
                    self.fail(id, "模拟器无法运行\(label)识别，请改用真机（\(error.localizedDescription)）")
                    #else
                    self.fail(id, error.localizedDescription)
                    #endif
                }
            }
        }
    }

    /// A subject-mask job: Vision segments the person, the engine stores the
    /// mask and applies it to the active layer. The canvas then composites the
    /// cutout; no mask pixels pass through SwiftUI state.
    func startMask() {
        job = "subject".withCString { name in
            "{\"backend\":\"platform\"}".withCString { params in pc_ai_job_start(name, params) }
        }
        guard job > 0 else {
            snapshot = AIJobSnapshot()
            return
        }
        maskApplied = false
        selectionApplied = false
        selectedRegion = nil
        poll()
        guard let image = Self.captureImage() else {
            fail(job, "no engine snapshot")
            return
        }
        let id = job
        queue.async {
            let outcome = Result { try VisionBackend.personMask(image: image) }
            DispatchQueue.main.async {
                switch outcome {
                case .success(let mask):
                    self.completeMask(id, mask)
                case .failure(let error):
                    #if targetEnvironment(simulator)
                    self.fail(id, "模拟器不支持人物蒙版，请在真机上运行（\(error.localizedDescription)）")
                    #else
                    self.fail(id, error.localizedDescription)
                    #endif
                }
            }
        }
    }

    func poll() {
        guard job > 0 else { return }
        apply(pc_ai_job_poll(job))
    }

    /// Spike-only: completes a subject job with a synthetic oval mask so the
    /// selection path can be exercised on the simulator, where Vision's
    /// person segmentation has no inference context. The mask is not a model
    /// result and is never used outside this debug action.
    func startSyntheticSubject() {
        job = "subject".withCString { name in
            "{\"backend\":\"platform\"}".withCString { params in pc_ai_job_start(name, params) }
        }
        guard job > 0 else { return }
        maskApplied = false
        selectionApplied = false
        poll()
        var width: UInt32 = 0
        var height: UInt32 = 0
        guard pc_ai_snapshot_size(&width, &height) > 0, width > 0, height > 0 else { return }
        let w = Int(width), h = Int(height)
        var gray = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h {
            let ny = (Double(y) / Double(h) - 0.5) / 0.36
            for x in 0..<w {
                let nx = (Double(x) / Double(w) - 0.5) / 0.24
                if nx * nx + ny * ny <= 1 { gray[y * w + x] = 255 }
            }
        }
        let id = job
        let reply = gray.withUnsafeBytes { bytes in
            "{\"regions\":[]}".withCString { json in
                pc_ai_job_complete_mask(id, json, width, height,
                                        bytes.bindMemory(to: UInt8.self).baseAddress, gray.count)
            }
        }
        if let reply {
            print("ios spike: synthetic mask \(String(cString: reply))")
            pc_engine_string_free(reply)
        }
        poll()
    }

    /// Spike-only: the deterministic mock pose carries a skeleton. This is
    /// the only way to check the overlay on the iOS simulator, where Vision
    /// body pose has no inference context. It is not a model result.
    func startSyntheticPose() {
        job = "pose".withCString { name in
            "{}".withCString { params in pc_ai_job_start(name, params) }
        }
        guard job > 0 else { return }
        maskApplied = false
        selectionApplied = false
        selectedRegion = nil
        for _ in 0..<4 { poll() }
    }

    func cancel() {
        guard job > 0 else { return }
        apply(pc_ai_job_cancel(job))
    }

    private func complete(_ id: Int64, _ json: String) {
        guard id == job else { return }
        let reply = json.withCString { pc_ai_job_complete(id, $0) }
        guard let reply else { return }
        pc_engine_string_free(reply)
        poll()
    }

    private func completeMask(_ id: Int64, _ mask: VisionBackend.PersonMask) {
        guard id == job else { return }
        let reply = mask.gray.withUnsafeBytes { bytes in
            "{\"regions\":[]}".withCString { json in
                pc_ai_job_complete_mask(
                    id, json,
                    UInt32(mask.width), UInt32(mask.height),
                    bytes.bindMemory(to: UInt8.self).baseAddress, mask.gray.count
                )
            }
        }
        if let reply {
            print("ios spike: mask completed \(String(cString: reply))")
            pc_engine_string_free(reply)
        }
        poll()
    }

    /// Applies the finished job's mask to the active layer. Detection never
    /// changes pixels on its own; the AI sheet asks for this.
    func applyMask() {
        guard job > 0 else { return }
        let applied = pc_ai_job_apply_mask(job, 0)
        var ok = false
        if let applied {
            let text = String(cString: applied)
            ok = text.contains("\"ok\":true")
            pc_engine_string_free(applied)
        }
        maskApplied = ok
        if ok { IOSCanvas.shared.present() }
        poll()
    }

    /// Turns the finished mask into the document selection. The layer's
    /// pixels are untouched; a later adjustment is limited to the selection.
    func applySelection() {
        guard job > 0 else { return }
        let applied = pc_ai_job_apply_selection(job)
        var ok = false
        if let applied {
            let text = String(cString: applied)
            ok = text.contains("\"ok\":true")
            pc_engine_string_free(applied)
        }
        selectionApplied = ok
        if ok { IOSCanvas.shared.present() }
        poll()
    }

    /// Turns one detected row into the document selection: a soft ellipse for
    /// a face and a soft rectangle for a person/torso. The layer's pixels are
    /// untouched, so the next adjustment is limited to the region.
    func selectRegion(_ index: Int) {
        guard job > 0 else { return }
        let applied = pc_ai_job_apply_region_selection(job, UInt32(index))
        var ok = false
        if let applied {
            let text = String(cString: applied)
            ok = text.contains("\"ok\":true")
            print("ios spike: ai region selection \(index) | \(text)")
            pc_engine_string_free(applied)
        }
        selectedRegion = ok ? index : nil
        if ok { IOSCanvas.shared.present() }
        poll()
    }

    private func fail(_ id: Int64, _ message: String) {
        guard id == job else { return }
        let reply = message.withCString { pc_ai_job_fail(id, $0) }
        guard let reply else { return }
        pc_engine_string_free(reply)
        poll()
    }

    private func apply(_ reply: UnsafeMutablePointer<CChar>?) {
        guard let reply else { return }
        defer { pc_engine_string_free(reply) }
        if let next = AIJobSnapshot(reply: String(cString: reply)) {
            snapshot = next
        }
    }

    /// The engine composites the active document to RGBA8 for the backend.
    static func captureImage() -> CGImage? {
        var width: UInt32 = 0
        var height: UInt32 = 0
        let needed = pc_ai_snapshot_size(&width, &height)
        guard needed > 0, width > 0, height > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: Int(needed))
        let written = bytes.withUnsafeMutableBufferPointer { buffer in
            pc_ai_snapshot(buffer.baseAddress, buffer.count, &width, &height)
        }
        guard written == needed else { return nil }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(
            width: Int(width), height: Int(height),
            bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: Int(width) * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )
    }
}

/// Surface-space transform for the current viewport, from the engine. The UI
/// uses it only to place normalized result boxes; document pixels stay in Rust.
struct AITransform {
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
}

extension AITransform {
    static func load() -> AITransform? {
        guard let reply = pc_engine_view_transform() else { return nil }
        defer { pc_engine_string_free(reply) }
        return AITransform(reply: String(cString: reply))
    }

    /// Map a rectangle in canvas-view points to document pixels; `pointScale`
    /// converts points to surface pixels.
    func documentRect(viewRect: CGRect, pointScale: CGFloat) -> CGRect {
        guard scale > 0 else { return .zero }
        let x0 = (viewRect.minX * pointScale - originX) / scale
        let y0 = (viewRect.minY * pointScale - originY) / scale
        let x1 = (viewRect.maxX * pointScale - originX) / scale
        let y1 = (viewRect.maxY * pointScale - originY) / scale
        return CGRect(x: min(x0, x1), y: min(y0, y1),
                      width: abs(x1 - x0), height: abs(y1 - y0))
    }
}

/// The live crop frame: a white rectangle and its document-pixel size.
struct CropOverlayView: View {
    let rect: CGRect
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
    @State private var transform: AITransform?

    var body: some View {
        GeometryReader { geo in
            if let transform {
                ForEach(boxes) { box in
                    let rect = self.rect(box, transform, geo.size)
                    Rectangle()
                        .stroke(Color.green, lineWidth: 2)
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                }
            }
        }
        .onAppear(perform: load)
    }

    private func load() {
        guard let reply = pc_engine_view_transform() else { return }
        defer { pc_engine_string_free(reply) }
        transform = AITransform(reply: String(cString: reply))
    }

    private func rect(_ box: AIBox, _ transform: AITransform, _ size: CGSize) -> CGRect {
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
    @State private var transform: AITransform?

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
        .onAppear(perform: load)
    }

    private func load() {
        transform = AITransform.load()
    }

    private func joint(_ id: Int, _ point: AIPosePoint, _ transform: AITransform,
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

@main
struct PhotoCraftIOSDemoApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .onAppear { LocalNetworkPermission.requestAtLaunch() }
        }
    }
}
