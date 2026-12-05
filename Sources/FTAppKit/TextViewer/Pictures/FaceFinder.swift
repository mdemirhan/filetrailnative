// The faces in a picture and their eyes, found by the Vision framework on the Mac
import CoreGraphics
import FTFoundation
import Vision

/// Finds the faces in a picture drawn, with the middle between each one's eyes, on the Mac itself: nothing is sent
/// anywhere. Run off the main thread.
enum FaceFinder {
    /// The faces in `image`, upright as it is drawn, in Zoom to Next Face's order (`PictureFaces.ordered`), as shares of
    /// its width and height from its top left; none where Vision finds none or can't look.
    nonisolated static func faces(in image: CGImage) -> [PictureFace] {
        let request = VNDetectFaceLandmarksRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return []
        }
        let found = (request.results ?? []).map(face)
        return PictureFaces.ordered(found)
    }

    /// A face Vision found, its box and its landmarks given from the picture's bottom left, from its top left.
    private nonisolated static func face(_ observation: VNFaceObservation) -> PictureFace {
        let box = observation.boundingBox
        let upright = CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
        return PictureFace(box: upright, eyes: eyes(of: observation))
    }

    /// The middle between the eyes, from their pupils where found, else from the eyes' outlines.
    private nonisolated static func eyes(of observation: VNFaceObservation) -> CGPoint? {
        guard let landmarks = observation.landmarks else { return nil }
        let pairs = [(landmarks.leftPupil, landmarks.rightPupil), (landmarks.leftEye, landmarks.rightEye)]
        for (left, right) in pairs {
            guard let left = middle(of: left, in: observation.boundingBox),
                let right = middle(of: right, in: observation.boundingBox)
            else { continue }
            return CGPoint(x: (left.x + right.x) / 2, y: 1 - (left.y + right.y) / 2)
        }
        return nil
    }

    /// The middle of a landmark's points, as a share of the picture from its bottom left.
    private nonisolated static func middle(of region: VNFaceLandmarkRegion2D?, in box: CGRect) -> CGPoint? {
        guard let region, region.pointCount > 0 else { return nil }
        let points = region.normalizedPoints
        let sum = points.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
        let count = CGFloat(points.count)
        // The points are shares of the face's box.
        return CGPoint(x: box.minX + sum.x / count * box.width, y: box.minY + sum.y / count * box.height)
    }
}

/// Finds the subjects of a picture drawn, where Vision's attention saliency says the eye goes, for ⇧Z on a picture with
/// no face: on the Mac, nothing sent anywhere. Run off the main thread.
enum SubjectFinder {
    /// The subjects of `image`, upright as it is drawn, the largest first, as shares of its width and height from its
    /// top left; none where Vision finds none or can't look.
    nonisolated static func subjects(in image: CGImage) -> [CGRect] {
        let request = VNGenerateAttentionBasedSaliencyImageRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return []
        }
        let objects = request.results?.first?.salientObjects ?? []
        return
            objects
            .map {
                CGRect(
                    x: $0.boundingBox.minX, y: 1 - $0.boundingBox.maxY, width: $0.boundingBox.width,
                    height: $0.boundingBox.height)
            }
            .filter { $0.width > 0 && $0.height > 0 }
            .sorted { $0.width * $0.height > $1.width * $1.height }
    }
}
