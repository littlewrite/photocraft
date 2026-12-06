import SwiftUI
import Foundation

/// One detected region, normalized to the document with a top-left origin.
public struct AIBox: Identifiable {
    public let id: Int
    public let label: String
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double
    public let confidence: Double

    public init(id: Int, label: String, x: Double, y: Double, width: Double, height: Double, confidence: Double) {
        self.id = id
        self.label = label
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.confidence = confidence
    }

    public var text: String {
        String(format: "%@  %.2f,%.2f %.2fx%.2f  %.2f",
               label, x, y, width, height, confidence)
    }

    public var title: String {
        switch label {
        case "face": return "人脸"
        case "person": return "人物"
        case "torso": return "躯干"
        default: return label
        }
    }
}

/// One pose joint, normalized to the document with a top-left origin. The
/// engine keeps `person` so the overlay can draw one skeleton per body.
public struct AIPosePoint: Identifiable {
    public let id: Int
    public let label: String
    public let person: Int
    public let x: Double
    public let y: Double
    public let confidence: Double

    public init(id: Int, label: String, person: Int, x: Double, y: Double, confidence: Double) {
        self.id = id
        self.label = label
        self.person = person
        self.x = x
        self.y = y
        self.confidence = confidence
    }
}

/// The bones both hosts draw. A missing joint simply drops its bones; no
/// platform-specific joint type reaches SwiftUI.
public enum AIPoseSkeleton {
    public static let bones: [(String, String)] = [
        ("nose", "neck"),
        ("neck", "left_shoulder"),
        ("neck", "right_shoulder"),
        ("left_shoulder", "right_shoulder"),
        ("left_shoulder", "left_elbow"),
        ("left_elbow", "left_wrist"),
        ("right_shoulder", "right_elbow"),
        ("right_elbow", "right_wrist"),
        ("neck", "root"),
        ("root", "left_hip"),
        ("root", "right_hip"),
        ("left_hip", "right_hip"),
        ("left_hip", "left_knee"),
        ("left_knee", "left_ankle"),
        ("right_hip", "right_knee"),
        ("right_knee", "right_ankle"),
    ]
}

/// The AI job's public state: the engine owns the job, the host owns the
/// platform model, and this is what both panels draw.
public struct AISnapshot {
    public var kind = "face"
    public var state = "idle"
    public var backend = "mock"
    public var error = ""
    public var progress = 0.0
    public var boxes: [AIBox] = []
    public var points: [AIPosePoint] = []
    /// "WxH" once the job carries a mask; nil for face/pose/torso.
    public var mask: String?

    public init() {}

    public init?(reply: String?) {
        guard let reply,
              let data = reply.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (root["ok"] as? Bool) == true,
              let result = root["result"] as? [String: Any] else { return nil }
        kind = result["kind"] as? String ?? "?"
        state = result["state"] as? String ?? "?"
        backend = result["backend"] as? String ?? "mock"
        progress = result["progress"] as? Double ?? 0
        error = result["error"] as? String ?? ""
        if let mask = result["mask"] as? [String: Any],
           let width = mask["width"] as? Int,
           let height = mask["height"] as? Int {
            self.mask = "\(width)x\(height)"
        }
        boxes = (result["regions"] as? [[String: Any]] ?? []).enumerated().map { index, region in
            AIBox(
                id: index,
                label: region["label"] as? String ?? "?",
                x: region["x"] as? Double ?? 0,
                y: region["y"] as? Double ?? 0,
                width: region["width"] as? Double ?? 0,
                height: region["height"] as? Double ?? 0,
                confidence: region["confidence"] as? Double ?? 0
            )
        }
        points = (result["points"] as? [[String: Any]] ?? []).enumerated().map { index, point in
            AIPosePoint(
                id: index,
                label: point["label"] as? String ?? "point",
                person: point["person"] as? Int ?? 0,
                x: point["x"] as? Double ?? 0,
                y: point["y"] as? Double ?? 0,
                confidence: point["confidence"] as? Double ?? 0
            )
        }
    }
}

/// The AI sheet both hosts present. Detection is a job; a subject job also
/// carries a mask, and adding that mask to the current layer is an explicit
/// action, never a side effect of detecting. Any result row can become the
/// document selection, which the next adjustment layer then consumes.
public struct AIControlPanel: View {
    public var snapshot: AISnapshot
    public var maskApplied: Bool
    public var selectionApplied: Bool
    /// The row index whose box was turned into the document selection, nil
    /// until the user asks. Reset when a new detection starts.
    public var selectedRegion: Int?
    public var onDetect: (String) -> Void
    public var onCancel: () -> Void
    public var onApplyMask: () -> Void
    public var onApplySelection: () -> Void
    public var onSelectRegion: (Int) -> Void
    public var onClose: () -> Void

