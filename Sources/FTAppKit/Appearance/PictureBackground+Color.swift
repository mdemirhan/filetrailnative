// The color behind pictures in the Previews view and the viewer, and of what is written over it
import AppKit
import FTFoundation

extension PictureBackground {
    /// The color drawn behind pictures, the same in light and dark; nil for the window's own background.
    var color: NSColor? { white.map { NSColor(srgbRed: $0, green: $0, blue: $0, alpha: 1) } }

    /// White text written over it, at `alpha` over black (`lightTextAlpha`).
    func lightText(alpha: Double) -> NSColor { NSColor.white.withAlphaComponent(lightTextAlpha(alpha)) }
}
