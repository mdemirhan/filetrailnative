// Focus peaking marks the sharp edges of a picture and not the blurred ones
import Foundation
import Testing

@testable import FTFoundation

struct FocusPeakingTests {
    /// A picture `width` by `height` of dark and light stripes `square` pixels wide, its right half blurred by a box
    /// `blur` pixels wide, as a lens out of focus would: RGBA, 4 bytes a pixel.
    private func halfBlurred(width: Int, height: Int, square: Int, blur: Int) -> [UInt8] {
        var light = [Double](repeating: 0, count: width * height)
        for row in 0..<height {
            for column in 0..<width {
                light[row * width + column] = (column / square) % 2 == 0 ? 235 : 20
            }
        }
        var blurred = light
        let half = blur / 2
        for row in 0..<height {
            for column in (width / 2)..<width {
                var sum = 0.0
                var count = 0.0
                for dy in -half...half {
                    for dx in -half...half {
                        let y = min(max(row + dy, 0), height - 1)
                        let x = min(max(column + dx, 0), width - 1)
                        sum += light[y * width + x]
                        count += 1
                    }
                }
                blurred[row * width + column] = sum / count
            }
        }
        var rgba = [UInt8](repeating: 255, count: width * height * 4)
        for index in 0..<(width * height) {
            let value = UInt8(blurred[index].rounded())
            rgba[index * 4] = value
            rgba[index * 4 + 1] = value
            rgba[index * 4 + 2] = value
        }
        return rgba
    }

    private func marks(_ rgba: [UInt8], width: Int, height: Int) -> (count: Int, marks: [UInt32]) {
        var marks = [UInt32](repeating: 7, count: width * height)
        let count = rgba.withUnsafeBytes { source in
            marks.withUnsafeMutableBytes { target in
                FocusPeaking.draw(rgba: source, width: width, height: height, bytesPerRow: width * 4, into: target)
            }
        }
        return (count, marks)
    }

    // The sharp half's edges are marked, the blurred half's not one, and every other pixel is cleared.
    @Test func onlyTheSharpHalfIsMarked() {
        let (width, height) = (160, 80)
        let picture = halfBlurred(width: width, height: height, square: 20, blur: 15)
        let (count, marks) = marks(picture, width: width, height: height)
        var left = 0
        var right = 0
        for row in 0..<height {
            for column in 0..<width where marks[row * width + column] != 0 {
                #expect(marks[row * width + column] == FocusPeaking.mark)
                if column < width / 2 - 2 { left += 1 } else if column >= width / 2 + 2 { right += 1 }
            }
        }
        #expect(left > 200, "\(left)")
        #expect(right == 0, "\(right)")
        #expect(count >= left)
        #expect(!marks.contains(7))
    }

    // A picture of one light, and one too small to have an inside, has nothing marked.
    @Test func aFlatOrTinyPictureHasNothingMarked() {
        let flat = [UInt8](repeating: 128, count: 20 * 20 * 4)
        #expect(marks(flat, width: 20, height: 20).count == 0)
        let tiny = halfBlurred(width: 2, height: 2, square: 1, blur: 1)
        let (count, cleared) = marks(tiny, width: 2, height: 2)
        #expect(count == 0 && cleared.allSatisfy { $0 == 0 })
    }

    // Rows read `bytesPerRow` apart, past what each row's pixels take.
    @Test func rowsAreReadTheirOwnWidthApart() {
        let (width, height) = (40, 20)
        let tight = halfBlurred(width: width, height: height, square: 5, blur: 1)
        #expect(tight.count == width * height * 4)
        var padded = [UInt8](repeating: 0, count: (width * 4 + 16) * height)
        for row in 0..<height {
            for byte in 0..<(width * 4) { padded[row * (width * 4 + 16) + byte] = tight[row * width * 4 + byte] }
        }
        var marks = [UInt32](repeating: 0, count: width * height)
        let count = padded.withUnsafeBytes { source in
            marks.withUnsafeMutableBytes { target in
                FocusPeaking.draw(rgba: source, width: width, height: height, bytesPerRow: width * 4 + 16, into: target)
            }
        }
        #expect(count == self.marks(tight, width: width, height: height).count && count > 0)
    }

    // A picture of a few pixels, its marks held in a `Data` small enough to be kept inline, unaligned: cleared, nothing
    // marked, nothing trapped.
    @Test func aFewPixelsMarksAreWrittenWhereverTheyAre() {
        for (width, height) in [(1, 1), (2, 1), (3, 1), (1, 3)] {
            let rgba = Data(repeating: 200, count: width * height * 4)
            var marks = Data(repeating: 9, count: width * height * 4)
            let count = rgba.withUnsafeBytes { source in
                marks.withUnsafeMutableBytes { target in
                    FocusPeaking.draw(rgba: source, width: width, height: height, bytesPerRow: width * 4, into: target)
                }
            }
            #expect(count == 0 && marks.allSatisfy { $0 == 0 })
        }
    }
}
