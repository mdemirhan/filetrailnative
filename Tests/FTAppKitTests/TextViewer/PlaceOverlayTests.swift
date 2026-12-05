// The caption of an item shown with others: the stars just before the name, as the Previews view has them
import AppKit
import FTFoundation
import Testing

@testable import FTAppKit

@MainActor
@Suite struct PlaceOverlayTests {
    private func part<T: NSView>(_ overlay: PlaceOverlay, _ identifier: String, as type: T.Type) throws -> T {
        try #require(overlay.subviews.first { $0.accessibilityIdentifier() == identifier } as? T)
    }

    // On the picture's foot the name starts at the line's left, "★4" just before it; below the picture it is centred
    // and the stars stay at the picture's bottom left.
    @Test func theStarsSitJustBeforeTheNameOnThePicturesFoot() throws {
        let overlay = PlaceOverlay(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        overlay.look = PlaceOverlay.Look(
            captions: .name, captionPlace: .over, name: "IMG_0138.ARW", rating: .stars(4))
        overlay.picture = NSRect(x: 20, y: 20, width: 360, height: 240)
        overlay.layoutSubtreeIfNeeded()
        let name = try part(overlay, "several.caption", as: NSTextField.self)
        let stars = try part(overlay, "several.rating", as: NSView.self)
        #expect(name.alignment == .left)
        #expect(name.frame.minX == stars.frame.maxX + PreviewItem.markGap)
        #expect(abs(name.frame.midY - stars.frame.midY) <= 1)

        overlay.look.captionPlace = .under
        overlay.layoutSubtreeIfNeeded()
        #expect(name.alignment == .center)
        #expect(stars.frame.minX < name.frame.midX && stars.frame.maxY <= overlay.picture.maxY)
    }
}
