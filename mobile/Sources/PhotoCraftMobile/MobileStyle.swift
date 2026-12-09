import SwiftUI

/// Product colors and control dimensions shared by the two mobile hosts.
/// Light management pages sit on warm paper; the editor is a dark workspace
/// with one orange accent. Panels attach to the edges instead of floating.
enum MobileStyle {
    static let accent = Color(red: 1.0, green: 0.353, blue: 0.0)
    static let accentBright = Color(red: 1.0, green: 0.541, blue: 0.239)
    static let accentSoft = accent.opacity(0.10)

    static let warm = Color(red: 0.957, green: 0.953, blue: 0.945)
    static let card = Color.white
    static let ink = Color(red: 0.110, green: 0.110, blue: 0.118)
    static let muted = Color(red: 0.557, green: 0.557, blue: 0.576)
    static let hairline = Color(red: 0.235, green: 0.235, blue: 0.263).opacity(0.13)

    static let canvas = Color(red: 0.063, green: 0.067, blue: 0.078)
    static let chrome = Color(red: 0.063, green: 0.067, blue: 0.078)
    static let chromeSelected = Color(white: 0.25)
    /// The raised fill of a chosen row or an input field on the chrome.
    static let chromeInset = Color(white: 0.16)
    static let chromeLabel = Color(white: 0.95)
    static let chromeSecondary = Color(white: 0.62)
    static let hairlineDark = Color.white.opacity(0.10)

    static let touchTarget: CGFloat = 44
    static let pageInset: CGFloat = 16
    static let cornerRadius: CGFloat = 10
    static let controlRadius: CGFloat = 6
    static let photoRadius: CGFloat = 4

    static func surface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.09) : warm
    }

    static func insetSurface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.16) : card
    }
}
