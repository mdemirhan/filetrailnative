// Select Area's area on a picture: drawn, moved and resized in the picture's pixels, its handles and its size
import CoreGraphics
import Foundation

/// A grip of the area Select Area draws: a corner or the middle of an edge, as the area shows on screen.
public enum PictureAreaHandle: CaseIterable, Sendable, Equatable {
    case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left

    /// Whether it moves the left or the right edge, the top or the bottom one; nil where it moves neither of the two.
    var movesLeft: Bool? {
        [.topLeft, .left, .bottomLeft].contains(self)
            ? true : [.topRight, .right, .bottomRight].contains(self) ? false : nil
    }
    var movesTop: Bool? {
        [.topLeft, .top, .topRight].contains(self)
            ? true : [.bottomLeft, .bottom, .bottomRight].contains(self) ? false : nil
    }

    /// Whether it is a corner, which moves two edges.
    public var isCorner: Bool { movesLeft != nil && movesTop != nil }

    /// The grip at the other side, as one dragged past the edge across from it becomes.
    func flipped(horizontally: Bool, vertically: Bool) -> PictureAreaHandle {
        let left = movesLeft.map { horizontally ? !$0 : $0 }
        let top = movesTop.map { vertically ? !$0 : $0 }
        switch (left, top) {
        case (true?, true?): return .topLeft
        case (nil, true?): return .top
        case (false?, true?): return .topRight
        case (false?, nil): return .right
        case (false?, false?): return .bottomRight
        case (nil, false?): return .bottom
        case (true?, false?): return .bottomLeft
        default: return .left
        }
    }

    /// Where it is on `rect`, a box from its top left.
    public func point(on rect: CGRect) -> CGPoint {
        let x = movesLeft.map { $0 ? rect.minX : rect.maxX } ?? rect.midX
        let y = movesTop.map { $0 ? rect.minY : rect.maxY } ?? rect.midY
        return CGPoint(x: x, y: y)
    }
}

/// The area Select Area draws, in the pixels of the picture as it shows (turned as it is turned, from its top left):
/// whole pixels, inside the picture, at least one each way. Pure arithmetic, so it is tested without a window.
public enum PictureAreaGeometry {
    /// The area a drag from `start` to `end` draws on a picture `size` pixels: the box between them, out to whole
    /// pixels, inside the picture; nil where it holds less than a pixel each way inside it.
    public static func drawn(from start: CGPoint, to end: CGPoint, in size: CGSize) -> CGRect? {
        guard size.width >= 1, size.height >= 1 else { return nil }
        let minX = clamp(min(start.x, end.x), 0, size.width).rounded(.down)
        let minY = clamp(min(start.y, end.y), 0, size.height).rounded(.down)
        let maxX = clamp(max(start.x, end.x), 0, size.width).rounded(.up)
        let maxY = clamp(max(start.y, end.y), 0, size.height).rounded(.up)
        guard maxX - minX >= 1, maxY - minY >= 1 else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// `rect` moved by `delta` pixels, whole ones, held inside a picture `size` pixels at its edges.
    public static func moved(_ rect: CGRect, by delta: CGSize, in size: CGSize) -> CGRect {
        let x = clamp((rect.minX + delta.width).rounded(), 0, max(0, size.width - rect.width))
        let y = clamp((rect.minY + delta.height).rounded(), 0, max(0, size.height - rect.height))
        return CGRect(x: x, y: y, width: rect.width, height: rect.height)
    }

    /// `rect` with the edges `handle` moves taken to `point`, inside a picture `size` pixels; dragged past the edge across
    /// from it, the area turns over and the handle with it, as a selection does in any picture editor. At least a pixel
    /// each way is kept.
    public static func resized(
        _ rect: CGRect, by handle: PictureAreaHandle, to point: CGPoint, in size: CGSize
    ) -> (rect: CGRect, handle: PictureAreaHandle) {
        var minX = rect.minX
        var maxX = rect.maxX
        var minY = rect.minY
        var maxY = rect.maxY
        let x = clamp(point.x, 0, size.width).rounded()
        let y = clamp(point.y, 0, size.height).rounded()
        var flipsX = false
        var flipsY = false
        if let left = handle.movesLeft {
            if left {
                if x >= maxX { (minX, maxX, flipsX) = (maxX, max(x, maxX + 1), true) } else { minX = x }
            } else {
                if x <= minX { (maxX, minX, flipsX) = (minX, min(x, minX - 1), true) } else { maxX = x }
            }
        }
        if let top = handle.movesTop {
            if top {
                if y >= maxY { (minY, maxY, flipsY) = (maxY, max(y, maxY + 1), true) } else { minY = y }
            } else {
                if y <= minY { (maxY, minY, flipsY) = (minY, min(y, minY - 1), true) } else { maxY = y }
            }
        }
        // Kept inside the picture with a pixel each way, whichever edge reached its side.
        minX = clamp(minX, 0, max(0, size.width - 1))
        minY = clamp(minY, 0, max(0, size.height - 1))
        maxX = clamp(maxX, minX + 1, max(minX + 1, size.width))
        maxY = clamp(maxY, minY + 1, max(minY + 1, size.height))
        return (
            CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY),
            handle.flipped(horizontally: flipsX, vertically: flipsY)
        )
    }

