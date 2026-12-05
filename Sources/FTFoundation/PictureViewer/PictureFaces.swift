// The faces Zoom to Next Face and Zoom to Previous Face go to, in their order, and the face of each other picture of
// Compare and among several pictures shown that is the same person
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

    /// The walk's step after `step` more from `from` (nil before it): the first step forward is 0, the first back -1,
    /// so two forward from the start are at 1.
    public static func walk(from: Int?, by step: Int) -> Int {
        guard let from else { return step > 0 ? step - 1 : step }
        return from + step
    }

    /// The place among `count` faces of a walk at `step`, round from the last to the first and back; nil with none.
    public static func index(at step: Int, count: Int) -> Int? {
        guard count > 0 else { return nil }
        return (step % count + count) % count
    }

    /// The face of a picture shown with the guide that ⇧Z's walk at `step` goes to, `faces` the picture's own (the
    /// owner, 2026-12-05): the one in the spot of the guide's `face` (`match`), as a subject in a burst stands in the
    /// same place whether or not each frame's every face was found; else its own face at the walk's step, round its
    /// own faces, so every picture with a face shows one; none for a picture with none, which goes to the guide's spot.
    public static func face(at step: Int, guideFace face: PictureFace?, among faces: [PictureFace]) -> PictureFace? {
        if let face, let same = match(face, among: faces) { return same }
        return index(at: step, count: faces.count).map { faces[$0] }
    }

    /// The face of another picture shown with the guide's that is the same person as `face` (the owner, 2026-12-04,
    /// replacing the face of the same rank, which a face missed in one picture moved on by one for every face after
    /// it): of `faces`, the one whose eyes are nearest `face`'s, by the share of each picture's width and height, and
    /// no further from them across than the wider of the two faces and up or down than the taller. None nearer: the
    /// picture goes to its own face at the walk's step (`face(at:guideFace:among:)`).
    public static func match(_ face: PictureFace, among faces: [PictureFace]) -> PictureFace? {
        var best: (face: PictureFace, distance: CGFloat)?
        for other in faces {
            let reach = CGSize(
                width: max(face.box.width, other.box.width), height: max(face.box.height, other.box.height))
            guard reach.width > 0, reach.height > 0 else { continue }
            let across = (other.target.x - face.target.x) / reach.width
            let down = (other.target.y - face.target.y) / reach.height
            guard abs(across) <= 1, abs(down) <= 1 else { continue }
            let distance = across * across + down * down
            if distance < best?.distance ?? .infinity { best = (other, distance) }
        }
        return best?.face
    }

    /// The middle of what shows, as a share of the picture as it shows turned by `rotation`, to center `face`.
    public static func middle(of face: PictureFace, turned rotation: PictureRotation) -> CGPoint {
        rotation.shown(face.target)
    }
}
