// Where the camera focused: the areas a picture's file records, from EXIF's subject area and from Sony's and Canon's
// maker notes, which ImageIO doesn't pass on
import CoreGraphics
import Foundation

/// An area the camera focused on, as a share of the upright picture's width and height from its top left.
public struct FocusArea: Equatable, Sendable {
    public var box: CGRect

    public init(box: CGRect) {
        self.box = box
    }

    /// Where Zoom to Focus Point centers it.
    public var target: CGPoint { CGPoint(x: box.midX, y: box.midY) }
}

/// Bytes of a file read where they are, so a header is read without the whole file.
public protocol ByteReader {
    /// The file's length in bytes.
    var count: Int { get }
    /// `length` bytes from `offset`; nil past the end.
    func bytes(at offset: Int, length: Int) -> Data?
}

/// Bytes already in memory.
public struct DataBytes: ByteReader {
    public let data: Data

    public init(_ data: Data) {
        self.data = data
    }

    public var count: Int { data.count }

    public func bytes(at offset: Int, length: Int) -> Data? {
        guard offset >= 0, length >= 0, offset <= data.count - length else { return nil }
        let start = data.startIndex + offset
        return data.subdata(in: start..<(start + length))
    }
}

/// Bytes of a file on disk, read as they are asked for.
public final class FileBytes: ByteReader {
    private let handle: FileHandle
    public let count: Int

    public init?(url: URL) {
        guard let handle = try? FileHandle(forReadingFrom: url), let end = try? handle.seekToEnd() else { return nil }
        self.handle = handle
        count = Int(end)
    }

    deinit {
        try? handle.close()
    }

    public func bytes(at offset: Int, length: Int) -> Data? {
        guard offset >= 0, length >= 0, offset <= count - length else { return nil }
        guard (try? handle.seek(toOffset: UInt64(offset))) != nil,
            let data = try? handle.read(upToCount: length), data.count == length
        else { return nil }
        return data
    }
}

/// What a file says of where its camera focused: the areas, and whether the reader knows where a file from that
/// camera records them, so a file with none can be told from one whose camera writes them where it doesn't look.
public struct FocusReading: Equatable, Sendable {
    public var areas: [FocusArea]
    /// Sony's and Canon's notes in a TIFF-based RAW or a JPEG, an iPhone's EXIF: a file of one of these with no
    /// areas records none. False for another camera (a Nikon, a Fuji, a Canon CR3), which may record one unread.
    public var knowsCamera: Bool

    public init(areas: [FocusArea], knowsCamera: Bool) {
        self.areas = areas
        self.knowsCamera = knowsCamera
    }
}

/// The areas a camera focused on, as its file records them.
public enum FocusAreas {
    /// What is known of the file besides its bytes, from ImageIO's properties.
    public struct Facts: Equatable, Sendable {
        /// The camera's maker and model, as EXIF's TIFF fields name them.
        public var make: String?
        public var model: String?
        /// EXIF's SubjectArea: a point, a circle or a box, in the stored picture's pixels.
        public var subjectArea: [Int]?
        /// EXIF's SubjectLocation: a point in the stored picture's pixels.
        public var subjectLocation: [Int]?
        /// The stored picture's size in pixels, before its orientation turns it.
        public var storedSize: CGSize
        /// How the picture is turned upright: an EXIF orientation from 1 to 8 (a sidecar's, where one turns it).
        public var orientation: Int

        public init(
            make: String?, model: String? = nil, subjectArea: [Int]? = nil, subjectLocation: [Int]? = nil,
            storedSize: CGSize, orientation: Int
        ) {
            self.make = make
            self.model = model
            self.subjectArea = subjectArea
            self.subjectLocation = subjectLocation
            self.storedSize = storedSize
            self.orientation = orientation
        }
    }

    /// The share of the shorter side a camera's focus point is drawn as a square of, where it records a point and no
    /// box (Sony, EXIF's subject location): about the size of a camera's small AF frame.
    public static let pointSide: CGFloat = 0.06

    /// The areas the camera focused on: those its maker's notes record, where they say (Sony's point, Canon's areas in
    /// focus), else EXIF's subject area or location; none where the file says nothing of it.
    public static func read(_ reader: any ByteReader, facts: Facts) -> [FocusArea] {
        let maker = (try? makerNoteAreas(reader, facts: facts)) ?? []
        if !maker.isEmpty { return maker }
        return exifAreas(facts)
    }

    /// What the file says, with whether the reader knows where its camera records it (`FocusReading.knowsCamera`).
    public static func reading(_ reader: any ByteReader, facts: Facts) -> FocusReading {
        let make = normalized(facts.make)
        // No maker at all (a screenshot, a scan, a graphic, an export stripped of EXIF): nothing records a point.
        let knows =
            make.isEmpty || make.hasPrefix("apple")
            || (readsNotes(facts) && (try? TIFFReader.locate(in: reader)) != nil)
        return FocusReading(areas: read(reader, facts: facts), knowsCamera: knows)
    }

