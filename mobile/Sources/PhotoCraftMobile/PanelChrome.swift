import SwiftUI

/// One bottom bar for both editor states: the tool rail while no edit is open
/// and an open edit's foot. Sharing the geometry keeps the canvas still when a
/// panel opens or closes.
struct EditorBar<Content: View>: View {
    var content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .frame(height: EditorDock.height)
            .background(MobileStyle.chrome)
    }
}

/// The ✕ / ✓ ends of the foot; one size, one hit target, one look.
struct EditorBarIcon: View {
    var symbol: String
    var label: String
    var identifier: String
    var tint: Color = MobileStyle.chromeSecondary
    var isEnabled = true
    var action: () -> Void

    /// Hosts already fade a disabled glyph (Compose draws text at 0.4, ArkUI
    /// at its own alpha), so a dim accent lost the shape entirely: an orange ✓
    /// at 0.55 × 0.4 measured 1.6:1 and read as a missing button. A disabled
    /// end turns white and keeps a measured 0.7 here, which lands at 3:1 on
    /// the dark chrome and stays a visible "not yet".
    private var resolvedTint: Color { isEnabled ? tint : Color(white: 1) }
    private var resolvedOpacity: Double { isEnabled ? 1 : 0.7 }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: MobileStyle.touchTarget, height: MobileStyle.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundColor(resolvedTint)
        .disabled(!isEnabled)
        // A disabled ✓ still has to be seen: at 0.35 a 0.62 grey over the
        // #101114 chrome measured ~1.7:1 and read as a missing button, not a
        // locked one.
        .opacity(resolvedOpacity)
        .accessibilityLabel(label)
        .accessibilityValue(isEnabled ? "" : "不可用")
        .accessibilityIdentifier(identifier)
    }
}

/// The one tile of every second-level strip: parameter choices, crop ratios
/// and quick actions. Selection is the accent plus a 2 pt underline, so a
/// chosen entry reads the same in every panel.
struct PanelTile: View {
    var title: String
    var symbol: String? = nil
    /// A drawn glyph (width, height), for ratio tiles that have no symbol.
    var glyph: CGSize? = nil
    var isSelected = false
    var isEnabled = true
    var minWidth: CGFloat = 54
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Group {
                    if let glyph {
                        RoundedRectangle(cornerRadius: 2)
                            .stroke(lineWidth: 1.5)
                            .frame(width: glyph.width, height: glyph.height)
                    } else if let symbol {
                        Image(systemName: symbol)
                            .font(.system(size: 18, weight: isSelected ? .semibold : .regular))
                    }
                }
                .frame(height: 22)
                Text(title)
                    .font(.system(size: 10, weight: isSelected ? .semibold : .regular))
                    .lineLimit(1)
            }
            .foregroundColor(isSelected ? MobileStyle.accent : MobileStyle.chromeSecondary)
            .frame(minWidth: minWidth, minHeight: 52)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                if isSelected {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(MobileStyle.accent)
                        .frame(width: 18, height: 2)
                        .padding(.bottom, 2)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        // Keep disabled entries legible on the dark chrome. 0.4 of an already
        // mid-grey secondary reads as invisible on Android/Harmony, so the
        // row looked like it was missing icons rather than showing locked ones.
        .opacity(isEnabled ? 1 : 0.62)
        .accessibilityLabel(title)
        .accessibilityValue(isEnabled ? (isSelected ? "Selected" : "") : "不可用")
    }
}

/// One row of same-level tiles. Tiles never wrap: when the row is wider than
/// the panel it scrolls sideways, so a panel keeps its height whatever the
/// width. A different level (a family and its filters) gets its own strip.
struct PanelStrip<Content: View>: View {
    var content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) { content }
        }
    }
}

/// The second-level switch used by the foot and the AI kinds row: plain text,
/// accent when chosen, no pill around it.
struct PanelTab: View {
    var title: String
    var isSelected: Bool
    var isEnabled = true
    var minWidth: CGFloat = 44
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                .foregroundColor(isSelected ? MobileStyle.accent : MobileStyle.chromeSecondary)
                .frame(minWidth: minWidth, minHeight: MobileStyle.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.5)
        .accessibilityLabel(title)
        .accessibilityValue(isEnabled ? (isSelected ? "Selected" : "") : "不可用")
    }
}

/// Title, slider, readout and reset: the one slider row for 调色, 变换 and 文字.
struct PanelSliderRow: View {
    var title: String
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step: Double = 1
    var text: String
    var reset: (() -> Void)? = nil
    var onEditingChanged: ((Bool) -> Void)? = nil

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 10.5))
                .foregroundColor(MobileStyle.chromeSecondary)
                .frame(width: 44, alignment: .leading)
            Slider(value: $value, in: range, step: step, onEditingChanged: { editing in
                onEditingChanged?(editing)
            })
            .tint(MobileStyle.accent)
            Text(text)
                .font(.system(size: 11).monospacedDigit())
                .foregroundColor(MobileStyle.chromeLabel)
                .frame(width: 52, alignment: .trailing)
            if let reset {
                Button(action: reset) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 12))
                        .frame(width: 30, height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundColor(MobileStyle.chromeSecondary)
                .accessibilityLabel("重置\(title)")
            } else {
                Color.clear.frame(width: 30, height: 30).accessibilityHidden(true)
            }
        }
    }
}

/// Marks a panel whose edits land inside the active selection.
struct SelectionScopeBadge: View {
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "rectangle.dashed")
            Text("作用于选区")
        }
        .font(.system(size: 10.5, weight: .semibold))
        .foregroundColor(MobileStyle.accent)
        .padding(.horizontal, 8)
        .frame(height: 22)
        .background(MobileStyle.accentSoft)
        .clipShape(Capsule())
        .accessibilityIdentifier("panel.scope")
    }
}

/// A persistent scope has to be visible outside the selection tool: this chip
/// sits on the canvas and clears the selection on tap.
struct SelectionScopeChip: View {
    var clear: () -> Void

    var body: some View {
        Button(action: clear) {
            HStack(spacing: 6) {
                Image(systemName: "rectangle.dashed")
                Text("选区已启用")
                Text("清除")
                    .foregroundColor(MobileStyle.accent)
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(MobileStyle.chromeLabel)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(Capsule().fill(Color.black.opacity(0.55)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("清除选区")
        .accessibilityIdentifier("editor.selection.clear")
    }
}

/// The one surface every editor panel sits on. A host decides where the panel
/// goes and how tall the slot is; the chrome, the dark scheme and the hit shape
/// live here, so a panel never paints a card or a header of its own.
struct EditorPanelSurface<Content: View>: View {
    var content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(MobileStyle.chrome)
            .environment(\.colorScheme, .dark)
            .clipped()
            .contentShape(Rectangle())
    }
}

extension View {
    /// The one inset for a panel above the foot: 14 pt sides, 10 pt top and
    /// bottom. Content fills whatever slot the host gave the panel, so slider
    /// tracks and layer cards run edge to edge on a wide bottom-placed panel
    /// as well as inside the narrow trailing rail. No fixed max width: a
    /// 640 pt cap used to leave a dead gutter on tablet-width windows.
    func editorPanel() -> some View {
        padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 10)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .foregroundColor(MobileStyle.chromeLabel)
    }
}
