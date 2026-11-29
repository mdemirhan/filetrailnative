// The Previews view's details line where a picture is narrow: whole facts left off its end, none cut short
import AppKit
import FTFoundation
import Testing

@testable import FTAppKit

@MainActor
@Suite struct PreviewCaptionFitTests {
    private func width(_ text: String) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: PreviewCaptionLabel.detailsFont]).width)
    }

    @Test func aLineThatFitsIsWhole() {
        let line = "1/125 s · f/10 · ISO 1600"
        #expect(PreviewCaptionLabel.fitted(line, width: width(line)) == line)
    }

    @Test func theLastFactsAreLeftOffWhereTheLineIsTooLong() {
        let line = "1/125 s · f/10 · ISO 1600"
        #expect(PreviewCaptionLabel.fitted(line, width: width(line) - 1) == "1/125 s · f/10")
        #expect(PreviewCaptionLabel.fitted(line, width: width("1/125 s · f/10") - 1) == "1/125 s")
    }

    @Test func theFirstFactStaysToBeCutWhereNothingElseFits() {
        #expect(PreviewCaptionLabel.fitted("1/125 s · f/10", width: 4) == "1/125 s")
        #expect(PreviewCaptionLabel.fitted("12 pages · 1.4 MB", width: 4) == "12 pages")
    }

    // A caption on top needs a picture wide enough for its name's start and a whole first fact; a narrower one shows
    // the picture alone.
    @Test func aCaptionOnTopNeedsAPictureWideEnoughForIt() {
        let least = PreviewItem.onTopLeastWidth
        #expect(PreviewItem.carriesCaptionOnTop(width: least))
        #expect(!PreviewItem.carriesCaptionOnTop(width: least - 1))
        // What it must hold fits: "1/125 s" beside the insets.
        let fact = ceil(("1/125 s" as NSString).size(withAttributes: [.font: PreviewCaptionLabel.detailsFont]).width)
        #expect(fact + 2 * CGFloat(PreviewPlaces.overInset) <= least)
    }
}
