import CoreGraphics
import FTFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers
import os

/// What the Previews view knows of a picture before its preview comes, read from the file's header and never from its
/// pixels: its shape upright, which Rows lays the picture out by, and the exposure its caption's details show; for a
/// PDF, its first page's shape and how many pages it has. A file whose data is in iCloud only is not read, so nothing
/// is downloaded for it.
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

    public init(
        width: Double, height: Double, exposure: String? = nil, pages: Int? = nil, dateTakenMs: Int64? = nil
    ) {
        self.width = width
        self.height = height
        self.exposure = exposure
        self.pages = pages
        self.dateTakenMs = dateTakenMs
    }

    /// When the picture was taken; nil without it.
    public var dateTaken: Date? { dateTakenMs.flatMap(FileTime.date(milliseconds:)) }

    /// Width over height; nil for a shape that is none.
    public var aspect: Double? { width > 0 && height > 0 ? width / height : nil }

    /// The kinds of file whose facts are read.
    public enum Kind: Sendable {
        case picture, pdf
    }

    /// The kind of a file of this extension whose facts can be read, found once per extension; nil for any other.
    public static func kind(ofExtension fileExtension: String) -> Kind? {
        let lowered = fileExtension.lowercased()
        guard !lowered.isEmpty else { return nil }
        if let known = kinds.withLock({ $0[lowered] }) { return known.kind }
        let type = UTType(filenameExtension: lowered)
        let kind: Kind? =
            type?.conforms(to: .pdf) == true ? .pdf : type?.conforms(to: .image) == true ? .picture : nil
        kinds.withLock { $0[lowered] = KnownKind(kind: kind) }
        return kind
    }

    private struct KnownKind: Sendable {
        var kind: Kind?
    }

    private static let kinds = OSAllocatedUnfairLock(initialState: [String: KnownKind]())

    /// What a read of a file's facts found.
    public enum Found: Sendable, Hashable {
        case facts(PreviewFacts)
        /// No picture or PDF, or one that can't be read.
        case none
        /// Its data is in iCloud only, and reading it would download it: it is read again once it may have come.
        case inCloudOnly
    }

    /// The facts of the file at `path`. A few hundred bytes of its header are read, for a large RAW too; nothing of a
    /// file in iCloud only.
    public static func find(_ path: String) -> Found {
        guard let kind = kind(ofExtension: String(NodePath.extname(path).dropFirst())) else { return .none }
        var info = stat()
        guard stat(path, &info) == 0 else { return .none }
        guard info.st_flags & UInt32(SF_DATALESS) == 0 else { return .inCloudOnly }
        let url = DiskPath(path).url(isDirectory: false)
        let facts: PreviewFacts?
        switch kind {
        case .picture: facts = picture(url)
        case .pdf: facts = pdf(url)
        }
        return facts.map(Found.facts) ?? .none
    }

    private static func picture(_ url: URL) -> PreviewFacts? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, options) as? [CFString: Any],
            let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
            let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue, width > 0, height > 0
        else { return nil }
        // Orientations 5 to 8 turn the picture a quarter: it is shown the other way round.
        let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        let turned = (5...8).contains(orientation)
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let iso = (exif?[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber])?.first?.intValue
        let exposure = PreviewCaptionText.exposure(
            seconds: (exif?[kCGImagePropertyExifExposureTime] as? NSNumber)?.doubleValue,
            fNumber: (exif?[kCGImagePropertyExifFNumber] as? NSNumber)?.doubleValue, iso: iso)
        return PreviewFacts(
            width: turned ? height : width, height: turned ? width : height, exposure: exposure,
            dateTakenMs: DatesTaken.taken(fromExif: exif).flatMap { DatesTaken.milliseconds(local: $0.local) })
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
