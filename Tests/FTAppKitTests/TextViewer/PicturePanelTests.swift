import AppKit
import Testing

@testable import FTAppKit

/// What is drawn over a picture in the viewer.
@MainActor
struct PicturePanelTests {
    // Compare's caption has the top left and the histogram the top right; in a half too narrow for both side by side
    // the histogram goes under the caption, and back to the top once the caption is gone.
    @Test func theHistogramGoesUnderCompareCaptionWhereAHalfIsTooNarrowForBoth() {
        let panel = PicturePanel(frame: NSRect(x: 0, y: 0, width: 900, height: 600))
        panel.histogram.isHidden = false
        panel.caption.stringValue = "Candidate: DSC01234-final-edit.ARW"
        panel.caption.isHidden = false
        panel.layoutSubtreeIfNeeded()
        #expect(!panel.caption.frame.intersects(panel.histogram.frame))
        #expect(panel.histogram.frame.minY == PicturePanel.margin, "a wide half keeps both at the top")

        panel.frame.size.width = 420
        panel.layoutSubtreeIfNeeded()
        #expect(!panel.caption.frame.intersects(panel.histogram.frame))
        #expect(panel.histogram.frame.minY > panel.caption.frame.maxY)
        #expect(panel.histogram.frame.maxX == panel.bounds.maxX - PicturePanel.margin)

        panel.caption.isHidden = true
        panel.needsLayout = true
        panel.layoutSubtreeIfNeeded()
        #expect(panel.histogram.frame.minY == PicturePanel.margin)
    }
}
