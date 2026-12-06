// iOS ImageCaptureCore probe: the same PTP path the Mac probe uses, on a phone.
//
// Facts this probe is built on (from the Mac probe and earlier runs):
//   * `requestSendPTPCommand` hands back (data phase, response container);
//     the response code lives in the container at offset 6.
//   * The body needs 0x9202 GetExtendedDeviceInfo between SDIO phase 2 and 3,
//     then 0xD26A=2 and 0xD222=0x11 before it answers property packets.
//   * Properties are read with 0x9209 GetAllDevicePropertyInfo, not 0x9204.
import SwiftUI
import ImageCaptureCore
import UIKit

private func le16(_ value: UInt16) -> [UInt8] { [UInt8(value & 0xff), UInt8(value >> 8)] }
private func le32(_ value: UInt32) -> [UInt8] {
    [UInt8(value & 0xff), UInt8((value >> 8) & 0xff), UInt8((value >> 16) & 0xff), UInt8(value >> 24)]
}
private func ptpCommand(_ code: UInt16, _ parameters: [UInt32] = [], transaction: UInt32 = 0) -> Data {
    var bytes = le32(UInt32(12 + parameters.count * 4)) + le16(1) + le16(code) + le32(transaction)
    for parameter in parameters { bytes += le32(parameter) }
    return Data(bytes)
}
private func read16(_ data: Data, _ offset: Int) -> UInt16 {
    guard offset + 1 < data.count else { return 0 }
    return UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
}
private func read32(_ data: Data, _ offset: Int) -> UInt32 {
    guard offset + 3 < data.count else { return 0 }
    return UInt32(data[offset]) | (UInt32(data[offset + 1]) << 8)
        | (UInt32(data[offset + 2]) << 16) | (UInt32(data[offset + 3]) << 24)
}
private func read64(_ data: Data, _ offset: Int) -> UInt64 {
    UInt64(read32(data, offset)) | (UInt64(read32(data, offset + 4)) << 32)
}
private func hex(_ data: Data, limit: Int = 24) -> String {
    data.prefix(limit).map { String(format: "%02x", $0) }.joined(separator: " ")
}
private func ptpString(_ data: Data, _ offset: inout Int) -> String {
    guard offset < data.count else { return "" }
    let count = Int(data[offset]); offset += 1
    guard count > 0 else { return "" }
    let start = offset
    offset = min(data.count, offset + count * 2)
    var out = ""
    for index in 0..<count {
        let position = start + index * 2
        guard position + 1 < data.count else { break }
        let unit = read16(data, position)
        if unit == 0 { break }
        if let scalar = Unicode.Scalar(unit) { out.unicodeScalars.append(scalar) }
    }
    return out
}

// MARK: - DeviceInfo

struct DeviceInfo {
    var operations: Set<UInt16> = []
    var properties: Set<UInt16> = []
    var maker = "", model = "", version = "", serial = ""
}

func parseDeviceInfo(_ data: Data) -> DeviceInfo {
    var info = DeviceInfo()
    var offset = 8
    _ = ptpString(data, &offset)
    offset = min(offset + 2, data.count)

    func readArray16() -> [UInt16] {
        guard offset + 4 <= data.count else { return [] }
        let count = Int(read32(data, offset))
        offset += 4
        var values: [UInt16] = []
        for _ in 0..<count {
            guard offset + 2 <= data.count else { break }
            values.append(read16(data, offset))
            offset += 2
        }
        return values
    }

    info.operations = Set(readArray16())
    _ = readArray16()
    info.properties = Set(readArray16())
    _ = readArray16()
    _ = readArray16()
    info.maker = ptpString(data, &offset)
    info.model = ptpString(data, &offset)
    info.version = ptpString(data, &offset)
    info.serial = ptpString(data, &offset)
    return info
}

// MARK: - Property packets (0x9209)

struct Prop {
    let code: UInt16
    let type: UInt16
    let value: Data
}

