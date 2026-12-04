// How the pictures of Compare and Survey move together, and one moved on its own
import Foundation

/// The places of pictures shown together, zoomed and moved as one: each shows the same part of itself, by the share of
/// its width and height, but for how far a picture was moved on its own (⌥-drag, or a face each is centered on), which
/// it keeps as they move together again, until they are linked again (Z, fit, another picture, ⌥Z).
public struct PictureLinks: Equatable, Sendable {
    /// How far each picture's middle is from where the link alone would put it, as a share of its width and height.
    public private(set) var offsets: [CGPoint]

    public init(count: Int) {
        offsets = Array(repeating: .zero, count: max(0, count))
    }

    /// Pictures each `offsets` from where the link alone would put it (those kept as a picture leaves).
    public init(offsets: [CGPoint]) {
        self.offsets = offsets
    }

    /// Whether one was moved on its own since they were last linked: their offsets differ. The same offset left on
    /// each (the one moved alone taken out of Survey) moves them as linked.
    public var isUnlinked: Bool {
        guard let first = offsets.first else { return false }
        return offsets.contains { $0 != first }
    }

    /// Where picture `index`'s middle goes when picture `moved` shows its middle at `middle`.
    public func middle(of index: Int, whenMoved moved: Int, to middle: CGPoint) -> CGPoint {
        guard offsets.indices.contains(index), offsets.indices.contains(moved) else { return middle }
        let base = CGPoint(x: middle.x - offsets[moved].x, y: middle.y - offsets[moved].y)
        return CGPoint(x: base.x + offsets[index].x, y: base.y + offsets[index].y)
    }

    /// Picture `index` was moved on its own to show its middle at `middle`, while picture `other`, which stayed,
    /// shows its middle at `otherMiddle`: the difference between them is kept from now on.
    public mutating func movedAlone(_ index: Int, to middle: CGPoint, beside other: Int, at otherMiddle: CGPoint) {
        guard offsets.indices.contains(index), offsets.indices.contains(other), index != other else { return }
        offsets[index] = CGPoint(
            x: middle.x - otherMiddle.x + offsets[other].x, y: middle.y - otherMiddle.y + offsets[other].y)
    }

    /// Each picture placed at its own middle, `middles` (a face each is centered on): the differences are kept as
    /// they move together.
    public mutating func placed(_ middles: [CGPoint]) {
        guard middles.count == offsets.count, let first = middles.first else { return }
        offsets = middles.map { CGPoint(x: $0.x - first.x, y: $0.y - first.y) }
    }

    /// Linked again: each shows the same part of itself.
    public mutating func relink() {
        offsets = offsets.map { _ in .zero }
    }

    /// Picture `index` left (taken out of Survey): the others keep theirs.
    public mutating func remove(at index: Int) {
        guard offsets.indices.contains(index) else { return }
        offsets.remove(at: index)
    }
}
