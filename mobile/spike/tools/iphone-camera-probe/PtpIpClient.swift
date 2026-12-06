import Foundation
import Darwin

// The PTP/IP client. It depends on Foundation and Darwin only, so the same file
// compiles for the iOS probe and for the macOS harness in tools/ptpip-swift-check. It mirrors the Python probe and the framing the
// Rust engine has to own: init handshake, event channel, OpenSession, Sony's
// three-phase SDIO handshake, property reads and live view frames.

private func le16(_ value: UInt16) -> [UInt8] { [UInt8(value & 0xff), UInt8(value >> 8)] }
private func le32(_ value: UInt32) -> [UInt8] {
    [UInt8(value & 0xff), UInt8((value >> 8) & 0xff), UInt8((value >> 16) & 0xff), UInt8(value >> 24)]
}
private func le64(_ value: UInt64) -> [UInt8] {
    le32(UInt32(truncatingIfNeeded: value)) + le32(UInt32(truncatingIfNeeded: value >> 32))
}

private enum PacketType {
    static let initCommandRequest: UInt32 = 0x0001
    static let initCommandAck: UInt32 = 0x0002
    static let initEventRequest: UInt32 = 0x0003
    static let initFail: UInt32 = 0x0005
    static let operationRequest: UInt32 = 0x0006
    static let operationResponse: UInt32 = 0x0007
    static let event: UInt32 = 0x0008
    static let startData: UInt32 = 0x0009
    static let data: UInt32 = 0x000A
    static let endData: UInt32 = 0x000C
}

private enum Opcode {
    static let getDeviceInfo: UInt16 = 0x1001
    static let openSession: UInt16 = 0x1002
    static let closeSession: UInt16 = 0x1003
    static let getObject: UInt16 = 0x1009
    static let sdioConnect: UInt16 = 0x9201
    static let getExtendedDeviceInfo: UInt16 = 0x9202
    static let getPropertyValue: UInt16 = 0x9204
    static let controlDevice: UInt16 = 0x9207
    static let getAllPropertyInfo: UInt16 = 0x9209

    static let dataIn: Set<UInt16> = [0x1001, 0x1004, 0x1007, 0x1008, 0x1009, 0x100A,
                                      0x1014, 0x1015, 0x101B, 0x9201, 0x9202, 0x9203,
                                      0x9204, 0x9206, 0x9209, 0x9211]
}

let okResponse: UInt16 = 0x2001
private let sessionNotOpen: UInt16 = 0x2003
private let liveViewHandle: UInt32 = 0xFFFF_C002

/// One TCP connection that reads whole PTP/IP packets only. A short read that
/// takes the 8-byte header and times out in the body would shift every later
/// packet by 8 bytes; the buffer keeps what arrived and resumes on the boundary.
final class PtpIpChannel {
    private(set) var descriptor: Int32 = -1
    private var buffer = Data()
    let label: String

    init(label: String) { self.label = label }

