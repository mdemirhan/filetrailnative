// Where the viewer reads ahead, how large it decodes a picture, how it turns one, and the JPEG in a RAW
import Foundation
import Testing

@testable import FTFoundation

@Suite struct PictureGeometryTests {
    // The file after and the one before, the way it was last stepped first, round the folder's end.
    @Test func theNeighboursAreTheFilesOnEitherSide() {
        #expect(PictureNeighbours.around(3, count: 10) == [4, 2])
        #expect(PictureNeighbours.around(3, count: 10, forward: false) == [2, 4])
        #expect(PictureNeighbours.around(0, count: 10) == [1, 9])
        #expect(PictureNeighbours.around(9, count: 10) == [0, 8])
        #expect(PictureNeighbours.around(0, count: 2) == [1])
        #expect(PictureNeighbours.around(0, count: 1).isEmpty)
        #expect(PictureNeighbours.around(5, count: 3).isEmpty)
        // Three ahead in the step's direction and one behind; six and two; round at the ends, none twice.
        #expect(PictureNeighbours.around(3, count: 10, ahead: 3, behind: 1) == [4, 5, 6, 2])
        #expect(PictureNeighbours.around(3, count: 10, forward: false, ahead: 3, behind: 1) == [2, 1, 0, 4])
        #expect(PictureNeighbours.around(8, count: 10, ahead: 6, behind: 2) == [9, 0, 1, 2, 3, 4, 7, 6])
        #expect(PictureNeighbours.around(1, count: 4, ahead: 6, behind: 2) == [2, 3, 0])
    }

    @Test func aRotationTurnsAQuarterAtATime() {
        var rotation = PictureRotation()
        #expect(rotation.quarters == 0 && !rotation.isSideways)
        rotation.turnRight()
        #expect(rotation.quarters == 1 && rotation.isSideways)
        #expect(rotation.turned(CGSize(width: 6000, height: 4000)) == CGSize(width: 4000, height: 6000))
        #expect(abs(rotation.radians + Double.pi / 2) < 1e-9)
        rotation.turnLeft()
        rotation.turnLeft()
        #expect(rotation.quarters == 3)
        for _ in 0..<5 { rotation.turnRight() }
        #expect(rotation.quarters == 0)
        #expect(PictureRotation(quarters: -6).quarters == 2)
        #expect(PictureRotation(quarters: 2).turned(CGSize(width: 3, height: 2)) == CGSize(width: 3, height: 2))
    }

    // A picture is decoded as large as it shows fitted to the screen, never larger than itself.
    @Test func aPictureIsDecodedAtTheSizeItShowsFitted() {
        let screen = CGSize(width: 3456, height: 2234)
        // A 24-megapixel 3:2 picture on a 16:10 screen: its height fits.
        #expect(PictureDecodeSize.longestSide(of: CGSize(width: 6000, height: 4000), room: screen) == 3351)
        // Upright, its height is the longest side.
        #expect(PictureDecodeSize.longestSide(of: CGSize(width: 4000, height: 6000), room: screen) == 2234)
        // A small one stays its size.
        #expect(PictureDecodeSize.longestSide(of: CGSize(width: 800, height: 600), room: screen) == 800)
        #expect(PictureDecodeSize.longestSide(of: CGSize(width: 800, height: 600), room: .zero) == 800)
    }

    /// A JPEG's bytes: its start, an APP1 segment of `inside` (a JPEG inside it), its frame by `frame`'s marker if
    /// given, a start of scan with stuffed bytes and a restart in its data, and its end.
    private func jpeg(payload: Int, inside: [UInt8] = [], frame: UInt8? = nil) -> [UInt8] {
        var bytes: [UInt8] = [0xFF, 0xD8]
        let app1 = [0x45, 0x78, 0x69, 0x66, 0, 0] + inside
        bytes += [0xFF, 0xE1, UInt8((app1.count + 2) >> 8), UInt8((app1.count + 2) & 0xFF)] + app1
        // A frame of one component, 16 by 16, 8 bits.
        if let frame { bytes += [0xFF, frame, 0, 11, 8, 0, 16, 0, 16, 1, 1, 0x11, 0] }
        bytes += [0xFF, 0xDA, 0, 4, 1, 2]
        for index in 0..<payload { bytes += index % 50 == 0 ? [0xFF, 0x00] : index % 77 == 0 ? [0xFF, 0xD3] : [7] }
        return bytes + [0xFF, 0xD9]
    }

