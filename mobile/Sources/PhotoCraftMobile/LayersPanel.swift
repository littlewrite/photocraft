import SwiftUI

/// Escape a string for the JSON command envelope. Names come from a keyboard,
/// so quotes, backslashes and newlines are the cases that matter.
func pcJsonString(_ value: String) -> String {
    var out = "\""
    for scalar in value.unicodeScalars {
        switch scalar {
        case "\"": out += "\\\""
        case "\\": out += "\\\\"
        case "\n": out += "\\n"
        case "\r": out += "\\r"
        case "\t": out += "\\t"
        default: out.unicodeScalars.append(scalar)
        }
    }
    return out + "\""
}

/// One row of `layer.list` (`flat: true`), enough for a layers panel. Both
/// hosts use this type so the panel and the parser cannot drift apart.
struct LayerRow: Identifiable {
    let id: Int
    let name: String
    let kind: String
    let visible: Bool
    let active: Bool
    let depth: Int
    let opacity: Double
    let blend: String
    let locked: Bool
    /// Document-pixel bounds from `layer.list`; nil for an empty layer.
    let bounds: CGRect?

    var transformUnavailableReason: String? {
        if locked { return "图层已锁定，先解锁再变换。" }
        guard let bounds, !bounds.isEmpty else {
            return "请选择带图像或文字内容的图层；当前图层没有可变换范围。"
        }
        return nil
    }

    var subtitle: String {
        var parts = [kind]
        if !blendLabel.isEmpty { parts.append(blendLabel) }
        if opacity < 0.995 { parts.append("\(Int((opacity * 100).rounded()))%") }
        if locked { parts.append("Locked") }
        return parts.joined(separator: " · ")
    }

    /// The chip label for a blend key; Normal draws no chip on the row.
    var blendLabel: String {
        if blend == "normal" { return "" }
        return pcBlendChoices.first { $0.key == blend }?.label ?? blend
    }
}

/// List first; properties and structural actions replace the list only when
/// requested. Every edit still goes through the same layer commands.
struct LayersPanel: View {
    var rows: [LayerRow]
    var status: String
    var close: () -> Void
    var run: (String, String) -> Void
    /// Start the canvas move mode for the active layer. 移动 is not a tool
    /// group; it is reached from here.
    var move: (() -> Void)? = nil
    /// The iOS edit head carries the title and the way out; the Android host
    /// keeps the panel's own header.
    var showsHeader: Bool = true
    /// The cap for the scrolling list; the panel is only that tall when its
    /// content does not fit, so a short list leaves the canvas uncovered.
    var maxHeight: CGFloat = 420

    @State private var renameText = ""
    @State private var page = "list"
    @State private var renaming = false
    @State private var choosingBlend = false
    @FocusState private var renameFocused: Bool

