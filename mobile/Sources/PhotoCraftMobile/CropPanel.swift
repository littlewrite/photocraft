import SwiftUI

/// The crop frame's width ÷ height rule. 原始 locks the document's own
/// aspect; 自由 leaves both sides independent.
enum CropAspect: Equatable {
    case original
    case free
    case ratio(CGFloat)
}

struct CropRatioOption: Identifiable {
    let title: String
    let aspect: CropAspect
    let glyphWidth: CGFloat
    let glyphHeight: CGFloat
    let symbol: String?

    var id: String { title }
}

let pcCropRatios: [CropRatioOption] = [
    CropRatioOption(title: "原始", aspect: .original, glyphWidth: 0, glyphHeight: 0,
                    symbol: "photo"),
    CropRatioOption(title: "自由", aspect: .free, glyphWidth: 0, glyphHeight: 0,
                    symbol: "rectangle.dashed"),
    CropRatioOption(title: "1:1", aspect: .ratio(1), glyphWidth: 18, glyphHeight: 18,
                    symbol: nil),
    CropRatioOption(title: "3:4", aspect: .ratio(3.0 / 4.0), glyphWidth: 15,
                    glyphHeight: 20, symbol: nil),
    CropRatioOption(title: "4:3", aspect: .ratio(4.0 / 3.0), glyphWidth: 20,
                    glyphHeight: 15, symbol: nil),
    CropRatioOption(title: "9:16", aspect: .ratio(9.0 / 16.0), glyphWidth: 12,
                    glyphHeight: 21, symbol: nil),
    CropRatioOption(title: "16:9", aspect: .ratio(16.0 / 9.0), glyphWidth: 21,
                    glyphHeight: 12, symbol: nil),
]

/// The reference editor's crop panel: one strip of ratio tiles. Choosing a
/// ratio frames the largest centered rect of that shape; dragging afterwards
/// keeps it locked.
struct CropPanel: View {
    var selected: CropAspect
    var select: (CropRatioOption) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ForEach(pcCropRatios) { option in
                    PanelTile(
                        title: option.title,
                        symbol: option.symbol,
                        glyph: option.symbol == nil
                            ? CGSize(width: option.glyphWidth,
                                     height: option.glyphHeight)
                            : nil,
                        isSelected: option.aspect == selected
                    ) {
                        select(option)
                    }
                    .accessibilityIdentifier("crop.ratio.\(option.title)")
                }
            }
            .padding(.vertical, 2)
        }
        .editorPanel()
    }
}