    // The largest whole JPEG in a file, walked by its markers: a small one inside another's EXIF is passed over, and
    // stuffed bytes and restarts are told from its end.
    @Test func theLargestJPEGInAFileIsFoundByItsMarkers() throws {
        let thumbnail = jpeg(payload: 300)
        let preview = jpeg(payload: 5000, inside: thumbnail)
        let other = jpeg(payload: 2000)
        let noise: [UInt8] = [0x49, 0x49, 0x2A, 0, 0xFF, 0xD8, 0x00, 0xFF, 0xD8, 0xFF, 0x01, 0x00]
        let file = noise + other + [1, 2, 3] + preview + noise
        let range = try #require(EmbeddedJPEG.largest(in: Data(file)))
        #expect(Array(file[range]) == preview)
        // Every whole one, the largest first: the thumbnail inside the preview too.
        let all = EmbeddedJPEG.candidates(in: Data(file), smallest: 100).map { Array(file[$0]) }
        #expect(all == [preview, other, thumbnail])
        #expect(EmbeddedJPEG.largest(in: Data(noise + other)) == noise.count..<(noise.count + other.count))
        #expect(EmbeddedJPEG.largest(in: Data(noise)) == nil)
        // Cut short, it isn't whole; with no picture data it isn't a picture.
        #expect(EmbeddedJPEG.largest(in: Data(Array(preview.dropLast(2)))) == nil)
        #expect(EmbeddedJPEG.largest(in: Data(thumbnail), smallest: 10_000) == nil)
        let empty: [UInt8] = [0xFF, 0xD8, 0xFF, 0xE0, 0, 4, 0, 0, 0xFF, 0xD9]
        #expect(EmbeddedJPEG.candidates(in: Data(empty), smallest: 1).isEmpty)
    }

    // A RAW's sensor data is often a lossless JPEG, larger than its preview, which ImageIO doesn't decode: the frames
    // a preview is made of (baseline, extended, progressive) are taken, and lossless, hierarchical and arithmetic ones
    // passed over.
    @Test func onlyTheJPEGsAPreviewIsMadeOfAreTaken() throws {
        let preview = jpeg(payload: 3000, frame: 0xC0)
        for refused: UInt8 in [0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF] {
            let sensor = jpeg(payload: 9000, frame: refused)
            let file = sensor + [1, 2, 3] + preview
            let range = try #require(EmbeddedJPEG.largest(in: Data(file)))
            #expect(Array(file[range]) == preview, "\(String(refused, radix: 16)) taken")
        }
        for taken: UInt8 in [0xC0, 0xC1, 0xC2] {
            let other = jpeg(payload: 9000, frame: taken)
            let file = other + [1, 2, 3] + preview
            #expect(
                EmbeddedJPEG.largest(in: Data(file)).map { Array(file[$0]) } == other, "\(String(taken, radix: 16))")
        }
        // A table of Huffman codes (C4) and arithmetic conditioning (CC) are no frames.
        let tables = jpeg(payload: 9000, frame: 0xC4)
        #expect(EmbeddedJPEG.largest(in: Data(tables)) == 0..<tables.count)
    }

    // A point of a picture shown turned, back on the picture upright: a quarter to the right takes the top left to
    // the top right, so the top right shown is the top left upright; four quarters are none.
    @Test func aTurnedPointIsFoundOnThePictureUpright() {
        let point = CGPoint(x: 0.75, y: 0.25)
        #expect(PictureRotation().upright(point) == point)
        #expect(PictureRotation(quarters: 1).upright(CGPoint(x: 1, y: 0)) == CGPoint(x: 0, y: 0))
        #expect(PictureRotation(quarters: 1).upright(point) == CGPoint(x: 0.25, y: 0.25))
        #expect(PictureRotation(quarters: 2).upright(point) == CGPoint(x: 0.25, y: 0.75))
        #expect(PictureRotation(quarters: 3).upright(point) == CGPoint(x: 0.75, y: 0.75))
        #expect(PictureRotation(quarters: -1).upright(point) == PictureRotation(quarters: 3).upright(point))
    }
}
