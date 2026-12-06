// Where the viewer reads ahead, how large it decodes a picture, and how it turns one
import Foundation

/// The files the viewer makes ready ahead of a step: the one after and the one before the file shown, the way it was
/// last stepped first, going round the folder's end as Next and Previous Item do.
public enum PictureNeighbours {
    /// The places among `count` files to make ready around `index`: `ahead` of it in the direction the last step went
    /// (`forward`: to the next file), nearest first, then `behind` it, nearest first, going round at the ends. None of
    /// them is `index`, and none comes twice.
    public static func around(
        _ index: Int, count: Int, forward: Bool = true, ahead: Int = 1, behind: Int = 1
    ) -> [Int] {
        guard count > 1, (0..<count).contains(index) else { return [] }
        let way = forward ? 1 : -1
        let steps = (0..<max(0, ahead)).map { ($0 + 1) * way } + (0..<max(0, behind)).map { -($0 + 1) * way }
        var seen = Set<Int>()
        return steps.map { ((index + $0) % count + count) % count }.filter { $0 != index && seen.insert($0).inserted }
    }
}

/// How the viewer turns a picture on screen, a quarter at a time; nothing is written to the file.
public struct PictureRotation: Equatable, Sendable, Hashable {
    /// Quarter turns to the right, from 0 to 3.
    public private(set) var quarters: Int

    public init(quarters: Int = 0) {
        self.quarters = ((quarters % 4) + 4) % 4
    }

    public mutating func turnRight() { self = PictureRotation(quarters: quarters + 1) }
    public mutating func turnLeft() { self = PictureRotation(quarters: quarters - 1) }

    /// Whether it lies on its side: its width and height trade places on screen.
    public var isSideways: Bool { quarters % 2 == 1 }

    /// The size a picture of `size` takes on screen turned so.
    public func turned(_ size: CGSize) -> CGSize {
        isSideways ? CGSize(width: size.height, height: size.width) : size
    }

    /// A point of the picture as it shows turned so, a share of its width and height from its top left, on the picture
    /// upright: where the same point of the scene is on a picture shown upright.
    public func upright(_ share: CGPoint) -> CGPoint {
        var point = share
        // A quarter turn to the right takes (x, y) of the upright picture to (1 - y, x): each is undone in turn.
        for _ in 0..<quarters { point = CGPoint(x: point.y, y: 1 - point.x) }
        return point
    }

    /// A point of the picture upright, a share of its width and height from its top left, on the picture as it shows
    /// turned so: the inverse of `upright`.
    public func shown(_ share: CGPoint) -> CGPoint {
        var point = share
        for _ in 0..<quarters { point = CGPoint(x: 1 - point.y, y: point.x) }
        return point
    }

    /// The angle to turn it by, in radians, counter-clockwise as Core Animation turns a layer.
    public var radians: Double { -Double(quarters) * Double.pi / 2 }
}

/// The size the viewer decodes a picture at to show it whole: as large as it shows fitted in `room` (the screen, in
/// pixels), never larger than the picture itself, so a picture taller than the screen's shape is decoded no wider
/// than it is shown. Zoomed past that, the part shown is made at its own pixels instead.
public enum PictureDecodeSize {
    /// The longest side, in pixels, to decode a picture of `size` pixels at for `room`.
    public static func longestSide(of size: CGSize, room: CGSize) -> Int {
        guard size.width > 0, size.height > 0, room.width > 0, room.height > 0 else {
            return Int(max(size.width, size.height, 1))
        }
        let scale = min(1, min(room.width / size.width, room.height / size.height))
        return max(1, Int((max(size.width, size.height) * scale).rounded()))
    }
}

/// Places on screen for a pointer: a box with a hole in it, as the boxes that cover the rest.
public enum PointerRects {
    /// `rect` without `hole`, as up to four boxes: the band above the hole, the one below, and the two beside it
    /// between them; `rect` whole where the hole misses it, nothing where it covers it.
    public static func rects(_ rect: CGRect, without hole: CGRect?) -> [CGRect] {
        guard let hole, !rect.isEmpty else { return rect.isEmpty ? [] : [rect] }
        let cut = rect.intersection(hole)
        guard !cut.isNull, !cut.isEmpty else { return [rect] }
        let bands = [
            CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: cut.minY - rect.minY),
            CGRect(x: rect.minX, y: cut.maxY, width: rect.width, height: rect.maxY - cut.maxY),
            CGRect(x: rect.minX, y: cut.minY, width: cut.minX - rect.minX, height: cut.height),
            CGRect(x: cut.maxX, y: cut.minY, width: rect.maxX - cut.maxX, height: cut.height),
        ]
        return bands.filter { $0.width > 0 && $0.height > 0 }
    }
}
