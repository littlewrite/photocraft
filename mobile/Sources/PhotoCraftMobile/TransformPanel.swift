import SwiftUI
import Foundation

/// Lets the edit head's ✓ apply the panel's draft without lifting the whole
/// panel state into the host. The panel installs the action when it appears.
final class TransformCommander {
    var apply: (() -> Void)?
}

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
    var runTransform: ((String, @escaping (String?) -> Void) -> Void)? = nil
    /// The iOS edit head carries the title and the way out; the Android host
    /// keeps the panel's own header.
    var showsHeader: Bool = true
    var commander: TransformCommander? = nil

    @State private var scale: Double = 100
    @State private var rotation: Double = 0
    @State private var status = ""

    var body: some View {
        VStack(spacing: 10) {
            if showsHeader {
                HStack(spacing: 8) {
                    Text("变换").font(.system(size: 17, weight: .semibold))
                    Text(layerName.isEmpty ? "未选图层" : layerName)
                        .font(.system(size: 12))
                        .foregroundColor(MobileStyle.chromeSecondary)
                        .lineLimit(1)
                    Spacer()
                    Button("完成") { close() }
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(MobileStyle.accent)
                }
                .padding(.horizontal, 4)
            }

            VStack(spacing: 10) {
                if let unavailableReason {
                    Text(unavailableReason).font(.system(size: 12))
                        .foregroundColor(MobileStyle.chromeSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                quickActions.disabled(unavailableReason != nil)
                PanelSliderRow(title: "缩放", value: $scale, range: 10...300,
                               text: "\(Int(scale.rounded()))%",
                               reset: { scale = 100 })
                    .disabled(unavailableReason != nil)
                PanelSliderRow(title: "旋转", value: $rotation, range: -180...180,
                               text: "\(Int(rotation.rounded()))°",
                               reset: { rotation = 0 })
                    .disabled(unavailableReason != nil)
                if !status.isEmpty {
                    Text(status)
                        .font(.system(size: 10.5))
                        .foregroundColor(MobileStyle.chromeSecondary)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                }
            }
        }
        .editorPanel()
        .onAppear {
            commander?.apply = { applyDraft() }
        }
    }

    private func applyDraft() {
        if abs(scale - 100) < 0.01 && abs(rotation) < 0.01 { return }
        apply(scaleX: scale, scaleY: scale, rotate: rotation,
              label: "已应用：\(Int(scale.rounded()))% · \(Int(rotation.rounded()))°")
    }

    private var quickActions: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                action("左转 90°", symbol: "rotate.left") { apply(rotate: -90, label: "已左转 90°") }
                action("右转 90°", symbol: "rotate.right") { apply(rotate: 90, label: "已右转 90°") }
                action("水平翻转", symbol: "arrow.left.and.right") { apply(scaleX: -100, scaleY: 100, label: "已水平翻转") }
                action("垂直翻转", symbol: "arrow.up.and.down") { apply(scaleX: 100, scaleY: -100, label: "已垂直翻转") }
            }
            .padding(.vertical, 2)
        }
    }

    private func action(_ title: String, symbol: String,
                        perform: @escaping () -> Void) -> some View {
        PanelTile(title: title, symbol: symbol, minWidth: 68, action: perform)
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
        let applyReply: (String?) -> Void = { reply in
            guard let reply else {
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
                let error = envelope?["error"] as? String ?? "请重试。"
                status = error == "nothing to transform" ? "请选择带图像或文字内容的图层。" : "变换失败：" + error
            }
        }
        if let runTransform {
            status = "正在变换…"
            runTransform(params, applyReply)
        } else {
            applyReply(run("edit.transform", params))
        }
    }
}
