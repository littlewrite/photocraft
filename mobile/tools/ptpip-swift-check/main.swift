// macOS harness for PtpIpClient.swift. It runs the same sequence as the iOS
// probe so a Swift trap prints its file and line here instead of being lost in
// an iOS crash report.

import Foundation

let host = ProcessInfo.processInfo.environment["PC_PROBE_HOST"] ?? "192.168.31.32"
let action = ProcessInfo.processInfo.environment["PC_PROBE_ACTION"] ?? "props"
let setArgument = ProcessInfo.processInfo.environment["PC_PROBE_SET"]

/// `UInt16(_:radix:)` traps on radix 0, so the `0x` prefix is stripped here.
func parseCode(_ text: String) -> UInt16? {
    let lowered = text.lowercased()
    if lowered.hasPrefix("0x") { return UInt16(lowered.dropFirst(2), radix: 16) }
    return UInt16(lowered)
}

func say(_ line: String) {
    print(line)
    fflush(stdout)
}

let camera = PtpIpCamera(host: host)
camera.onLog = { say("   " + $0) }

var connected: UInt32?
for format in ["standard", "noVersion", "lengthPrefixed",
               "lengthPrefixedNoVersion", "lengthPrefixedWith32BitLength", "versionOnly"] {
    do {
        connected = try camera.connect(format: format)
        say("init as \(format), connection \(connected ?? 0)")
        break
    } catch {
        say("init as \(format) failed: \(error.localizedDescription)")
    }
}
guard connected != nil else {
    say("✗ no init format accepted")
    exit(1)
}

do {
    try camera.sonyHandshake()
    let properties = try camera.readAllProperties()
    say("read \(properties.count) properties")

    let wanted: [(UInt16, String, (Int64) -> String)] = [
        (0xD218, "battery", { "\($0)%" }),
        (0x5007, "aperture", { String(format: "f/%g", Double($0) / 100) }),
        (0xD20D, "shutter", { String(format: "%d/%d s", $0 >> 16, $0 & 0xFFFF) }),
        (0xD21E, "ISO", { "\($0)" }),
    ]
    for (code, label, render) in wanted {
        guard let item = properties[code] else { continue }
        say(String(format: "prop 0x%04X ", code) + label + " = " + render(item.current))
    }

    if let setArgument {
        let pieces = setArgument.split(separator: "=")
        if pieces.count == 2, let code = parseCode(String(pieces[0])), let value = Int64(pieces[1]) {
            guard let item = properties[code] else {
                say("no descriptor for that code")
                exit(1)
            }
            let width = [1: 1, 2: 1, 3: 2, 4: 2, 5: 4, 6: 4, 7: 8, 8: 8][item.type] ?? 4
            var bytes: [UInt8] = []
            for index in 0..<width { bytes.append(UInt8(truncatingIfNeeded: value >> (index * 8))) }
            say("writing 0x\(String(format: "%04X", code)) = \(value), \(bytes.count) bytes")
            let (response, _) = try camera.send(0x9205, [UInt32(code)], outData: Data(bytes))
            say(String(format: "set answered 0x%04X", response))
            var readBack = item.current
            for attempt in 0..<12 {
                Thread.sleep(forTimeInterval: attempt == 0 ? 0.5 : 0.25)
                guard let now = try? camera.readAllProperties()[code] else { continue }
                readBack = now.current
                if readBack == value { break }
            }
            say("read back \(readBack)\(readBack == value ? " ok" : " (did not take)")")
        }
    }

    if action != "props" {
        let started = Date()
        var frames = 0
        while Date().timeIntervalSince(started) < 5 {
            let (code, data) = try camera.liveViewFrame()
            guard code == 0x2001, PtpIpCamera.jpeg(from: data) != nil else {
                Thread.sleep(forTimeInterval: 0.2)
                continue
            }
            frames += 1
        }
        say("live view: \(frames) frames in 5 s")
    }
    say("harness finished")
} catch {
    say("✗ \(error.localizedDescription)")
    exit(1)
}
camera.close()
