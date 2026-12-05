// Scores: how sharp a picture is where it matters, its faces with their eyes open or closed, and its quality as
// Vision rates it, worked out for the pictures the viewer shows
import CoreGraphics
import Foundation

/// A face scored: where it is, as a share of the picture upright from its top left, how well it was caught (Vision's
/// face capture quality, 0 to 100), and whether an eye is closed.
public struct ScoredFace: Equatable, Sendable {
    public var box: CGRect
    public var quality: Int?
    public var eyesClosed: Bool

    public init(box: CGRect, quality: Int?, eyesClosed: Bool) {
        self.box = box
        self.quality = quality
        self.eyesClosed = eyesClosed
    }
}

/// What Scores says of a picture.
public struct PictureScores: Equatable, Sendable {
    /// How sharp it is where it matters (`PictureSharpness`), 0 to 100.
    public var sharpness: Int
    /// Vision's rating of the picture as a photograph, 0 to 100; nil where Vision gave none.
    public var quality: Int?
    /// Its faces, left to right.
    public var faces: [ScoredFace]

    public init(sharpness: Int, quality: Int?, faces: [ScoredFace]) {
        self.sharpness = sharpness
        self.quality = quality
        self.faces = faces
    }

    /// How many faces have an eye closed.
    public var eyesClosed: Int { faces.filter(\.eyesClosed).count }

    /// The word for its sharpness: Sharp, Soft or Blurry.
    public var sharpnessWord: String { PictureSharpness.word(sharpness) }

    /// What a place among several says of it on one line: "Sharp 82 · 1 of 3 with eyes closed".
    public var line: String {
        var parts = ["\(sharpnessWord) \(sharpness)"]
        if eyesClosed > 0 { parts.append("\(eyesClosed) of \(faces.count) with eyes closed") }
        return parts.joined(separator: " · ")
    }

    /// Vision's aesthetics score, from −1 to 1, as 0 to 100.
    public static func quality(fromAesthetics score: Float) -> Int {
        Int((max(-1, min(1, score)) + 1) * 50 + 0.5)
    }

    /// Vision's face capture quality, from 0 to 1, as 0 to 100.
    public static func quality(fromFaceCapture score: Float) -> Int {
        Int(max(0, min(1, score)) * 100 + 0.5)
    }

    /// The longest side, in pixels, a picture is scored at, whatever size it is shown at: the same picture scores
    /// the same shown alone or among eleven.
    public static let scoredSide = 1536

    /// How many points one picture must be sharper than another, both shown in Compare, to be called the sharper.
    public static let sharperBy = 8
}

/// Which faces have an eye closed: Vision finds the faces, and Core Image's face detector, which says of each face it
/// finds whether each eye is closed, is matched to them by where its faces are. The shape of the eye outlines Vision
/// gives was tried first and left: a smile's squint measured as a closed eye does, and small faces' outlines were
/// noise.
public enum FaceEyes {
    /// How much two boxes must share, as a share of the area the two cover together, for a face of one detector to be
    /// the other's.
    public static let sameFace: CGFloat = 0.3

    /// For each of `faces`, whether the face of `blinks` over it most, sharing at least `sameFace`, has an eye
    /// closed; false for a face no blink matches.
    public static func closed(faces: [CGRect], blinks: [(box: CGRect, closed: Bool)]) -> [Bool] {
        faces.map { face in
            let best = blinks.map { ($0.closed, overlap(face, $0.box)) }.max { $0.1 < $1.1 }
            guard let best, best.1 >= sameFace else { return false }
            return best.0
        }
    }

    /// The area two boxes share, as a share of the area both cover.
    static func overlap(_ one: CGRect, _ other: CGRect) -> CGFloat {
        let shared = one.intersection(other)
        guard !shared.isNull, shared.width > 0, shared.height > 0 else { return 0 }
        let area = shared.width * shared.height
        return area / (one.width * one.height + other.width * other.height - area)
    }
}

/// How sharp a picture is: the variance of the Laplacian of its luminance over the part that matters, as many
/// culling tools measure focus, scaled to 0 to 100.
public enum PictureSharpness {
    /// The variance at which a picture scores half: tuned on sharp and blurred portraits and landscapes scored at
    /// `PictureScores.scoredSide`.
    public static let half: Double = 60

