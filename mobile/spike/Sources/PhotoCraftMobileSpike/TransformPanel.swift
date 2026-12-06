import SwiftUI
import Foundation

/// Scale and rotation for the active layer. The panel previews the two
/// numbers and writes them in one `edit.transform` when the user applies
/// them, so a slider drag over a large photo never resamples the layer on
/// every tick. Quick actions write one transform each; every write is one
/// history step and Undo takes the layer back.
struct TransformPanel: View {
    var layerID: Int?
    var layerName: String
    var unavailableReason: String? = nil
    var close: () -> Void
    /// Runs one command and returns the full reply (`{"ok":…,"result":…}`).
    var run: (String, String) -> String?

    @State private var scale: Double = 100
    @State private var rotation: Double = 0
    @State private var status = "缩放和旋转在应用时写入文档"

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Text("变换").font(.headline)
                Text(layerName.isEmpty ? "未选图层" : layerName)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                Spacer()
                Button("完成") { close() }
            }
            .padding(.horizontal, 4)

            ScrollView {
                VStack(spacing: 10) {
                    if let unavailableReason {
                        Text(unavailableReason).font(.footnote)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    quickActions.disabled(unavailableReason != nil)
                    row("缩放", value: $scale, range: 10...300, text: "\(Int(scale.rounded()))%").disabled(unavailableReason != nil)
                    row("旋转", value: $rotation, range: -180...180, text: "\(Int(rotation.rounded()))°").disabled(unavailableReason != nil)
                    applyControls.disabled(unavailableReason != nil)
                    Text(status)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                }
            }
        }
        .padding(12)
    }

    private var quickActions: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                action("左转 90°") { apply(rotate: -90, label: "已左转 90°") }
                action("右转 90°") { apply(rotate: 90, label: "已右转 90°") }
                action("水平翻转") { apply(scaleX: -100, scaleY: 100, label: "已水平翻转") }
                action("垂直翻转") { apply(scaleX: 100, scaleY: -100, label: "已垂直翻转") }
            }
        }
    }

    private var applyControls: some View {
        HStack(spacing: 10) {
            Button {
                if abs(scale - 100) < 0.01 && abs(rotation) < 0.01 {
                    status = "没有变化"
                } else {
                    apply(scaleX: scale, scaleY: scale, rotate: rotation,
                          label: "已应用：\(Int(scale.rounded()))% · \(Int(rotation.rounded()))°")
                }
            } label: {
                Text("应用变换")
                    .font(.footnote)
                    .frame(minHeight: 40)
                    .padding(.horizontal, 16)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.22)))
            }
            .buttonStyle(.plain)
            Button {
                scale = 100
                rotation = 0
                status = "已重置为 100% · 0°"
            } label: {
                Text("重置")
                    .font(.footnote)
                    .frame(minHeight: 40)
                    .padding(.horizontal, 16)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.12)))
            }
            .buttonStyle(.plain)
            Spacer()
        }
        .padding(.horizontal, 4)
    }

    private func row(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, text: String) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.footnote)
                .frame(width: 44, alignment: .leading)
            Slider(value: value, in: range, step: 1)
            Text(text)
                .font(.footnote.monospacedDigit())
                .foregroundColor(.secondary)
                .frame(width: 56, alignment: .trailing)
        }
        .padding(.horizontal, 4)
    }

    private func action(_ title: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Text(title)
                .font(.caption)
                .lineLimit(1)
                .frame(minWidth: 62, minHeight: 40)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.12)))
        }
        .buttonStyle(.plain)
    }

    private func apply(scaleX: Double = 100, scaleY: Double = 100, rotate: Double = 0, label: String) {
        if let unavailableReason {
            status = unavailableReason
            return
        }
        guard let layerID else {
            status = "先选择一个图层"
            return
        }
        let params = "{\"layer\":\(layerID),\"scaleX\":\(scaleX),\"scaleY\":\(scaleY),\"rotate\":\(rotate)}"
        guard let reply = run("edit.transform", params) else {
            status = "变换失败：没有回复"
            return
        }
        if reply.contains("\"ok\":true") {
            status = "\(label) · 图层 \(layerID)"
            scale = 100
            rotation = 0
        } else {
            let data = Data(reply.utf8)
            let envelope = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let error = envelope?["error"] as? String ?? "Please try again."
            status = error == "nothing to transform" ? "Choose a layer with image or text content." : "Transform failed: " + error
        }
    }
}
