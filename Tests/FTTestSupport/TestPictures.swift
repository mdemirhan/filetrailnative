import CoreGraphics
import Foundation
import ImageIO

/// Small pictures written for a test: a JPEG or a HEIC by ImageIO with the EXIF it is given, and a camera RAW (a DNG)
/// written byte by byte, as ImageIO writes no RAW.
public enum TestPictures {
    /// The EXIF of a picture taken with a camera, as ImageIO's dictionaries take it.
    public static var cameraProperties: [CFString: Any] {
        [
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifExposureTime: 0.004, kCGImagePropertyExifFNumber: 8.0,
                kCGImagePropertyExifExposureProgram: 3, kCGImagePropertyExifMeteringMode: 5,
                kCGImagePropertyExifWhiteBalance: 1, kCGImagePropertyExifLightSource: 1, kCGImagePropertyExifFlash: 16,
                kCGImagePropertyExifExposureBiasValue: -2.0 / 3, kCGImagePropertyExifFocalLength: 50.0,
                kCGImagePropertyExifFocalLenIn35mmFilm: 75, kCGImagePropertyExifLensModel: "XF35mmF1.4 R",
                kCGImagePropertyExifISOSpeedRatings: [200], kCGImagePropertyExifDateTimeOriginal: "2026:11:24 09:12:03",
            ] as [CFString: Any],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFMake: "FUJIFILM", kCGImagePropertyTIFFModel: "X-T5"],
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 38.7223, kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 9.1393, kCGImagePropertyGPSLongitudeRef: "W",
            ] as [CFString: Any],
            kCGImagePropertyIPTCDictionary: [
                kCGImagePropertyIPTCKeywords: ["harbour", "boats"], kCGImagePropertyIPTCCopyrightNotice: "Demo",
            ] as [CFString: Any],
        ]
    }

    /// A plain picture of `width` × `height`.
    public static func picture(width: Int, height: Int) -> CGImage? {
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.setFillColor(red: 0.2, green: 0.45, blue: 0.7, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    /// Writes a picture of `type` ("public.jpeg", "public.heic") with `properties` and, where asked, a thumbnail of
    /// its own; false where ImageIO couldn't.
    @discardableResult
    public static func write(
        _ path: String, type: String, width: Int = 64, height: Int = 48, properties: [CFString: Any] = [:],
        thumbnail: Bool = false
    ) -> Bool {
        guard let image = picture(width: width, height: height),
            let destination = CGImageDestinationCreateWithURL(
                URL(fileURLWithPath: path) as CFURL, type as CFString, 1, nil)
        else { return false }
        var all = properties
        if thumbnail {
            all[kCGImageDestinationEmbedThumbnail] = true
            all[kCGImageDestinationImageMaxPixelSize] = max(width, height)
        }
        CGImageDestinationAddImage(destination, image, all as CFDictionary)
        return CGImageDestinationFinalize(destination)
    }

    /// The bytes of a JPEG of `width` × `height`.
    public static func jpeg(width: Int, height: Int) -> Data {
        let data = NSMutableData()
        guard let image = picture(width: width, height: height),
            let destination = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil)
        else { return Data() }
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
        return data as Data
    }

    /// A DNG as a camera writes one, small: a 64 × 48 thumbnail first, the sensor's data (640 × 480, one colour a
    /// pixel), and an embedded JPEG preview of `preview`, with the camera's EXIF. ImageIO reads it as a RAW.
    public static func writeDNG(_ path: String, preview: (width: Int, height: Int) = (480, 320)) throws {
        var file = TIFFFile()
        let (thumbWidth, thumbHeight) = (64, 48)
        let (rawWidth, rawHeight) = (640, 480)
        let identity: [(Int32, Int32)] = (0..<9).map { $0 % 4 == 0 ? (1, 1) : (0, 1) }
        let first = file.directory([
            (254, .long([1])), (256, .long([UInt32(thumbWidth)])), (257, .long([UInt32(thumbHeight)])),
            (258, .short([8, 8, 8])), (259, .short([1])), (262, .short([2])), (271, .ascii("FUJIFILM")),
            (272, .ascii("X-T5")), (273, .long([0])), (277, .short([3])), (278, .long([UInt32(thumbHeight)])),
            (279, .long([UInt32(thumbWidth * thumbHeight * 3)])), (284, .short([1])), (330, .long([0, 0])),
            (34665, .long([0])), (50706, .byte([1, 4, 0, 0])), (50707, .byte([1, 1, 0, 0])),
            (50708, .ascii("Fujifilm X-T5")), (50721, .signedRational(identity)),
            (50728, .rational([(1, 1), (1, 1), (1, 1)])), (50778, .short([21])),
        ])
        let raw = file.directory([
            (254, .long([0])), (256, .long([UInt32(rawWidth)])), (257, .long([UInt32(rawHeight)])),
            (258, .short([16])), (259, .short([1])), (262, .short([32803])), (273, .long([0])), (277, .short([1])),
            (278, .long([UInt32(rawHeight)])), (279, .long([UInt32(rawWidth * rawHeight * 2)])), (284, .short([1])),
            (33421, .short([2, 2])), (33422, .byte([0, 1, 1, 2])), (50717, .long([4095])),
        ])
        let jpeg = jpeg(width: preview.width, height: preview.height)
        let embedded = file.directory([
            (254, .long([1])), (256, .long([UInt32(preview.width)])), (257, .long([UInt32(preview.height)])),
            (258, .short([8, 8, 8])), (259, .short([7])), (262, .short([6])), (273, .long([0])), (277, .short([3])),
            (278, .long([UInt32(preview.height)])), (279, .long([UInt32(jpeg.count)])), (284, .short([1])),
        ])
        let exif = file.directory([
            (33434, .rational([(1, 250)])), (33437, .rational([(8, 1)])), (34850, .short([3])), (34855, .short([200])),
            (36867, .ascii("2026:11:24 09:12:03")), (37380, .signedRational([(-2, 3)])), (37383, .short([5])),
            (37385, .short([16])), (37386, .rational([(50, 1)])), (41987, .short([0])), (41989, .short([75])),
            (42036, .ascii("XF35mmF1.4 R")),
        ])
        file.set(first, 273, file.append(Data(repeating: 128, count: thumbWidth * thumbHeight * 3)))
        file.set(first, 34665, UInt32(exif))
        file.set(first, 330, [UInt32(raw), UInt32(embedded)])
        file.set(raw, 273, file.append(Data(repeating: 0x40, count: rawWidth * rawHeight * 2)))
        file.set(embedded, 273, file.append(jpeg))
        try file.data.write(to: URL(fileURLWithPath: path))
    }
}