func valueByteCount(_ type: UInt16, _ data: Data, _ offset: Int) -> Int {
    let arrayElementSize: Int?
    switch type {
    case 0x4001: arrayElementSize = 1
    case 0x4002: arrayElementSize = 2
    case 0x4003: arrayElementSize = 4
    case 0x4004: arrayElementSize = 8
    case 0x4005, 0x4006: arrayElementSize = 16
    default: arrayElementSize = nil
    }
    if let element = arrayElementSize {
        guard offset + 4 <= data.count else { return 4 }
        return 4 + Int(read32(data, offset)) * element
    }
    switch type {
    case 0x0001, 0x0002: return 1
    case 0x0003, 0x0004: return 2
    case 0x0005, 0x0006: return 4
    case 0x0007, 0x0008: return 8
    case 0x0009, 0x000A: return 16
    case 0xFFFF:
        guard offset < data.count else { return 1 }
        return 1 + Int(data[offset]) * 2
    default: return 0
    }
}

func propertyCount(_ data: Data) -> Int {
    data.count >= 4 ? Int(read32(data, 0)) : 0
}

func currentProp(_ code: UInt16, in data: Data) -> Prop? {
    guard data.count > 20 else { return nil }
    var offset = 8
    while offset + 10 <= data.count {
        if read16(data, offset) == code, data[offset + 4] == 0x01 {
            let type = read16(data, offset + 2)
            let width = valueByteCount(type, data, offset + 6)
            let start = offset + 6 + width
            if width > 0, start + width <= data.count {
                return Prop(code: code, type: type, value: data.subdata(in: start..<start + width))
            }
        }
        offset += 1
    }
    return nil
}

func intValue(_ prop: Prop) -> Int64? {
    switch prop.value.count {
    case 1: return Int64(prop.value[0])
    case 2: return Int64(read16(prop.value, 0))
    case 4: return Int64(read32(prop.value, 0))
    case 8: return Int64(bitPattern: read64(prop.value, 0))
    default: return nil
    }
}

let knownProps: [UInt16: String] = [
    0x5001: "BatteryLevel", 0x5005: "WhiteBalance", 0x5007: "FNumber",
    0x500A: "FocusMode", 0x500C: "FocusMetering", 0x500E: "ExposureProgramMode",
    0x5010: "ExposureBiasCompensation",
    0xD20D: "ShutterSpeed", 0xD21E: "IsoSpeedRate", 0xD221: "StillQuality",
    0xD222: "SDIO_MediaProfile", 0xD26A: "SDIO_FileTransferMode",
    0xD211: "AspectRatio", 0xD215: "LastCapturedHandle", 0xD269: "FileFormat",
]

// MARK: - Probe

final class CameraProbe: NSObject, ObservableObject, ICDeviceBrowserDelegate, ICCameraDeviceDelegate {
    @Published private(set) var log = ""
    private let browser = ICDeviceBrowser()
    private var camera: ICCameraDevice?
    private var started = false
    private var controlAuthorized = false
    private var props = Data()
    private var liveViewFrames = 0
    private var liveViewBytes = 0

    private var action: String { ProcessInfo.processInfo.environment["PC_PROBE_ACTION"] ?? "live" }

    func authName(_ status: ICAuthorizationStatus) -> String {
        switch status.rawValue {
        case ICAuthorizationStatus.notDetermined.rawValue: return "notDetermined"
        case ICAuthorizationStatus.restricted.rawValue: return "restricted"
        case ICAuthorizationStatus.denied.rawValue: return "denied"
        case ICAuthorizationStatus.authorized.rawValue: return "authorized"
        default: return "unknown(\(status.rawValue))"
        }
    }

