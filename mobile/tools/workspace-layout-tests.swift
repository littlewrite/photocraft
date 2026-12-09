import Foundation
import CoreGraphics

@main
struct WorkspaceLayoutTests {
    static func main() {
        func check(_ size: CGSize, _ placement: WorkspaceLayout.Placement) {
            let layout = WorkspaceLayout(size: size, showsInspector: true)
            precondition(layout.placement == placement, "unexpected placement for \(size): \(layout)")
            let bounds = CGRect(origin: .zero, size: size)
            precondition(bounds.contains(layout.canvas) && bounds.contains(layout.inspector))
            if placement != .overlay {
                precondition(!layout.canvas.intersects(layout.inspector))
                precondition(layout.canvas.height >= 180)
            }
            if placement == .trailing {
                precondition(layout.canvas.width >= WorkspaceLayout.minimumCanvasWidth)
                precondition(layout.inspector.width == WorkspaceLayout.inspectorWidth)
            }
        }
        check(CGSize(width: 375, height: 600), .bottom)
        check(CGSize(width: 375, height: 360), .overlay)
        check(CGSize(width: 375, height: 400), .bottom)
        check(CGSize(width: 667, height: 240), .overlay)
        check(CGSize(width: 820, height: 900), .bottom)
        check(CGSize(width: 832, height: 600), .trailing)
        check(CGSize(width: 1024, height: 500), .trailing)
        check(CGSize(width: 1366, height: 800), .trailing)
        check(CGSize(width: 1024, height: 319), .overlay)
        check(CGSize(width: 831, height: 400), .bottom)
        check(CGSize(width: 831, height: 399), .overlay)
        // Continuous dragging of a split-view divider, without device assumptions.
        for width in stride(from: 280, through: 1600, by: 7) {
            for height in stride(from: 180, through: 1200, by: 13) {
                let size = CGSize(width: width, height: height)
                let layout = WorkspaceLayout(size: size, showsInspector: true)
                check(size, layout.placement)
                let hidden = WorkspaceLayout(size: size, showsInspector: false)
                precondition(hidden.placement == .hidden && hidden.canvas.size == size)
                let overlay = WorkspaceLayout(size: size, showsInspector: true, overlaysCanvas: true)
                precondition(overlay.canvas == hidden.canvas && overlay.placement == layout.placement)
                precondition(overlay.inspector == layout.inspector)
            }
        }
        let invalid = WorkspaceLayout(size: CGSize(width: CGFloat.nan, height: -1), showsInspector: true)
        precondition(invalid.canvas == .zero && invalid.inspector == .zero)
        print("Workspace layout: thresholds, short windows and resize sweep passed")
    }
}