    func connect(host: String, port: UInt16, timeout: TimeInterval) throws {
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        guard inet_pton(AF_INET, host, &address.sin_addr) == 1 else {
            throw ProbeError.message("\(host) is not an IPv4 address")
        }
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { throw ProbeError.message("socket: \(errno)") }
        var seconds = Int32(max(timeout, 1))
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &seconds, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &seconds, socklen_t(MemoryLayout<Int32>.size))
        var mutable = address
        let result = withUnsafePointer(to: &mutable) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard result == 0 else {
            let code = errno
            Darwin.close(fd)
            throw ProbeError.message("connect \(host):\(port) failed (\(code))")
        }
        descriptor = fd
    }

    func close() {
        if descriptor >= 0 { Darwin.close(descriptor) }
        descriptor = -1
    }

    func send(_ bytes: [UInt8]) throws {
        guard descriptor >= 0 else { throw ProbeError.message("\(label) is closed") }
        var offset = 0
        while offset < bytes.count {
            let written = bytes.withUnsafeBytes { pointer in
                Darwin.send(descriptor, pointer.baseAddress!.advanced(by: offset),
                            bytes.count - offset, 0)
            }
            if written <= 0 { throw ProbeError.message("\(label) send failed (\(errno))") }
            offset += written
        }
    }

    func read(deadline: Date) throws -> (UInt32, Data)? {
        while true {
            if buffer.count >= 8 {
                let length = Int(buffer.u32(0))
                let type = buffer.u32(4)
                if length < 8 || length > 64 * 1024 * 1024 {
                    throw ProbeError.message("\(label) bad packet length \(length)")
                }
                if buffer.count >= length {
                    let payload = buffer.subdata(in: 8..<length)
                    buffer.removeSubrange(0..<length)
                    return (type, payload)
                }
            }
            let remaining = deadline.timeIntervalSinceNow
            if remaining <= 0 { return nil }
            var chunk = [UInt8](repeating: 0, count: 65_536)
            let got = recv(descriptor, &chunk, chunk.count, 0)
            if got <= 0 {
                if got < 0 && (errno == EAGAIN || errno == EWOULDBLOCK) { return nil }
                throw ProbeError.message("\(label) closed by the camera")
            }
            buffer.append(contentsOf: chunk[0..<got])
        }
    }
}

enum ProbeError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        if case .message(let text) = self { return text }
        return nil
    }
}

extension Data {
    func u8(_ offset: Int) -> UInt8 { offset < count ? self[startIndex + offset] : 0 }
    func u16(_ offset: Int) -> UInt16 {
        UInt16(u8(offset)) | (UInt16(u8(offset + 1)) << 8)
    }
    func u32(_ offset: Int) -> UInt32 {
        UInt32(u8(offset)) | (UInt32(u8(offset + 1)) << 8)
            | (UInt32(u8(offset + 2)) << 16) | (UInt32(u8(offset + 3)) << 24)
    }
}

final class PtpIpCamera {
    private let control = PtpIpChannel(label: "control")
    private let events = PtpIpChannel(label: "events")
    private var transaction: UInt32 = 1
    private var sonyFraming = false
    let host: String
    let port: UInt16
    var onLog: ((String) -> Void)?

    init(host: String, port: UInt16 = 15740) {
        self.host = host
        self.port = port
    }

    private func log(_ line: String) { onLog?(line) }

    // MARK: handshake

    func connect(format: String) throws -> UInt32 {
        try control.connect(host: host, port: port, timeout: 4)
        let guid = PtpIpCamera.clientGUID()
        try control.send(frame(PacketType.initCommandRequest, initPayload(guid: guid, format: format)))
        let deadline = Date().addingTimeInterval(5)
        guard let (type, payload) = try control.read(deadline: deadline) else {
            throw ProbeError.message("no answer to the init request")
        }
        if type == PacketType.initFail {
            throw ProbeError.message(String(format: "init refused (0x%08X)", payload.u32(0)))
        }
        guard type == PacketType.initCommandAck else {
            throw ProbeError.message(String(format: "unexpected init answer 0x%04X", type))
        }
        let connection = payload.u32(0)
        try events.connect(host: host, port: port, timeout: 4)
        try events.send(frame(PacketType.initEventRequest, le32(connection)))
        return connection
    }

    func close() {
        if control.descriptor >= 0 {
            let id = transaction
            transaction += 1
            var payload = le32(0) + le16(Opcode.closeSession) + le32(id)
            payload = le32(UInt32(payload.count)) + le32(PacketType.operationRequest) + payload
            try? control.send(payload)
            _ = try? readResponse(id: id, deadline: Date().addingTimeInterval(2), logs: false)
        }
        events.close()
        control.close()
    }

