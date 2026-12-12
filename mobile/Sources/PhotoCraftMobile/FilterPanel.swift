import SwiftUI

/// The 滤镜 panel: one strip of preset tiles. Every preset is the same engine
/// object — a Color Lookup adjustment layer — so choosing another one edits that
/// layer instead of stacking a second look, and 原图 puts the document back where
/// the panel opened.
///
/// A tile is a preview over its name, the way the reference editor shows looks.
/// That preview is a placeholder for now on purpose: our eight looks are 33³
/// tables inside the engine, so a colour invented here (Core Image, a gradient)
/// would disagree with what the layer actually produces. The tile turns into a
/// real preview the day the engine hands back a thumbnail; nothing else about
/// the panel has to change then.
struct FilterPanel: View {
    var selected: Int
    var select: (Int) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(pcFilterPresets.enumerated()), id: \.element.id) { index, preset in
                    FilterTile(preset: preset, isSelected: index == selected) {
                        select(index)
                    }
                    .accessibilityIdentifier("editor.filter.\(preset.lut ?? "none")")
                }
            }
            .padding(.vertical, 2)
        }
        .editorPanel()
    }
}

/// One preset: preview above, name below. Selection is the accent ring plus the
/// accent name bar, so a chosen look reads like every other panel's selected
/// tile while still carrying an image's shape.
private struct FilterTile: View {
    var preset: FilterPreset
    var isSelected: Bool
    var action: () -> Void

    private static let width: CGFloat = 62
    private static let previewHeight: CGFloat = 58
    private static let labelHeight: CGFloat = 20

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                ZStack {
                    LinearGradient(colors: [Color(white: 0.24), Color(white: 0.13)],
                                   startPoint: .top, endPoint: .bottom)
                    Image(systemName: preset.lut == nil ? "circle.slash" : "photo")
                        .font(.system(size: 15))
                        .foregroundColor(Color(white: 1).opacity(0.32))
                }
                .frame(width: Self.width, height: Self.previewHeight)
                Text(preset.title)
                    .font(.system(size: 10, weight: isSelected ? .semibold : .regular))
                    .foregroundColor(isSelected ? .white : MobileStyle.chromeSecondary)
                    .lineLimit(1)
                    .frame(width: Self.width, height: Self.labelHeight)
                    .background(isSelected ? MobileStyle.accent
                                           : Color(white: 1).opacity(0.06))
            }
            .frame(width: Self.width, height: Self.previewHeight + Self.labelHeight)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isSelected ? MobileStyle.accent : MobileStyle.hairlineDark,
                            lineWidth: isSelected ? 2 : 0.5)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(preset.title)
        .accessibilityValue(isSelected ? "Selected" : "")
    }
}
