import CoreGraphics
import FTFoundation
import Foundation
import ImageIO

/// What the Previews view knows of a picture before its preview comes, read from the file's header and never from its
/// pixels: its shape upright, which Rows lays the picture out by, the exposure its caption's details show, and the
/// rating and turn its XMP gives it (its sidecars' and its own); for a PDF, its first page's shape and how many pages it
/// has. A file whose data is in iCloud only is not read, so nothing is downloaded for it.
public struct PreviewFacts: Sendable, Hashable {
    /// Upright, in pixels (a PDF's page in points).
    public var width: Double
    public var height: Double
    /// "1/250 s · f/8 · ISO 100"; nil for a picture without them.
    public var exposure: String?
    /// A PDF's pages; nil for anything else.
    public var pages: Int?
    /// When the picture was taken, as its EXIF says, in milliseconds since 1970 (`DatesTaken`); nil without it.
    public var dateTakenMs: Int64?
    /// Its rating, as its XMP says (`XMPSummary`); nil for none.
    public var rating: XMPRating?
    /// The turn a sidecar gives a RAW, an EXIF orientation 1 to 8, in place of the RAW's own; nil where no sidecar
    /// turns it. The shape above is already turned by it.
    public var sidecarTurn: UInt8?

    public init(
        width: Double, height: Double, exposure: String? = nil, pages: Int? = nil, dateTakenMs: Int64? = nil,
        rating: XMPRating? = nil, sidecarTurn: UInt8? = nil
    ) {
        self.width = width
        self.height = height
        self.exposure = exposure
        self.pages = pages
        self.dateTakenMs = dateTakenMs
        self.rating = rating
        self.sidecarTurn = sidecarTurn
    }

    /// When the picture was taken; nil without it.
    public var dateTaken: Date? { dateTakenMs.flatMap(FileTime.date(milliseconds:)) }

    /// Width over height; nil for a shape that is none.
    public var aspect: Double? { width > 0 && height > 0 ? width / height : nil }

    /// The kinds of file whose facts are read.
    public enum Kind: Sendable {
        case picture, pdf
    }

    /// The kind of a file of this extension whose facts can be read: a picture or a PDF, as its category says; nil for
    /// any other.
    public static func kind(ofExtension fileExtension: String) -> Kind? {
        guard !fileExtension.isEmpty else { return nil }
        switch FileCategory.of(fileExtension: fileExtension, isFolder: false) {
        case .pictures: return .picture
        case .pdfs: return .pdf
        default: return nil
        }
    }

    /// What a read of a file's facts found.
    public enum Found: Sendable, Hashable {
        case facts(PreviewFacts)
        /// No picture or PDF, or one that can't be read.
        case none
        /// Its data is in iCloud only, and reading it would download it: it is read again once it may have come.
        case inCloudOnly
        /// The picture's own facts, read while a sidecar of it is in iCloud only, which reading would download: its
        /// shape, exposure and date for now, without what that sidecar says (its stars, a RAW's turn). Not kept as
        /// what the picture has: it is read again as a file in iCloud only is, and never kept on disk.
        case forNow(PreviewFacts)

        /// The facts it gives, final or for now.
        public var facts: PreviewFacts? {
            switch self {
            case .facts(let facts), .forNow(let facts): facts
            case .none, .inCloudOnly: nil
            }
        }
    }

    /// The facts of the file at `path`, whose sidecars are at `sidecars` (from the folder's names, `SidecarIndex`). A
    /// few hundred bytes of its header are read, for a large RAW too, and its sidecars, small files; nothing of a file
    /// in iCloud only. A picture's own XMP comes from the header already open, at no measurable cost. A sidecar in
    /// iCloud only (`inCloudOnly`, asked of the disk; a test's stands for one) isn't read either: the picture's facts
    /// without it are facts for now (`Found.forNow`). Only a sidecar whose contents are read (an XMP, a `.pp3`) holds
    /// them back so: one only named (an editing app's file, a camera's thumbnail) says the same in iCloud as here.
    public static func find(
        _ path: String, sidecars: [String] = [],
        inCloudOnly: (String) -> Bool = { QuickLookThumbnailRenderer.isInCloudOnly($0) }
    ) -> Found {
        guard let kind = kind(ofExtension: String(NodePath.extname(path).dropFirst())) else { return .none }
        var info = stat()
        guard stat(path, &info) == 0 else { return .none }
        guard info.st_flags & UInt32(SF_DATALESS) == 0 else { return .inCloudOnly }
        let url = DiskPath(path).url(isDirectory: false)
        switch kind {
        case .picture:
            let here = sidecars.filter { !(readsContents(ofSidecar: $0) && inCloudOnly($0)) }
            guard let facts = picture(url, name: NodePath.basename(path), sidecars: here) else { return .none }
            return here.count == sidecars.count ? .facts(facts) : .forNow(facts)
        case .pdf:
            return pdf(url).map(Found.facts) ?? .none
        }
    }

