// macOS ImageCaptureCore probe: the normal USB path on a Mac.
// System ptpcamerad owns the PTP interface, so a direct IOKit claim fails;
// this asks ImageCaptureCore for the same device and sends PTP commands.
//
// What it proves without touching the shutter:
//   1. DeviceInfo operations table (does the body advertise live view / capture?)
//   2. 0x9209 property packet parses into code/type/value records
//   3. 0x9205 writes a property and 0x9209 reads the new value back (then restores)
//   4. 0x1009 + 0x9203 pulls one live-view JPEG
import Foundation
import ImageCaptureCore

let outDir = "/tmp/photocraft-zve10-usb"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

func append32(_ data: inout Data, _ value: UInt32) {
    for i in 0..<4 { data.append(UInt8((value >> (8 * UInt32(i))) & 0xff)) }
}
func append16(_ data: inout Data, _ value: UInt16) {
    data.append(UInt8(value & 0xff)); data.append(UInt8(value >> 8))
}
func command(_ code: UInt16, _ params: [UInt32] = []) -> Data {
    var data = Data()
    append32(&data, UInt32(12 + params.count * 4))
    append16(&data, 1)
    append16(&data, code)
    append32(&data, 0)
    for p in params { append32(&data, p) }
    return data
}
func read16(_ data: Data, _ offset: Int) -> UInt16 {
    guard offset + 1 < data.count else { return 0 }
    return UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
}
func read32(_ data: Data, _ offset: Int) -> UInt32 {
    guard offset + 3 < data.count else { return 0 }
    return UInt32(data[offset]) | (UInt32(data[offset + 1]) << 8)
        | (UInt32(data[offset + 2]) << 16) | (UInt32(data[offset + 3]) << 24)
}
func read64(_ data: Data, _ offset: Int) -> UInt64 {
    UInt64(read32(data, offset)) | (UInt64(read32(data, offset + 4)) << 32)
}
func ptpString(_ data: Data, _ offset: inout Int) -> String {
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
func hex(_ data: Data, limit: Int = 24) -> String {
    data.prefix(limit).map { String(format: "%02X", $0) }.joined()
}

// MARK: - DeviceInfo

struct DeviceInfo {
    var operations: Set<UInt16> = []
    var properties: Set<UInt16> = []
    var maker = "", model = "", version = "", serial = ""
}

func parseDeviceInfo(_ data: Data) -> DeviceInfo {
    var info = DeviceInfo()
    var offset = 8  // past standard version, vendor extension id and version
    _ = ptpString(data, &offset)  // vendor extension description
    offset = min(offset + 2, data.count)  // functional mode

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
    _ = readArray16()  // events
    info.properties = Set(readArray16())
    _ = readArray16()  // capture formats
    _ = readArray16()  // image formats
    info.maker = ptpString(data, &offset)
    info.model = ptpString(data, &offset)
    info.version = ptpString(data, &offset)
    info.serial = ptpString(data, &offset)
    return info
}

// MARK: - Device properties (0x9209)
//
// Sony's packet starts with an 8-byte header (u32 property count, u32 reserved)
// followed by variable-length descriptors. A descriptor holds a default and a
// current value before its form list; the form lists are not modelled here
// because only the current value is needed to read or restore a setting.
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
        // A descriptor opens with the property code, then type, then the get/set
        // byte. Requiring that byte rejects stray matches inside value payloads.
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
    0xD2C1: "WhiteBalanceMode", 0xD2C8: "ExposureMode",
]

// MARK: - Probe

final class Probe: NSObject, ICDeviceBrowserDelegate, ICDeviceDelegate {
    let browser = ICDeviceBrowser()
    var camera: ICCameraDevice?
    var finished = false
    var info: DeviceInfo?

    func start() {
        browser.delegate = self
        browser.start()
        RunLoop.main.run(until: Date().addingTimeInterval(90))
        if !finished { print("timeout: no complete session") }
        exit(finished ? 0 : 3)
    }

    func deviceBrowser(_ browser: ICDeviceBrowser, didRemove device: ICDevice, moreGoing: Bool) {
        print("browser removed: \(device.name ?? "device")")
    }

    func deviceBrowser(_ browser: ICDeviceBrowser, didAdd device: ICDevice, moreComing: Bool) {
        guard let camera = device as? ICCameraDevice,
              device.usbVendorID == 0x054C, device.usbProductID == 0x0D97 else { return }
        print("found: \(camera.name ?? "camera")")
        self.camera = camera
        camera.delegate = self
        camera.requestOpenSession()
    }

