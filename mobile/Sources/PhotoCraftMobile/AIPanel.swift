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

/// The 选区 sheet both hosts present. One panel for every way of making a
/// selection: `method` is "ai" for detection, "rect" or "lasso" for drawing on
/// the canvas. Detection is a job; a subject job also carries a mask, and
/// adding that mask to the current layer is an explicit action, never a side
/// effect of detecting. Any result row can become the document selection,
/// which the next adjustment layer then consumes.
public struct SelectionPanel: View {
    public var snapshot: AISnapshot
    public var maskApplied: Bool
    public var selectionApplied: Bool
    /// The row index whose box was turned into the document selection, nil
    /// until the user asks. Reset when a new detection starts.
    public var selectedRegion: Int?
    /// "ai", "rect" or "lasso": the method the canvas is armed with.
    public var method: String = "ai"
    /// Feather in document pixels for the next drawn selection.
    public var feather: Double = 0
    /// The document has a selection that later edits are masked by.
    public var hasSelection: Bool = false
    public var onDetect: (String) -> Void
    public var onCancel: () -> Void
    public var onApplyMask: () -> Void
    public var onApplySelection: () -> Void
    public var onSelectRegion: (Int) -> Void
    public var onClearSelection: () -> Void
    public var onClose: () -> Void
    public var onFeather: (Double) -> Void = { _ in }
    public var onApplyFeather: () -> Void = {}
    public var onInvert: () -> Void = {}
    public var onSelectAll: () -> Void = {}
    /// Radius in document pixels for the whole-selection modify ops. The row
    /// reads it from the host so the sheet and the engine agree on one value.
    public var modifyRadius: Double = 8
    public var onModifyRadius: (Double) -> Void = { _ in }
    /// One of "expand" / "contract" / "smooth" / "border": the engine's
    /// `select.modify.*` family, run against the live document selection.
    public var onModify: (String) -> Void = { _ in }

    public init(snapshot: AISnapshot, maskApplied: Bool, selectionApplied: Bool,
                selectedRegion: Int?,
                method: String = "ai",
                feather: Double = 0,
                hasSelection: Bool = false,
                onDetect: @escaping (String) -> Void,
                onCancel: @escaping () -> Void,
                onApplyMask: @escaping () -> Void,
                onApplySelection: @escaping () -> Void,
                onSelectRegion: @escaping (Int) -> Void,
                onClearSelection: @escaping () -> Void,
                onClose: @escaping () -> Void,
                onFeather: @escaping (Double) -> Void = { _ in },
                onApplyFeather: @escaping () -> Void = {},
                onInvert: @escaping () -> Void = {},
                onSelectAll: @escaping () -> Void = {},
                modifyRadius: Double = 8,
                onModifyRadius: @escaping (Double) -> Void = { _ in },
                onModify: @escaping (String) -> Void = { _ in }) {
        self.snapshot = snapshot
        self.maskApplied = maskApplied
        self.selectionApplied = selectionApplied
        self.selectedRegion = selectedRegion
        self.method = method
        self.feather = feather
        self.hasSelection = hasSelection
        self.onDetect = onDetect
        self.onCancel = onCancel
        self.onApplyMask = onApplyMask
        self.onApplySelection = onApplySelection
        self.onSelectRegion = onSelectRegion
        self.onClearSelection = onClearSelection
        self.onClose = onClose
        self.onFeather = onFeather
        self.onApplyFeather = onApplyFeather
        self.onInvert = onInvert
        self.onSelectAll = onSelectAll
        self.modifyRadius = modifyRadius
        self.onModifyRadius = onModifyRadius
        self.onModify = onModify
    }

    private var scopeActive: Bool {
        hasSelection || selectionApplied || selectedRegion != nil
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
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("选区")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(MobileStyle.chromeLabel)
                Text(backendTitle)
                    .font(.system(size: 11))
                    .foregroundColor(MobileStyle.chromeSecondary)
                Spacer(minLength: 8)
                Button("关闭") { onClose() }
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(MobileStyle.accent)
                    .frame(minWidth: 44, minHeight: 28, alignment: .trailing)
                    .buttonStyle(.plain)
            }

            if method == "ai" {
                detection
            } else {
                drawing
            }

