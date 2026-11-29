// A picture's histogram, what of it is clipped, and the marks of its blown highlights and blocked shadows
import Foundation
import Testing

@testable import FTFoundation

@Suite struct PictureHistogramTests {
    /// `pixels` as 8-bit RGBA, `width` a row, with `padding` bytes after each row.
    private func rgba(_ pixels: [(UInt8, UInt8, UInt8)], width: Int, padding: Int = 0) -> (Data, Int) {
        let bytesPerRow = width * 4 + padding
        var data = Data(count: bytesPerRow * (pixels.count / width))
        for (index, pixel) in pixels.enumerated() {
            let at = (index / width) * bytesPerRow + (index % width) * 4
            data[at] = pixel.0
            data[at + 1] = pixel.1
            data[at + 2] = pixel.2
            data[at + 3] = 255
        }
        return (data, bytesPerRow)
    }

    @Test func eachChannelIsCountedAtItsLevel() {
        let pixels: [(UInt8, UInt8, UInt8)] = [(10, 20, 30), (10, 200, 30), (0, 0, 0), (255, 128, 1)]
        let (data, bytesPerRow) = rgba(pixels, width: 2, padding: 8)
        let histogram = data.withUnsafeBytes {
            PictureHistogram(rgba: $0, width: 2, height: 2, bytesPerRow: bytesPerRow)
        }
        #expect(histogram.pixels == 4)
        #expect(histogram.red[10] == 2 && histogram.red[0] == 1 && histogram.red[255] == 1)
        #expect(histogram.green[20] == 1 && histogram.green[200] == 1 && histogram.green[128] == 1)
        #expect(histogram.blue[30] == 2 && histogram.blue[1] == 1)
        #expect(histogram.red.reduce(0, +) == 4)
    }

    // Blown where the brightest channel is at the top, blocked where it is at the bottom: a deep blue sky with no red
    // is neither.
    @Test func blownAndBlockedAreTheBrightestChannelAtTheEnds() {
        let pixels: [(UInt8, UInt8, UInt8)] = [
            (255, 255, 255), (255, 20, 20), (0, 0, 0), (1, 1, 0), (0, 30, 200), (128, 128, 128), (2, 1, 1),
            (254, 0, 0),
        ]
        let (data, bytesPerRow) = rgba(pixels, width: 4)
        let histogram = data.withUnsafeBytes {
            PictureHistogram(rgba: $0, width: 4, height: 2, bytesPerRow: bytesPerRow)
        }
        #expect(histogram.blown == 3)
        #expect(histogram.blocked == 2)
        #expect(histogram.blownShare == 3.0 / 8 && histogram.blockedShare == 2.0 / 8)
        #expect(histogram.clippedText == "25% shadows · 38% highlights")
    }

    @Test func theClippedShareIsWrittenAsAPercentage() {
        #expect(PictureHistogram.percent(0) == "0%")
        #expect(PictureHistogram.percent(0.0004) == "<0.1%")
        #expect(PictureHistogram.percent(0.0042) == "0.4%")
        #expect(PictureHistogram.percent(0.123) == "12%")
        #expect(PictureHistogram.percent(1) == "100%")
    }

    // The bars are drawn against the highest level but the two ends, which much black or white would make tower.
    @Test func thePeakLeavesOutTheEnds() {
        var pixels = [(UInt8, UInt8, UInt8)](repeating: (0, 0, 0), count: 90)
        pixels += [(UInt8, UInt8, UInt8)](repeating: (100, 100, 100), count: 10)
        let (data, bytesPerRow) = rgba(pixels, width: 10)
        let histogram = data.withUnsafeBytes {
            PictureHistogram(rgba: $0, width: 10, height: 10, bytesPerRow: bytesPerRow)
        }
        #expect(histogram.drawnPeak == 10)
        let (empty, emptyRow) = rgba([(0, 0, 0)], width: 1)
        #expect(
            empty.withUnsafeBytes { PictureHistogram(rgba: $0, width: 1, height: 1, bytesPerRow: emptyRow) }
                .drawnPeak == 1)
    }

    @Test func aBufferTooSmallCountsNothing() {
        let data = Data(count: 8)
        let histogram = data.withUnsafeBytes { PictureHistogram(rgba: $0, width: 4, height: 4, bytesPerRow: 16) }
        #expect(histogram.pixels == 0 && histogram.blownShare == 0)
    }

    // The marks: red over what is blown, blue over what is blocked, clear elsewhere, pixel for pixel.
    @Test func theMarksAreRedOverBlownAndBlueOverBlocked() {
        let pixels: [(UInt8, UInt8, UInt8)] = [(255, 255, 255), (0, 0, 0), (100, 100, 100), (0, 255, 0)]
        let (data, bytesPerRow) = rgba(pixels, width: 2, padding: 4)
        var marks = Data(count: 16)
        let marked = marks.withUnsafeMutableBytes { target in
            data.withUnsafeBytes {
                ExposureMarks.draw(rgba: $0, width: 2, height: 2, bytesPerRow: bytesPerRow, into: target)
            }
        }
        #expect(marked == 3)
        #expect(Array(marks[0..<4]) == [255, 0, 0, 255])
        #expect(Array(marks[4..<8]) == [0, 0, 255, 255])
        #expect(Array(marks[8..<12]) == [0, 0, 0, 0])
        #expect(Array(marks[12..<16]) == [255, 0, 0, 255])
        var small = Data(count: 4)
        #expect(
            small.withUnsafeMutableBytes { target in
                data.withUnsafeBytes {
                    ExposureMarks.draw(rgba: $0, width: 2, height: 2, bytesPerRow: bytesPerRow, into: target)
                }
            } == 0)
    }
}
