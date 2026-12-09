import Foundation

/// Canvas-space crop gesture. A drag either starts a new rectangle, moves the
/// existing one, or resizes it from a corner. Coordinates are the canvas view's
/// points, the same space `cropViewRect` lives in.
struct CropInteraction {
    enum Corner { case topLeft, topRight, bottomLeft, bottomRight }

    enum Mode {
        case idle
        case create
        case move
        case resize(Corner)
    }

    static let handleRadius: CGFloat = 22
    static let minimumSize: CGFloat = 24
    /// Anything smaller than this after a drag is a tap, not a crop.
    static let minimumCreatedSize: CGFloat = 12

    private(set) var mode: Mode = .idle
    private var startPoint: CGPoint = .zero
    private var startRect: CGRect = .zero
    /// Width ÷ height a drag keeps, or nil for a free crop. The ratio presets
    /// set it; 自由 clears it.
    var aspect: CGFloat? = nil

    var isIdle: Bool {
        if case .idle = mode { return true }
        return false
    }

    static func corner(at point: CGPoint, in rect: CGRect) -> Corner? {
        guard rect.width >= 1, rect.height >= 1 else { return nil }
        let corners: [(Corner, CGPoint)] = [
            (.topLeft, CGPoint(x: rect.minX, y: rect.minY)),
            (.topRight, CGPoint(x: rect.maxX, y: rect.minY)),
            (.bottomLeft, CGPoint(x: rect.minX, y: rect.maxY)),
            (.bottomRight, CGPoint(x: rect.maxX, y: rect.maxY)),
        ]
        return corners.first {
            abs(point.x - $0.1.x) <= handleRadius && abs(point.y - $0.1.y) <= handleRadius
        }?.0
    }

    mutating func begin(at point: CGPoint, rect: CGRect, within bounds: CGRect) {
        startPoint = point
        startRect = rect
        if let corner = Self.corner(at: point, in: rect) {
            mode = .resize(corner)
        } else if rect.width >= 1, rect.height >= 1, rect.contains(point) {
            mode = .move
        } else {
            mode = .create
        }
    }

    mutating func update(to point: CGPoint, within bounds: CGRect) -> CGRect {
        switch mode {
        case .idle:
            return startRect
        case .create:
            return Self.rect(from: startPoint, to: point, within: bounds,
                             aspect: aspect)
        case .move:
            guard startRect.width >= 1, startRect.height >= 1 else { return startRect }
            let dx = point.x - startPoint.x
            let dy = point.y - startPoint.y
            let maxX = max(bounds.minX, bounds.maxX - startRect.width)
            let maxY = max(bounds.minY, bounds.maxY - startRect.height)
            let x = min(max(startRect.minX + dx, bounds.minX), maxX)
            let y = min(max(startRect.minY + dy, bounds.minY), maxY)
            return CGRect(x: x, y: y, width: startRect.width, height: startRect.height)
        case .resize(let corner):
            return Self.resized(startRect, corner: corner, to: point,
                                within: bounds, aspect: aspect)
        }
    }

    mutating func end() {
        mode = .idle
    }

    private static func rect(from a: CGPoint, to b: CGPoint, within bounds: CGRect,
                             aspect: CGFloat?) -> CGRect {
        if let aspect, aspect > 0 {
            let dx = b.x - a.x
            let dy = b.y - a.y
            var width = max(abs(dx), minimumSize)
            var height = width / aspect
            if height < abs(dy) {
                height = max(abs(dy), minimumSize / aspect)
                width = height * aspect
            }
            width = min(width, bounds.width)
            height = width / aspect
            let x = dx >= 0 ? a.x : a.x - width
            let y = dy >= 0 ? a.y : a.y - height
            return clamp(CGRect(x: x, y: y, width: width, height: height), within: bounds)
        }
        let x0 = min(max(min(a.x, b.x), bounds.minX), bounds.maxX)
        let y0 = min(max(min(a.y, b.y), bounds.minY), bounds.maxY)
        let x1 = min(max(max(a.x, b.x), bounds.minX), bounds.maxX)
        let y1 = min(max(max(a.y, b.y), bounds.minY), bounds.maxY)
        return CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    /// The largest rect of `aspect` centered in `bounds` — what a ratio
    /// preset selects before the finger touches the canvas.
    static func fitted(aspect: CGFloat, within bounds: CGRect) -> CGRect {
        guard aspect > 0, bounds.width > 0, bounds.height > 0 else { return .zero }
        var width = bounds.width
        var height = width / aspect
        if height > bounds.height {
            height = bounds.height
            width = height * aspect
        }
        return CGRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2,
                      width: width, height: height)
    }

    private static func clamp(_ rect: CGRect, within bounds: CGRect) -> CGRect {
        var r = rect
        r.size.width = min(r.width, bounds.width)
        r.size.height = min(r.height, bounds.height)
        r.origin.x = min(max(r.minX, bounds.minX), bounds.maxX - r.width)
        r.origin.y = min(max(r.minY, bounds.minY), bounds.maxY - r.height)
        return r
    }

    private static func resized(_ rect: CGRect, corner: Corner, to point: CGPoint,
                                within bounds: CGRect, aspect: CGFloat?) -> CGRect {
        let isLeft = corner == .topLeft || corner == .bottomLeft
        let isTop = corner == .topLeft || corner == .topRight
        let fixedX = isLeft ? rect.maxX : rect.minX
        let fixedY = isTop ? rect.maxY : rect.minY
        if let aspect, aspect > 0 {
            let maxWidth = isLeft ? fixedX - bounds.minX : bounds.maxX - fixedX
            let maxHeight = isTop ? fixedY - bounds.minY : bounds.maxY - fixedY
            var width = max(abs(point.x - fixedX), abs(point.y - fixedY) * aspect)
            width = min(width, maxWidth)
            width = min(width, maxHeight * aspect)
            width = max(width, minimumSize * max(1, aspect))
            let height = width / aspect
            let x = isLeft ? fixedX - width : fixedX
            let y = isTop ? fixedY - height : fixedY
            return clamp(CGRect(x: x, y: y, width: width, height: height), within: bounds)
        }
        var x = min(max(point.x, bounds.minX), bounds.maxX)
        var y = min(max(point.y, bounds.minY), bounds.maxY)
        if isLeft {
            x = min(x, fixedX - minimumSize)
        } else {
            x = max(x, fixedX + minimumSize)
        }
        if isTop {
            y = min(y, fixedY - minimumSize)
        } else {
            y = max(y, fixedY + minimumSize)
        }
        x = min(max(x, bounds.minX), bounds.maxX)
        y = min(max(y, bounds.minY), bounds.maxY)
        let minX = min(x, fixedX)
        let minY = min(y, fixedY)
        return CGRect(x: minX, y: minY,
                      width: abs(x - fixedX), height: abs(y - fixedY))
    }
}
