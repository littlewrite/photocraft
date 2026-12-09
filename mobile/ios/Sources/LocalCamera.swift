import AVFoundation
import SwiftUI
import UIKit

/// The phone's own camera behind the shared camera page. The page owns the
/// layout and the shutter cadence; this model owns the capture session, the
/// preview layer and the files a press writes. Captures land in the same
/// `Captures` folder the tether uses, so the batch panel takes either source.
final class LocalCameraModel: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    @Published private(set) var state = LocalCameraState()
    /// Files saved during this visit; the page hands them to the batch panel.
    @Published private(set) var captures: [String] = []

    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "photocraft.local-camera")
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var input: AVCaptureDeviceInput?
    private var position: AVCaptureDevice.Position = .back
    private var flash: AVCaptureDevice.FlashMode = .off
    private var started = false
    /// One photo output write at a time; a second press waits for the first.
    private var saving = false

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            begin()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if granted { self.begin() } else { self.fail("相机权限被拒绝") }
                }
            }
        default:
            fail("相机权限被拒绝")
        }
    }

    func stop() {
        guard started else { return }
        started = false
        queue.async { [weak self] in
            guard let self else { return }
            if self.session.isRunning { self.session.stopRunning() }
            DispatchQueue.main.async { self.state.running = false }
        }
    }

    func switchLens() {
        let next: AVCaptureDevice.Position = position == .back ? .front : .back
        guard started, let device = captureDevice(for: next) else { return }
        position = next
        flash = .off
        state.lens = next == .back ? "后置" : "前置"
        state.flash = "关"
        queue.async { [weak self] in
            guard let self else { return }
            self.session.beginConfiguration()
            self.install(device)
            self.session.commitConfiguration()
        }
    }

    func cycleFlash() {
        guard position == .back,
              let device = captureDevice(for: .back),
              device.hasFlash else {
            state.flash = "关"
            return
        }
        switch flash {
        case .off:
            flash = .auto
            state.flash = "自动"
        case .auto:
            flash = .on
            state.flash = "开"
        default:
            flash = .off
            state.flash = "关"
        }
    }

    func setEV(_ value: Double) {
        let clamped = min(3, max(-3, value))
        state.ev = clamped
        guard started, let device = captureDevice(for: position) else { return }
        queue.async {
            do {
                try device.lockForConfiguration()
                let bias = max(device.minExposureTargetBias,
                               min(device.maxExposureTargetBias, Float(clamped)))
                device.setExposureTargetBias(bias)
                device.unlockForConfiguration()
            } catch {
                print("ios: exposure bias failed: \(error)")
            }
        }
    }

    /// The page reports the tap in preview coordinates; the layer converts it
    /// so a front-camera preview's mirroring does not invert the focus point.
    func focus(normalized point: CGPoint) {
        guard started, let device = captureDevice(for: position) else { return }
        var devicePoint = point
        if let layer = previewLayer, layer.bounds.width > 0 {
            let layerPoint = CGPoint(x: point.x * layer.bounds.width,
                                     y: point.y * layer.bounds.height)
            devicePoint = layer.captureDevicePointConverted(fromLayerPoint: layerPoint)
        } else if position == .front {
            devicePoint.x = 1 - devicePoint.x
        }
        queue.async {
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = devicePoint
                    device.focusMode = .autoFocus
                }
                if device.isExposurePointOfInterestSupported {
                    device.exposurePointOfInterest = devicePoint
                    device.exposureMode = .autoExpose
                }
                device.unlockForConfiguration()
            } catch {
                print("ios: focus failed: \(error)")
            }
        }
    }

    func capture() {
        guard started, !saving else { return }
        saving = true
        state.error = ""
        let flashMode = flash
        queue.async { [weak self] in
            guard let self else { return }
            let settings = AVCapturePhotoSettings()
            if self.photoOutput.supportedFlashModes.contains(flashMode) {
                settings.flashMode = flashMode
            }
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    func attach(previewLayer layer: AVCaptureVideoPreviewLayer) {
        previewLayer = layer
    }

    // MARK: - Session

    private func begin() {
        #if targetEnvironment(simulator)
        fail("模拟器没有相机设备")
        #else
        guard !started else { return }
        guard let device = captureDevice(for: position) else {
            fail("没有找到相机")
            return
        }
        started = true
        state.available = true
        state.error = ""
        queue.async { [weak self] in
            guard let self else { return }
            self.session.beginConfiguration()
            self.session.sessionPreset = .photo
            self.install(device)
            if self.session.canAddOutput(self.photoOutput) {
                self.session.addOutput(self.photoOutput)
            }
            self.session.commitConfiguration()
            self.session.startRunning()
            let running = self.session.isRunning
            DispatchQueue.main.async {
                self.state.running = running
                if !running { self.state.error = "相机启动失败" }
            }
        }
        #endif
    }

    /// Runs inside a configuration block; the old input is replaced in place so
    /// the running session keeps its outputs.
    private func install(_ device: AVCaptureDevice) {
        do {
            let next = try AVCaptureDeviceInput(device: device)
            if let input { session.removeInput(input) }
            guard session.canAddInput(next) else {
                DispatchQueue.main.async { self.fail("相机输入失败") }
                return
            }
            session.addInput(next)
            input = next
        } catch {
            print("ios: camera input failed: \(error)")
            DispatchQueue.main.async { self.fail("相机输入失败") }
        }
    }

    private func captureDevice(for position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera],
            mediaType: .video,
            position: position
        ).devices.first
    }

    private func fail(_ message: String) {
        state.error = message
        state.running = false
    }

    // MARK: - Photo output

    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishProcessingPhoto photo: AVCapturePhoto,
                     error: Error?) {
        if let error {
            print("ios: local capture failed: \(error)")
        }
        DispatchQueue.main.async {
            self.saving = false
            guard let data = photo.fileDataRepresentation(), error == nil else {
                self.state.error = "保存照片失败"
                return
            }
            guard let path = Self.nextPath() else {
                self.state.error = "无法创建拍摄文件夹"
                return
            }
            do {
                try data.write(to: URL(fileURLWithPath: path), options: .atomic)
            } catch {
                print("ios: local capture write failed: \(error)")
                self.state.error = "保存照片失败"
                return
            }
            self.captures.append(path)
            self.state.file = path
            self.state.name = (path as NSString).lastPathComponent
            self.state.bytes = data.count
            self.state.shots += 1
        }
    }

    private static func nextPath() -> String? {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = docs.appendingPathComponent("Captures", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            print("ios: capture folder failed: \(error)")
            return nil
        }
        return dir.appendingPathComponent("local-\(Int(Date().timeIntervalSince1970 * 1000)).jpg").path
    }
}

/// The preview surface: the capture session's layer fills the page's preview
/// frame, so the session never renders into the page twice.
final class CameraPreviewUIView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let connection = previewLayer.connection,
              connection.isVideoRotationAngleSupported(90) else { return }
        connection.videoRotationAngle = rotationAngle
    }

    /// The angle the stream rotates to match the interface; the preview layer
    /// does not follow device rotation on its own.
    private var rotationAngle: CGFloat {
        switch window?.windowScene?.interfaceOrientation {
        case .landscapeRight: return 0
        case .landscapeLeft: return 180
        case .portraitUpsideDown: return 270
        default: return 90
        }
    }
}

struct LocalCameraPreview: UIViewRepresentable {
    let model: LocalCameraModel

    func makeUIView(context: Context) -> CameraPreviewUIView {
        let view = CameraPreviewUIView()
        view.backgroundColor = .black
        view.previewLayer.videoGravity = .resizeAspectFill
        view.previewLayer.session = model.session
        model.attach(previewLayer: view.previewLayer)
        return view
    }

    func updateUIView(_ view: CameraPreviewUIView, context: Context) {
        if view.previewLayer.session !== model.session {
            view.previewLayer.session = model.session
        }
    }
}
