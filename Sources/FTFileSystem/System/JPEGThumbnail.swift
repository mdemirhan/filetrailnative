// The size of a JPEG's own EXIF thumbnail, read from its header: ImageIO doesn't say whether it has one, and asking it
// for one decodes the whole picture where there is none
import FTFoundation
import Foundation

enum JPEGThumbnail {
    /// What is read of the file at most: EXIF is one APP1 segment, of 64 KB at most, near the start.
    static let headLimit = 256 * 1024

    /// The size of the thumbnail EXIF keeps in the JPEG at `path`, or nil where it keeps none.
    static func size(_ path: String) -> InfoDetails.Image.Size? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        guard let head = try? handle.read(upToCount: headLimit) else { return nil }
        return size(inJPEG: head)
    }

    /// The same of a JPEG's first bytes. Nothing in them is trusted: every offset is checked against what was read.
    static func size(inJPEG data: Data) -> InfoDetails.Image.Size? {
        let bytes = [UInt8](data)
        guard bytes.count > 4, bytes[0] == 0xFF, bytes[1] == 0xD8 else { return nil }
        var at = 2
        while at + 4 <= bytes.count {
            guard bytes[at] == 0xFF else { return nil }
            let marker = bytes[at + 1]
            // Fill bytes, and markers that stand alone.
            if marker == 0xFF {
                at += 1
                continue
            }
            if marker == 0x01 || (0xD0...0xD7).contains(marker) {
                at += 2
                continue
            }
            // The picture's data starts: EXIF comes before it.
            if marker == 0xDA || marker == 0xD9 { return nil }
            let length = Int(bytes[at + 2]) << 8 | Int(bytes[at + 3])
            guard length >= 2, at + 2 + length <= bytes.count else { return nil }
            let segment = Array(bytes[(at + 4)..<(at + 2 + length)])
            if marker == 0xE1, segment.starts(with: Array("Exif".utf8) + [0, 0]) {
                return thumbnail(inTIFF: Array(segment.dropFirst(6)))
            }
            at += 2 + length
        }
        return nil
    }

    /// EXIF's second picture directory, the thumbnail's: its own size where it is stored as it is, else the size its
    /// JPEG says.
    private static func thumbnail(inTIFF tiff: [UInt8]) -> InfoDetails.Image.Size? {
        guard tiff.count >= 8 else { return nil }
        let little: Bool
        switch (tiff[0], tiff[1]) {
        case (0x49, 0x49): little = true
        case (0x4D, 0x4D): little = false
        default: return nil
        }
        func u16(_ offset: Int) -> Int? {
            guard offset >= 0, offset + 2 <= tiff.count else { return nil }
            let (a, b) = (Int(tiff[offset]), Int(tiff[offset + 1]))
            return little ? a | b << 8 : a << 8 | b
        }
        func u32(_ offset: Int) -> Int? {
            guard let first = u16(offset), let second = u16(offset + 2) else { return nil }
            return little ? first | second << 16 : first << 16 | second
        }
        guard let first = u32(4), let count = u16(first), let second = u32(first + 2 + count * 12), second > 0,
            let entries = u16(second)
        else { return nil }
        var tags: [Int: Int] = [:]
        for index in 0..<entries {
            let entry = second + 2 + index * 12
            guard let tag = u16(entry), let type = u16(entry + 2) else { return nil }
            // A short or a long, the two types these tags take.
            let value = type == 3 ? u16(entry + 8) : type == 4 ? u32(entry + 8) : nil
            if let value { tags[tag] = value }
        }
        if let width = tags[0x0100], let height = tags[0x0101], width > 0, height > 0 {
            return InfoDetails.Image.Size(width: width, height: height)
        }
        guard let offset = tags[0x0201], let length = tags[0x0202], length > 0, offset + length <= tiff.count else {
            return nil
        }
        return frameSize(Array(tiff[offset..<(offset + length)]))
    }

    /// The size a JPEG's frame header says.
    private static func frameSize(_ bytes: [UInt8]) -> InfoDetails.Image.Size? {
        guard bytes.count > 4, bytes[0] == 0xFF, bytes[1] == 0xD8 else { return nil }
        var at = 2
        while at + 4 <= bytes.count {
            guard bytes[at] == 0xFF else { return nil }
            let marker = bytes[at + 1]
            if marker == 0xFF {
                at += 1
                continue
            }
            let length = Int(bytes[at + 2]) << 8 | Int(bytes[at + 3])
            // A frame's start, of any of its kinds: not C4 (tables), C8 (reserved) or CC (arithmetic tables).
            if (0xC0...0xCF).contains(marker), ![0xC4, 0xC8, 0xCC].contains(marker) {
                guard at + 9 <= bytes.count else { return nil }
                let height = Int(bytes[at + 5]) << 8 | Int(bytes[at + 6])
                let width = Int(bytes[at + 7]) << 8 | Int(bytes[at + 8])
                return width > 0 && height > 0 ? InfoDetails.Image.Size(width: width, height: height) : nil
            }
            guard length >= 2, marker != 0xDA else { return nil }
            at += 2 + length
        }
        return nil
    }
}
