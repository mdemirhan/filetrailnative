// When the viewer makes a picture whole at its own pixels rather than the part shown: by the kind of picture, its size,
// the light above white and the Mac's memory
import CoreGraphics
import FTFoundation

/// A picture made whole at all its pixels, so a pan and any zoom need nothing more: made with `screen`, the picture of
/// the file made at the screen's size, which it is drawn over.
struct WholePicture: @unchecked Sendable {
    let picture: DecodedPicture
    /// The picture at the screen's size it was made for: a whole is drawn only over that version of the file.
    let screen: CGImage

    var bytes: Int { picture.bytes }
}

/// The rules for making a picture whole at its own pixels, measured on ten cameras' RAWs, JPEGs, HEICs and a TIFF of
/// 12 to 50 megapixels (2026-12-04, `docs/records/whole-pictures.md`): rendering a RAW whole takes 0.02 to 0.07 s more than at the screen's size up to 36
/// megapixels and 0.2 s at 45 to 50; a JPEG or a HEIC decoded whole takes no longer than at the screen's size.
/// What decides is the memory: what the whole keeps (4 bytes a pixel, 8 with the light above white), and, for a large
/// RAW, the 2 to 3.4 GB its rendering takes while it runs.
struct PictureWholeRules: Equatable, Sendable {
    /// A RAW of more pixels than this (light above white counted twice) is large: its rendering whole took 2.1 to 3.4 GB
    /// while it ran (a 45 MP Nikon D850 3.4 GB, a 50 MP Sony A1 2.6 GB), against 1.0 to 1.6 GB for the cameras of 36 MP
    /// and fewer (a 36.2 MP Nikon D810 1.1 GB).
    var largeRawPixels: CGFloat = 37_000_000
    /// The Mac's memory from which a large RAW is rendered whole, for one of up to `largeRawMemoryPixels`; below it,
    /// it has areas made. A larger RAW needs as much more as it has pixels more: measured to 50 MP, the memory a
    /// rendering takes grows with them (a 100 MP RAW needs 32 GB).
    var largeRawMemory: UInt64 = 16 << 30
    var largeRawMemoryPixels: CGFloat = 50_000_000
    /// A picture other than a RAW of more pixels than this has areas made: a panorama of 150 megapixels decoded whole
    /// took 600 MB, and as much again while it was decoded.
    var largePicturePixels: CGFloat = 50_000_000
    /// The longest side the GPU draws as one picture, on every Mac.
    var longestSide: CGFloat = 16_384
    /// Zoomed in to this share of its pixels or more, a large RAW has the area shown made first (0.35 s against
    /// 0.64 s whole, a 50 MP A1), then the whole; below it, an area takes nearly as long as the whole.
    var areaFirstShare: CGFloat = 0.5
    /// How long a picture rests before its whole is asked for after its area, or fitted with More, and before a whole
    /// made fitted is drawn: a step before then begins no rendering that couldn't be stopped, and hands nothing to the
    /// screen.
    var rest: Duration = .milliseconds(500)

    /// The pixels `header` is counted as: twice its own when made with the light above white, which takes 8 bytes a
    /// pixel.
    func pixels(_ header: PictureHeader, hdr: Bool) -> CGFloat {
        header.pixelSize.width * header.pixelSize.height * (hdr ? 2 : 1)
    }

    /// Whether a picture may be made whole at all on a Mac with `physicalMemory`: a still picture the system reads,
    /// no longer on a side than the GPU draws, a RAW unless large on a Mac of less memory, any other up to
    /// `largePicturePixels`. `hdr`: made with the light above white.
    func allows(_ header: PictureHeader, hdr: Bool, physicalMemory: UInt64) -> Bool {
        guard header.frames == 1, header.readsInImageIO else { return false }
        let size = header.pixelSize
        guard size.width > 0, size.height > 0, max(size.width, size.height) <= longestSide else { return false }
        if header.isRaw {
            let pixels = pixels(header, hdr: hdr)
            guard pixels > largeRawPixels else { return true }
            let needed = Double(largeRawMemory) * max(1, Double(pixels / largeRawMemoryPixels))
            return Double(physicalMemory) >= needed
        }
        return size.width * size.height <= largePicturePixels
    }

    /// Whether a whole shows more than the picture made at the screen's size, `longestSide` pixels on its longer side:
    /// one made at its own size already needs none.
    static func addsToScreen(_ header: PictureHeader, longestSide: Int) -> Bool {
        max(header.pixelSize.width, header.pixelSize.height) > CGFloat(longestSide) * 1.05
    }

    /// Whether the area shown goes before the whole: a large RAW zoomed in to `areaFirstShare` of its pixels or more.
    func areaFirst(_ header: PictureHeader, hdr: Bool, shown: CGFloat) -> Bool {
        header.isRaw && pixels(header, hdr: hdr) > largeRawPixels && shown >= areaFirstShare
    }

}

extension PictureHeader {
    /// Whether its pictures are made with the light above white it holds, for a display that shows it (`hdr`).
    func madeHDR(_ hdr: Bool) -> Bool { hdr && holdsHDR }
}