    public init(snapshot: AISnapshot, maskApplied: Bool, selectionApplied: Bool,
                selectedRegion: Int?,
                onDetect: @escaping (String) -> Void,
                onCancel: @escaping () -> Void,
                onApplyMask: @escaping () -> Void,
                onApplySelection: @escaping () -> Void,
                onSelectRegion: @escaping (Int) -> Void,
                onClose: @escaping () -> Void) {
        self.snapshot = snapshot
        self.maskApplied = maskApplied
        self.selectionApplied = selectionApplied
        self.selectedRegion = selectedRegion
        self.onDetect = onDetect
        self.onCancel = onCancel
        self.onApplyMask = onApplyMask
        self.onApplySelection = onApplySelection
        self.onSelectRegion = onSelectRegion
        self.onClose = onClose
    }

    private var kinds: [(id: String, title: String)] {
        [("face", "人脸"), ("pose", "姿态"), ("torso", "躯干"), ("subject", "人物")]
    }

    private var stateText: String {
        switch snapshot.state {
        case "running": return "识别中 \(Int(snapshot.progress * 100))%"
        case "done": return "完成"
        case "cancelled": return "已取消"
        case "failed": return "失败"
        default: return "待识别"
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text("AI 识别").font(.headline)
                Text(backendTitle).font(.caption).foregroundColor(.secondary)
                Spacer()
                Button("关闭") { onClose() }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(kinds, id: \.id) { kind in
                        Button {
                            onDetect(kind.id)
                        } label: {
                            Text(kind.title)
                                .font(.subheadline)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(
                                    snapshot.kind == kind.id
                                        ? Color.accentColor.opacity(0.2)
                                        : Color.secondary.opacity(0.12)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 10) {
                Text(stateText).font(.subheadline).monospacedDigit()
                if snapshot.state == "running" {
                    Button("取消") { onCancel() }.font(.caption)
                }
            }

            if !snapshot.points.isEmpty {
                Text("\(snapshot.points.count) 个姿态关键点")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            if !snapshot.error.isEmpty {
                Text(snapshot.error).font(.caption).foregroundColor(.red)
            }

            VStack(alignment: .leading, spacing: 6) {
                if snapshot.boxes.isEmpty {
                    Text(snapshot.state == "running" ? "正在识别…"
                         : (snapshot.mask == nil ? "还没有结果" : "人物蒙版已就绪"))
                        .font(.footnote)
                        .foregroundColor(.secondary)
                } else {
                    ForEach(snapshot.boxes) { box in
                        // A tappable row, not a Button: CrossSwift measures a
                        // native button to its truncated title width, while a
                        // Text keeps the four characters. The row offers the
                        // same action ("设为选区") the mask section offers.
                        HStack(spacing: 8) {
                            Text(box.title).font(.footnote)
                            Text("\(Int((box.confidence * 100).rounded()))%")
                                .font(.footnote.monospacedDigit())
                                .foregroundColor(.secondary)
                            Spacer()
                            Text(selectedRegion == box.id ? "已设为选区" : "设为选区")
                                .font(.caption)
                                .foregroundColor(
                                    selectedRegion == box.id ? Color.secondary : Color.accentColor
                                )
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if selectedRegion != box.id { onSelectRegion(box.id) }
                        }
                    }
                }
            }

            if let mask = snapshot.mask, snapshot.state == "done" {
                Divider()
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("人物蒙版").font(.footnote)
                        Text(mask).font(.caption2).foregroundColor(.secondary)
                    }
                    Spacer()
                }
                HStack(spacing: 10) {
                    Button(selectionApplied ? "已设为选区" : "用作选区") { onApplySelection() }
                        .disabled(selectionApplied)
                        .frame(maxWidth: .infinity)
                    Button(maskApplied ? "蒙版已添加" : "生成蒙版") { onApplyMask() }
                        .disabled(maskApplied)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                Text("用作选区后，调整只作用于人物；生成蒙版会裁出人物并保留原图。")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            Text("“设为选区”把检测框变成软边区域，之后的调整只作用于它；人物蒙版是单独的显式操作。")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .padding(16)
    }

    private var backendTitle: String {
        switch snapshot.backend {
        case "platform": return "系统模型"
        case "vision": return "Apple Vision"
        case "mlkit": return "ML Kit"
        default: return "模拟"
        }
    }
}