    func didRemove(_ device: ICDevice) { print("device removed") }

    func device(_ device: ICDevice, didCloseSessionWithError error: Error?) {
        if let error { print("close session: \(error.localizedDescription)") }
    }

    func device(_ device: ICDevice, didOpenSessionWithError error: Error?) {
        if let error {
            print("open session failed: \(error.localizedDescription)")
            finish(2); return
        }
        print("session opened")
        send(0x1001, [], label: "GetDeviceInfo") { data in
            let info = parseDeviceInfo(data)
            self.info = info
            print("device: \(info.maker) \(info.model) firmware \(info.version) serial \(info.serial)")
            print("caps: operations=\(info.operations.count) properties=\(info.properties.count)")
            let checks: [(UInt16, String)] = [
                (0x9205, "SetDevicePropValueEx"), (0x9209, "GetAllDevicePropertyInfo"),
                (0x1009, "StartLiveView"), (0x9203, "GetLiveViewImage"),
                (0x100E, "InitiateCapture"), (0x9207, "SonyCaptureS1"),
            ]
            for (code, name) in checks {
                let op = info.operations.contains(code) ? "yes" : "no"
                let raw = info.properties.contains(code) ? " property-slot" : ""
                print(String(format: "  op 0x%04X %-26@ %@%@", code, name, op, raw))
            }
            print("operations: " + info.operations.sorted().map { String(format: "%04X", $0) }.joined(separator: " "))
            self.configure()
        }
    }

