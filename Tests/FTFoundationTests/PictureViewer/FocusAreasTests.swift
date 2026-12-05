// Where the camera focused: EXIF's subject area, Sony's focus location and Canon's AF areas, read from bytes made here,
// turned upright, and nothing read from a file that lies
import Foundation
import Testing

@testable import FTFoundation

struct FocusAreasTests {
    /// Bytes written in one byte order.
    private struct Writer {
        let littleEndian: Bool
        var data = Data()

        mutating func u16(_ value: UInt16) {
            let bytes =
                littleEndian ? [UInt8(value & 0xFF), UInt8(value >> 8)] : [UInt8(value >> 8), UInt8(value & 0xFF)]
            data.append(contentsOf: bytes)
        }

        mutating func u32(_ value: UInt32) {
            let bytes = (0..<4).map { UInt8((value >> (8 * UInt32($0))) & 0xFF) }
            data.append(contentsOf: littleEndian ? bytes : bytes.reversed())
        }
    }

    /// An IFD entry of unsigned shorts, or of one long (an offset, type 4), or of undefined bytes (type 7).
    private enum Value {
        case shorts([UInt16])
        case long(UInt32)
    }

    /// An IFD at `start` (from the TIFF's base) with its values after it: the IFD's bytes.
    private static func ifd(_ entries: [(UInt16, Value)], at start: Int, littleEndian: Bool) -> Data {
        var head = Writer(littleEndian: littleEndian)
        var values = Writer(littleEndian: littleEndian)
        let valuesStart = start + 2 + 12 * entries.count + 4
        head.u16(UInt16(entries.count))
        for (tag, value) in entries {
            head.u16(tag)
            switch value {
            case .shorts(let shorts):
                head.u16(3)
                head.u32(UInt32(shorts.count))
                if shorts.count <= 2 {
                    var inline = Writer(littleEndian: littleEndian)
                    for short in shorts { inline.u16(short) }
                    while inline.data.count < 4 { inline.data.append(0) }
                    head.data.append(inline.data)
                } else {
                    head.u32(UInt32(valuesStart + values.data.count))
                    for short in shorts { values.u16(short) }
                }
            case .long(let long):
                head.u16(4)
                head.u32(1)
                head.u32(long)
            }
        }
        head.u32(0)
        return head.data + values.data
    }

    /// A TIFF (a RAW's start, or a JPEG's EXIF) whose EXIF has a maker note made by `note`, given where it starts.
    private static func tiff(littleEndian: Bool = true, note: (Int) -> Data) -> Data {
        var w = Writer(littleEndian: littleEndian)
        w.data.append(contentsOf: littleEndian ? [0x49, 0x49, 0x2A, 0x00] : [0x4D, 0x4D, 0x00, 0x2A])
        w.u32(8)
        let exifAt = 8 + 18
        let noteAt = exifAt + 18
        let made = note(noteAt)
        w.data.append(ifd([(0x8769, .long(UInt32(exifAt)))], at: 8, littleEndian: littleEndian))
        // The maker note: type 7, as many bytes as it has.
        var exif = Writer(littleEndian: littleEndian)
        exif.u16(1)
        exif.u16(0x927C)
        exif.u16(7)
        exif.u32(UInt32(made.count))
        exif.u32(UInt32(noteAt))
        exif.u32(0)
        w.data.append(exif.data)
        w.data.append(made)
        return w.data
    }

    /// Sony's notes with FocusLocation, with the "SONY DSC" head older bodies write or without it.
    private static func sony(
        _ values: [UInt16], head: Bool = false, littleEndian: Bool = true
    ) -> Data {
        tiff(littleEndian: littleEndian) { start in
            let prefix = head ? Data("SONY DSC \0\0\0".utf8) : Data()
            return prefix + ifd([(0x2027, .shorts(values))], at: start + prefix.count, littleEndian: littleEndian)
        }
    }

    /// Canon's notes with AFInfo2 for `areas` (width, height, x, y from the middle, up), those in `inFocus` in focus,
    /// on a picture `size` the camera took.
    private static func canon(
        _ areas: [(w: UInt16, h: UInt16, x: Int16, y: Int16)], inFocus: Set<Int>, size: (UInt16, UInt16) = (6000, 4000),
        afSize: (UInt16, UInt16)? = nil
    ) -> Data {
        tiff { start in
            let count = areas.count
            var words: [UInt16] = [0, 2, UInt16(count), UInt16(count), size.0, size.1]
            words += [afSize?.0 ?? size.0, afSize?.1 ?? size.1]
            words += areas.map(\.w) + areas.map(\.h)
            words += areas.map { UInt16(bitPattern: $0.x) } + areas.map { UInt16(bitPattern: $0.y) }
            var mask = [UInt16](repeating: 0, count: (count + 15) / 16)
            for index in inFocus { mask[index / 16] |= 1 << UInt16(index % 16) }
            words += mask + mask + [0]
            words[0] = UInt16(words.count * 2)
            return ifd([(0x0026, .shorts(words))], at: start, littleEndian: true)
        }
    }

