import SwiftUI

/// One swatch of the text colour strip. `hex` is what the engine receives.
struct TextSwatch: Identifiable {
    var name: String
    var hex: String
    var color: Color
    var id: String { hex }
}

let pcTextSwatches: [TextSwatch] = [
    TextSwatch(name: "白色", hex: "#ffffff", color: .white),
    TextSwatch(name: "黑色", hex: "#000000", color: .black),
    TextSwatch(name: "橙色", hex: "#ff5a00", color: MobileStyle.accent),
    TextSwatch(name: "黄色", hex: "#ffcc00", color: Color(red: 1, green: 0.8, blue: 0)),
    TextSwatch(name: "红色", hex: "#ff3b30", color: Color(red: 1, green: 0.231, blue: 0.188)),
]

let pcTextAligns: [(name: String, symbol: String, value: String)] = [
    ("左对齐", "text.alignleft", "left"),
    ("居中", "text.aligncenter", "center"),
    ("右对齐", "text.alignright", "right"),
]

/// The 文字 panel, one implementation for iOS, Android and Harmony.
///
/// It is an inspector like 滤镜/校正: the host's foot closes it, it has no
/// title or 收起 button of its own, and it says nothing when it works — the
/// canvas is the confirmation. A refusal is the only line it ever prints.
struct TextPanel: View {
    /// The open document's size readout, e.g. "1600×1200": the new layer is
    /// centred in it. The panel never guesses a document size.
    var documentSize: String
    var run: (String, String) -> String?
    /// Rebuilds the preview after the layer lands, so closing does not wait
    /// for a composite.
    var present: () -> Void
    var close: () -> Void

    @State private var text = ""
    @State private var size: Double = 72
    @State private var colorIndex = 0
    @State private var alignIndex = 1
    @State private var status = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("输入文字", text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 15))
                .foregroundColor(MobileStyle.chromeLabel)
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .background(MobileStyle.chromeInset)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .accessibilityIdentifier("text.field")

            PanelSliderRow(title: "字号", value: $size, range: 12...240,
                           text: "\(Int(size))", reset: { size = 72 })

            // Colour and alignment are two levels of one panel, so two strips;
            // each strip is one row and scrolls instead of wrapping.
            PanelStrip {
                ForEach(Array(pcTextSwatches.enumerated()), id: \.offset) { index, swatch in
                    Button { colorIndex = index } label: {
                        Circle()
                            .fill(swatch.color)
                            .overlay(Circle().stroke(
                                index == colorIndex ? MobileStyle.accent
                                                    : Color.white.opacity(0.18),
                                lineWidth: index == colorIndex ? 2 : 1))
                            .frame(width: 22, height: 22)
                            .frame(width: 40, height: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(swatch.name)
                    .accessibilityValue(index == colorIndex ? "Selected" : "")
                    .accessibilityIdentifier("text.color.\(index)")
                }
            }

            PanelStrip {
                ForEach(Array(pcTextAligns.enumerated()), id: \.offset) { index, align in
                    PanelTile(title: align.name, symbol: align.symbol,
                              isSelected: index == alignIndex) {
                        alignIndex = index
                    }
                    .accessibilityIdentifier("text.align.\(index)")
                }
            }

            Button("创建文字图层") { createLayer() }
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(MobileStyle.accent)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .buttonStyle(.plain)
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("text.create")

            if !status.isEmpty {
                Text(status)
                    .font(.system(size: 10.5))
                    .foregroundColor(MobileStyle.chromeSecondary)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .editorPanel()
    }

    private func createLayer() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let parts = documentSize.split(whereSeparator: { !$0.isNumber }).compactMap { Double($0) }
        let width = parts.first ?? 800
        let height = parts.count > 1 ? parts[1] : 600
        let swatch = pcTextSwatches[min(max(colorIndex, 0), pcTextSwatches.count - 1)]
        let align = pcTextAligns[min(max(alignIndex, 0), pcTextAligns.count - 1)]
        let params = "{\"text\":\(quoted(trimmed)),\"x\":\(width / 2),\"y\":\(height / 2),"
            + "\"size\":\(Int(size)),\"align\":\"\(align.value)\",\"color\":\"\(swatch.hex)\","
            + "\"name\":\(quoted(String(trimmed.prefix(24))))}"
        let reply = run("type.create", params) ?? ""
        guard reply.contains("\"ok\":true") else {
            status = "无法添加文字，请重试"
            return
        }
        status = ""
        present()
        close()
    }

    /// Minimal JSON string escaping; the text comes from a keyboard, so quotes,
    /// backslashes and newlines are the cases that matter.
    private func quoted(_ value: String) -> String {
        var out = "\""
        for scalar in value.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if scalar.value < 0x20 { out += String(format: "\\u%04x", scalar.value) }
                else { out.unicodeScalars.append(scalar) }
            }
        }
        return out + "\""
    }
}