    /// Whether the maker's notes of the file's camera are read: Sony's, and Canon's EOS bodies', whose AF areas were
    /// checked against where faces are. Canon's compacts (PowerShot, IXUS) are said to count their areas' height the
    /// other way, unchecked, so theirs aren't read rather than marked upside down.
    static func readsNotes(_ facts: Facts) -> Bool {
        let make = normalized(facts.make)
        if make.hasPrefix("sony") { return true }
        return make.hasPrefix("canon") && normalized(facts.model).contains("eos")
    }

    /// A maker's name as EXIF writes it, trimmed and in lower case.
    static func normalized(_ make: String?) -> String {
        (make ?? "").trimmingCharacters(in: .whitespaces).lowercased()
    }

    // MARK: EXIF

    /// The area EXIF's SubjectArea gives (a point, a circle by its middle and diameter, or a box by its middle, width
    /// and height), else SubjectLocation's point, upright.
    public static func exifAreas(_ facts: Facts) -> [FocusArea] {
        let size = facts.storedSize
        guard size.width > 0, size.height > 0 else { return [] }
        let values = facts.subjectArea ?? facts.subjectLocation ?? []
        let box: CGRect
        switch values.count {
        case 2:
            box = pointBox(x: CGFloat(values[0]), y: CGFloat(values[1]), size: size)
        case 3:
            let side = CGFloat(values[2])
            box = CGRect(
                x: CGFloat(values[0]) - side / 2, y: CGFloat(values[1]) - side / 2, width: side, height: side)
        case 4:
            let (w, h) = (CGFloat(values[2]), CGFloat(values[3]))
            box = CGRect(x: CGFloat(values[0]) - w / 2, y: CGFloat(values[1]) - h / 2, width: w, height: h)
        default:
            return []
        }
        return area(stored: box, size: size, orientation: facts.orientation).map { [$0] } ?? []
    }

    /// A square of `pointSide` of the shorter side around a point, in the stored picture's pixels.
    static func pointBox(x: CGFloat, y: CGFloat, size: CGSize) -> CGRect {
        let side = min(size.width, size.height) * pointSide
        return CGRect(x: x - side / 2, y: y - side / 2, width: side, height: side)
    }

    /// `stored`, a box in the stored picture's pixels of `size`, as a share of the upright picture; nil where it lies
    /// outside the picture or has no size (a camera that writes zeros for none).
    static func area(stored: CGRect, size: CGSize, orientation: Int) -> FocusArea? {
        let picture = CGRect(origin: .zero, size: size)
        let inside = stored.intersection(picture)
        guard !inside.isNull, inside.width > 0, inside.height > 0, stored.midX >= 0, stored.midY >= 0,
            stored.midX <= size.width, stored.midY <= size.height
        else { return nil }
        let share = CGRect(
            x: inside.minX / size.width, y: inside.minY / size.height, width: inside.width / size.width,
            height: inside.height / size.height)
        return FocusArea(box: upright(share, orientation: orientation))
    }

    /// A point of the stored picture, as a share of its width and height from its top left, on the picture turned
    /// upright by EXIF's `orientation`.
    public static func upright(_ point: CGPoint, orientation: Int) -> CGPoint {
        let (x, y) = (point.x, point.y)
        switch orientation {
        case 2: return CGPoint(x: 1 - x, y: y)
        case 3: return CGPoint(x: 1 - x, y: 1 - y)
        case 4: return CGPoint(x: x, y: 1 - y)
        case 5: return CGPoint(x: y, y: x)
        case 6: return CGPoint(x: 1 - y, y: x)
        case 7: return CGPoint(x: 1 - y, y: 1 - x)
        case 8: return CGPoint(x: y, y: 1 - x)
        default: return point
        }
    }

    /// A box of the stored picture, as a share, on the picture turned upright.
    public static func upright(_ share: CGRect, orientation: Int) -> CGRect {
        let one = upright(CGPoint(x: share.minX, y: share.minY), orientation: orientation)
        let other = upright(CGPoint(x: share.maxX, y: share.maxY), orientation: orientation)
        return CGRect(
            x: min(one.x, other.x), y: min(one.y, other.y), width: abs(one.x - other.x), height: abs(one.y - other.y))
    }

    // MARK: Maker notes

    /// The areas the maker's notes record, for the makers whose notes say where they focused (Sony, Canon); none for
    /// any other, or a file whose notes say nothing of it.
    static func makerNoteAreas(_ reader: any ByteReader, facts: Facts) throws -> [FocusArea] {
        guard readsNotes(facts), let tiff = try TIFFReader.locate(in: reader) else { return [] }
        let isSony = normalized(facts.make).hasPrefix("sony")
        guard let note = try tiff.makerNote() else { return [] }
        if isSony { return try sonyAreas(tiff, note: note, facts: facts) }
        return try canonAreas(tiff, note: note, facts: facts)
    }

