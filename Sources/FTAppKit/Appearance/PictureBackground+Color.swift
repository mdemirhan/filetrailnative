// The color behind pictures in the Previews view and the viewer
import AppKit
import FTFoundation

extension PictureBackground {
    /// The color drawn behind pictures, the same in light and dark; nil for the window's own background.
    var color: NSColor? { white.map { NSColor(srgbRed: $0, green: $0, blue: $0, alpha: 1) } }
}
