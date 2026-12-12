import CoreGraphics
import Foundation
import SwiftUI
import UIKit

/// The editor's regions, placed from the available workspace size alone.
/// No device model, orientation or platform is read: resize the window and the
/// regions re-flow. iOS-only while the right-rail layout is being validated;
/// the shared hosts keep their current arrangement until sign-off.
///
/// One rule holds in every tier, which is why there is no per-tier special
/// case for the chrome: **the rail and the panel share one slot** — at the
/// foot they trade places (the panel takes the bar with its ✕/✓ head, the
/// rail comes back when it closes), and in the expanded column the rail is a
/// sidebar beside the panel, so both stand. The panel always stacks up from
/// its bottom edge (the controls stay in thumb reach in a drawer and in a
/// column alike), and the filmstrip is always the canvas column's footer.
struct EditorChromeLayout {
    enum Tier: String { case overlay, compact, wide, expanded }

    /// Bottom bar height, used by the horizontal rail and the edit head.
    static let barHeight: CGFloat = 56
    /// Width of the vertically stacked tool rail on the right edge.
    static let verticalRailWidth: CGFloat = 60
    /// Width of the parameter panel when it sits beside the canvas.
    static let sidePanelWidth: CGFloat = 340
    /// Height of the multi-photo filmstrip under the canvas (expanded only).
    static let filmstripHeight: CGFloat = 74

    let tier: Tier
    /// The native canvas surface region.
    let canvas: CGRect
    /// The tool rail — horizontal at the foot, or vertical on the trailing edge.
    let rail: CGRect
    /// The parameter / layers / history panel. `.zero` when nothing is open.
    let panel: CGRect
    /// The ✕ / ✓ head when there is no panel to host it. 移动 is the one edit
    /// with no controls, so it alone puts the head at the canvas top.
    let foot: CGRect
    /// The multi-photo filmstrip, a footer of the canvas column only. `.zero`
    /// on every tier except expanded with more than one photo.
    let filmstrip: CGRect
    let railVertical: Bool

    init(size: CGSize, showsPanel: Bool, isEdit: Bool, showsFilmstrip: Bool = false) {
        let w = size.width.isFinite ? max(0, size.width) : 0
        let h = size.height.isFinite ? max(0, size.height) : 0
        let bounds = CGRect(x: 0, y: 0, width: w, height: h)

        // Too short to hold a useful canvas and a bar: cover, keep everything
        // mounted. 400 matches the shared WorkspaceLayout overlay threshold.
        guard h >= 400, w > 0 else {
            tier = .overlay
            canvas = bounds
            rail = CGRect(x: 0, y: max(0, h - Self.barHeight), width: w,
                          height: min(Self.barHeight, h))
            panel = .zero
            foot = .zero
            filmstrip = .zero
            railVertical = false
            return
        }

        if w >= 1024, h >= 600 {
            // Expanded: canvas | panel | vertical rail, the rail full height.
            // The filmstrip is the canvas column's footer, not a full-width
            // bar, so the rail and panel reach the bottom edge.
            tier = .expanded
            railVertical = true
            let railW = Self.verticalRailWidth
            let leftW = max(0, w - railW)
            let stripH = showsFilmstrip ? Self.filmstripHeight : 0
            rail = CGRect(x: w - railW, y: 0, width: railW, height: h)
            if showsPanel {
                let canvasW = max(0, leftW - Self.sidePanelWidth)
                panel = CGRect(x: canvasW, y: 0, width: Self.sidePanelWidth, height: h)
                canvas = CGRect(x: 0, y: 0, width: canvasW, height: max(0, h - stripH))
                filmstrip = stripH > 0
                    ? CGRect(x: 0, y: h - stripH, width: canvasW, height: stripH) : .zero
                foot = .zero
            } else {
                let headH = isEdit ? Self.barHeight : 0
                panel = .zero
                canvas = CGRect(x: 0, y: headH, width: leftW,
                                height: max(0, h - headH - stripH))
                filmstrip = stripH > 0
                    ? CGRect(x: 0, y: h - stripH, width: leftW, height: stripH) : .zero
                foot = headH > 0 ? CGRect(x: 0, y: 0, width: leftW, height: headH) : .zero
            }
            return
        }

        // Compact and wide put one bar at the foot, and it holds one thing:
        // the tool rail while nothing is open, or the open panel with its ✕/✓
        // head. The two never stack — on a phone a drawer perched on a rail
        // leaves nothing but chrome, and the panel closing puts the rail back.
        railVertical = false
        let barY = h - Self.barHeight
        let stageH = max(0, barY)
        filmstrip = .zero
        let headH = (isEdit && !showsPanel) ? Self.barHeight : 0
        foot = headH > 0 ? CGRect(x: 0, y: 0, width: w, height: headH) : .zero
        rail = showsPanel ? .zero : CGRect(x: 0, y: barY, width: w, height: Self.barHeight)
        // A panel owns the bar's strip too, so it runs to the window's bottom.
        let panelH = showsPanel ? h : stageH

        if w >= 832 {
            tier = .wide
            let panelW = showsPanel ? Self.sidePanelWidth : 0
            canvas = CGRect(x: 0, y: headH, width: max(0, w - panelW),
                            height: max(0, stageH - headH))
            panel = showsPanel
                ? CGRect(x: w - panelW, y: 0, width: panelW, height: panelH) : .zero
            return
        }

        // Compact: the panel is a drawer that keeps a canvas sliver, and it is
        // the whole foot once open — no rail underneath it.
        tier = .compact
        canvas = CGRect(x: 0, y: headH, width: w, height: max(0, stageH - headH))
        panel = showsPanel
            ? CGRect(x: 0, y: min(40, stageH), width: w, height: max(0, h - min(40, stageH)))
            : .zero
    }
}

/// The canvas-column footer for the expanded tier: one thumbnail per photo the
/// app knows about (imports, camera captures and batch sources all land in the
/// library), tap to switch the photo being edited. Thumbnails come from the
/// `.thumb.jpg` files the library already writes, so this adds no new storage;
/// a missing thumbnail falls back to the placeholder rather than the full image.
struct PhotoFilmstrip: View {
    var photos: [LibraryPhoto]
    var current: String?
    var select: (String) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(photos.enumerated()), id: \.element.path) { index, photo in
                        FilmstripTile(photo: photo, isCurrent: photo.path == current) {
                            select(photo.path)
                        }
                        .accessibilityIdentifier("filmstrip.tile.\(index)")
                        .id(photo.path)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
            }
            .onAppear {
                if let current { proxy.scrollTo(current, anchor: .center) }
            }
        }
        .background(MobileStyle.chrome)
        .overlay(
            Rectangle().fill(MobileStyle.hairlineDark).frame(height: 1),
            alignment: .top
        )
    }
}

private struct FilmstripTile: View {
    var photo: LibraryPhoto
    var isCurrent: Bool
    var action: () -> Void
    @State private var image: UIImage?

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.black.opacity(0.25))
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    Image(systemName: "photo")
                        .font(.system(size: 16))
                        .foregroundColor(MobileStyle.chromeSecondary)
                }
            }
            .frame(width: 54, height: 54)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isCurrent ? MobileStyle.accent : MobileStyle.hairlineDark,
                            lineWidth: isCurrent ? 2 : 0.5)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(photo.name)
        .accessibilityValue(isCurrent ? "当前" : "")
        .task(id: photo.path) {
            guard image == nil else { return }
            let path = photo.thumbnail ?? photo.path
            if let loaded = UIImage(contentsOfFile: path) { image = loaded }
        }
    }
}
