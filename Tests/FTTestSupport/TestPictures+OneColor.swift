// Pictures made for the tests: JPEGs of one color with what a camera writes of them, and DNGs, a camera's RAW
// files, with an embedded JPEG of one color and RAW data of another
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Small pictures written by the tests themselves, so a test of the viewer's RAW handling needs no camera's file.
extension TestPictures {
    /// A color, each part from 0 to 1.
    public struct Color: Sendable, Equatable {
        public var red: Double
        public var green: Double
        public var blue: Double

        public init(_ red: Double, _ green: Double, _ blue: Double) {
            self.red = red
            self.green = green
            self.blue = blue
        }

        public static let red = Color(0.9, 0.1, 0.1)
        public static let green = Color(0.1, 0.8, 0.1)
        public static let blue = Color(0.1, 0.1, 0.9)
        public static let grey = Color(0.5, 0.5, 0.5)
    }

    /// What a camera writes of how a picture was taken, as `CGImageDestination` takes it.
    public struct Exif: Sendable {
        public var make = "Canon"
        public var model = "Canon EOS R5"
        public var lens = "RF24-70mm F2.8 L IS USM"
        public var exposureTime = 1.0 / 250
        public var fNumber = 8.0
        public var iso = 100
        public var focalLength = 35.0
        public var taken = "2026:05:01 10:20:30"
        /// EXIF's SubjectArea, where the camera focused, in the picture's pixels; none written when nil.
        public var subjectArea: [Int]?

        public init() {}
    }