    /// The handles drawn on an area `rect` points on screen: the corners always, the middles of the edges only where the
    /// area is long enough for them to stand apart from the corners.
    public static func handles(on rect: CGRect, minimumSide: CGFloat = 32) -> [PictureAreaHandle] {
        PictureAreaHandle.allCases.filter { handle in
            if handle.isCorner { return true }
            return handle.movesLeft == nil ? rect.width >= minimumSide : rect.height >= minimumSide
        }
    }

    /// The handle under `point` on an area `rect` points on screen, within `reach` points of it, the corners first and
    /// then the nearest; nil where none is that near.
    public static func handle(at point: CGPoint, on rect: CGRect, reach: CGFloat = 6) -> PictureAreaHandle? {
        let near = handles(on: rect).map { ($0, hypot($0.point(on: rect).x - point.x, $0.point(on: rect).y - point.y)) }
            .filter { $0.1 <= reach }
        return near.first { $0.0.isCorner }?.0 ?? near.min { $0.1 < $1.1 }?.0
    }

    /// Where the size's label goes, a box `label` points, beside an area `rect` points on screen in a view `bounds`
    /// (both from the top left): `gap` points out from the corner being dragged (`corner`), below and right of the
    /// bottom right corner at rest, as the pointer leads it; held inside `bounds` by `margin`, and put inside the area
    /// where outside it would be cut off.
    public static func labelOrigin(
        label: CGSize, area rect: CGRect, corner: PictureAreaHandle?, in bounds: CGRect, gap: CGFloat = 6,
        margin: CGFloat = 4
    ) -> CGPoint {
        let at = corner ?? .bottomRight
        let right = at.movesLeft.map { !$0 } ?? true
        let below = at.movesTop.map { !$0 } ?? true
        let anchor = at.point(on: rect)
        var x = right ? anchor.x + gap : anchor.x - gap - label.width
        var y = below ? anchor.y + gap : anchor.y - gap - label.height
        // Cut off outside the view: inside the area, along the same corner, where it goes in.
        if x < bounds.minX + margin || x + label.width > bounds.maxX - margin {
            x = right ? anchor.x - gap - label.width : anchor.x + gap
        }
        if y < bounds.minY + margin || y + label.height > bounds.maxY - margin {
            y = below ? anchor.y - gap - label.height : anchor.y + gap
        }
        x = clamp(x, bounds.minX + margin, max(bounds.minX + margin, bounds.maxX - margin - label.width))
        y = clamp(y, bounds.minY + margin, max(bounds.minY + margin, bounds.maxY - margin - label.height))
        return CGPoint(x: x, y: y)
    }

    /// `rect`, a box of a picture upright (as its EXIF `orientation`, 1 to 8, shows it, from its top left), in the
    /// pixels the file stores, `stored` wide and high, from their top left: where to cut the stored picture before it
    /// is turned upright. Any other orientation is taken as 1.
    public static func storedRect(ofUpright rect: CGRect, stored: CGSize, orientation: Int) -> CGRect {
        let (w, h) = (stored.width, stored.height)
        func inStored(_ point: CGPoint) -> CGPoint {
            let (x, y) = (point.x, point.y)
            switch orientation {
            case 2: return CGPoint(x: w - x, y: y)
            case 3: return CGPoint(x: w - x, y: h - y)
            case 4: return CGPoint(x: x, y: h - y)
            case 5: return CGPoint(x: y, y: x)
            case 6: return CGPoint(x: y, y: h - x)
            case 7: return CGPoint(x: w - y, y: h - x)
            case 8: return CGPoint(x: w - y, y: x)
            default: return point
            }
        }
        let one = inStored(CGPoint(x: rect.minX, y: rect.minY))
        let other = inStored(CGPoint(x: rect.maxX, y: rect.maxY))
        return CGRect(
            x: min(one.x, other.x), y: min(one.y, other.y), width: abs(one.x - other.x), height: abs(one.y - other.y))
    }

    /// The size an area says, its width and height in pixels: "3,104 × 2,071".
    public static func sizeText(_ size: CGSize) -> String {
        "\(FormatLocale.count(Int(size.width.rounded()))) × \(FormatLocale.count(Int(size.height.rounded())))"
    }

    private static func clamp(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
        min(max(value, low), high)
    }
}
