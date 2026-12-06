import SwiftUI

/// Keep both children at the same identity across every breakpoint. Resizing
/// changes only their frames; native surfaces and panel drafts stay mounted.
struct AdaptiveWorkspace<Canvas: View, Inspector: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    var showsInspector: Bool
    var canvas: Canvas
    var inspector: Inspector

    init(showsInspector: Bool, @ViewBuilder canvas: () -> Canvas,
         @ViewBuilder inspector: () -> Inspector) {
        self.showsInspector = showsInspector
        self.canvas = canvas()
        self.inspector = inspector()
    }

    var body: some View {
        GeometryReader { proxy in
            let layout = WorkspaceLayout(size: proxy.size, showsInspector: showsInspector)
            ZStack(alignment: .topLeading) {
                canvas
                    .frame(width: layout.canvas.width, height: layout.canvas.height)
                    .clipped()
                    .allowsHitTesting(layout.placement != .overlay)
                    .accessibilityHidden(layout.placement == .overlay)
                    .offset(x: layout.canvas.minX, y: layout.canvas.minY)
                inspector
                    .frame(width: layout.inspector.width, height: layout.inspector.height)
                    .background(colorScheme == .dark ? Color(white: 0.12) : Color(white: 0.96))
                    .clipped()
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
enum EditorInspector { case layers, adjust, transform }
