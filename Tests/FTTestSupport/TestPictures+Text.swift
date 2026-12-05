import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

extension TestPictures {
    /// A picture of `lines` in large dark type on a light ground, one under another from its top left, each line
    /// `lineHeight` pixels tall: for the text a picture holds to be found in it (Live Text).
    public static func textPicture(
        lines: [String], width: Int = 1600, height: Int = 1000, lineHeight: CGFloat = 90
    ) -> CGImage? {
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.setFillColor(red: 0.95, green: 0.94, blue: 0.9, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let previous = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        defer { NSGraphicsContext.current = previous }
        let font = NSFont.systemFont(ofSize: lineHeight * 0.6, weight: .semibold)
        for (index, line) in lines.enumerated() {
            let top = CGFloat(height) * 0.06 + CGFloat(index) * lineHeight
            NSAttributedString(string: line, attributes: [.font: font, .foregroundColor: NSColor.black])
                .draw(at: NSPoint(x: CGFloat(width) * 0.05, y: CGFloat(height) - top - lineHeight * 0.75))
        }
        return context.makeImage()
    }

    /// Writes `textPicture` as a JPEG at `url`.
    public static func writeTextJPEG(
        lines: [String], width: Int = 1600, height: Int = 1000, to url: URL
    ) throws {
        guard let image = textPicture(lines: lines, width: width, height: height),
            let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(
            destination, image, [kCGImageDestinationLossyCompressionQuality: 0.92] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    }
}