    /// `tiff` as a JPEG's EXIF, after a JFIF segment, before the picture's data.
    private static func jpeg(_ tiff: Data) -> Data {
        var data = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10])
        data.append(Data("JFIF\0".utf8) + Data(repeating: 0, count: 9))
        let length = 2 + 6 + tiff.count
        data.append(contentsOf: [0xFF, 0xE1, UInt8(length >> 8), UInt8(length & 0xFF)])
        data.append(Data("Exif\0\0".utf8) + tiff)
        data.append(contentsOf: [0xFF, 0xDA, 0x00, 0x02, 0x11, 0x22])
        return data
    }

    /// A Canon is an EOS body unless `model` says otherwise.
    private func facts(
        _ make: String?, model: String? = nil, size: CGSize = CGSize(width: 6000, height: 4000), orientation: Int = 1,
        subjectArea: [Int]? = nil, subjectLocation: [Int]? = nil
    ) -> FocusAreas.Facts {
        FocusAreas.Facts(
            make: make, model: model ?? (make == "Canon" ? "Canon EOS 5D Mark IV" : nil), subjectArea: subjectArea,
            subjectLocation: subjectLocation, storedSize: size, orientation: orientation)
    }

    private func read(_ data: Data, _ facts: FocusAreas.Facts) -> [FocusArea] {
        FocusAreas.read(DataBytes(data), facts: facts)
    }

    private func near(_ one: CGPoint, _ other: CGPoint) -> Bool {
        abs(one.x - other.x) < 0.0001 && abs(one.y - other.y) < 0.0001
    }

    // Sony: the point it focused on, a small square around it, whether its notes have the old head or none, in
    // either byte order, from a RAW or a JPEG.
    @Test func sonysFocusLocationIsAPointWithASquareAroundIt() throws {
        for head in [false, true] {
            for littleEndian in [true, false] {
                let raw = Self.sony([6000, 4000, 1500, 1000], head: head, littleEndian: littleEndian)
                let areas = read(raw, facts("SONY"))
                #expect(areas.count == 1)
                let area = try #require(areas.first)
                #expect(near(area.target, CGPoint(x: 0.25, y: 0.25)))
                // A square of 6% of the shorter side: 240 pixels.
                #expect(abs(area.box.width - 240.0 / 6000) < 0.0001 && abs(area.box.height - 240.0 / 4000) < 0.0001)
                #expect(read(Self.jpeg(raw), facts("SONY")) == areas)
            }
        }
    }

    // Sony writes zeros where it focused on nothing (manual focus): no area.
    @Test func sonysZerosAreNoFocusPoint() {
        #expect(read(Self.sony([6000, 4000, 0, 0]), facts("SONY")).isEmpty)
        #expect(read(Self.sony([0, 0, 10, 10]), facts("SONY")).isEmpty)
        // Outside the picture it says it took.
        #expect(read(Self.sony([6000, 4000, 7000, 100]), facts("SONY")).isEmpty)
    }

    // The camera's point is of the picture as it was taken: turned upright by the orientation, a portrait's (8, as a
    // camera held with its grip up writes) and the others.
    @Test func theFocusPointTurnsWithTheOrientation() throws {
        // A point off both diagonals, at (0.2, 0.4) of the picture as taken, so no two turns land it in one place.
        let raw = Self.sony([6000, 4000, 1200, 1600])
        let expected: [Int: CGPoint] = [
            1: CGPoint(x: 0.2, y: 0.4), 2: CGPoint(x: 0.8, y: 0.4), 3: CGPoint(x: 0.8, y: 0.6),
            4: CGPoint(x: 0.2, y: 0.6), 5: CGPoint(x: 0.4, y: 0.2), 6: CGPoint(x: 0.6, y: 0.2),
            7: CGPoint(x: 0.6, y: 0.8), 8: CGPoint(x: 0.4, y: 0.8),
        ]
        for (orientation, point) in expected {
            let area = try #require(read(raw, facts("SONY", orientation: orientation)).first)
            #expect(near(area.target, point), "orientation \(orientation)")
            // Turned on its side, the square's shares trade places.
            if orientation >= 5 { #expect(area.box.width > area.box.height) }
        }
    }

    // The reader knows where Sony's and Canon's TIFF-based files and JPEGs, and iPhones, record the point; for any
    // other camera, or Sony's and Canon's other files (a CR3, a HIF), a file with none may record one unread.
    @Test func whetherTheReaderKnowsTheCamera() {
        let raw = Self.sony([6000, 4000, 1500, 1000])
        #expect(FocusAreas.reading(DataBytes(raw), facts: facts("SONY")).knowsCamera)
        #expect(FocusAreas.reading(DataBytes(Self.jpeg(raw)), facts: facts("Canon")).knowsCamera)
        #expect(FocusAreas.reading(DataBytes(Data()), facts: facts("Apple")).knowsCamera)
        // No maker at all (a screenshot, a scan): nothing records a point, so none is recorded.
        #expect(FocusAreas.reading(DataBytes(Data()), facts: facts(nil)).knowsCamera)
        #expect(FocusAreas.reading(DataBytes(Data()), facts: facts("  ")).knowsCamera)
        // Canon's compacts aren't read: said to count their areas the other way, unchecked.
        let compact = Self.canon([(100, 100, 750, 0)], inFocus: [0])
        let powerShot = facts("Canon", model: "Canon PowerShot G7 X Mark III")
        #expect(!FocusAreas.reading(DataBytes(compact), facts: powerShot).knowsCamera)
        #expect(read(compact, powerShot).isEmpty)
        #expect(read(compact, facts("Canon")).count == 1)
        #expect(!FocusAreas.reading(DataBytes(raw), facts: facts("NIKON CORPORATION")).knowsCamera)
        #expect(!FocusAreas.reading(DataBytes(raw), facts: facts("FUJIFILM")).knowsCamera)
        // An ISO media file (a CR3) from Canon: not a TIFF nor a JPEG.
        let cr3 = Data([0, 0, 0, 0x18]) + Data("ftypcrx ".utf8) + Data(repeating: 0, count: 16)
        #expect(!FocusAreas.reading(DataBytes(cr3), facts: facts("Canon")).knowsCamera)
        #expect(FocusAreas.reading(DataBytes(raw), facts: facts("SONY")).areas.count == 1)
    }

    // A JPEG with more segments before its EXIF than any camera writes is looked into no further: the walk ends.
    @Test func aJPEGsSegmentsAreWalkedOnlySoFar() {
        let raw = Self.sony([6000, 4000, 1500, 1000])
        var many = Data([0xFF, 0xD8])
        for _ in 0..<(TIFFReader.maxSegments + 1) { many.append(contentsOf: [0xFF, 0xE2, 0x00, 0x02]) }
        let jpeg = Self.jpeg(raw)
        let late = many + jpeg.dropFirst(2)
        #expect(read(late, facts("SONY")).isEmpty)
        var few = Data([0xFF, 0xD8])
        for _ in 0..<4 { few.append(contentsOf: [0xFF, 0xE2, 0x00, 0x02]) }
        #expect(read(few + jpeg.dropFirst(2), facts("SONY")).count == 1)
    }

    // Canon: the areas in focus, each its own size, placed from the middle, up as Canon counts; those not in focus
    // left out, past 16 areas too.
    @Test func canonsAreasInFocusAreRead() throws {
        var areas = [(w: UInt16, h: UInt16, x: Int16, y: Int16)](repeating: (100, 100, 0, 0), count: 20)
        areas[3] = (200, 300, -1500, 1000)
        areas[17] = (120, 120, 1500, -1000)
        let read = read(Self.canon(areas, inFocus: [3, 17]), facts("Canon"))
        #expect(read.count == 2)
        let first = try #require(read.first)
        #expect(near(first.target, CGPoint(x: 0.25, y: 0.25)))
        #expect(abs(first.box.width - 200.0 / 6000) < 0.0001 && abs(first.box.height - 300.0 / 4000) < 0.0001)
        #expect(near(try #require(read.last).target, CGPoint(x: 0.75, y: 0.75)))
        // None in focus: none.
        #expect(self.read(Self.canon(areas, inFocus: []), facts("Canon")).isEmpty)
    }

    // Canon places its areas on its own AF picture where it gives one, the picture's size otherwise.
    @Test func canonsAreasAreOnItsAFPicture() throws {
        let areas: [(w: UInt16, h: UInt16, x: Int16, y: Int16)] = [(100, 100, 750, 0)]
        let onAF = Self.canon(areas, inFocus: [0], afSize: (3000, 2000))
        #expect(near(try #require(read(onAF, facts("Canon")).first).target, CGPoint(x: 0.75, y: 0.5)))
        let onPicture = Self.canon(areas, inFocus: [0], afSize: (0, 0))
        #expect(near(try #require(read(onPicture, facts("Canon")).first).target, CGPoint(x: 0.625, y: 0.5)))
    }

    // Only Sony's and Canon's notes are read: another maker's, or none named, gives no area from them.
    @Test func otherMakersNotesAreNotRead() {
        let raw = Self.sony([6000, 4000, 1500, 1000])
        #expect(read(raw, facts("NIKON CORPORATION")).isEmpty)
        #expect(read(raw, facts(nil)).isEmpty)
        // Sony's maker name as some bodies write it, with spaces and in capitals.
        #expect(read(raw, facts("  Sony  ")).count == 1)
    }

    // EXIF's subject area, for any maker: a point, a circle, a box; its subject location, a point.
    @Test func exifsSubjectAreaIsRead() throws {
        let size = CGSize(width: 4000, height: 3000)
        let point = try #require(read(Data(), facts("Apple", size: size, subjectArea: [1000, 1500])).first)
        #expect(near(point.target, CGPoint(x: 0.25, y: 0.5)))
        let circle = try #require(read(Data(), facts("Apple", size: size, subjectArea: [2000, 1500, 400])).first)
        #expect(abs(circle.box.width - 0.1) < 0.0001 && near(circle.target, CGPoint(x: 0.5, y: 0.5)))
        let box = try #require(read(Data(), facts("Apple", size: size, subjectArea: [2000, 750, 800, 300])).first)
        #expect(abs(box.box.width - 0.2) < 0.0001 && abs(box.box.height - 0.1) < 0.0001)
        #expect(near(box.target, CGPoint(x: 0.5, y: 0.25)))
        let location = try #require(read(Data(), facts(nil, size: size, subjectLocation: [3000, 750])).first)
        #expect(near(location.target, CGPoint(x: 0.75, y: 0.25)))
        // A box partly outside is cut at the picture's edge; one whose middle is outside, or of no size, is none.
        let edge = try #require(read(Data(), facts(nil, size: size, subjectArea: [100, 100, 400, 400])).first)
        #expect(edge.box.minX == 0 && edge.box.minY == 0)
        #expect(read(Data(), facts(nil, size: size, subjectArea: [5000, 100, 400, 400])).isEmpty)
        #expect(read(Data(), facts(nil, size: size, subjectArea: [100, 100, 0, 0])).isEmpty)
        #expect(read(Data(), facts(nil, size: size, subjectArea: [1, 2, 3, 4, 5])).isEmpty)
    }

    // The maker's notes come first where they say where; EXIF's area where they say nothing.
    @Test func makerNotesComeBeforeEXIF() throws {
        let raw = Self.sony([6000, 4000, 1500, 1000])
        let both = try #require(read(raw, facts("SONY", subjectArea: [3000, 2000])).first)
        #expect(near(both.target, CGPoint(x: 0.25, y: 0.25)))
        let manual = try #require(read(Self.sony([6000, 4000, 0, 0]), facts("SONY", subjectArea: [3000, 2000])).first)
        #expect(near(manual.target, CGPoint(x: 0.5, y: 0.5)))
    }

    // A file that lies gives nothing, never a crash: cut short anywhere, an IFD's count past the limit, an offset past
    // the end, a JPEG with no EXIF, bytes that are no picture.
    @Test func aFileThatLiesGivesNothing() {
        let raw = Self.sony([6000, 4000, 1500, 1000])
        for length in 0..<raw.count {
            #expect(read(raw.prefix(length), facts("SONY")).isEmpty, "cut at \(length)")
        }
        var huge = raw
        // IFD0's count: 0xFFFF entries.
        huge[8] = 0xFF
        huge[9] = 0xFF
        #expect(read(huge, facts("SONY")).isEmpty)
        var away = raw
        // IFD0's offset: far past the end.
        away.replaceSubrange(4..<8, with: [0xFF, 0xFF, 0xFF, 0x7F])
        #expect(read(away, facts("SONY")).isEmpty)
        let noExif = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x04, 0x00, 0x00, 0xFF, 0xDA, 0x00, 0x02])
        #expect(read(noExif, facts("SONY")).isEmpty)
        #expect(read(Data("not a picture at all".utf8), facts("Canon")).isEmpty)
        #expect(read(Data([0xFF, 0xD8, 0xFF, 0xE1, 0x00, 0x01]), facts("Canon")).isEmpty)
    }

    // The bytes of a file on disk are read where they are asked for, and none past its end.
    @Test func fileBytesReadWhereAsked() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("focus-\(UUID().uuidString).bin")
        try Data([1, 2, 3, 4, 5]).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let bytes = try #require(FileBytes(url: url))
        #expect(bytes.count == 5)
        #expect(bytes.bytes(at: 1, length: 3) == Data([2, 3, 4]))
        #expect(bytes.bytes(at: 3, length: 3) == nil)
        #expect(bytes.bytes(at: -1, length: 1) == nil)
    }
}
