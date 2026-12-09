import SwiftUI

/// The editor's compact navigation, document size, history controls and files.
struct EditorTopBar: View {
    var title: String = "PhotoCraft"
    var documentSize: String
    var undo: () -> Void
    var redo: () -> Void
    var history: (() -> Void)? = nil
    var back: (() -> Void)? = nil
    var files: (() -> Void)? = nil
    /// Layer list entry. It lives in the top bar because 图层 is not a tool
    /// group in the product menu.
    var layers: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 2) {
            if let back {
                icon("chevron.left", label: "返回图库", id: "editor.library", action: back)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundColor(MobileStyle.chromeLabel)
                    .lineLimit(1)
                if !documentSize.isEmpty {
                    Text(documentSize)
                        .font(.system(size: 10.5))
                        .foregroundColor(MobileStyle.chromeSecondary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .accessibilityIdentifier("editor.documentSize")
                }
            }
            .padding(.leading, 2)
            Spacer(minLength: 4)
            icon("arrow.uturn.backward", label: "撤销", id: "editor.undo", action: undo)
            icon("arrow.uturn.forward", label: "重做", id: "editor.redo", action: redo)
            if let layers {
                icon("square.3.layers.3d", label: "图层", id: "editor.layers", action: layers)
            }
            if let history {
                icon("clock.arrow.circlepath", label: "历史", id: "editor.history", action: history)
            }
            if let files {
                Button(action: files) {
                    Text("完成")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 13)
                        .frame(height: 30)
                        .background(MobileStyle.accent)
                        .clipShape(RoundedRectangle(cornerRadius: MobileStyle.controlRadius))
                }
                .buttonStyle(.plain)
                .padding(.leading, 4)
                .accessibilityLabel("保存与导出")
                .accessibilityIdentifier("editor.files")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 56)
        .foregroundColor(MobileStyle.chromeLabel)
        .background(MobileStyle.chrome)
        .overlay(
            Rectangle().fill(MobileStyle.hairlineDark).frame(height: 1),
            alignment: .bottom
        )
    }

    private func icon(_ symbol: String, label: String, id: String,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16))
                .frame(width: 34, height: 44)
        }.buttonStyle(.plain).foregroundColor(MobileStyle.chromeLabel)
            .accessibilityLabel(label).accessibilityIdentifier(id)
    }
}

/// Press and hold to show the document as opened; release returns to the
/// current edit. Viewport-only: neither press nor release changes the document.
struct CompareButton: View {
    var press: () -> Void
    var release: () -> Void

    @State private var holding = false

    var body: some View {
        Image(systemName: "eye")
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(.white)
            .frame(width: 38, height: 38)
            .background(Circle().fill(Color.black.opacity(holding ? 0.7 : 0.45)))
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !holding else { return }
                        holding = true
                        press()
                    }
                    .onEnded { _ in
                        holding = false
                        release()
                    }
            )
            .accessibilityLabel("按住看原图")
            .accessibilityIdentifier("editor.compare")
    }
}

/// The product editor's tool rail: the nine product groups, one scrolling row.
/// The host owns which group is open and what a repeat tap does.
struct EditorToolBar: View {
    var active: EditorGroup?
    var select: (EditorGroup) -> Void
    var extraAvailable: Set<EditorGroup> = []

    var body: some View {
        EditorDock(active: active, select: select, extraAvailable: extraAvailable)
    }
}
