import SwiftUI
import UIKit
import Darwin
import Network

// MARK: - Probe screen

@MainActor
final class WifiProbeModel: ObservableObject {
    @Published private(set) var log = ""
    @Published private(set) var frame: UIImage?
    @Published private(set) var running = false
    private var camera: PtpIpCamera?

    /// `UInt16(_:radix:)` traps on radix 0, so the `0x` prefix is stripped here.
    nonisolated static func parseCode(_ text: String) -> UInt16? {
        let lowered = text.lowercased()
        if lowered.hasPrefix("0x") { return UInt16(lowered.dropFirst(2), radix: 16) }
        return UInt16(lowered)
    }

    nonisolated var host: String {
        ProcessInfo.processInfo.environment["PC_PROBE_HOST"] ?? "192.168.31.32"
    }

    func append(_ line: String) {
        log += line + "\n"
        writeLog()
    }

    private func writeLog() {
        guard let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("wifi-probe.log") else { return }
        try? log.write(to: url, atomically: true, encoding: .utf8)
    }

    private var bonjour: NWBrowser?

    func start() {
        guard !running else { return }
        running = true
        // TN3179: a local network operation raises the alert, and a UDP connect
        // does it without sending traffic. A Bonjour browse backs it up because
        // the alert only ever appears while the app is in the foreground.
        _ = PtpIpCamera.raiseLocalNetworkAlert(host: ProcessInfo.processInfo.environment["PC_PROBE_HOST"] ?? "192.168.31.32", port: 15740)
        let browser = NWBrowser(for: .bonjour(type: "_ptp._tcp", domain: nil), using: .tcp)
        browser.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in
                switch state {
                case .waiting(let error):
                    self?.append("bonjour waiting: \(error.localizedDescription)")
                case .failed(let error):
                    self?.append("bonjour failed: \(error.localizedDescription)")
                case .ready:
                    self?.append("bonjour ready (local network reachable)")
                    self?.bonjour?.cancel()
                    self?.bonjour = nil
                default:
                    break
                }
            }
        }
        browser.start(queue: .main)
        bonjour = browser
        // A suspended app drops the socket mid-run; keep the screen awake while probing.
        UIApplication.shared.isIdleTimerDisabled = true
        Thread.detachNewThread { [weak self] in
            self?.run()
        }
    }

    private nonisolated func run() {
        let camera = PtpIpCamera(host: host)
        Task { @MainActor in self.camera = camera }
        camera.onLog = { [weak self] line in
            Task { @MainActor in self?.append(line) }
        }
        func say(_ line: String) {
            Task { @MainActor in self.append(line) }
        }
        say("local addresses: " + PtpIpCamera.localIPv4Addresses())

        // TCP reachability first: the camera and the Mac's diagnostic listener are
        // on the same subnet, so a difference separates a blocked LAN from a body
        // that simply is not answering.
        let diag = ProcessInfo.processInfo.environment["PC_PROBE_DIAG"] ?? "192.168.31.28:9999"
        let parts = diag.split(separator: ":")
        if parts.count == 2, let diagPort = UInt16(parts[1]) {
            say("diag \(diag): " + PtpIpCamera.tcpProbe(host: String(parts[0]), port: diagPort))
        }
        say("diag \(host):15740: " + PtpIpCamera.tcpProbe(host: host, port: 15740))

        do {
            var connected: UInt32?
            // The Local Network prompt blocks the first attempts; keep retrying so a
            // tap on the phone connects without relaunching.
            let deadline = Date().addingTimeInterval(30)
            var formatIndex = 0
            var lastError = ""
            while Date() < deadline, connected == nil {
                let format = ["standard", "noVersion", "lengthPrefixed",
                              "lengthPrefixedNoVersion", "lengthPrefixedWith32BitLength",
                              "versionOnly"][formatIndex % 6]
                do {
                    connected = try camera.connect(format: format)
                    say("init as \(format), connection \(connected ?? 0) (\(host):15740)")
                    break
                } catch {
                    let text = error.localizedDescription
                    if text != lastError {
                        say("init as \(format) failed: \(text)")
                        lastError = text
                    }
                }
                formatIndex += 1
                Thread.sleep(forTimeInterval: 1.0)
            }
            guard connected != nil else { throw ProbeError.message("no init format accepted") }

            try camera.sonyHandshake()
            let properties = try camera.readAllProperties()
            say("read \(properties.count) properties")
            let wanted: [(UInt16, String, (Int64) -> String)] = [
                (0xD218, "battery", { "\($0)%" }),
                (0x5007, "aperture", { String(format: "f/%g", Double($0) / 100) }),
                (0xD20D, "shutter", { String(format: "%d/%d s", $0 >> 16, $0 & 0xFFFF) }),
                (0xD21E, "ISO", { "\($0)" }),
                (0x5010, "exposure comp", { String(format: "%+.2f EV", Double($0) / 1000) }),
                (0xD26A, "live view quality", { "\($0)" }),
                (0xD215, "last captured", { String(format: "0x%08X", $0) }),
            ]
            for (code, label, format) in wanted {
                if let item = properties[code] {
                    let write = item.getSet == 0 ? " (read-only)" : ""
                    say(String(format: "prop 0x%04X %@ = %@%@", code, label, format(item.current), write))
                }
            }

            // PC_PROBE_SET=0xD21E=800 writes a property and reads it back, which
            // exercises the data-out phase without touching the shutter.
            if let set = ProcessInfo.processInfo.environment["PC_PROBE_SET"] {
                let pieces = set.split(separator: "=")
                if pieces.count == 2, let code = WifiProbeModel.parseCode(String(pieces[0])),
                   let value = Int64(pieces[1]) {
                    try writeProperty(camera, code: code, value: value,
                                      properties: properties, say: say)
                } else {
                    say("PC_PROBE_SET must look like 0xD21E=800")
                }
            }

            if ProcessInfo.processInfo.environment["PC_PROBE_ACTION"] != "props" {
                try liveView(camera)
            }
            if ProcessInfo.processInfo.environment["PC_PROBE_ACTION"] == "capture" {
                try capture(camera, say: say)
            }
            say("probe finished")
        } catch {
            say("✗ \(error.localizedDescription)")
        }
        camera.close()
        Task { @MainActor in
            self.running = false
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    /// Writes a property with the width its descriptor names, then polls the
    /// read-back: the body acknowledges before it applies the value (P-066).
    private nonisolated func writeProperty(_ camera: PtpIpCamera, code: UInt16, value: Int64,
                                           properties: [UInt16: PtpIpCamera.Property],
                                           say: @escaping (String) -> Void) throws {
        guard let item = properties[code] else {
            say(String(format: "0x%04X is not in the body's list", code))
            return
        }
        let width = [1: 1, 2: 1, 3: 2, 4: 2, 5: 4, 6: 4, 7: 8, 8: 8][item.type] ?? 4
        var bytes: [UInt8] = []
        for index in 0..<width { bytes.append(UInt8(truncatingIfNeeded: value >> (index * 8))) }
        let (response, _) = try camera.send(0x9205, [UInt32(code)], outData: Data(bytes))
        say(String(format: "set 0x%04X %lld -> %lld answered 0x%04X", code, item.current, value, response))
        var readBack = item.current
        for attempt in 0..<12 {
            Thread.sleep(forTimeInterval: attempt == 0 ? 0.5 : 0.25)
            guard let now = try? camera.readAllProperties()[code] else { continue }
            readBack = now.current
            if readBack == value { break }
        }
        say(String(format: "read back 0x%04X = %lld%@", code, readBack,
                   readBack == value ? " ok" : " (did not take)"))
    }

    /// S1 half press, S2 full press, both releases, then the newest object's handle
    /// from 0xD215 and that object's bytes. This is a real photo on the body.
    private nonisolated func capture(_ camera: PtpIpCamera, say: @escaping (String) -> Void) throws {
        for (name, control) in [("S1 half press", UInt16(0xD2C1)), ("S2 full press", UInt16(0xD2C2))] {
            let (response, _) = try camera.send(0x9207, [UInt32(control)], outData: Data([2, 0]), timeout: 6)
            say(String(format: "%@ answered 0x%04X", name, response))
            Thread.sleep(forTimeInterval: 0.4)
        }
        Thread.sleep(forTimeInterval: 0.8)
        for (name, control) in [("S2 release", UInt16(0xD2C2)), ("S1 release", UInt16(0xD2C1))] {
            let (response, _) = try camera.send(0x9207, [UInt32(control)], outData: Data([1, 0]), timeout: 6)
            say(String(format: "%@ answered 0x%04X", name, response))
        }

        // The body publishes the shot's handle a moment after the release.
        var handle: UInt32 = 0
        for _ in 0..<20 {
            Thread.sleep(forTimeInterval: 0.5)
            guard let item = try? camera.readAllProperties()[0xD215] else { continue }
            handle = UInt32(truncatingIfNeeded: item.current)
            if handle != 0 { break }
        }
        guard handle != 0 else {
            say("0xD215 stayed 0; no shot to fetch")
            return
        }
        say(String(format: "last captured handle 0x%08X", handle))
        let (response, data) = try camera.send(0x1009, [handle], timeout: 10)
        say(String(format: "GetObject answered 0x%04X, %d bytes", response, data.count))
        guard response == 0x2001, !data.isEmpty else { return }
        if let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("wifi-capture.jpg") {
            try? data.write(to: url)
            say("saved wifi-capture.jpg (\(data.count) bytes)")
        }
        if let image = UIImage(data: data) {
            say("image \(Int(image.size.width))x\(Int(image.size.height))")
        }
    }

    private nonisolated func liveView(_ camera: PtpIpCamera) throws {
        Task { @MainActor in self.append("live view: 5 s") }
        let started = Date()
        var frames = 0
        var bytes = 0
        var lastSize = CGSize.zero
        var first: Data?
        while Date().timeIntervalSince(started) < 5 {
            let (code, data) = try camera.liveViewFrame()
            guard code == okResponse, let jpeg = PtpIpCamera.jpeg(from: data) else {
                Thread.sleep(forTimeInterval: 0.2)
                continue
            }
            frames += 1
            bytes += jpeg.count
            if first == nil { first = jpeg }
            if let image = UIImage(data: jpeg) { lastSize = image.size }
            if frames % 5 == 0, let image = UIImage(data: jpeg) {
                Task { @MainActor in self.frame = image }
            }
        }
        let seconds = Date().timeIntervalSince(started)
        let fps = Double(frames) / max(seconds, 0.001)
        let summary = String(format: "live view: %d frames, %.1f fps, avg %d bytes, %dx%d",
                             frames, fps, frames > 0 ? bytes / frames : 0,
                             Int(lastSize.width), Int(lastSize.height))
        Task { @MainActor in self.append(summary) }
        if let first,
           let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("wifi-liveview.jpg") {
            try? first.write(to: url)
        }
    }
}

struct WifiProbeView: View {
    @StateObject private var model = WifiProbeModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("PhotoCraft Wi-Fi Probe").font(.headline)
                Text("Sony ZV-E10 over PTP/IP · \(model.host):15740")
                    .font(.caption)
            }
            if let frame = model.frame {
                Image(uiImage: frame)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxHeight: 180)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            ScrollView {
                Text(model.log.isEmpty ? "connecting…" : model.log)
                    .font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(12)
        .onAppear { model.start() }
    }
}
