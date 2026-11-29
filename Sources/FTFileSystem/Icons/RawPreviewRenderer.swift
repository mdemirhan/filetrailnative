import CoreGraphics
import FTFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers
import os

/// The Previews view's camera RAWs, read by ImageIO from the JPEG each holds when that is large enough (as its camera
/// shows it), and from its sensor's data otherwise; everything else (a JPEG, a HEIC, a PDF, a video, a RAW ImageIO
/// can't read) by Quick Look, as the other views have it.
///
/// Measured (`docs/records/previews-quick-look-and-imageio.md`): of RAWs, ImageIO brought a screen in twice as fast as
/// Quick Look on a first visit and a whole folder in 2.5 times as fast, and lost a third of a second a screen only on
/// a return Quick Look's cache still held. Of JPEGs and HEICs it gained a quarter on a first visit and lost about ten
/// times over on such a return, so they stay with Quick Look.
///
/// A file whose data is in iCloud only goes to Quick Look, which has the system's preview of it without downloading it.
public struct RawPreviewRenderer: ThumbnailRendering {
    private let quickLook: any ThumbnailRendering

    public init(quickLook: any ThumbnailRendering = QuickLookThumbnailRenderer()) {
        self.quickLook = quickLook
    }

    public func renderThumbnail(path: String, size: Int) async -> ThumbnailPicture? {
        let side = min(max(size, 16), 8192)
        // The RAW's own JPEG, read outside Swift's shared pool as its disk may have stopped answering; its sensor's
        // data, which takes hundreds of megabytes and every core for a while, as a large picture's decode does: two at
        // most at once.
        let embedded = await BlockingWork.run { () -> (picture: ThumbnailPicture?, url: URL?) in
            guard let url = Self.readable(path) else { return (nil, nil) }
            return (Self.embedded(url, side: side).flatMap(Self.picture), url)
        }
        if let picture = embedded.picture { return picture }
        if let url = embedded.url, !Task.isCancelled,
            let picture = await QuickLookThumbnailRenderer.decodes.run({ Self.sensor(url, side: side).flatMap(Self.picture) })
        {
            return picture
        }
        guard !Task.isCancelled else { return nil }
        return await quickLook.renderThumbnail(path: path, size: size)
    }

    /// The picture kept of `image`: at 8 bits a color, with its average color where it is opaque.
    private static func picture(_ image: CGImage) -> ThumbnailPicture? {
        guard let kept = QuickLookThumbnailRenderer.eightBitImage(image) else { return nil }
        let opaque = QuickLookThumbnailRenderer.isOpaque(kept)
        return ThumbnailPicture(
            cgImage: kept, isOpaque: opaque, averageColor: opaque ? PictureColor.average(of: kept) : nil)
    }

    /// The file's URL when it is a camera's RAW whose data is on this Mac; nil for anything else.
    static func readable(_ path: String) -> URL? {
        guard isRaw(extension: String(NodePath.extname(path).dropFirst())), !QuickLookThumbnailRenderer.isInCloudOnly(path)
        else { return nil }
        return QuickLookThumbnailRenderer.linkTarget(of: DiskPath(path).fileURL())
    }

    /// The RAW's own JPEG upright, its longer side at most `side`, when it has at least nine tenths of the pixels
    /// across asked for (never more than the RAW has); nil when it hasn't one that large, or ImageIO can't read it.
    /// Nothing of the sensor's data is decoded.
    static func embedded(_ url: URL, side: Int) -> CGImage? {
        guard let source = source(url) else { return nil }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let longest = max(
            properties?[kCGImagePropertyPixelWidth] as? Int ?? 0, properties?[kCGImagePropertyPixelHeight] as? Int ?? 0)
        let wanted = longest > 0 ? min(side, longest) : side
        // Neither of the keys that make a thumbnail from the image itself: only the one the file holds is taken.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: side,
            kCGImageSourceShouldCacheImmediately: true, kCGImageSourceDecodeRequest: kCGImageSourceDecodeToSDR,
        ]
        guard let own = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
            max(own.width, own.height) * 10 >= wanted * 9
        else { return nil }
        return own
    }

    /// The RAW's picture made from its sensor's data, upright, its longer side at most `side` and never larger than
    /// the image; nil when ImageIO can't read it.
    static func sensor(_ url: URL, side: Int) -> CGImage? {
        guard let source = source(url) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side, kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceDecodeRequest: kCGImageSourceDecodeToSDR,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    private static func source(_ url: URL) -> CGImageSource? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
            CGImageSourceGetCount(source) > 0
        else { return nil }
        return source
    }

    /// Whether files of the extension are a camera's RAW, found once per extension.
    static func isRaw(extension fileExtension: String) -> Bool {
        let lowered = fileExtension.lowercased()
        guard !lowered.isEmpty else { return false }
        if let known = raws.withLock({ $0[lowered] }) { return known }
        let raw = UTType(filenameExtension: lowered)?.conforms(to: .rawImage) == true
        raws.withLock { $0[lowered] = raw }
        return raw
    }

    private static let raws = OSAllocatedUnfairLock(initialState: [String: Bool]())
}