    func configure() {
        // Sony's SDIO handshake: start rec mode, then extended device info, then the
        // settings the camera needs before it will answer property calls.
        send(0x9201, [1, 0, 0], label: "SDIO 1") { _ in
            self.send(0x9201, [2, 0, 0], label: "SDIO 2") { _ in
                self.send(0x1001, [], label: "GetDeviceInfo 2") { _ in
                    self.send(0x9202, [0x12C, 1], label: "ExtendedDeviceInfo", allowOther: true) { _ in
                        self.send(0x9201, [3, 0, 0], label: "SDIO 3", allowOther: true) { _ in
                            self.send(0x9205, [0xD26A], label: "PC transfer 0xD26A=2",
                                      outData: Data([2, 0]), allowOther: true) { _ in
                                self.send(0x9205, [0xD222], label: "Store 0xD222=0x11",
                                          outData: Data([0x11, 0]), allowOther: true) { _ in
                                    self.reread { data in
                                        self.printKnown(data)
                                        self.writeTest(0xD26A, "FileTransferMode", Data([1])) {
                                            self.writeTest(0xD21E, "ISO", Data([0x20, 0x03, 0, 0])) {
                                                self.evTest {
                                                    self.liveView()
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    var readCount = 0

    func reread(_ then: @escaping (Data) -> Void) {
        readCount += 1
        let number = readCount
        send(0x9209, [], label: "props #\(number)") { data in
            try? data.write(to: URL(fileURLWithPath: "\(outDir)/props-\(number).bin"))
            if number == 1 {
                print("props #1: \(data.count) bytes, header count=\(propertyCount(data))")
                self.printKnown(data)
            }
            then(data)
        }
    }

    func printKnown(_ data: Data) {
        for (code, name) in knownProps.sorted(by: { $0.key < $1.key }) {
            if let prop = currentProp(code, in: data) {
                let value = intValue(prop).map(String.init) ?? "0x" + hex(prop.value, limit: 8)
                print(String(format: "  %-24@ 0x%04X type=0x%04X current=%@",
                             name, code, prop.type, value))
            }
        }
    }

    func writeTest(_ code: UInt16, _ name: String, _ target: Data, then: @escaping () -> Void) {
        reread { data in
            guard let prop = currentProp(code, in: data) else {
                print("\(name): property absent, skipping"); then(); return
            }
            let original = prop.value
            let before = intValue(prop).map(String.init) ?? "0x" + hex(original, limit: 8)
            print("\(name) 0x\(String(format: "%04X", code)) before=\(before)")
            self.send(0x9205, [UInt32(code)], label: "\(name) write", outData: target) { _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    self.pollValue(code, target: target, attempt: 0) { after in
                        let applied = currentProp(code, in: after).flatMap(intValue).map(String.init) ?? "missing"
                        print("\(name) after write=\(applied)")
                        self.send(0x9205, [UInt32(code)], label: "\(name) restore", outData: original) { _ in
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                self.pollValue(code, target: original, attempt: 0) { back in
                                    let restored = currentProp(code, in: back).flatMap(intValue).map(String.init) ?? "missing"
                                    print("\(name) restored=\(restored) (was \(before))")
                                    then()
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Exposure compensation is unavailable in Manual with a fixed ISO on this
    // body. Put ISO in Auto, try +0.3 EV, then restore both settings.
    func evTest(then: @escaping () -> Void) {
        reread { data in
            guard let iso = currentProp(0xD21E, in: data),
                  let ev = currentProp(0x5010, in: data) else {
                print("EV test: missing ISO or EV"); then(); return
            }
            let iso0 = iso.value, ev0 = ev.value
            let autoISO = Data([0xFF, 0xFF, 0xFF, 0x00])
            self.send(0x9205, [0xD21E], label: "ISO auto", outData: autoISO) { _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    self.pollValue(0xD21E, target: autoISO, attempt: 0) { _ in
                        self.send(0x9205, [0x5010], label: "EV +0.3", outData: Data([0x2c, 0x01])) { _ in
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                self.pollValue(0x5010, target: Data([0x2c, 0x01]), attempt: 0) { after in
                                    let ev = currentProp(0x5010, in: after).flatMap(intValue).map(String.init) ?? "missing"
                                    print("EV +0.3 with auto ISO after write=\(ev)")
                                    self.send(0x9205, [0x5010], label: "EV restore", outData: ev0) { _ in
                                        self.send(0x9205, [0xD21E], label: "ISO restore", outData: iso0) { _ in
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                                self.pollValue(0xD21E, target: iso0, attempt: 0) { _ in
                                                    then()
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // The body acknowledges a write before it applies it. Poll rather than
    // reading once: ISO and exposure compensation can take several tenths.
    func pollValue(_ code: UInt16, target: Data, attempt: Int,
                   then: @escaping (Data) -> Void) {
        reread { data in
            let now = currentProp(code, in: data)?.value
            if now == target || attempt >= 11 {
                then(data)
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                self.pollValue(code, target: target, attempt: attempt + 1, then: then)
            }
        }
    }

    func liveView() {
        // The body answers StartLiveView with the first frame already attached, so
        // keep that data; 0x9203 is only a fallback for bodies that poll instead.
        send(0x1009, [0xFFFFC002], label: "StartLiveView", allowOther: true) { data in
            try? data.write(to: URL(fileURLWithPath: "\(outDir)/liveview-raw.bin"))
            if let jpeg = self.jpeg(in: data) {
                self.save(jpeg, name: "liveview.jpg")
                self.stopLiveView()
                return
            }
            self.send(0x9203, [], label: "GetLiveViewImage", allowOther: true) { image in
                if let jpeg = self.jpeg(in: image) {
                    self.save(jpeg, name: "liveview.jpg")
                } else {
                    print("live view: no JPEG (start=\(hex(data, limit: 16)) poll=\(hex(image, limit: 16)))")
                }
                self.stopLiveView()
            }
        }
    }

    func jpeg(in data: Data) -> Data? {
        var index = 0
        while index + 1 < data.count {
            if data[index] == 0xFF, data[index + 1] == 0xD8 {
                return data.subdata(in: index..<data.count)
            }
            index += 1
        }
        return nil
    }

    func save(_ jpeg: Data, name: String) {
        let path = "\(outDir)/\(name)"
        try? jpeg.write(to: URL(fileURLWithPath: path))
        print("live view: JPEG \(jpeg.count) bytes -> \(path)")
    }

    func stopLiveView() {
        send(0x100C, [], label: "EndLiveView", allowOther: true) { _ in
            self.finish(0)
        }
    }

    func send(_ code: UInt16, _ params: [UInt32], label: String,
              outData: Data? = nil, allowOther: Bool = false,
              then handler: @escaping (Data) -> Void) {
        guard let camera else { return }
        camera.requestSendPTPCommand(command(code, params), outData: outData) { data, response, error in
            if let error {
                print("\(label): error \(error.localizedDescription)")
                self.finish(4); return
            }
            let responseCode = read16(response, 6)
            print("\(label): response 0x\(String(format: "%04X", responseCode)) data=\(data.count)")
            guard responseCode == 0x2001 || allowOther else { self.finish(4); return }
            handler(data)
        }
    }

    func finish(_ code: Int32) {
        guard !finished else { return }
        finished = true
        if let camera { camera.requestCloseSession() }
        browser.stop()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { exit(code) }
    }
}

let probe = Probe()
probe.start()
