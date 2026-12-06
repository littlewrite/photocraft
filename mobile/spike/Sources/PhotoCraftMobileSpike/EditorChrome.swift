import SwiftUI

/// The editor's compact navigation, document size, history controls and files.
struct EditorTopBar: View {
    var documentSize: String
    var undo: () -> Void
    var redo: () -> Void
    var back: (() -> Void)? = nil
    var files: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 2) {
            if let back {
                icon("chevron.left", label: "返回图库", id: "editor.library", action: back)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("PhotoCraft").font(.headline).lineLimit(1)
                if !documentSize.isEmpty {
                    Text(documentSize).font(.caption2).foregroundColor(MobileStyle.chromeSecondary).monospacedDigit()
                        .accessibilityIdentifier("editor.documentSize")
                }
            }
            Spacer(minLength: 0)
            icon("arrow.uturn.backward", label: "撤销", id: "editor.undo", action: undo)
            icon("arrow.uturn.forward", label: "重做", id: "editor.redo", action: redo)
            if let files {
                icon("ellipsis", label: "文件与导出", id: "editor.files", action: files)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .foregroundColor(MobileStyle.chromeLabel)
        .background(MobileStyle.chrome)
    }

    private func icon(_ symbol: String, label: String, id: String,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.body).frame(width: 44, height: 48)
        }.buttonStyle(.plain).accessibilityLabel(label).accessibilityIdentifier(id)
    }
}

/// The product editor's bottom toolbar. `移动` and `裁切` are modes and show
/// their state; the rest open a panel. One bar, one row, scrolls on a phone.
struct EditorToolBar: View {
    var moving: Bool
    var cropping: Bool
    var inspector: EditorInspector? = nil
    var layers: () -> Void
    var move: () -> Void
    var transform: () -> Void
    var crop: () -> Void
    var text: () -> Void
    var adjust: () -> Void
    var ai: () -> Void

    private struct Tool: Identifiable {
        var label: String
        var symbol: String
        var active: Bool
        var action: () -> Void
        var id: String { label }
    }

    private var tools: [Tool] {
        [
            Tool(label: "图层", symbol: "square.3.layers.3d", active: inspector == .layers, action: layers),
            Tool(label: "移动", symbol: "arrow.up.and.down.and.arrow.left.and.right", active: moving, action: move),
            Tool(label: "变换", symbol: "arrow.up.left.and.arrow.down.right", active: inspector == .transform, action: transform),
            Tool(label: "裁切", symbol: "rectangle.inset", active: cropping, action: crop),
            Tool(label: "文字", symbol: "textformat", active: false, action: text),
            Tool(label: "调整", symbol: "slider.horizontal.3", active: inspector == .adjust, action: adjust),
            Tool(label: "选区", symbol: "person.crop.circle", active: false, action: ai)
        ]
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ForEach(tools) { tool in
                    Button(action: tool.action) {
                        VStack(spacing: 5) {
                            Image(systemName: tool.symbol).font(.system(size: 20))
                            Text(tool.label).font(.caption2)
                        }
                        .frame(minWidth: MobileStyle.touchTarget, minHeight: 56)
                        .foregroundColor(tool.active ? MobileStyle.chromeLabel : MobileStyle.chromeSecondary)
                        .background(tool.active ? MobileStyle.chromeSelected : Color.clear)
                        .cornerRadius(10)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tool.label)
                    .accessibilityValue(tool.active ? "Selected" : "")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
        .background(MobileStyle.chrome)
    }
}