    /// Sony's FocusLocation (0x2027): the picture's width and height as the camera took it, and the point it focused
    /// on, from the top left; zeros where it focused on none (manual focus).
    static func sonyAreas(_ tiff: TIFFReader, note: Int, facts: Facts) throws -> [FocusArea] {
        // Older bodies start their notes "SONY DSC " or "SONY CAM " and 3 bytes of 0; newer ones with the IFD itself.
        let head = tiff.reader.bytes(at: note, length: 4) ?? Data()
        let start = head == Data("SONY".utf8) ? note + 12 : note
        let entries = try tiff.entries(at: start)
        guard let location = entries[0x2027], let values = try tiff.unsignedShorts(location), values.count >= 4 else {
            return []
        }
        let (width, height, x, y) = (CGFloat(values[0]), CGFloat(values[1]), CGFloat(values[2]), CGFloat(values[3]))
        guard width > 0, height > 0, x > 0 || y > 0 else { return [] }
        let size = CGSize(width: width, height: height)
        return area(stored: pointBox(x: x, y: y, size: size), size: size, orientation: facts.orientation)
            .map { [$0] } ?? []
    }

    /// Canon's AFInfo2 (0x0026): every AF area's size and middle, from the middle of the picture the camera took
    /// (up from it, as Canon counts), and which were in focus; the areas in focus, none where none was (manual focus).
    static func canonAreas(_ tiff: TIFFReader, note: Int, facts: Facts) throws -> [FocusArea] {
        let entries = try tiff.entries(at: note)
        guard let info = entries[0x0026], let words = try tiff.unsignedShorts(info), words.count > 8 else { return [] }
        let count = Int(words[2])
        let maskWords = (count + 15) / 16
        guard count > 0, words.count >= 8 + 4 * count + maskWords else { return [] }
        // The picture the AF areas are placed on: its own size where Canon gives one, else the picture's.
        let width = CGFloat(words[6] > 0 ? words[6] : words[4])
        let height = CGFloat(words[7] > 0 ? words[7] : words[5])
        guard width > 0, height > 0 else { return [] }
        let size = CGSize(width: width, height: height)
        func signed(_ word: UInt16) -> CGFloat { CGFloat(Int16(bitPattern: word)) }
        var areas: [FocusArea] = []
        for index in 0..<count {
            let mask = words[8 + 4 * count + index / 16]
            guard mask & (1 << UInt16(index % 16)) != 0 else { continue }
            let (w, h) = (CGFloat(words[8 + index]), CGFloat(words[8 + count + index]))
            let x = signed(words[8 + 2 * count + index])
            let y = signed(words[8 + 3 * count + index])
            guard w > 0, h > 0 else { continue }
            let middle = CGPoint(x: width / 2 + x, y: height / 2 - y)
            let box = CGRect(x: middle.x - w / 2, y: middle.y - h / 2, width: w, height: h)
            if let area = area(stored: box, size: size, orientation: facts.orientation) { areas.append(area) }
        }
        return areas
    }
}

/// A TIFF structure inside a file, from its header: a RAW that is one (Sony's ARW, Canon's CR2, Nikon's NEF, DNG), or
/// the EXIF of a JPEG. Every read is checked against the file's length, and every count against a limit, so a file
/// that lies gives nothing rather than a crash or a long read.
struct TIFFReader {
    let reader: any ByteReader
    /// Where the TIFF header is: offsets in it count from here.
    let base: Int
    let littleEndian: Bool

    /// The most entries an IFD is read with, the most bytes a value is read of, and the most segments of a JPEG
    /// passed over looking for its EXIF (a camera's is among its first few).
    static let maxEntries = 1024
    static let maxValueBytes = 1 << 16
    static let maxSegments = 64

    enum Failure: Error { case malformed }

    /// The TIFF structure of the file: at its start for a TIFF-based RAW, in a JPEG's EXIF segment, nil for any other.
    static func locate(in reader: any ByteReader) throws -> TIFFReader? {
        guard let head = reader.bytes(at: 0, length: 4) else { return nil }
        let bytes = [UInt8](head)
        if let tiff = TIFFReader(reader, base: 0) { return tiff }
        guard bytes[0] == 0xFF, bytes[1] == 0xD8 else { return nil }
        // A JPEG: its segments from its start, up to the picture's data, for the EXIF one.
        var offset = 2
        var segments = 0
        while segments < maxSegments, let marker = reader.bytes(at: offset, length: 4) {
            segments += 1
            let m = [UInt8](marker)
            guard m[0] == 0xFF else { return nil }
            // The picture's data begins: no EXIF before it.
            if m[1] == 0xDA || m[1] == 0xD9 { return nil }
            let length = Int(m[2]) << 8 | Int(m[3])
            guard length >= 2 else { return nil }
            if m[1] == 0xE1, length >= 8, let exif = reader.bytes(at: offset + 4, length: 6),
                exif == Data("Exif\0\0".utf8)
            {
                return TIFFReader(reader, base: offset + 10)
            }
            offset += 2 + length
        }
        return nil
    }

