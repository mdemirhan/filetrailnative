// The turns sidecars give RAWs, for the pictures made of them: a RAW turned in Lightroom shows turned
import CoreGraphics
import FTFoundation
import Foundation
import os

/// The turns sidecars give RAWs (`PreviewFacts.sidecarTurn`), as their facts are read, by path: the Previews view's
/// pictures of them are made turned, and kept on disk with the turn, so only a new turn makes one again. Only RAWs a
/// sidecar turns are in it, a few bytes each. Shared between the main thread, which learns the turns, and the threads
/// that make the pictures.
public final class SidecarTurns: Sendable {
    private let turns = OSAllocatedUnfairLock(initialState: [DiskPath: UInt8]())

    public init() {}

    /// The turn of the picture at `path`, an EXIF orientation 1 to 8; nil where no sidecar turns it.
    public func turn(ofPath path: String) -> UInt8? {
        turns.withLock { $0[DiskPath(path)] }
    }

    /// Takes in the turn of the picture at `path` (nil for none), and says whether it differs from the one known.
    @discardableResult
    public func set(_ turn: UInt8?, forPath path: String) -> Bool {
        let key = DiskPath(path)
        let usable = turn.flatMap { (1...8).contains($0) ? $0 : nil }
        return turns.withLock {
            guard $0[key] != usable else { return false }
            $0[key] = usable
            return true
        }
    }

    /// Forgets every turn (a test's start).
    public func removeAll() {
        turns.withLock { $0.removeAll() }
    }
}

/// The pictures of the views that read no facts (the Icons view's, the filmstrip's, the Info panel's): Quick Look's,
/// as ever, but for a RAW a sidecar beside it turns, which Quick Look doesn't know of: that one is made by ImageIO,
/// turned (`XMPLookup.turn`).
public struct SidecarTurnedRenderer: ThumbnailRendering {
    private let base: any ThumbnailRendering
    private let turned: PicturePreviewRenderer
    private let turn: @Sendable (String) -> UInt8?

    public init(
        base: any ThumbnailRendering = QuickLookThumbnailRenderer(),
        turn: @escaping @Sendable (String) -> UInt8? = { XMPLookup.turn(ofPicture: $0) }
    ) {
        self.base = base
        self.turn = turn
        turned = PicturePreviewRenderer(quickLook: base, turn: turn)
    }

    public func renderThumbnail(path: String, size: Int) async -> ThumbnailPicture? {
        let turn = self.turn
        guard PicturePreviewRenderer.isRaw(extension: String(NodePath.extname(path).dropFirst())),
            await BlockingWork.run({ turn(path) }) != nil
        else { return await base.renderThumbnail(path: path, size: size) }
        return await turned.renderThumbnail(path: path, size: size)
    }

    /// The version of a file's picture: its own, and for a RAW a sidecar turns, the turn, so a new turn makes its
    /// picture again and a sidecar rewritten with the same turn doesn't.
    public static func version(ofPath path: String) -> String? {
        guard let version = FileThumbnailService.fileVersion(ofPath: path) else { return nil }
        guard PicturePreviewRenderer.isRaw(extension: String(NodePath.extname(path).dropFirst())),
            let turn = XMPLookup.turn(ofPicture: path)
        else { return version }
        return "\(version):turn\(turn)"
    }
}

/// A picture turned as an EXIF orientation says, drawn anew: what ImageIO's own transform does to a picture of that
/// orientation, for a turn that comes from elsewhere (a sidecar).
public enum PictureTurn {
    /// `image`, stored as its file holds it, shown as `orientation` (1 to 8) says; nil where it can't be drawn.
    public static func turned(_ image: CGImage, orientation: UInt8) -> CGImage? {
        guard (1...8).contains(orientation) else { return nil }
        if orientation == 1 { return image }
        let (w, h) = (CGFloat(image.width), CGFloat(image.height))
        let quarter = orientation >= 5
        let (width, height) = quarter ? (image.height, image.width) : (image.width, image.height)
        let space =
            image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)
            ?? CGColorSpaceCreateDeviceRGB()
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        // In Core Graphics' coordinates, y up: where the stored picture's points go on the canvas.
        let transform: CGAffineTransform =
            switch orientation {
            case 2: CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: w, ty: 0)
            case 3: CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: w, ty: h)
            case 4: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: h)
            // Mirrored and turned a quarter left: the top left corner stays, the top right goes to the bottom left.
            case 5: CGAffineTransform(a: 0, b: -1, c: -1, d: 0, tx: h, ty: w)
            // A quarter right: the top left corner goes to the top right.
            case 6: CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: w)
            // Mirrored and turned a quarter right: the top left corner goes to the bottom right.
            case 7: CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0)
            // A quarter left: the top left corner goes to the bottom left.
            default: CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: h, ty: 0)
            }
        context.concatenate(transform)
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return context.makeImage()
    }
}