    /// A picture `width` by `height` of `color`, drawn in sRGB: its left `blackColumns` columns black and its right
    /// `whiteColumns` white, for the exposure warnings.
    public static func image(
        width: Int, height: Int, color: Color, blackColumns: Int = 0, whiteColumns: Int = 0
    ) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.setFillColor(CGColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: blackColumns, height: height))
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: width - whiteColumns, y: 0, width: whiteColumns, height: height))
        return context.makeImage()
    }

    /// The JPEG of `image`, with `exif` if given.
    public static func jpeg(_ image: CGImage, exif: Exif? = nil, quality: Double = 0.9) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        var properties: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        if let exif {
            properties[kCGImagePropertyTIFFDictionary] = [
                kCGImagePropertyTIFFMake: exif.make, kCGImagePropertyTIFFModel: exif.model,
            ]
            properties[kCGImagePropertyExifDictionary] = [
                kCGImagePropertyExifLensModel: exif.lens, kCGImagePropertyExifExposureTime: exif.exposureTime,
                kCGImagePropertyExifFNumber: exif.fNumber, kCGImagePropertyExifISOSpeedRatings: [exif.iso],
                kCGImagePropertyExifFocalLength: exif.focalLength,
                kCGImagePropertyExifDateTimeOriginal: exif.taken,
            ]
            if let area = exif.subjectArea {
                var dictionary = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
                dictionary[kCGImagePropertyExifSubjectArea] = area
                properties[kCGImagePropertyExifDictionary] = dictionary
            }
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    /// A JPEG of one color, `width` by `height`, with what a camera writes of it.
    public static func writeJPEG(
        width: Int, height: Int, color: Color, exif: Exif? = Exif(), blackColumns: Int = 0, whiteColumns: Int = 0,
        to url: URL
    ) throws {
        guard
            let image = image(
                width: width, height: height, color: color, blackColumns: blackColumns, whiteColumns: whiteColumns),
            let data = jpeg(image, exif: exif)
        else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url)
    }

    /// An animated GIF, `width` by `height`, a frame of each of `colors` in turn, each shown a tenth of a second.
    public static func writeGIF(width: Int, height: Int, colors: [Color], to url: URL) throws {
        guard
            let destination = CGImageDestinationCreateWithURL(
                url as CFURL, UTType.gif.identifier as CFString, colors.count, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationSetProperties(
            destination,
            [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        for color in colors {
            guard let frame = image(width: width, height: height, color: color) else {
                throw CocoaError(.fileWriteUnknown)
            }
            CGImageDestinationAddImage(
                destination, frame,
                [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.1]] as CFDictionary)
        }
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    }

    /// A DNG, `width` by `height`: a camera's RAW file, its data `raw`'s color as linear RGB (a LinearRaw DNG, which
    /// needs no demosaicing), with a JPEG of `embedded`'s color in it, `embeddedWidth` wide, as cameras put one in.
    /// `camera`: the camera it says took it; "Unknown" for one macOS can't render, which writes no DNG tags. `xmp`: an XMP
    /// packet of its own, as Lightroom writes a DNG's edits into it.
    public static func dng(
        width: Int, height: Int, raw: Color, embedded: Color, embeddedWidth: Int, make: String = "File Trail",
        model: String = "Test Camera", xmp: String? = nil
    ) -> Data? {
        let embeddedHeight = max(1, embeddedWidth * height / width)
        guard let preview = image(width: embeddedWidth, height: embeddedHeight, color: embedded),
            let jpeg = jpeg(preview)
        else { return nil }
        var tiff = TIFFWriter()
        // The RAW data: 16 bits a sample, three samples a pixel, linear.
        var pixels = Data(capacity: width * height * 6)
        let samples = [raw.red, raw.green, raw.blue].map { UInt16(($0 * 65535).rounded()) }
        var row = Data(capacity: width * 6)
        for _ in 0..<width {
            for sample in samples { row.append(contentsOf: withUnsafeBytes(of: sample.littleEndian, Array.init)) }
        }
        for _ in 0..<height { pixels.append(row) }
        let rawOffset = tiff.append(pixels)
        let jpegOffset = tiff.append(jpeg)
        let neutral: [(UInt32, UInt32)] = [(1, 1), (1, 1), (1, 1)]
        // XYZ to linear sRGB under D65: the camera "sees" sRGB, so its data is the picture's color.
        let matrix: [(Int32, Int32)] = [
            (32406, 10000), (-15372, 10000), (-4986, 10000), (-9689, 10000), (18758, 10000), (415, 10000),
            (557, 10000), (-2040, 10000), (10570, 10000),
        ]
        let rawIFD: [TIFFWriter.Entry] = [
            .long(254, [0]), .long(256, [UInt32(width)]), .long(257, [UInt32(height)]), .short(258, [16, 16, 16]),
            .short(259, [1]), .short(262, [34892]), .long(273, [UInt32(rawOffset)]), .short(277, [3]),
            .long(278, [UInt32(height)]), .long(279, [UInt32(pixels.count)]), .short(284, [1]),
            .long(50717, [65535]),
        ]
        let rawIFDOffset = tiff.appendIFD(rawIFD, next: 0)
        var main: [TIFFWriter.Entry] = [
            .long(254, [1]), .long(256, [UInt32(embeddedWidth)]), .long(257, [UInt32(embeddedHeight)]),
            .short(258, [8, 8, 8]), .short(259, [7]), .short(262, [6]), .ascii(271, make), .ascii(272, model),
            .long(273, [UInt32(jpegOffset)]), .short(274, [1]), .short(277, [3]), .long(278, [UInt32(embeddedHeight)]),
            .long(279, [UInt32(jpeg.count)]), .long(330, [UInt32(rawIFDOffset)]),
        ]
        if let xmp { main.append(.bytes(700, Array(xmp.utf8))) }
        if make != "Unknown" {
            main += [
                .bytes(50706, [1, 4, 0, 0]), .bytes(50707, [1, 1, 0, 0]), .ascii(50708, "\(make) \(model)"),
                .srational(50721, matrix), .rational(50728, neutral), .short(50778, [21]),
            ]
        }
        tiff.finish(firstIFD: main)
        return tiff.data
    }

    /// Writes `dng(…)` to `url`.
    public static func writeDNG(
        width: Int, height: Int, raw: Color, embedded: Color, embeddedWidth: Int, make: String = "File Trail",
        xmp: String? = nil, to url: URL
    ) throws {
        guard
            let data = dng(
                width: width, height: height, raw: raw, embedded: embedded, embeddedWidth: embeddedWidth, make: make,
                xmp: xmp)
        else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url)
    }

    /// The color at the middle of `image`, drawn in sRGB.
    public static func middleColor(of image: CGImage) -> Color? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: space,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
            let middle = image.cropping(
                to: CGRect(x: image.width / 2, y: image.height / 2, width: 1, height: 1))
        else { return nil }
        context.draw(middle, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        guard let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        return Color(Double(bytes[0]) / 255, Double(bytes[1]) / 255, Double(bytes[2]) / 255)
    }
}