            if scopeActive {
                scopeRow
            } else if method == "ai" {
                Text("“设为选区”把检测框变成软边区域，之后的编辑只作用于它。")
                    .font(.system(size: 10.5))
                    .foregroundColor(MobileStyle.chromeSecondary)
            }
        }
        .editorPanel()
    }

    private var detection: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ForEach(kinds, id: \.id) { kind in
                        PanelTab(title: kind.title, isSelected: snapshot.kind == kind.id) {
                            onDetect(kind.id)
                        }
                        .accessibilityIdentifier("ai.kind.\(kind.id)")
                    }
                }
            }

            HStack(spacing: 10) {
                Text(stateText)
                    .font(.system(size: 12))
                    .foregroundColor(MobileStyle.chromeLabel)
                    .monospacedDigit()
                if snapshot.state == "running" {
                    Button("取消") { onCancel() }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(MobileStyle.accent)
                        .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
                if !snapshot.points.isEmpty {
                    Text("\(snapshot.points.count) 个关键点")
                        .font(.system(size: 11))
                        .foregroundColor(MobileStyle.chromeSecondary)
                }
            }

            if !snapshot.error.isEmpty {
                Text(snapshot.error).font(.system(size: 11)).foregroundColor(.red)
            }

            // The rows size to their content; only a long list scrolls, so an
            // empty result never reserves height inside the panel.
            if snapshot.boxes.count > 3 {
                ScrollView(.vertical, showsIndicators: false) { results }
                    .frame(maxHeight: 132)
            } else {
                results
            }
        }
    }

    /// The drawn methods share one row: what the drag does, and the feather
    /// that softens the edge it leaves.
    private var drawing: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(method == "rect"
                 ? "在画面上拖出一个矩形，松开即成为选区。"
                 : "按住画面拖动圈出区域，松开即成为选区。")
                .font(.system(size: 11.5))
                .foregroundColor(MobileStyle.chromeSecondary)
            PanelSliderRow(
                title: "羽化",
                value: Binding(get: { feather }, set: { onFeather($0) }),
                range: 0...100,
                step: 1,
                text: "\(Int(feather.rounded())) px")
        }
    }

    /// The scope is the same object every method makes: the row names it and
    /// the operations that act on the whole selection.
    private var scopeRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text("选区已启用")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(MobileStyle.accent)
                Text("之后的编辑只作用于它")
                    .font(.system(size: 10.5))
                    .foregroundColor(MobileStyle.chromeSecondary)
            }
            .accessibilityIdentifier("ai.selection.active")
            PanelSliderRow(
                title: "范围",
                value: Binding(get: { modifyRadius }, set: { onModifyRadius($0) }),
                range: 1...40,
                step: 1,
                text: "\(Int(modifyRadius.rounded())) px",
                reset: { onModifyRadius(8) })
            // One layer of whole-selection operations stays on one row and
            // scrolls horizontally; the radius above is their parameter.
            PanelStrip {
                action("扩大") { onModify("expand") }
                action("收缩") { onModify("contract") }
                action("平滑") { onModify("smooth") }
                action("描边") { onModify("border") }
                action("反选") { onInvert() }
                action("全选") { onSelectAll() }
                if method != "ai", hasSelection {
                    action("羽化当前") { onApplyFeather() }
                }
                action("清除选区") { onClearSelection() }
            }
        }
    }

    private func action(_ title: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(MobileStyle.chromeLabel)
                .frame(minWidth: 44, minHeight: 32)
                .padding(.horizontal, 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var results: some View {
        VStack(alignment: .leading, spacing: 2) {
            if snapshot.boxes.isEmpty {
                Text(snapshot.state == "running" ? "正在识别…"
                     : (snapshot.mask == nil ? "还没有结果" : "人物蒙版已就绪"))
                    .font(.system(size: 11.5))
                    .foregroundColor(MobileStyle.chromeSecondary)
            } else {
                ForEach(snapshot.boxes) { box in
                    // A tappable row, not a Button: CrossSwift measures a
                    // native button to its truncated title width, while a Text
                    // keeps the four characters. The row offers the same
                    // action ("设为选区") the mask section offers.
                    HStack(spacing: 8) {
                        Text(box.title)
                            .font(.system(size: 12.5))
                            .foregroundColor(MobileStyle.chromeLabel)
                        Text("\(Int((box.confidence * 100).rounded()))%")
                            .font(.system(size: 12.5))
                            .monospacedDigit()
                            .foregroundColor(MobileStyle.chromeSecondary)
                        Spacer()
                        Text(selectedRegion == box.id ? "已设为选区" : "设为选区")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(
                                selectedRegion == box.id ? MobileStyle.chromeSecondary : MobileStyle.accent
                            )
                    }
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if selectedRegion != box.id { onSelectRegion(box.id) }
                    }
                }
            }

            if let mask = snapshot.mask, snapshot.state == "done" {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("人物蒙版")
                            .font(.system(size: 12))
                            .foregroundColor(MobileStyle.chromeLabel)
                        Text(mask)
                            .font(.system(size: 10.5))
                            .foregroundColor(MobileStyle.chromeSecondary)
                    }
                    Spacer()
                    Button(maskApplied ? "蒙版已添加" : "生成蒙版") { onApplyMask() }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(maskApplied ? MobileStyle.chromeSecondary : MobileStyle.chromeLabel)
                        .frame(minWidth: 88, minHeight: 34)
                        .background(Color(white: 0.14))
                        .clipShape(RoundedRectangle(cornerRadius: MobileStyle.controlRadius))
                        .disabled(maskApplied)
                        .buttonStyle(.plain)
                    Button(selectionApplied ? "已设为选区" : "用作选区") { onApplySelection() }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(selectionApplied ? MobileStyle.chromeSecondary : .white)
                        .frame(minWidth: 88, minHeight: 34)
                        .background(selectionApplied ? Color(white: 0.22) : MobileStyle.accent)
                        .clipShape(RoundedRectangle(cornerRadius: MobileStyle.controlRadius))
                        .disabled(selectionApplied)
                        .buttonStyle(.plain)
                }
                .padding(.top, 6)
            }
        }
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
