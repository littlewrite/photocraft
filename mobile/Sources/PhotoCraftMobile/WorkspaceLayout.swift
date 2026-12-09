import Foundation

/// Constraints in logical points, measured inside the workspace after chrome
/// and system insets. No device model or orientation participates in the rule.
struct WorkspaceLayout {
    enum Placement: String { case hidden, trailing, bottom, overlay }

    static let minimumCanvasWidth: CGFloat = 480
    static let inspectorWidth: CGFloat = 340
    static let gap: CGFloat = 12
    static let minimumSideHeight: CGFloat = 320
    static let minimumStackHeight: CGFloat = 400

    let placement: Placement
    let canvas: CGRect
    let inspector: CGRect

    init(size: CGSize, showsInspector: Bool, overlaysCanvas: Bool = false,
         preferredInspectorHeight: CGFloat? = nil) {
        let width = size.width.isFinite ? max(0, size.width) : 0
        let height = size.height.isFinite ? max(0, size.height) : 0
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        guard showsInspector, width > 0, height > 0 else {
            placement = .hidden
            canvas = bounds
            inspector = .zero
            return
        }
        if width >= Self.minimumCanvasWidth + Self.inspectorWidth + Self.gap,
           height >= Self.minimumSideHeight {
            placement = .trailing
            canvas = overlaysCanvas ? bounds : CGRect(x: 0, y: 0, width: width - Self.inspectorWidth - Self.gap, height: height)
            inspector = CGRect(x: width - Self.inspectorWidth, y: 0, width: Self.inspectorWidth, height: height)
        } else if height >= Self.minimumStackHeight {
            let fullHeight = min(360, floor(height * 0.5))
            let panelHeight = min(fullHeight, preferredInspectorHeight ?? fullHeight)
            placement = .bottom
            canvas = overlaysCanvas ? bounds : CGRect(x: 0, y: 0, width: width, height: height - panelHeight - Self.gap)
            inspector = CGRect(x: 0, y: height - panelHeight, width: width, height: panelHeight)
        } else {
            // A short window cannot fit useful canvas and controls together.
            // Cover the canvas without unmounting its native surface.
            placement = .overlay
            canvas = bounds
            inspector = bounds
        }
    }
}
