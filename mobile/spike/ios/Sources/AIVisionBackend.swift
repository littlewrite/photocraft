import CoreImage
import Vision

/// Apple Vision detection on the engine snapshot. Regions are normalized to
/// the document with a top-left origin, the same shape the mock returns.
enum VisionBackend {
    /// A GRAY8 person mask, row-major, 0 = background, 255 = person.
    struct PersonMask {
        let width: Int
        let height: Int
        let gray: Data
    }

    struct Region {
        let label: String
        let x: Double
        let y: Double
        let width: Double
        let height: Double
        let confidence: Double
    }

    /// One pose joint in document coordinates, top-left origin.
    struct Point {
        let label: String
        let person: Int
        let x: Double
        let y: Double
        let confidence: Double
    }

    static func detect(kind: String, image: CGImage) throws -> String {
        let handler = VNImageRequestHandler(cgImage: image, orientation: .up, options: [:])
        var regions: [Region] = []
        var points: [Point] = []
        if kind == "face" {
            do {
                let request = VNDetectFaceRectanglesRequest()
                try handler.perform([request])
                for face in (request.results ?? []).prefix(8) {
                    let box = face.boundingBox
                    regions.append(Region(
                        label: "face",
                        x: Double(box.minX), y: Double(1 - box.maxY),
                        width: Double(box.width), height: Double(box.height),
                        confidence: Double(face.confidence)
                    ))
                }
            } catch {
                // Vision's neural face detector cannot build an inference
                // context on the iOS simulator; Core Image runs the same
                // face detector on the CPU there (and anywhere the request
                // is unavailable).
                regions = coreImageFaces(image)
            }
            // On the simulator the request often succeeds with no results
            // instead of throwing, so an empty answer also gets the CPU
            // detector. It never overrides a real Vision hit.
            if regions.isEmpty {
                regions = coreImageFaces(image)
            }
        } else {
            let request = VNDetectHumanBodyPoseRequest()
            try handler.perform([request])
            for (personIndex, person) in (request.results ?? []).prefix(4).enumerated() {
                let recognized = try person.recognizedPoints(.all)
                let strong = recognized.values.filter { $0.confidence > 0.25 }
                guard !strong.isEmpty else { continue }
                let xs = strong.map { $0.location.x }
                let ys = strong.map { $0.location.y }
                let x0 = Double(xs.min()!), x1 = Double(xs.max()!)
                let y0 = Double(ys.min()!), y1 = Double(ys.max()!)
                let confidence = Double(strong.map { $0.confidence }.reduce(0, +)) / Double(strong.count)
                if kind == "torso" {
                    if let torso = torso(recognized) { regions.append(torso) }
                } else {
                    regions.append(Region(
                        label: "person",
                        x: x0, y: 1 - y1, width: x1 - x0, height: y1 - y0,
                        confidence: confidence
                    ))
                    for (name, label) in jointNames {
                        guard let joint = recognized[name], joint.confidence > 0.25 else { continue }
                        points.append(Point(
                            label: label, person: personIndex,
                            x: Double(joint.location.x),
                            y: 1 - Double(joint.location.y),
                            confidence: Double(joint.confidence)
                        ))
                    }
                }
            }
        }
        return encode(regions, points: points)
    }

    /// The stable joint names the mobile overlay draws. Vision's raw names are
    /// platform-specific; the result contract uses these labels on both hosts.
    private static let jointNames: [(VNHumanBodyPoseObservation.JointName, String)] = [
        (.nose, "nose"),
        (.neck, "neck"),
        (.leftShoulder, "left_shoulder"),
        (.rightShoulder, "right_shoulder"),
        (.leftElbow, "left_elbow"),
        (.rightElbow, "right_elbow"),
        (.leftWrist, "left_wrist"),
        (.rightWrist, "right_wrist"),
        (.root, "root"),
        (.leftHip, "left_hip"),
        (.rightHip, "right_hip"),
        (.leftKnee, "left_knee"),
        (.rightKnee, "right_knee"),
        (.leftAnkle, "left_ankle"),
        (.rightAnkle, "right_ankle"),
    ]

    /// Vision's person segmentation. Output is one byte per pixel at the
    /// segmentation resolution; the engine scales it to the canvas.
    static func personMask(image: CGImage) throws -> PersonMask {
        let handler = VNImageRequestHandler(cgImage: image, orientation: .up, options: [:])
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .accurate
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        try handler.perform([request])
        guard let result = request.results?.first else {
            throw NSError(domain: "PhotoCraftVision", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "no person segmentation result"])
        }
        let buffer = result.pixelBuffer
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let width = CVPixelBufferGetWidth(buffer)
        let height = CVPixelBufferGetHeight(buffer)
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        guard let base = CVPixelBufferGetBaseAddress(buffer), width > 0, height > 0 else {
            throw NSError(domain: "PhotoCraftVision", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "empty segmentation buffer"])
        }
        var gray = Data(count: width * height)
        gray.withUnsafeMutableBytes { out in
            guard let destination = out.baseAddress else { return }
            for y in 0..<height {
                memcpy(destination.advanced(by: y * width),
                       base.advanced(by: y * stride), width)
            }
        }
        return PersonMask(width: width, height: height, gray: gray)
    }

    /// A real face detector that does not need the neural inference context.
    private static func coreImageFaces(_ image: CGImage) -> [Region] {
        let width = Double(image.width)
        let height = Double(image.height)
        let detector = CIDetector(
            ofType: CIDetectorTypeFace,
            context: CIContext(),
            options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]
        )
        let faces = detector?.features(in: CIImage(cgImage: image)) ?? []
        return faces.prefix(8).map { face in
            let box = face.bounds
            return Region(
                label: "face",
                x: Double(box.minX) / width,
                y: 1 - Double(box.maxY) / height,
                width: Double(box.width) / width,
                height: Double(box.height) / height,
                confidence: 0.9
            )
        }
    }

    /// The box around the shoulders and hips, when Vision found them.
    private static func torso(_ points: [VNHumanBodyPoseObservation.JointName: VNRecognizedPoint]) -> Region? {
        let names: [VNHumanBodyPoseObservation.JointName] = [.leftShoulder, .rightShoulder, .leftHip, .rightHip]
        let found = names.compactMap { points[$0] }.filter { $0.confidence > 0.25 }
        guard found.count >= 2 else { return nil }
        let xs = found.map { $0.location.x }
        let ys = found.map { $0.location.y }
        let x0 = Double(xs.min()!), x1 = Double(xs.max()!)
        let y0 = Double(ys.min()!), y1 = Double(ys.max()!)
        let confidence = Double(found.map { $0.confidence }.reduce(0, +)) / Double(found.count)
        return Region(label: "torso", x: x0, y: 1 - y1, width: x1 - x0, height: y1 - y0, confidence: confidence)
    }

    private static func encode(_ regions: [Region], points: [Point] = []) -> String {
        let items: [[String: Any]] = regions.map {
            ["label": $0.label, "x": $0.x, "y": $0.y,
             "width": $0.width, "height": $0.height, "confidence": $0.confidence]
        }
        let pointItems: [[String: Any]] = points.map {
            ["label": $0.label, "person": $0.person, "x": $0.x, "y": $0.y,
             "confidence": $0.confidence]
        }
        guard let data = try? JSONSerialization.data(
            withJSONObject: ["regions": items, "points": pointItems]
        ), let text = String(data: data, encoding: .utf8) else {
            return "{\"regions\":[],\"points\":[]}"
        }
        return text
    }
}