    /// A score from 0 to 100 for a variance: 50 at `half`, rising toward 100 as the edges get crisper.
    public static func score(variance: Double) -> Int {
        guard variance > 0 else { return 0 }
        return Int((100 * variance / (variance + half)).rounded())
    }

    /// Where a face's eyes are, as faces are drawn upright: a band across its upper middle, most of its width and a
    /// third of its height.
    public static func eyes(of face: CGRect) -> CGRect {
        CGRect(
            x: face.minX + face.width * 0.1, y: face.minY + face.height * 0.2, width: face.width * 0.8,
            height: face.height * 0.35)
    }

    /// Sharp from 60, Soft from 35, Blurry below.
    public static func word(_ score: Int) -> String {
        score >= 60 ? "Sharp" : score >= 35 ? "Soft" : "Blurry"
    }

    /// The part of a picture its sharpness is measured over, as a share of it upright: across the eyes of the largest
    /// face (`eyes(of:)`: a face's smooth skin has few edges, sharp or not), else around where the camera focused,
    /// else the middle half (the owner's plan, 2026-12-05: a portrait whose focus missed the eyes reads soft, though
    /// the place the camera locked on is crisp); never smaller than a tenth of the picture's side, so a small focus
    /// point still has edges to measure.
    public static func region(focus: [CGRect], faces: [CGRect]) -> CGRect {
        let chosen: CGRect
        if let face = faces.max(by: { $0.width * $0.height < $1.width * $1.height }) {
            chosen = eyes(of: face)
        } else if let first = focus.first {
            chosen = focus.dropFirst().reduce(first) { $0.union($1) }
        } else {
            return CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)
        }
        let side: CGFloat = 0.1
        let grown = chosen.insetBy(dx: min(0, (chosen.width - side) / 2), dy: min(0, (chosen.height - side) / 2))
        let inside = grown.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        // A box wholly off the picture (a face Vision placed past its edge) leaves the middle half.
        guard !inside.isNull, inside.width > 0, inside.height > 0 else {
            return CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)
        }
        return inside
    }

    /// The variance of the Laplacian of `luminance`, `width` by `height` bytes a row apart by `rowBytes`, over
    /// `rect` (in its pixels, from its top left): the edges' strength, which blur lowers.
    public static func variance(
        luminance: UnsafePointer<UInt8>, width: Int, height: Int, rowBytes: Int, rect: CGRect
    ) -> Double {
        guard !rect.isNull, !rect.isInfinite, rect.minX.isFinite, rect.minY.isFinite, rect.maxX.isFinite,
            rect.maxY.isFinite
        else { return 0 }
        let left = max(1, Int(rect.minX))
        let right = min(width - 1, Int(rect.maxX))
        let top = max(1, Int(rect.minY))
        let bottom = min(height - 1, Int(rect.maxY))
        guard right > left, bottom > top else { return 0 }
        var sum = 0.0
        var squares = 0.0
        var count = 0.0
        for y in top..<bottom {
            let row = luminance + y * rowBytes
            let above = row - rowBytes
            let below = row + rowBytes
            for x in left..<right {
                let value = Int(row[x - 1]) + Int(row[x + 1]) + Int(above[x]) + Int(below[x]) - 4 * Int(row[x])
                let laplacian = Double(value)
                sum += laplacian
                squares += laplacian * laplacian
                count += 1
            }
        }
        let mean = sum / count
        return squares / count - mean * mean
    }

    /// The score of `image` over `share` of it: drawn to luminance, the Laplacian's variance over that part.
    public static func score(of image: CGImage, over share: CGRect) -> Int {
        let width = image.width
        let height = image.height
        guard width > 2, height > 2,
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
            let data = context.data
        else { return 0 }
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let rect = CGRect(
            x: share.minX * CGFloat(width), y: share.minY * CGFloat(height), width: share.width * CGFloat(width),
            height: share.height * CGFloat(height))
        let luminance = UnsafePointer(data.assumingMemoryBound(to: UInt8.self))
        return score(
            variance: variance(
                luminance: luminance, width: width, height: height, rowBytes: context.bytesPerRow, rect: rect))
    }
}
