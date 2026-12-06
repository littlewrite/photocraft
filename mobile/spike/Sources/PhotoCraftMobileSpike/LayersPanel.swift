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
        if locked { return "Unlock this layer before transforming it." }
        guard let bounds, !bounds.isEmpty else {
            return "Choose a layer with image or text content. This layer has no transformable bounds."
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

    @Environment(\.colorScheme) private var colorScheme
    @State private var renameText = ""
    @State private var page = "list"
    @State private var renaming = false
    @State private var choosingBlend = false
    @FocusState private var renameFocused: Bool

    private var active: LayerRow? { rows.first { $0.active } }

    var body: some View {
        VStack(spacing: 8) {
            header
            ScrollView {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(page)
            if page == "list" { footer }
        }
        .padding(12)
        .background(MobileStyle.surface(colorScheme))
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("图层 \(rows.count)").font(.headline)
            Spacer()
            if page != "list" {
                control("Back") {
                    renameFocused = false
                    renaming = false
                    page = "list"
                }
            }
            control("收起", action: close)
        }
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
            if let active {
                control("Properties") {
                    renameText = active.name
                    renaming = false
                    choosingBlend = false
                    page = "properties"
                }
            }
            control("More") { page = "actions" }
        }
    }

    private func control(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.footnote)
                .frame(minWidth: 44, minHeight: MobileStyle.touchTarget)
                .padding(.horizontal, 8)
        }
        .buttonStyle(.plain)
    }

    /// Visibility and selection have separate targets; metadata gets its own
    /// line so narrow windows do not compress the name into a few characters.
    private func rowView(_ row: LayerRow) -> some View {
        HStack(spacing: 8) {
            Button(row.visible ? "◉" : "○") {
                run(row.visible ? "layer.hideLayers" : "layer.showLayers", "{\"layer\":\(row.id)}")
            }
            .frame(width: 44, height: 48)
            .buttonStyle(.plain)
            .accessibilityLabel((row.visible ? "Hide " : "Show ") + row.name)
            Button {
                run("layer.select", "{\"layer\":\(row.id)}")
                renameText = row.name
            } label: {
                HStack(spacing: 8) {
                    rowLabel(row)
                    Spacer(minLength: 0)
                    if row.active { Text("✓").font(.footnote) }
                }
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 6)
        .background(row.active ? MobileStyle.insetSurface(colorScheme) : Color.clear)
        .cornerRadius(MobileStyle.cornerRadius)
    }

    private func rowLabel(_ row: LayerRow) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(String(repeating: "  ", count: row.depth) + row.name)
                .font(.footnote).lineLimit(1)
            Text(row.subtitle).font(.caption2)
                .foregroundColor(.secondary).lineLimit(1)
        }
    }

    private func details(_ row: LayerRow) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(row.name).font(.headline).lineLimit(1)
            HStack {
                Text("透明度").font(.footnote)
                Spacer()
                control("−10") { setOpacity(row, row.opacity - 0.1) }
                Text("\(Int((row.opacity * 100).rounded()))%")
                    .font(.footnote).monospacedDigit()
                control("+10") { setOpacity(row, row.opacity + 0.1) }
            }
            control(row.locked ? "解锁" : "锁定") {
                run("layer.setProps", "{\"layer\":\(row.id),\"locked\":\(row.locked ? "false" : "true")}")
            }
            control("Rename") { renaming.toggle() }
            if renaming {
                TextField("图层名", text: $renameText)
                    .textFieldStyle(.roundedBorder)
                    .focused($renameFocused)
                    .onSubmit { rename(row) }
                control("改名") { rename(row) }
            }
            control("Blend · " + (pcBlendChoices.first { $0.key == row.blend }?.label ?? row.blend)) {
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
                Text(active.name).font(.headline).lineLimit(1)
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
            Text(status).font(.caption2).foregroundColor(.secondary).lineLimit(3)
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
