import AppKit
import FTFoundation

/// The icons of favorites and locations and the eject, the system's symbols as Finder's; the headings and the
/// chevron are line icons drawn from SVG paths.
enum SidebarIcons {
    /// A heading's line icon, as an SVG path: 24-unit box, stroke 1.7, round caps and joins, no fill.
    enum Heading {
        case favorites
        case locations

        var path: String {
            switch self {
            case .favorites: "M12 4.5l2.2 4.45 4.9.7-3.55 3.46.84 4.89L12 15.7 7.6 18l.84-4.89L4.9 9.65l4.9-.7z"
            case .locations:
                "M5 7.5h14l1.5 4.5H3.5zM5.5 12h13l-1 5.5a1.5 1.5 0 0 1-1.47 1.23H7.97A1.5 1.5 0 0 1 6.5 17.5zM16.5 15.75h.01M13.5 15.75h.01"
            }
        }
    }

    static let headingStroke = 1.7

    /// Strokes a heading's icon into `rect` (a flipped context), in `color`.
    static func drawHeading(_ heading: Heading, in rect: NSRect, color: NSColor) {
        stroke(SVGPath.path(heading.path), box: 24, in: rect, width: headingStroke, color: color)
    }

    /// The symbol of a row under Locations: the startup disk has its own, and a share, which the list marks as a
    /// server, is a network place as in Finder.
    static func locationSymbolName(for icon: FavoriteIconID, path: String?) -> String {
        if path == "/" { return "internaldrive" }
        return icon == .server ? "network" : icon.symbolName
    }

    /// The symbol of a favorite: its own, or a folder's when it has none or the running macOS hasn't its own (a symbol
    /// saved on a later release), which would draw as nothing.
    @MainActor
    static func favoriteSymbolName(
        for icon: FavoriteIconID?, exists: @MainActor (String) -> Bool = SymbolGlyph.exists
    ) -> String {
        let name = (icon ?? .folder).symbolName
        return exists(name) ? name : FavoriteIconID.folder.symbolName
    }

    /// A symbol at a point size, a template that takes the color of whatever shows it.
    static func symbol(_ name: String, pointSize: Double) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: pointSize, weight: .regular))
    }

    /// Finder's eject symbol.
    static func drawEject(in rect: NSRect, color: NSColor) {
        SymbolGlyph.draw(CommandIcon.eject.symbolName, in: rect, color: color)
    }

    /// The disclosure chevron of rows, pointing right, in a 24-unit box; `rotation` turns it about the
    /// center of `rect` (90° when open).
    static func drawChevron(in rect: NSRect, color: NSColor, stroke width: Double, rotation: CGFloat) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        if rotation != 0 {
            let transform = NSAffineTransform()
            transform.translateX(by: rect.midX, yBy: rect.midY)
            transform.rotate(byRadians: rotation)
            transform.translateX(by: -rect.midX, yBy: -rect.midY)
            transform.concat()
        }
        stroke(SVGPath.path("M9.5 7l5 5-5 5"), box: 24, in: rect, width: width, color: color)
    }

    private static func stroke(_ path: NSBezierPath, box: Double, in rect: NSRect, width: Double, color: NSColor) {
        let scale = rect.width / box
        var transform = AffineTransform(translationByX: rect.minX, byY: rect.minY)
        transform.scale(x: scale, y: scale)
        path.transform(using: transform)
        path.lineWidth = width * scale
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        color.setStroke()
        path.stroke()
    }
}
