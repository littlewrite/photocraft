import SwiftUI

/// Keep both children at the same identity across every breakpoint. Resizing
/// changes only their frames; native surfaces and panel drafts stay mounted.
struct AdaptiveWorkspace<Canvas: View, Inspector: View>: View {
    var showsInspector: Bool
    var overlaysCanvas: Bool
    var inspectorHeight: CGFloat?
    var canvas: Canvas
    var inspector: Inspector

    init(showsInspector: Bool, overlaysCanvas: Bool = false, inspectorHeight: CGFloat? = nil,
         @ViewBuilder canvas: () -> Canvas,
         @ViewBuilder inspector: () -> Inspector) {
        self.showsInspector = showsInspector
        self.overlaysCanvas = overlaysCanvas
        self.inspectorHeight = inspectorHeight
        self.canvas = canvas()
        self.inspector = inspector()
    }

    var body: some View {
        GeometryReader { proxy in
            let layout = WorkspaceLayout(size: proxy.size, showsInspector: showsInspector,
                                         overlaysCanvas: overlaysCanvas,
                                         preferredInspectorHeight: inspectorHeight)
            ZStack(alignment: .topLeading) {
                canvas
                    .frame(width: layout.canvas.width, height: layout.canvas.height)
                    .clipped()
                    // While an inspector is open the canvas must stop taking
                    // hits. On the Apple hosts the top-most panel already wins
                    // hit-testing, but the ArkUI host maps every node to
                    // HitTestMode.Transparent, so a drag on a slider or a
                    // scrolling layer list also reaches the canvas drag area
                    // underneath and pans the document. Fold the panel state
                    // into the canvas so both hosts agree.
                    .allowsHitTesting(layout.placement != .overlay && !showsInspector)
                    .accessibilityHidden(layout.placement == .overlay)
                    .offset(x: layout.canvas.minX, y: layout.canvas.minY)
                inspector
                    .frame(width: layout.inspector.width, height: layout.inspector.height)
                    .background(MobileStyle.chrome)
                    .environment(\.colorScheme, .dark)
                    .clipped()
                    .contentShape(Rectangle())
                    .allowsHitTesting(showsInspector)
                    .accessibilityHidden(!showsInspector)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("editor.inspector")
                    .offset(x: layout.inspector.minX, y: layout.inspector.minY)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("editor.workspace")
            .accessibilityValue(layout.placement.rawValue)
        }
    }
}

/// One active editor panel. Erase only at the host's panel-selection boundary,
/// keeping the editor's main view builder shallow on iOS and CrossSwift.
enum EditorInspector { case layers, adjust, transform, desktopTool, text }