/// A little-endian TIFF written in one pass: the data first, then the IFDs, the first one's place in the header.
private struct TIFFWriter {
    enum Entry {
        case short(UInt16, [UInt16])
        case long(UInt16, [UInt32])
        case bytes(UInt16, [UInt8])
        case ascii(UInt16, String)
        case rational(UInt16, [(UInt32, UInt32)])
        case srational(UInt16, [(Int32, Int32)])

        var tag: UInt16 {
            switch self {
            case .short(let tag, _), .long(let tag, _), .bytes(let tag, _), .ascii(let tag, _), .rational(let tag, _),
                .srational(let tag, _):
                tag
            }
        }

        /// The field's type, its count and its bytes.
        var field: (type: UInt16, count: Int, bytes: [UInt8]) {
            func le<T: FixedWidthInteger>(_ value: T) -> [UInt8] { withUnsafeBytes(of: value.littleEndian, Array.init) }
            switch self {
            case .short(_, let values): return (3, values.count, values.flatMap(le))
            case .long(_, let values): return (4, values.count, values.flatMap(le))
            case .bytes(_, let values): return (1, values.count, values)
            case .ascii(_, let text):
                let bytes = Array(text.utf8) + [0]
                return (2, bytes.count, bytes)
            case .rational(_, let values): return (5, values.count, values.flatMap { le($0.0) + le($0.1) })
            case .srational(_, let values): return (10, values.count, values.flatMap { le($0.0) + le($0.1) })
            }
        }
    }

    private(set) var data = Data([0x49, 0x49, 42, 0, 0, 0, 0, 0])

    /// Appends `bytes` on a word's boundary, and returns where they are.
    mutating func append(_ bytes: Data) -> Int {
        if data.count % 2 == 1 { data.append(0) }
        let offset = data.count
        data.append(bytes)
        return offset
    }

    /// Appends an IFD of `entries`, in their tags' order, with its larger values after it, and returns where it is.
    mutating func appendIFD(_ entries: [Entry], next: UInt32) -> Int {
        let sorted = entries.sorted { $0.tag < $1.tag }
        if data.count % 2 == 1 { data.append(0) }
        let start = data.count
        let ifdSize = 2 + sorted.count * 12 + 4
        var values = Data()
        var ifd = Data()
        func le<T: FixedWidthInteger>(_ value: T) -> [UInt8] { withUnsafeBytes(of: value.littleEndian, Array.init) }
        ifd.append(contentsOf: le(UInt16(sorted.count)))
        for entry in sorted {
            let field = entry.field
            ifd.append(contentsOf: le(entry.tag) + le(field.type) + le(UInt32(field.count)))
            if field.bytes.count <= 4 {
                ifd.append(contentsOf: field.bytes + [UInt8](repeating: 0, count: 4 - field.bytes.count))
            } else {
                if values.count % 2 == 1 { values.append(0) }
                ifd.append(contentsOf: le(UInt32(start + ifdSize + values.count)))
                values.append(contentsOf: field.bytes)
            }
        }
        ifd.append(contentsOf: le(next))
        data.append(ifd)
        data.append(values)
        return start
    }

    /// Writes the first IFD and points the header at it.
    mutating func finish(firstIFD: [Entry]) {
        let offset = appendIFD(firstIFD, next: 0)
        data.replaceSubrange(4..<8, with: withUnsafeBytes(of: UInt32(offset).littleEndian, Array.init))
    }
}
