// Where the viewer reads ahead, how large it decodes a picture, and how it turns one
import Foundation

/// The files the viewer makes ready ahead of a step: the one after and the one before the file shown, the way it was
/// last stepped first, going round the folder's end as Next and Previous File do.
public enum PictureNeighbours {
    /// The places among `count` files to make ready around `index`, nearest first; `forward`: the last step went to
    /// the next file. None of them is `index`, and none comes twice.
    public static func around(_ index: Int, count: Int, forward: Bool = true) -> [Int] {
        guard count > 1, (0..<count).contains(index) else { return [] }
        let next = (index + 1) % count
        let previous = (index - 1 + count) % count
        let order = forward ? [next, previous] : [previous, next]
        var seen = Set<Int>()
        return order.filter { $0 != index && seen.insert($0).inserted }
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
