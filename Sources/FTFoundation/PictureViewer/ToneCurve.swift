// A tone curve through points, and the tables a picture's tones are mapped through
import Foundation

/// A curve through points from 0 to 1, as Lightroom's and Capture One's point curves are: smooth between its points and
/// never turning back, so a tone brighter than another stays brighter (Fritsch and Carlson's monotone cubic). Flat
/// beyond its first and last points.
public struct ToneCurve: Equatable, Sendable {
    public struct Point: Equatable, Sendable {
        public var x: Double
        public var y: Double

        public init(_ x: Double, _ y: Double) {
            self.x = x
            self.y = y
        }
    }

    /// The points, by x, each x once, every value within 0...1.
    public let points: [Point]
    /// The slope at each point, worked out once.
    private let tangents: [Double]

    /// The straight line from black to white: no change.
    public static let identity = ToneCurve(points: [Point(0, 0), Point(1, 1)])

    /// Points closer than this along x are one, as no curve tool sets two so close: the first by x is kept.
    static let closest = 1e-6

    /// The curve through `points`, each brought into 0...1 and sorted; of two at one x the later given is kept, and of
    /// two closer than `closest` the first by x. Fewer than two points is no curve: the identity.
    public init(points: [Point]) {
        var sorted: [Point] = []
        let clamped = points.filter { $0.x.isFinite && $0.y.isFinite }.map {
            Point(min(max($0.x, 0), 1), min(max($0.y, 0), 1))
        }
        // Sorted by x, the later given of two at one x first, so it is the one kept.
        let byX = clamped.enumerated().sorted { a, b in
            a.element.x != b.element.x ? a.element.x < b.element.x : a.offset > b.offset
        }
        for point in byX.map(\.element) {
            if let last = sorted.last, point.x - last.x < Self.closest { continue }
            sorted.append(point)
        }
        let points = sorted.count >= 2 ? sorted : [Point(0, 0), Point(1, 1)]
        self.points = points
        tangents = Self.tangents(of: points)
    }

    /// Whether it changes nothing: every point on the straight line from black to white, which it then is.
    public var isIdentity: Bool {
        points.allSatisfy { abs($0.x - $0.y) < 1e-6 } && points.first?.x == 0 && points.last?.x == 1
    }

    /// The curve's value at `x`.
    public func value(at x: Double) -> Double {
        let count = points.count
        if x <= points[0].x { return points[0].y }
        if x >= points[count - 1].x { return points[count - 1].y }
        var index = 0
        while index < count - 2, x > points[index + 1].x { index += 1 }
        let (p0, p1) = (points[index], points[index + 1])
        let h = p1.x - p0.x
        let t = (x - p0.x) / h
        let (m0, m1) = (tangents[index], tangents[index + 1])
        let t2 = t * t
        let t3 = t2 * t
        let value =
            (2 * t3 - 3 * t2 + 1) * p0.y + (t3 - 2 * t2 + t) * h * m0 + (-2 * t3 + 3 * t2) * p1.y
            + (t3 - t2) * h * m1
        return min(max(value, 0), 1)
    }

    /// The slope at each of `points`, kept from overshooting so the curve never turns back between two points.
    private static func tangents(of points: [Point]) -> [Double] {
        let count = points.count
        var secants = [Double](repeating: 0, count: count - 1)
        for index in 0..<(count - 1) {
            secants[index] = (points[index + 1].y - points[index].y) / (points[index + 1].x - points[index].x)
        }
        var slopes = [Double](repeating: 0, count: count)
        slopes[0] = secants[0]
        slopes[count - 1] = secants[count - 2]
        if count > 2 {
            for index in 1..<(count - 1) {
                let (before, after) = (secants[index - 1], secants[index])
                slopes[index] = before * after <= 0 ? 0 : (before + after) / 2
            }
        }
        for index in 0..<(count - 1) where secants[index] == 0 {
            slopes[index] = 0
            slopes[index + 1] = 0
        }
        // A slope that isn't a number (points too close for the division) is flat.
        for index in slopes.indices where !slopes[index].isFinite { slopes[index] = 0 }
        for index in 0..<(count - 1) where secants[index] != 0 && secants[index].isFinite {
            let a = slopes[index] / secants[index]
            let b = slopes[index + 1] / secants[index]
            let length = a * a + b * b
            if length > 9 {
                let scale = 3 / length.squareRoot()
                slopes[index] = scale * a * secants[index]
                slopes[index + 1] = scale * b * secants[index]
            }
        }
        // And none left that isn't one, however steep the points were.
        for index in slopes.indices where !slopes[index].isFinite { slopes[index] = 0 }
        return slopes
    }

    /// Two curves are the same where their points are: the slopes are worked out from them.
    public static func == (lhs: ToneCurve, rhs: ToneCurve) -> Bool { lhs.points == rhs.points }
}
