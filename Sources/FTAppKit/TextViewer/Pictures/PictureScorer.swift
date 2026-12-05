// Scores, worked out on the Mac for a picture shown: its faces and their quality by Vision, closed eyes by Core
// Image's face detector, the picture's quality by Vision, and its sharpness where it matters
import AppKit
import CoreImage
import FTFoundation
import ImageIO
import Vision

/// Works out a picture's scores (`PictureScores`) from a copy of it `PictureScores.scoredSide` pixels on its longest
/// side, upright as it is drawn: nothing is sent anywhere. Run off the main thread.
enum PictureScorer {
    /// The scores of `image`, sharpness measured around `focus` (the areas the camera focused on) where there are any.
    nonisolated static func scores(of image: CGImage, focus: [FocusArea]) -> PictureScores {
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        let faces = VNDetectFaceRectanglesRequest()
        let aesthetics = VNCalculateImageAestheticsScoresRequest()
        try? handler.perform([faces, aesthetics])
        let found = faces.results ?? []
        var qualities: [Int?] = Array(repeating: nil, count: found.count)
        if !found.isEmpty {
            let quality = VNDetectFaceCaptureQualityRequest()
            quality.inputFaceObservations = found
            try? handler.perform([quality])
            // Vision gives them back in the order they were given.
            for (index, face) in (quality.results ?? []).enumerated() where index < qualities.count {
                qualities[index] = face.faceCaptureQuality.map(PictureScores.quality(fromFaceCapture:))
            }
        }
        // As a share of the picture upright from its top left; Vision's run up from its foot.
        let boxes = found.map { face in
            let box = face.boundingBox
            return CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
        }
        // Core Image looks for closed eyes only where Vision found a face: a landscape costs it nothing.
        let closed = boxes.isEmpty ? [] : FaceEyes.closed(faces: boxes, blinks: blinks(in: image))
        let scored = boxes.indices.map { ScoredFace(box: boxes[$0], quality: qualities[$0], eyesClosed: closed[$0]) }
            .sorted { ($0.box.midX, $0.box.midY) < ($1.box.midX, $1.box.midY) }
        let region = PictureSharpness.region(focus: focus.map(\.box), faces: boxes)
        return PictureScores(
            sharpness: PictureSharpness.score(of: image, over: region),
            quality: aesthetics.results?.first.map { PictureScores.quality(fromAesthetics: $0.overallScore) },
            faces: scored)
    }

    /// The faces Core Image's detector finds in `image`, as shares of it upright, each with whether an eye is closed.
    private nonisolated static func blinks(in image: CGImage) -> [(box: CGRect, closed: Bool)] {
        guard
            let detector = CIDetector(
                ofType: CIDetectorTypeFace, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
        else { return [] }
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        return detector.features(in: CIImage(cgImage: image), options: [CIDetectorEyeBlink: true])
            .compactMap { $0 as? CIFaceFeature }
            .map { face in
                let box = face.bounds
                let share = CGRect(
                    x: box.minX / width, y: 1 - box.maxY / height, width: box.width / width,
                    height: box.height / height)
                return (share, face.leftEyeClosed || face.rightEyeClosed)
            }
    }
}

/// At most four pictures scored at a time, whichever viewers ask: eleven shown together are scored four by four, and
/// a picture asked for after them waits its turn rather than slowing them all.
actor ScoringLimit {
    static let shared = ScoringLimit(4)

    private let limit: Int
    private var running = 0
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(_ limit: Int) {
        self.limit = limit
    }

    /// Runs `work` once a turn is free.
    func run<T: Sendable>(_ work: @Sendable () async -> T) async -> T {
        if running < limit {
            running += 1
        } else {
            // A turn given up is handed to the first waiting, its count kept.
            await withCheckedContinuation { waiting.append($0) }
        }
        defer {
            if waiting.isEmpty {
                running -= 1
            } else {
                waiting.removeFirst().resume()
            }
        }
        return await work()
    }
}
