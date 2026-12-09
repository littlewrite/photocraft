import Foundation

/// View state contains scoped file paths and parameter values, never pixels or
/// a document. The engine applies the same new adjustment to each source.
struct BatchAdjustments {
    var exposure: Double = 0
    var hue: Double = 0
    var saturation: Double = 0
    var sizePercent: Double = 100

    func steps() -> [[Any]] {
        var result: [[Any]] = []
        if exposure != 0 {
            result.append(["layer.newAdjustmentLayer.exposure", ["exposure": exposure]])
        }
        if hue != 0 || saturation != 0 {
            result.append(["layer.newAdjustmentLayer.hueSaturation", ["hue": hue, "saturation": saturation]])
        }
        if sizePercent != 100 {
            result.append(["image.imageSize", ["percent": sizePercent]])
        }
        return result
    }

    func request(sources: [String], selected: Set<String>, output: String) throws -> String {
        let inputs = sources.filter { selected.contains($0) }
        guard !inputs.isEmpty, inputs.count <= 256,
              Set(inputs).count == inputs.count,
              exposure.isFinite, (-20...20).contains(exposure),
              hue.isFinite, (-180...180).contains(hue),
              saturation.isFinite, (-100...100).contains(saturation),
              sizePercent.isFinite, (1...100).contains(sizePercent) else {
            throw NSError(domain: "PhotoCraft.Batch", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Select 1–256 photos and valid adjustment values."])
        }
        let value: [String: Any] = ["inputs": inputs, "output": output,
                                    "steps": steps(), "format": "jpg"]
        let data = try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
        return String(decoding: data, as: UTF8.self)
    }
}

struct BatchItemSnapshot: Decodable, Identifiable {
    var source: String
    var state: String
    var files: [String]
    var error: String?
    var id: String { source }
}

struct BatchSnapshot: Decodable {
    var id: UInt64
    var state: String
    var completed: Int
    var total: Int
    var cancelRequested: Bool
    var output: String?
    var error: String?
    var items: [BatchItemSnapshot]
    var running: Bool { state == "running" }
}