    private init?(_ reader: any ByteReader, base: Int) {
        guard let head = reader.bytes(at: base, length: 4) else { return nil }
        let b = [UInt8](head)
        if b[0] == 0x49, b[1] == 0x49, b[2] == 0x2A, b[3] == 0x00 {
            littleEndian = true
        } else if b[0] == 0x4D, b[1] == 0x4D, b[2] == 0x00, b[3] == 0x2A {
            littleEndian = false
        } else {
            return nil
        }
        self.reader = reader
        self.base = base
    }

    func u16(_ data: Data, _ at: Int) -> UInt16 {
        let (a, b) = (UInt16(data[data.startIndex + at]), UInt16(data[data.startIndex + at + 1]))
        return littleEndian ? a | b << 8 : a << 8 | b
    }

    func u32(_ data: Data, _ at: Int) -> UInt32 {
        let bytes = (0..<4).map { UInt32(data[data.startIndex + at + $0]) }
        return littleEndian
            ? bytes[0] | bytes[1] << 8 | bytes[2] << 16 | bytes[3] << 24
            : bytes[0] << 24 | bytes[1] << 16 | bytes[2] << 8 | bytes[3]
    }

    /// An IFD's entry: its type, its count, and where its value is in the file.
    struct Entry: Equatable {
        var type: UInt16
        var count: Int
        /// The value's place in the file: in the entry where it fits in 4 bytes, else where the entry points.
        var offset: Int
    }

    /// The size of one value of a TIFF type, nil for a type not known.
    static func size(of type: UInt16) -> Int? {
        switch type {
        case 1, 2, 6, 7: 1
        case 3, 8: 2
        case 4, 9, 11, 13: 4
        case 5, 10, 12: 8
        default: nil
        }
    }

    /// The entries of the IFD at `offset` in the file, by tag.
    func entries(at offset: Int) throws -> [UInt16: Entry] {
        guard let countData = reader.bytes(at: offset, length: 2) else { throw Failure.malformed }
        let count = Int(u16(countData, 0))
        guard count > 0, count <= Self.maxEntries, let table = reader.bytes(at: offset + 2, length: 12 * count) else {
            throw Failure.malformed
        }
        var entries: [UInt16: Entry] = [:]
        for index in 0..<count {
            let at = 12 * index
            let tag = u16(table, at)
            let type = u16(table, at + 2)
            let valueCount = Int(u32(table, at + 4))
            guard let size = Self.size(of: type) else { continue }
            let bytes = size * valueCount
            let place = bytes <= 4 ? offset + 2 + at + 8 : base + Int(u32(table, at + 8))
            entries[tag] = Entry(type: type, count: valueCount, offset: place)
        }
        return entries
    }

    /// The value of `entry` as unsigned 16-bit numbers; nil for another type, or one too long to be what is looked for.
    func unsignedShorts(_ entry: Entry) throws -> [UInt16]? {
        guard entry.type == 3 || entry.type == 8, entry.count > 0, entry.count * 2 <= Self.maxValueBytes else {
            return nil
        }
        guard let data = reader.bytes(at: entry.offset, length: entry.count * 2) else { throw Failure.malformed }
        return (0..<entry.count).map { u16(data, 2 * $0) }
    }

    /// The value of `entry` as one unsigned 32-bit number (an offset); nil for another type.
    func offset(_ entry: Entry) throws -> Int? {
        guard entry.type == 4 || entry.type == 13, entry.count == 1 else { return nil }
        guard let data = reader.bytes(at: entry.offset, length: 4) else { throw Failure.malformed }
        return base + Int(u32(data, 0))
    }

    /// Where the maker's notes start in the file: EXIF's MakerNote (0x927C), in the EXIF IFD that IFD0 points to.
    func makerNote() throws -> Int? {
        guard let first = reader.bytes(at: base + 4, length: 4) else { throw Failure.malformed }
        let ifd0 = try entries(at: base + Int(u32(first, 0)))
        guard let exifEntry = ifd0[0x8769], let exif = try offset(exifEntry) else { return nil }
        let exifEntries = try entries(at: exif)
        guard let note = exifEntries[0x927C], note.count > 0, note.offset + note.count <= reader.count else {
            return nil
        }
        return note.offset
    }
}
