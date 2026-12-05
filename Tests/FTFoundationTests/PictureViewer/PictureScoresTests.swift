// Scores: sharpness measured where it matters and named, faces matched to the closed eyes Core Image finds, the
// qualities on one scale, and what a place among several says
import CoreGraphics
import Foundation
import Testing

@testable import FTFoundation

struct PictureScoresTests {
    /// A grey picture `size` pixels square with a black square in its middle, its edges blurred over `blur` pixels.
    private func picture(size: Int = 400, blur: Int = 0) throws -> CGImage {
        let context = try #require(
            CGContext(
                data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        let data = try #require(context.data).assumingMemoryBound(to: UInt8.self)
        let low = size / 4
        let high = size * 3 / 4
        for y in 0..<size {
            for x in 0..<size {
                // The distance into the square, from its nearest edge, outside it negative: a ramp `blur` wide.
                let inside = min(x - low, high - x, y - low, high - y)
                let value: Double
                if blur == 0 {
                    value = inside >= 0 ? 0 : 200
                } else {
                    value = 200 * (1 - max(0, min(1, (Double(inside) + Double(blur) / 2) / Double(blur))))
                }
                data[y * context.bytesPerRow + x] = UInt8(value)
            }
        }
        return try #require(context.makeImage())
    }

    // A sharp edge scores high and Sharp; the same edge blurred scores lower, and lower the more it is blurred; a
    // picture of one color has no edge: 0, Blurry.
    @Test func blurLowersTheScore() throws {
        let all = CGRect(x: 0, y: 0, width: 1, height: 1)
        let sharp = PictureSharpness.score(of: try picture(), over: all)
        let soft = PictureSharpness.score(of: try picture(blur: 3), over: all)
        let blurred = PictureSharpness.score(of: try picture(blur: 12), over: all)
        #expect(sharp > soft && soft > blurred)
        #expect(PictureSharpness.word(sharp) == "Sharp")
        #expect(PictureSharpness.score(of: try picture(blur: 400), over: all) < 35)
        // One color, large enough to be measured: no edge.
        let flat = try picture(size: 60)
        #expect(PictureSharpness.score(of: flat, over: CGRect(x: 0, y: 0, width: 0.2, height: 0.2)) == 0)
    }

    // The score rises with the variance toward 100 and is half at `half`; the words' bounds are 60 and 35.
    @Test func theScaleAndItsWords() {
        #expect(PictureSharpness.score(variance: 0) == 0)
        #expect(PictureSharpness.score(variance: PictureSharpness.half) == 50)
        #expect(PictureSharpness.score(variance: 1_000_000) == 100)
        #expect(PictureSharpness.score(variance: 10) < PictureSharpness.score(variance: 20))
        #expect(PictureSharpness.word(60) == "Sharp" && PictureSharpness.word(59) == "Soft")
        #expect(PictureSharpness.word(35) == "Soft" && PictureSharpness.word(34) == "Blurry")
    }

    // Measured across the largest face's eyes; else where the camera focused, all its areas together; else the middle
    // half; never smaller than a tenth of the picture, and inside it.
    private func near(_ one: CGRect, _ other: CGRect) -> Bool {
        [one.minX - other.minX, one.minY - other.minY, one.width - other.width, one.height - other.height]
            .allSatisfy { abs($0) < 0.0001 }
    }

    @Test func theRegionMeasuredIsWhereItMatters() {
        let focus = [CGRect(x: 0.2, y: 0.2, width: 0.1, height: 0.1), CGRect(x: 0.4, y: 0.2, width: 0.1, height: 0.1)]
        #expect(near(PictureSharpness.region(focus: focus, faces: []), CGRect(x: 0.2, y: 0.2, width: 0.3, height: 0.1)))
        // With a face, its eyes come first, wherever the camera focused: a portrait whose focus missed the eyes is
        // measured where it matters.
        let portrait = CGRect(x: 0.6, y: 0.1, width: 0.2, height: 0.3)
        #expect(near(PictureSharpness.region(focus: focus, faces: [portrait]), PictureSharpness.eyes(of: portrait)))
        let small = PictureSharpness.region(focus: [CGRect(x: 0.5, y: 0.5, width: 0.02, height: 0.02)], faces: [])
        #expect(abs(small.width - 0.1) < 0.0001 && abs(small.midX - 0.51) < 0.0001)
        let face = CGRect(x: 0.6, y: 0.1, width: 0.2, height: 0.3)
        let eyes = PictureSharpness.region(focus: [], faces: [CGRect(x: 0, y: 0, width: 0.05, height: 0.05), face])
        #expect(near(eyes, PictureSharpness.eyes(of: face)))
        #expect(eyes.minY > face.minY && eyes.maxY < face.midY + 0.06)
        #expect(PictureSharpness.region(focus: [], faces: []) == CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5))
        let corner = PictureSharpness.region(focus: [CGRect(x: 0.98, y: 0.98, width: 0.02, height: 0.02)], faces: [])
        #expect(corner.maxX <= 1 && corner.maxY <= 1)
        // A face Vision placed wholly past the picture's edge: the middle half, never a null box.
        let off = PictureSharpness.region(focus: [], faces: [CGRect(x: 1.4, y: 1.2, width: 0.2, height: 0.2)])
        #expect(off == CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5))
        var none = 0.0
        [UInt8](repeating: 0, count: 100).withUnsafeBufferPointer { buffer in
            none = PictureSharpness.variance(
                luminance: buffer.baseAddress!, width: 10, height: 10, rowBytes: 10, rect: .null)
        }
        #expect(none == 0)
    }

    // A face is closed where the face Core Image found over it most, sharing enough of it, says an eye is closed; a
    // face no blink matches, or one too far off, is open.
    @Test func closedEyesAreMatchedByPlace() {
        let one = CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.2)
        let two = CGRect(x: 0.6, y: 0.1, width: 0.2, height: 0.2)
        let three = CGRect(x: 0.4, y: 0.6, width: 0.2, height: 0.2)
        let blinks: [(box: CGRect, closed: Bool)] = [
            (CGRect(x: 0.12, y: 0.11, width: 0.19, height: 0.21), true),
            (CGRect(x: 0.6, y: 0.1, width: 0.2, height: 0.2), false),
            // Over the third, but sharing too little of it.
            (CGRect(x: 0.55, y: 0.75, width: 0.2, height: 0.2), true),
        ]
        #expect(FaceEyes.closed(faces: [one, two, three], blinks: blinks) == [true, false, false])
        #expect(FaceEyes.closed(faces: [one], blinks: []) == [false])
        #expect(FaceEyes.closed(faces: [], blinks: blinks).isEmpty)
    }

    // Vision's scores on the same scale of 0 to 100; what a place among several says on its line.
    @Test func theQualitiesAndTheLine() {
        #expect(PictureScores.quality(fromAesthetics: -1) == 0 && PictureScores.quality(fromAesthetics: 1) == 100)
        #expect(PictureScores.quality(fromAesthetics: 0.42) == 71 && PictureScores.quality(fromAesthetics: 3) == 100)
        #expect(PictureScores.quality(fromFaceCapture: 0.734) == 73 && PictureScores.quality(fromFaceCapture: -1) == 0)
        let face = ScoredFace(box: .zero, quality: 70, eyesClosed: false)
        var scores = PictureScores(sharpness: 82, quality: 71, faces: [face, face, face])
        #expect(scores.line == "Sharp 82" && scores.eyesClosed == 0)
        scores.faces[1].eyesClosed = true
        #expect(scores.line == "Sharp 82 · 1 of 3 with eyes closed" && scores.eyesClosed == 1)
        #expect(PictureScores(sharpness: 20, quality: nil, faces: []).line == "Blurry 20")
    }
}