    private var active: LayerRow? { rows.first { $0.active } }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if showsHeader {
                header
            } else if page != "list" {
                HStack {
                    control("返回", action: backToList)
                    Spacer()
                }
            }
            if contentHeight > maxHeight {
                ScrollView {
                    content
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: maxHeight)
                .id(page)
            } else {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if page == "list" { footer }
        }
        .editorPanel()
    }

    /// The height the current page asks for; the list is one 56 pt row per
    /// layer, the blend menu adds its own rows while it is open.
    private var contentHeight: CGFloat {
        switch page {
        case "properties":
            return 220 + (choosingBlend ? CGFloat(pcBlendChoices.count) * 44 : 0)
        case "actions":
            return 280
        default:
            return CGFloat(rows.count) * 56
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("图层 \(rows.count)")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(MobileStyle.chromeLabel)
            Spacer()
            if page != "list" {
                control("返回", action: backToList)
            }
            control("收起", action: close)
        }
    }

    private func backToList() {
        renameFocused = false
        renaming = false
        page = "list"
    }

    /// Erase the page boundary so the host never builds one deep view type.
    private var content: AnyView {
        if page == "properties", let active {
            return AnyView(details(active))
        }
        if page == "actions" {
            return AnyView(actions)
        }
        return AnyView(VStack(spacing: 4) {
            ForEach(rows) { row in rowView(row) }
        })
    }

    private var footer: some View {
        HStack(spacing: 8) {
            control("+ 新建") { run("layer.new.layer", "{}") }
            if active != nil, let move {
                control("移动", action: move)
            }
            if let active {
                control("属性") {
                    renameText = active.name
                    renaming = false
                    choosingBlend = false
                    page = "properties"
                }
            }
            control("更多") { page = "actions" }
        }
    }

    private func control(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundColor(MobileStyle.chromeLabel)
                .frame(minWidth: 44, minHeight: MobileStyle.touchTarget)
                .padding(.horizontal, 8)
        }
        .buttonStyle(.plain)
    }

    /// Visibility and selection have separate targets. Selection is carried by
    /// the row's own fill and leading accent bar, so no checkmark competes with
    /// the radio-like visibility control.
    private func rowView(_ row: LayerRow) -> some View {
        HStack(spacing: 8) {
            Button {
                run(row.visible ? "layer.hideLayers" : "layer.showLayers", "{\"layer\":\(row.id)}")
            } label: {
                Image(systemName: row.visible ? "eye" : "eye.slash")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(row.visible
                        ? MobileStyle.chromeSecondary
                        : MobileStyle.chromeSecondary.opacity(0.4))
                    .frame(width: 44, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel((row.visible ? "Hide " : "Show ") + row.name)
            Button {
                run("layer.select", "{\"layer\":\(row.id)}")
                renameText = row.name
            } label: {
                rowLabel(row)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(row.active ? "Selected" : "")
        }
        .padding(.leading, 4)
        .padding(.trailing, 10)
        .background(row.active ? MobileStyle.chromeInset : Color.clear)
        .overlay(alignment: .leading) {
            if row.active {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(MobileStyle.accent)
                    .frame(width: 3)
                    .padding(.vertical, 8)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: MobileStyle.cornerRadius))
    }

    private func rowLabel(_ row: LayerRow) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(row.name)
                .font(.system(size: 12.5, weight: row.active ? .semibold : .regular))
                .foregroundColor(MobileStyle.chromeLabel)
                .lineLimit(1)
            Text(row.subtitle)
                .font(.system(size: 10.5))
                .foregroundColor(MobileStyle.chromeSecondary)
                .lineLimit(1)
        }
        .padding(.leading, CGFloat(row.depth) * 14)
    }

    private func details(_ row: LayerRow) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(row.name)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(MobileStyle.chromeLabel)
                .lineLimit(1)
            HStack {
                Text("透明度")
                    .font(.system(size: 12.5))
                    .foregroundColor(MobileStyle.chromeSecondary)
                Spacer()
                control("−10") { setOpacity(row, row.opacity - 0.1) }
                Text("\(Int((row.opacity * 100).rounded()))%")
                    .font(.system(size: 12.5).monospacedDigit())
                    .foregroundColor(MobileStyle.chromeLabel)
                control("+10") { setOpacity(row, row.opacity + 0.1) }
            }
            control(row.locked ? "解锁" : "锁定") {
                run("layer.setProps", "{\"layer\":\(row.id),\"locked\":\(row.locked ? "false" : "true")}")
            }
            control("重命名") { renaming.toggle() }
            if renaming {
                TextField("图层名", text: $renameText)
                    .textFieldStyle(.roundedBorder)
                    .focused($renameFocused)
                    .onSubmit { rename(row) }
                control("改名") { rename(row) }
            }
            control("混合 · " + (pcBlendChoices.first { $0.key == row.blend }?.label ?? row.blend)) {
                choosingBlend.toggle()
            }
            if choosingBlend {
                ForEach(pcBlendChoices, id: \.key) { choice in
                    control((row.blend == choice.key ? "✓ " : "") + choice.label) {
                        run("layer.setProps", "{\"layer\":\(row.id),\"blend\":\"\(choice.key)\"}")
                        choosingBlend = false
                    }
                }
            }
        }
    }

    private func rename(_ row: LayerRow) {
        let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        renameFocused = false
        run("layer.renameLayer", "{\"layer\":\(row.id),\"name\":\(pcJsonString(name))}")
        renaming = false
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let active {
                Text(active.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(MobileStyle.chromeLabel)
                    .lineLimit(1)
                HStack {
                    control("复制") { run("layer.duplicate", "{}") }
                    control("成组") { run("layer.groupLayers", "{}") }
                }
                HStack {
                    control("上移") { run("layer.arrange.bringForward", "{}") }
                    control("下移") { run("layer.arrange.sendBackward", "{}") }
                }
                HStack {
                    control("置顶") { run("layer.arrange.bringToFront", "{}") }
                    control("置底") { run("layer.arrange.sendToBack", "{}") }
                }
                control("删除") { run("layer.delete", "{}") }
            }
            HStack {
                control("撤销") { run("edit.undo", "{}") }
                control("重做") { run("edit.redo", "{}") }
            }
            Text(status)
                .font(.system(size: 10.5))
                .foregroundColor(MobileStyle.chromeSecondary)
                .lineLimit(3)
        }
    }

    private func setOpacity(_ row: LayerRow, _ value: Double) {
        let clamped = min(1, max(0, (value * 100).rounded() / 100))
        run("layer.setProps", "{\"layer\":\(row.id),\"opacity\":\(String(format: "%.2f", clamped))}")
    }
}

let pcBlendChoices: [(key: String, label: String)] = [
    ("normal", "正常"),
    ("multiply", "正片叠底"),
    ("screen", "滤色"),
    ("overlay", "叠加"),
    ("softlight", "柔光"),
    ("hardlight", "强光"),
    ("darken", "变暗"),
    ("lighten", "变亮"),
    ("difference", "差值"),
    ("luminosity", "明度"),
]
