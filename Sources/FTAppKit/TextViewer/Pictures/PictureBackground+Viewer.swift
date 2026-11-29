// How the viewer draws and names the background behind pictures
import AppKit
import FTFoundation

extension PictureBackground {
    /// The name in the viewer's ⋯ menu.
    var viewerMenuTitle: String {
        switch self {
        case .window: "Window"
        case .neutralGrey: "Neutral Grey"
        case .black: "Black"
        }
    }

    /// The color behind a picture in the viewer; nil for the viewer's own background. Neutral grey is 18% of white's
    /// light, the photographer's middle grey, which sRGB writes as 46%: the same in light and dark.
    var viewerColor: NSColor? {
        switch self {
        case .window: nil
        case .neutralGrey: NSColor(srgbRed: 0.4614, green: 0.4614, blue: 0.4614, alpha: 1)
        case .black: .black
        }
    }
}