    private func initPayload(guid: Data, format: String) -> [UInt8] {
        var bytes = [UInt8](guid.prefix(16))
        if bytes.count < 16 { bytes += [UInt8](repeating: 0, count: 16 - bytes.count) }
        let name = "photocraft@iphone.local"
        let units: [UInt8] = name.utf16.flatMap { le16($0) } + [UInt8(0), UInt8(0)]
        let version = le32(0x0001_0000)
        let countByte: [UInt8] = [UInt8(name.count + 1)]
        let count32 = le32(UInt32(name.count + 1))
        switch format {
        case "noVersion": return bytes + units
        case "lengthPrefixed": return bytes + countByte + units + version
        case "lengthPrefixedNoVersion": return bytes + countByte + units
        case "lengthPrefixedWith32BitLength": return bytes + count32 + units + version
        case "versionOnly": return bytes + version
        default: return bytes + units + version
        }
    }

    private func frame(_ type: UInt32, _ payload: [UInt8]) -> [UInt8] {
        le32(UInt32(8 + payload.count)) + le32(type) + payload
    }

    /// The subnet the phone is on decides whether the camera is reachable at all:
    /// a camera on 192.168.31.x is invisible over cellular or another router.
    static func localIPv4Addresses() -> String {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return "none" }
        defer { freeifaddrs(head) }
        var found: [String] = []
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let entry = cursor {
            defer { cursor = entry.pointee.ifa_next }
            guard let address = entry.pointee.ifa_addr,
                  address.pointee.sa_family == UInt8(AF_INET) else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(address, socklen_t(MemoryLayout<sockaddr_in>.size),
                           &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                let name = String(cString: entry.pointee.ifa_name)
                found.append("\(name)=\(String(cString: host))")
            }
        }
        return found.isEmpty ? "none" : found.joined(separator: " ")
    }

    /// TN3179's trigger: connecting a UDP socket to a local address makes the
    /// system present the Local Network alert without sending any traffic. There
    /// is no API that shows the alert directly, and an attempt from the
    /// background is denied silently and not recorded.
    @discardableResult
    static func raiseLocalNetworkAlert(host: String, port: UInt16) -> Bool {
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        guard inet_pton(AF_INET, host, &address.sin_addr) == 1 else { return false }
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else { return false }
        defer { Darwin.close(fd) }
        var mutable = address
        let result = withUnsafePointer(to: &mutable) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        return result == 0
    }

    /// A bare TCP connect, reported the way the log reads: connected, or the errno.
    static func tcpProbe(host: String, port: UInt16, timeout: TimeInterval = 3) -> String {
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        guard inet_pton(AF_INET, host, &address.sin_addr) == 1 else { return "bad address" }
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return "socket error \(errno)" }
        defer { Darwin.close(fd) }
        var seconds = Int32(max(timeout, 1))
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &seconds, socklen_t(MemoryLayout<Int32>.size))
        var mutable = address
        let result = withUnsafePointer(to: &mutable) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        if result == 0 { return "connected" }
        let code = errno
        return "errno \(code)" + (code == 65 ? " (EHOSTUNREACH: LAN blocked or host isolated)" : "")
    }

    private static func clientGUID() -> Data {
        let key = "PhotoCraftPtpIpGUID"
        let defaults = UserDefaults.standard
        if let text = defaults.string(forKey: key), let uuid = UUID(uuidString: text) {
            return withUnsafeBytes(of: uuid.uuid) { Data($0) }
        }
        let uuid = UUID()
        defaults.set(uuid.uuidString, forKey: key)
        return withUnsafeBytes(of: uuid.uuid) { Data($0) }
    }

    // MARK: operations

    func send(_ opcode: UInt16, _ parameters: [UInt32] = [], outData: Data? = nil,
              timeout: TimeInterval = 8) throws -> (UInt16, Data) {
        let id = transaction
        transaction += 1
        let phase: UInt32 = outData != nil ? 2 : (Opcode.dataIn.contains(opcode) ? 1 : 0)
        var payload = le32(phase) + le16(opcode) + le32(id)
        for value in parameters { payload += le32(value) }
        // Anything the body queued before this operation would read as its answer.
        drainControl()
        try control.send(frame(PacketType.operationRequest, payload))
        if let outData {
            try control.send(frame(PacketType.startData, le32(id) + le64(UInt64(outData.count))))
            if sonyFraming {
                // A Sony body takes a write whole in EndData.
                try control.send(frame(PacketType.endData, le32(id) + [UInt8](outData)))
            } else {
                if !outData.isEmpty {
                    try control.send(frame(PacketType.data, [UInt8](outData)))
                }
                try control.send(frame(PacketType.endData, []))
            }
        }
        return try readResponse(id: id, deadline: Date().addingTimeInterval(timeout), logs: true)
    }

    private func drainControl() {
        while let (type, payload) = try? control.read(deadline: Date()) {
            if type == PacketType.event { noteEvent(payload) }
        }
    }

    private func readResponse(id: UInt32, deadline: Date, logs: Bool) throws -> (UInt16, Data) {
        var chunks: [Data] = []
        var expected: Int?
        var dataOwner: UInt32?
        var assembled = Data()
        while true {
            guard let (type, payload) = try control.read(deadline: deadline) else {
                throw ProbeError.message("transaction \(id) timed out")
            }
            switch type {
            case PacketType.startData:
                let owner = payload.u32(0)
                dataOwner = owner == id ? id : nil
                if dataOwner == id {
                    chunks.removeAll()
                    expected = Int(payload.u32(4))
                    if logs { log(String(format: "   data phase %u start, %d bytes", id, expected ?? 0)) }
                }
            case PacketType.data, PacketType.endData:
                guard dataOwner == id else { continue }
                chunks.append(payload)
                if type == PacketType.endData {
                    assembled = assemble(chunks: chunks, expected: expected)
                    chunks.removeAll()
                    dataOwner = nil
                    if logs { log("   data phase \(id) end, \(assembled.count) bytes") }
                }
            case PacketType.operationResponse:
                let code = payload.u16(0)
                let owner = payload.u32(2)
                guard owner == id else { continue }
                return (code, assembled)
            case PacketType.event:
                noteEvent(payload)
            default:
                continue
            }
        }
    }

    private func assemble(chunks: [Data], expected: Int?) -> Data {
        guard !chunks.isEmpty else { return Data() }
        let raw = chunks.reduce(0) { $0 + $1.count }
        if let expected, raw == expected + 4 * chunks.count {
            if !sonyFraming {
                sonyFraming = true
                log("   Sony data framing detected")
            }
            return Data(chunks.map { $0.dropFirst(4) }.joined())
        }
        if sonyFraming { return Data(chunks.map { $0.dropFirst(4) }.joined()) }
        return Data(chunks.map { $0 }.joined())
    }

    var seenEvents: [UInt16] = []

    private func noteEvent(_ payload: Data) {
        let code = payload.u16(0)
        seenEvents.append(code)
        log(String(format: "event 0x%04X", code))
    }

    func drainEvents(seconds: TimeInterval) {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            guard let (type, payload) = try? events.read(deadline: deadline) else { return }
            if type == PacketType.event { noteEvent(payload) }
        }
    }

    // MARK: Sony handshake

    func sonyHandshake() throws {
        var (code, data) = try send(Opcode.getDeviceInfo)
        guard code == okResponse else {
            throw ProbeError.message(String(format: "GetDeviceInfo answered 0x%04X", code))
        }
        let info = PtpIpCamera.parseDeviceInfo(data)
        log("device info: \(info)")

        (code, _) = try send(Opcode.sdioConnect, [1, 0, 0])
        if code == sessionNotOpen {
            log("   body has no open session; opening one")
            let opened = try send(Opcode.openSession, [1])
            log(String(format: "   OpenSession answered 0x%04X", opened.0))
            (code, _) = try send(Opcode.sdioConnect, [1, 0, 0])
        }
        log(String(format: "SDIOConnect 1 answered 0x%04X", code))

        let second = try send(Opcode.sdioConnect, [2, 0, 0])
        log(String(format: "SDIOConnect 2 answered 0x%04X", second.0))
        _ = try send(Opcode.getDeviceInfo)

        var extended = false
        for modern in [true, false] {
            for _ in 0..<2 {
                let parameters: [UInt32] = modern ? [0x12C, 1] : [0x12C]
                if let (value, info) = try? send(Opcode.getExtendedDeviceInfo, parameters),
                   value == okResponse, info.count >= 6 {
                    log("   extended device info: protocol \(info.u16(0)), \(info.u32(2)) property codes")
                    extended = true
                    break
                }
                Thread.sleep(forTimeInterval: 0.3)
            }
            if extended { break }
        }
        if !extended { log("   extended device info did not answer") }

        let third = try send(Opcode.sdioConnect, [3, 0, 0])
        log(String(format: "SDIOConnect 3 answered 0x%04X", third.0))
    }

    private static func parseDeviceInfo(_ data: Data) -> String {
        var offset = 8
        func string(_ at: inout Int) -> String {
            guard at < data.count else { return "" }
            let count = Int(data.u8(at))
            at += 1
            guard count > 0, at + count * 2 <= data.count else { at += count * 2; return "" }
            var units: [UInt16] = []
            for index in 0..<count { units.append(data.u16(at + index * 2)) }
            at += count * 2
            return String(decoding: units, as: UTF16.self).trimmingCharacters(in: ["\0"])
        }
        _ = string(&offset)
        offset += 2
        for _ in 0..<5 {
            let count = Int(data.u32(offset))
            offset += 4 + count * 2
        }
        let maker = string(&offset)
        let model = string(&offset)
        let version = string(&offset)
        let serial = string(&offset)
        return "\(maker) \(model), firmware \(version), serial \(serial)"
    }

    // MARK: properties

    struct Property {
        let code: UInt16
        let type: UInt16
        let getSet: UInt8
        let current: Int64
    }

    func readAllProperties() throws -> [UInt16: Property] {
        let (code, data) = try send(Opcode.getAllPropertyInfo)
        guard code == okResponse else {
            throw ProbeError.message(String(format: "GetAllDevicePropertyInfo answered 0x%04X", code))
        }
        var offset = 8
        var result: [UInt16: Property] = [:]
        func value(_ at: inout Int, _ type: UInt16) -> Int64 {
            if type == 0xFFFF {
                let count = Int(data.u8(at)); at += 1 + count * 2
                return 0
            }
            if type & 0x4000 != 0 {
                let count = Int(data.u32(at)); at += 4
                for _ in 0..<count { _ = value(&at, type & ~0x4000) }
                return 0
            }
            let width = [1: 1, 2: 1, 3: 2, 4: 2, 5: 4, 6: 4, 7: 8, 8: 8][type] ?? 4
            var raw: Int64 = 0
            for index in 0..<width { raw |= Int64(data.u8(at + index)) << (index * 8) }
            at += width
            return raw
        }
        while offset + 6 <= data.count {
            let code = data.u16(offset)
            let type = data.u16(offset + 2)
            let getSet = data.u8(offset + 4)
            offset += 6
            _ = value(&offset, type)
            let current = value(&offset, type)
            let form = data.u8(offset)
            offset += 1
            if form == 1 {
                for _ in 0..<3 { _ = value(&offset, type) }
            } else if form == 2 {
                for _ in 0..<2 {
                    let count = Int(data.u16(offset)); offset += 2
                    for _ in 0..<count { _ = value(&offset, type) }
                }
            }
            result[code] = Property(code: code, type: type, getSet: getSet, current: current)
        }
        return result
    }

    func liveViewFrame() throws -> (UInt16, Data) {
        let (code, data) = try send(Opcode.getObject, [liveViewHandle], timeout: 5)
        return (code, data)
    }

    /// A live view reply is the JPEG's offset and length, then the data padded past
    /// its own end marker.
    static func jpeg(from frame: Data) -> Data? {
        guard frame.count >= 8 else { return nil }
        let offset = Int(frame.u32(0))
        let length = Int(frame.u32(4))
        guard length > 2, offset + length <= frame.count else { return nil }
        var jpeg = frame.subdata(in: offset..<(offset + length))
        if let end = jpeg.range(of: Data([0xFF, 0xD9]), options: .backwards)?.upperBound {
            jpeg.removeSubrange(end..<jpeg.count)
        }
        return jpeg.isEmpty ? nil : jpeg
    }
}