    private static func picture(_ url: URL, name: String, sidecars: [String]) -> PreviewFacts? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, options) as? [CFString: Any],
            let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
            let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue, width > 0, height > 0
        else { return nil }
        let xmp = xmpSummary(of: source, name: name, sidecars: sidecars)
        // Orientations 5 to 8 turn the picture a quarter: it is shown the other way round. A sidecar's turn of a RAW
        // takes the place of the RAW's own.
        let orientation =
            xmp?.orientation.map(Int.init) ?? (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        let turned = (5...8).contains(orientation)
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let iso = (exif?[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber])?.first?.intValue
        let exposure = PreviewCaptionText.exposure(
            seconds: (exif?[kCGImagePropertyExifExposureTime] as? NSNumber)?.doubleValue,
            fNumber: (exif?[kCGImagePropertyExifFNumber] as? NSNumber)?.doubleValue, iso: iso)
        return PreviewFacts(
            width: turned ? height : width, height: turned ? width : height, exposure: exposure,
            dateTakenMs: DatesTaken.taken(fromExif: exif).flatMap { DatesTaken.milliseconds(local: $0.local) },
            rating: xmp?.rating, sidecarTurn: xmp?.orientation)
    }

    /// Whether the sidecar at `path` is read for what it says: an XMP, or another app's that is (`OtherSidecars`).
    static func readsContents(ofSidecar path: String) -> Bool {
        let fileExtension = (NodePath.basename(path) as NSString).pathExtension
        return fileExtension.lowercased() == "xmp" || OtherSidecars.readsText(extension: fileExtension)
    }

    /// What the picture's sidecars and its own XMP say, put together; nil where neither says anything.
    static func xmpSummary(of source: CGImageSource, name: String, sidecars: [String]) -> XMPSummary? {
        var packets: [XMPPacket] = sidecars.compactMap { path in
            let name = NodePath.basename(path)
            let fields =
                (name as NSString).pathExtension.lowercased() == "xmp"
                ? XMPReader.sidecar(at: path) : XMPLookup.otherSidecar(at: path)
            return fields.map { XMPPacket(origin: .sidecar(name), fields: $0) }
        }
        if let own = XMPReader.embedded(in: source) { packets.append(XMPPacket(origin: .file, fields: own)) }
        guard !packets.isEmpty else { return nil }
        let isRaw = PicturePreviewRenderer.isRaw(extension: String(NodePath.extname(name).dropFirst()))
        let summary = XMPSummary(packets: packets, pictureName: name, isRaw: isRaw)
        return summary.isEmpty ? nil : summary
    }

    /// The stamp of a picture's sidecars as the folder read gave them: their names, times and sizes, hashed (FNV-1a),
    /// so a sidecar changed, added or removed reads the picture's facts again; 0 for none.
    public static func sidecarsStamp(_ sidecars: [DirectoryEntry]) -> UInt64 {
        guard !sidecars.isEmpty else { return 0 }
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        func mix(_ byte: UInt8) {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        func mix(_ value: Int64?) {
            var bits = UInt64(bitPattern: value ?? Int64.min)
            for _ in 0..<8 {
                mix(UInt8(truncatingIfNeeded: bits))
                bits >>= 8
            }
        }
        for sidecar in sidecars {
            for byte in sidecar.name.utf8 { mix(byte) }
            mix(0)
            mix(sidecar.modifiedMs)
            mix(sidecar.sizeBytes)
        }
        return hash == 0 ? 1 : hash
    }

    private static func pdf(_ url: URL) -> PreviewFacts? {
        guard let document = CGPDFDocument(url as CFURL), document.numberOfPages > 0,
            let page = document.page(at: 1)
        else { return nil }
        let box = page.getBoxRect(.cropBox)
        let turned = (page.rotationAngle / 90) % 2 != 0
        guard box.width > 0, box.height > 0 else { return nil }
        return PreviewFacts(
            width: Double(turned ? box.height : box.width), height: Double(turned ? box.width : box.height),
            pages: document.numberOfPages)
    }
}
