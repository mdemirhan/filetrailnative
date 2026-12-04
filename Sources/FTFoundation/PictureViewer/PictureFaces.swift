// The faces Zoom to Next Face goes to, in their order, and where each picture of Compare is placed on one
import Foundation

/// A face found in a picture, as a share of the upright picture's width and height from its top left.
public struct PictureFace: Equatable, Sendable {
    /// The face.
    public var box: CGRect
    /// The middle between its eyes, where they were found.
    public var eyes: CGPoint?

    public init(box: CGRect, eyes: CGPoint? = nil) {
        self.box = box
        self.eyes = eyes
    }

    /// Where Zoom to Next Face centers it: on its eyes, or the middle of the face without them.
    public var target: CGPoint { eyes ?? CGPoint(x: box.midX, y: box.midY) }
}

/// The order of a picture's faces and the walk through them.
public enum PictureFaces {
    /// `faces` left to right by their middles; faces one above another, whose middles are nearer across than half the
    /// wider one's width to the leftmost of them, the largest first.
    public static func ordered(_ faces: [PictureFace]) -> [PictureFace] {
        let byMiddle = faces.sorted { ($0.box.midX, $0.box.midY) < ($1.box.midX, $1.box.midY) }
        var columns: [[PictureFace]] = []
        for face in byMiddle {
            if let first = columns.last?.first,
                face.box.midX - first.box.midX < max(face.box.width, first.box.width) / 2
            {
                columns[columns.count - 1].append(face)
            } else {
                columns.append([face])
            }
        }
        return columns.flatMap { column in
            column.sorted { one, other in
                let (big, small) = (one.box.width * one.box.height, other.box.width * other.box.height)
                return big != small ? big > small : one.box.midY < other.box.midY
            }
        }
    }

    /// The rank after `rank` among `count` faces: the first from none, none after the last (the picture fits again).
    public static func next(after rank: Int?, count: Int) -> Int? {
        guard count > 0 else { return nil }
        guard let rank else { return 0 }
        return rank + 1 < count ? rank + 1 : nil
    }

    /// The middle of what shows, as a share of the picture as it shows turned by `rotation`, to center `face`.
    public static func middle(of face: PictureFace, turned rotation: PictureRotation) -> CGPoint {
        rotation.shown(face.target)
    }
}
