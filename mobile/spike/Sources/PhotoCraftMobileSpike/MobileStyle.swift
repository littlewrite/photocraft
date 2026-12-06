import SwiftUI

/// Product colors and control dimensions shared by the two mobile hosts.
/// Library surfaces follow appearance; editor chrome stays neutral and dark
/// so the photo, rather than a platform's default accent, leads the workspace.
enum MobileStyle {
    static let canvas = Color(red: 0.063, green: 0.067, blue: 0.078)
    static let chrome = Color(red: 0.086, green: 0.090, blue: 0.106)
    static let chromeSelected = Color(white: 0.25)
    static let chromeLabel = Color(white: 0.95)
    static let chromeSecondary = Color(white: 0.72)
    static let touchTarget: CGFloat = 48
    static let pageInset: CGFloat = 16
    static let cornerRadius: CGFloat = 12

    static func surface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.09) : Color.white
    }

    static func insetSurface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.16) : Color(red: 0.965, green: 0.965, blue: 0.977)
    }
}