    func start() {
        guard !started else { return }
        started = true
        append("probe start, action=\(action)")
        browser.delegate = self
        browser.browsedDeviceTypeMask = ICDeviceTypeMask(
            rawValue: ICDeviceTypeMask.camera.rawValue | ICDeviceLocationTypeMask.local.rawValue) ?? .camera
        let status = browser.controlAuthorizationStatus
        append("control authorization: \(authName(status))")
        controlAuthorized = status == ICAuthorizationStatus.authorized
        if controlAuthorized { beginBrowsing(); return }
        append("asking for control authorization — watch the phone")
        browser.requestControlAuthorization { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                self.append("control authorization result: \(self.authName(result))")
                self.controlAuthorized = result == ICAuthorizationStatus.authorized
                self.beginBrowsing()
            }
        }
    }

    private func beginBrowsing() {
        guard !browser.isBrowsing else { return }
        browser.start()
        append("browsing for local cameras…")
    }

    func deviceBrowser(_ browser: ICDeviceBrowser, didAdd device: ICDevice, moreComing: Bool) {
        append("device added: \(device.name ?? "?")")
        guard let camera = device as? ICCameraDevice else { return }
        self.camera = camera
        camera.delegate = self
        append("camera: vendor=\(camera.usbVendorID) product=\(camera.usbProductID)")
        guard controlAuthorized else {
            append("no control authorization; not opening a session")
            return
        }
        camera.requestOpenSession()
    }

    func didRemove(_ device: ICDevice) {
        append("device removed by the system")
    }

    func deviceBrowser(_ browser: ICDeviceBrowser, didRemove device: ICDevice, moreGoing: Bool) {
        append("device removed: \(device.name ?? "?")")
    }

    func device(_ device: ICDevice, didCloseSessionWithError error: Error?) {
        append("session closed: \(error?.localizedDescription ?? "ok")")
    }

    func device(_ device: ICDevice, didOpenSessionWithError error: Error?) {
        if let error { append("open session failed: \(error.localizedDescription)"); return }
        append("session open")
        handshake()
    }

    func deviceDidBecomeReady(withCompleteContentCatalog device: ICCameraDevice) {
        append("content catalog ready")
    }
    func cameraDevice(_ camera: ICCameraDevice, didAdd items: [ICCameraItem]) {}
    func cameraDevice(_ camera: ICCameraDevice, didRemove items: [ICCameraItem]) {}
    func cameraDevice(_ camera: ICCameraDevice, didRenameItems items: [ICCameraItem]) {}
    func cameraDeviceDidChangeCapability(_ camera: ICCameraDevice) {}
    private var lastObjectAdded: UInt32?

    func cameraDevice(_ camera: ICCameraDevice, didReceivePTPEvent eventData: Data) {
        let code = read16(eventData, 6)
        var params: [UInt32] = []
        var offset = 12
        while offset + 4 <= eventData.count {
            params.append(read32(eventData, offset))
            offset += 4
        }
        append(String(format: "PTP event 0x%04x %@", code,
                      params.map { String(format: "0x%08x", $0) }.joined(separator: " ")))
        if code == 0x4002, let handle = params.first {
            lastObjectAdded = handle
        }
    }
    func cameraDevice(_ camera: ICCameraDevice, didReceiveThumbnail thumbnail: CGImage?,
                      for item: ICCameraItem, error: Error?) {}
    func cameraDevice(_ camera: ICCameraDevice, didReceiveMetadata metadata: [AnyHashable: Any]?,
                      for item: ICCameraItem, error: Error?) {}
    func cameraDeviceDidRemoveAccessRestriction(_ device: ICDevice) {}
    func cameraDeviceDidEnableAccessRestriction(_ device: ICDevice) {}

    // MARK: - Handshake, mirroring tools/macos-usb-probe

    private func handshake() {
        send(0x1001, [], label: "GetDeviceInfo") { [weak self] info in
            guard let self else { return }
            let parsed = parseDeviceInfo(info)
            self.append("device: \(parsed.maker) \(parsed.model) fw \(parsed.version)")
            self.append("ops=\(parsed.operations.count) props=\(parsed.properties.count) " +
                        "capture=\(parsed.operations.contains(0x100E)) liveview=\(parsed.operations.contains(0x9203))")
            self.send(0x9201, [1, 0, 0], label: "SDIO 1") { _ in
                self.send(0x9201, [2, 0, 0], label: "SDIO 2") { _ in
                    self.send(0x1001, [], label: "GetDeviceInfo 2") { _ in
                        self.send(0x9202, [0x12C, 1], label: "ExtendedDeviceInfo", allowOther: true) { _ in
                            self.send(0x9201, [3, 0, 0], label: "SDIO 3", allowOther: true) { _ in
                                self.send(0x9205, [0xD26A], label: "PC transfer 0xD26A=2",
                                          outData: Data([2, 0]), allowOther: true) { _ in
                                    self.send(0x9205, [0xD222], label: "Store 0xD222=0x11",
                                              outData: Data([0x11, 0]), allowOther: true) { _ in
                                        self.append("handshake complete")
                                        self.readProperties()
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func readProperties() {
        send(0x9209, [], label: "props 0x9209") { [weak self] data in
            guard let self else { return }
            self.props = data
            self.append("props: \(propertyCount(data)) entries, \(data.count) bytes")
            if self.action == "dump" {
                var offset = 8
                while offset + 6 <= data.count {
                    let code = read16(data, offset)
                    let type = read16(data, offset + 2)
                    let width = valueByteCount(type, data, offset + 6)
                    let start = offset + 6 + width
                    if width > 0, start + width <= data.count {
                        let value = data.subdata(in: start..<start + width)
                        self.append(String(format: "   0x%04x type=0x%04x %@ (%d)",
                                           code, type, hex(value, limit: 8), width))
                    }
                    offset += 1
                    // Step to the next descriptor by matching the same record.
                    while offset + 6 <= data.count {
                        let candidate = read16(data, offset)
                        if data[offset + 4] == 0x01, candidate != 0 || true { break }
                        offset += 1
                    }
                }
            }
            for (code, name) in knownProps.sorted(by: { $0.key < $1.key }) {
                if let prop = currentProp(code, in: data) {
                    let value = intValue(prop).map(String.init) ?? "0x" + hex(prop.value, limit: 8)
                    self.append(String(format: "   %-22@ 0x%04x type=0x%04x value=%@", name, code, prop.type, value))
                }
            }
            if self.action == "props" {
                self.append("done (props only)")
            } else if self.action == "write" {
                self.isoTest()
            } else {
                self.startLiveView()
            }
        }
    }

    /// Writes ISO to 200, reads it back through 0x9209, then restores the original value.
    private func isoTest() {
        guard let prop = currentProp(0xD21E, in: props), let original = intValue(prop) else {
            append("iso absent from the property packet")
            return
        }
        var target = Data()
        for index in 0..<4 { target.append(UInt8((UInt32(200) >> (8 * UInt32(index))) & 0xff)) }
        append("iso write 200 (was \(original))")
        send(0x9205, [0xD21E], label: "ISO write 200", outData: target, allowOther: true) { [weak self] _ in
            guard let self else { return }
            self.pollIso(tried: 0, target: 200) { value in
                self.append("iso after write = \(value.map(String.init) ?? "absent")")
                self.send(0x9205, [0xD21E], label: "ISO restore", outData: prop.value, allowOther: true) { [weak self] _ in
                    guard let self else { return }
                    self.pollIso(tried: 0, target: original) { back in
                        self.append("iso restored = \(back.map(String.init) ?? "absent") (was \(original))")
                        self.append("done (write round trip)")
                    }
                }
            }
        }
    }

    private func pollIso(tried: Int, target: Int64, then: @escaping (Int64?) -> Void) {
        send(0x9209, [], label: "iso readback", allowOther: true, quiet: true) { [weak self] data in
            guard let self else { return }
            let value = currentProp(0xD21E, in: data).flatMap(intValue)
            if value == target || tried >= 10 { then(value); return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                self.pollIso(tried: tried + 1, target: target, then: then)
            }
        }
    }

    // MARK: - Live view

    private func startLiveView() {
        append("live view: StartLiveView")
        send(0x1009, [0xFFFF_C002], label: "StartLiveView", allowOther: true) { [weak self] data in
            guard let self else { return }
            if let jpeg = self.jpeg(in: data) {
                self.append("live view: first frame \(jpeg.count) bytes")
                self.liveViewFrames += 1
                self.liveViewBytes += jpeg.count
                if let image = UIImage(data: jpeg) {
                    self.append("   frame size \(Int(image.size.width))x\(Int(image.size.height))")
                    try? jpeg.write(to: self.documents.appendingPathComponent("liveview.jpg"))
                }
            } else {
                self.append("live view: start returned \(data.count) bytes without JPEG: \(hex(data, limit: 16))")
            }
            self.pollLiveView(started: Date())
        }
    }

    private func pollLiveView(started: Date) {
        guard Date().timeIntervalSince(started) < 6 else {
            let seconds = Date().timeIntervalSince(started)
            let fps = Double(liveViewFrames) / max(seconds, 0.001)
            append(String(format: "live view: %d frames, %.1f fps, avg %d bytes",
                         liveViewFrames, fps, liveViewFrames > 0 ? liveViewBytes / liveViewFrames : 0))
            finish()
            return
        }
        send(0x1009, [0xFFFF_C002], label: "liveview frame", allowOther: true, quiet: true) { [weak self] data in
            guard let self else { return }
            if let jpeg = self.jpeg(in: data) {
                self.liveViewFrames += 1
                self.liveViewBytes += jpeg.count
            }
            self.pollLiveView(started: started)
        }
    }

    private func finish() {
        if action == "capture" {
            send(0x100C, [], label: "EndLiveView", allowOther: true) { [weak self] _ in
                self?.capture()
            }
        } else {
            append("done (set PC_PROBE_ACTION=capture to press the shutter)")
        }
    }

    // MARK: - Shutter

    func captureNow() { capture() }

    private var captureRunning = false

    /// Sony's order, as the Android probe proved it: release a stuck button, let the body
    /// wake for three seconds, ask for JPEG, half press, full press, poll focus, release,
    /// then read the shot out of the RAM object.
    private func capture() {
        guard !captureRunning else { return }
        captureRunning = true
        releaseShutter {
            self.waitForBody { [weak self] in
                guard let self else { return }
                self.send(0x9205, [0xD269], label: "file format 0xD269=2",
                          outData: Data([2]), allowOther: true) { _ in
                    self.append("capture: S1 down")
                    self.shutter(0xD2C1, pressed: true) {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            self.append("capture: S2 down")
                            self.shutter(0xD2C2, pressed: true) {
                                self.pollFocus(until: Date().addingTimeInterval(1.0)) {
                                    self.append("capture: release")
                                    self.releaseShutter {
                                        self.awaitImage(started: Date(), attempt: 0)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func releaseShutter(_ then: @escaping () -> Void) {
        shutter(0xD2C2, pressed: false) {
            self.shutter(0xD2C1, pressed: false) { then() }
        }
    }

    private func waitForBody(_ then: @escaping () -> Void) {
        append("capture: polling props for 3 s while the body wakes up")
        let deadline = Date().addingTimeInterval(3)
        func poll() {
            if Date() >= deadline { then(); return }
            send(0x9209, [], label: "wake props", allowOther: true, quiet: true) { _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { poll() }
            }
        }
        poll()
    }

    private func pollFocus(until deadline: Date, then: @escaping () -> Void) {
        if Date() >= deadline { then(); return }
        send(0x9209, [], label: "focus poll", allowOther: true, quiet: true) { [weak self] data in
            guard let self else { return }
            if let focus = currentProp(0xD213, in: data).flatMap(intValue) {
                if focus == 2 || focus == 3 { self.append("capture: focus found"); then(); return }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.pollFocus(until: deadline, then: then) }
        }
    }

    private func awaitImage(started: Date, attempt: Int) {
        if Date().timeIntervalSince(started) > 25 {
            append("capture: no image after 25 s")
            captureRunning = false
            return
        }
        send(0x1009, [0xFFFF_C001], label: "GetObject RAM 0xffffc001", allowOther: true, quiet: true) { [weak self] data in
            guard let self else { return }
            if let jpeg = self.jpeg(in: data), let loaded = UIImage(data: jpeg) {
                self.append("capture: RAM image \(jpeg.count) bytes, \(Int(loaded.size.width))x\(Int(loaded.size.height))")
                try? jpeg.write(to: self.documents.appendingPathComponent("last-capture.jpg"))
                self.captureRunning = false
                return
            }
            if attempt % 4 == 0 {
                self.send(0x1009, [0xFFFF_C003], label: "GetObject host package", allowOther: true, quiet: true) { package in
                    if let jpeg = self.jpeg(in: package), let loaded = UIImage(data: jpeg) {
                        self.append("capture: host package \(jpeg.count) bytes, \(Int(loaded.size.width))x\(Int(loaded.size.height))")
                        try? jpeg.write(to: self.documents.appendingPathComponent("last-capture.jpg"))
                        self.captureRunning = false
                        return
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        self.awaitImage(started: started, attempt: attempt + 1)
                    }
                }
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    self.awaitImage(started: started, attempt: attempt + 1)
                }
            }
        }
    }

    private func shutter(_ control: UInt16, pressed: Bool, then: @escaping () -> Void) {
        send(0x9207, [UInt32(control)], label: "shutter 0x\(String(format: "%04x", control))=\(pressed ? 2 : 1)",
             outData: Data([pressed ? 2 : 1, 0]), allowOther: true) { _ in
            then()
        }
    }

    // MARK: - PTP

    private var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    /// The completion gives (data phase, response container). `then` receives the
    /// data phase; a body that answers with a non-OK code is only allowed when the
    /// caller says so.
    private func send(_ code: UInt16, _ parameters: [UInt32] = [], label: String,
                      outData: Data? = nil, allowOther: Bool = false, quiet: Bool = false,
                      then: @escaping (Data) -> Void) {
        guard let camera else { return }
        let command = ptpCommand(code, parameters)
        var answered = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            guard !answered else { return }
            answered = true
            self?.append("… \(label): no completion after 8 s")
            then(Data())
        }
        camera.requestSendPTPCommand(command, outData: outData) { [weak self] data, response, error in
            DispatchQueue.main.async {
                answered = true
                let status = read16(response, 6)
                if let error = error {
                    self?.append("✗ \(label): \(error.localizedDescription)")
                } else if !quiet {
                    self?.append(String(format: "← %@: 0x%04x, %d bytes%@", label, status, data.count,
                                        data.isEmpty ? "" : " \(hex(data, limit: 12))"))
                }
                guard error == nil, status == 0x2001 || allowOther else {
                    then(Data())
                    return
                }
                then(data)
            }
        }
    }

    private func jpeg(in data: Data) -> Data? {
        guard data.count > 4 else { return nil }
        var index = 0
        while index + 1 < data.count {
            if data[index] == 0xFF, data[index + 1] == 0xD8 {
                return data.subdata(in: index..<data.count)
            }
            index += 1
        }
        return nil
    }

    private func append(_ line: String) {
        log += line + "\n"
        print("PC_PROBE \(line)")
        try? log.write(to: documents.appendingPathComponent("camera-probe.log"), atomically: true, encoding: .utf8)
    }
}

struct CameraProbeView: View {
    @StateObject private var probe = CameraProbe()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("PhotoCraft Camera Probe").font(.headline)
                    Text("Sony ZV-E10 over USB · ImageCaptureCore PTP").font(.caption)
                }
                Spacer()
                Button("Shutter") { probe.captureNow() }
            }
            ScrollView {
                Text(probe.log.isEmpty ? "starting…" : probe.log)
                    .font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(12)
        .onAppear { probe.start() }
    }
}

@main
struct CameraProbeApp: App {
    var body: some Scene {
        WindowGroup {
            CameraProbeView()
        }
    }
}