/// A little-endian TIFF written directory by directory: each value too long for its entry goes after it, and the
/// offsets of what comes later are set once it is written.
struct TIFFFile {
    enum Value {
        case byte([UInt8])
        case ascii(String)
        case short([UInt16])
        case long([UInt32])
        case rational([(UInt32, UInt32)])
        case signedRational([(Int32, Int32)])
    }

    /// Its header: "II", 42, and the first directory at 8.
    var data = Data([0x49, 0x49, 42, 0, 8, 0, 0, 0])

    private static func bytes(_ value: UInt16) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }
    private static func bytes(_ value: UInt32) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }

    private mutating func align() {
        if data.count % 2 == 1 { data.append(0) }
    }

    /// Writes a directory of `entries` at the end; its offset.
    mutating func directory(_ entries: [(UInt16, Value)]) -> Int {
        align()
        let start = data.count
        let sorted = entries.sorted { $0.0 < $1.0 }
        let tableSize = 2 + sorted.count * 12 + 4
        var table = Self.bytes(UInt16(sorted.count))
        var after = Data()
        for (tag, value) in sorted {
            let (type, count, payload) = Self.encoded(value)
            table += Self.bytes(tag) + Self.bytes(type) + Self.bytes(count)
            if payload.count <= 4 {
                table += payload + Data(repeating: 0, count: 4 - payload.count)
            } else {
                if after.count % 2 == 1 { after.append(0) }
                table += Self.bytes(UInt32(start + tableSize + after.count))
                after += payload
            }
        }
        table += Self.bytes(UInt32(0))
        data += table + after
        return start
    }

    private static func encoded(_ value: Value) -> (UInt16, UInt32, Data) {
        switch value {
        case .byte(let values): (1, UInt32(values.count), Data(values))
        case .ascii(let text): (2, UInt32(text.utf8.count + 1), Data(text.utf8) + [0])
        case .short(let values): (3, UInt32(values.count), values.reduce(Data()) { $0 + bytes($1) })
        case .long(let values): (4, UInt32(values.count), values.reduce(Data()) { $0 + bytes($1) })
        case .rational(let values):
            (5, UInt32(values.count), values.reduce(Data()) { $0 + bytes($1.0) + bytes($1.1) })
        case .signedRational(let values):
            (
                10, UInt32(values.count),
                values.reduce(Data()) { $0 + bytes(UInt32(bitPattern: $1.0)) + bytes(UInt32(bitPattern: $1.1)) }
            )
        }
    }

    /// Writes `bytes` at the end; their offset.
    mutating func append(_ bytes: Data) -> UInt32 {
        align()
        let offset = data.count
        data += bytes
        return UInt32(offset)
    }

    /// Sets the long values of `tag` in the directory at `directory`: in its entry, or where the entry points.
    mutating func set(_ directory: Int, _ tag: UInt16, _ values: [UInt32]) {
        let count = Int(data[directory]) | Int(data[directory + 1]) << 8
        for index in 0..<count {
            let entry = directory + 2 + index * 12
            guard (UInt16(data[entry]) | UInt16(data[entry + 1]) << 8) == tag else { continue }
            var at = entry + 8
            if values.count > 1 {
                at = Int(data[at]) | Int(data[at + 1]) << 8 | Int(data[at + 2]) << 16 | Int(data[at + 3]) << 24
            }
            for (offset, value) in values.enumerated() {
                data.replaceSubrange((at + 4 * offset)..<(at + 4 * offset + 4), with: Self.bytes(value))
            }
        }
    }

    mutating func set(_ directory: Int, _ tag: UInt16, _ value: UInt32) { set(directory, tag, [value]) }
}
