//! macOS host probe for the iOS AI path: the engine composites the document
//! to RGBA8 over the same C ABI the app uses, Apple Vision runs the same
//! `VisionBackend`, and the result returns through `pc_ai_job_complete`.
//! Usage: AIVisionProbe <document.pcraft>
import CoreGraphics
import Foundation

@_silgen_name("pc_engine_create")
private func pc_engine_create(_ width: UInt32, _ height: UInt32) -> Int32

@_silgen_name("pc_engine_open_pcraft_path")
private func pc_engine_open_pcraft_path(_ path: UnsafePointer<CChar>?) -> Int32

@_silgen_name("pc_engine_string_free")
private func pc_engine_string_free(_ text: UnsafeMutablePointer<CChar>?)

@_silgen_name("pc_engine_destroy")
private func pc_engine_destroy()

@_silgen_name("pc_ai_snapshot_size")
private func pc_ai_snapshot_size(_ width: UnsafeMutablePointer<UInt32>?, _ height: UnsafeMutablePointer<UInt32>?) -> Int64

@_silgen_name("pc_ai_snapshot")
private func pc_ai_snapshot(_ out: UnsafeMutablePointer<UInt8>?, _ capacity: Int, _ width: UnsafeMutablePointer<UInt32>?, _ height: UnsafeMutablePointer<UInt32>?) -> Int64

@_silgen_name("pc_ai_job_start")
private func pc_ai_job_start(_ kind: UnsafePointer<CChar>?, _ params: UnsafePointer<CChar>?) -> Int64

@_silgen_name("pc_ai_job_poll")
private func pc_ai_job_poll(_ id: Int64) -> UnsafeMutablePointer<CChar>?

@_silgen_name("pc_ai_job_complete")
private func pc_ai_job_complete(_ id: Int64, _ json: UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>?

private func take(_ pointer: UnsafeMutablePointer<CChar>?) -> String {
    guard let pointer else { return "null" }
    defer { pc_engine_string_free(pointer) }
    return String(cString: pointer)
}

private func snapshot() -> CGImage? {
    var width: UInt32 = 0
    var height: UInt32 = 0
    let needed = pc_ai_snapshot_size(&width, &height)
    guard needed > 0, width > 0, height > 0 else { return nil }
    var bytes = [UInt8](repeating: 0, count: Int(needed))
    let written = bytes.withUnsafeMutableBufferPointer {
        pc_ai_snapshot($0.baseAddress, $0.count, &width, &height)
    }
    guard written == needed, let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
    return CGImage(
        width: Int(width), height: Int(height),
        bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: Int(width) * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
    )
}

@main
enum AIVisionProbe {
    static func main() {
    let arguments = CommandLine.arguments
    guard arguments.count > 1 else {
        FileHandle.standardError.write(Data("usage: AIVisionProbe <document.pcraft>\n".utf8))
        exit(2)
    }
    _ = pc_engine_create(1024, 768)
    let opened = arguments[1].withCString { pc_engine_open_pcraft_path($0) }
    guard opened == 0 else {
        print("open failed: \(opened)")
        exit(1)
    }
    guard let image = snapshot() else {
        print("snapshot failed")
        exit(1)
    }
    print("snapshot \(image.width)x\(image.height)")

    var failures = 0
    for kind in ["face", "pose", "torso"] {
        let job = kind.withCString { name in
            "{\"backend\":\"platform\"}".withCString { params in pc_ai_job_start(name, params) }
        }
        guard job > 0 else {
            print("\(kind): start failed \(job)")
            failures += 1
            continue
        }
        let running = take(pc_ai_job_poll(job))
        guard let json = try? VisionBackend.detect(kind: kind, image: image) else {
            print("\(kind): detection threw")
            failures += 1
            continue
        }
        let completed = json.withCString { pc_ai_job_complete(job, $0) }
        pc_engine_string_free(completed)
        let done = take(pc_ai_job_poll(job))
        let result = (try? JSONSerialization.jsonObject(with: Data(done.utf8))) as? [String: Any]
        let inner = result?["result"] as? [String: Any]
        let regions = inner?["regions"] as? [[String: Any]] ?? []
        print("\(kind): started=running waiting=\(running.contains("\"state\":\"running\"")) state=\(inner?["state"] ?? "?") regions=\(regions.count)")
        for region in regions {
            print("  \(region["label"] ?? "?") \(region["x"] ?? 0),\(region["y"] ?? 0) \(region["width"] ?? 0)x\(region["height"] ?? 0) conf=\(region["confidence"] ?? 0)")
        }
        if regions.isEmpty { failures += 1 }
    }
    pc_engine_destroy()
    exit(failures == 0 ? 0 : 1)
    }
}
