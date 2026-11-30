// What the status bar lets go of where the pane is narrow, and in what order
import AppKit
import FTFoundation
import Testing

@testable import FTAppKit

@MainActor
struct StatusBarGiveWayTests {
    /// A status bar of the Previews view in a folder with sidecars, at `width`, laid out.
    private func bar(width: Double) -> PathBarRowView {
        let bar = PathBarRowView(frame: NSRect(x: 0, y: 0, width: width, height: 28))
        bar.path = "/Users/someone/Pictures/2026 Shoot"
        bar.showsSizeSlider = true
        bar.previewLook = .defaults
        bar.sidecarMode = .fold
        bar.statusText = "3 of 120 selected · 24.6 MB"
        bar.layoutSubtreeIfNeeded()
        return bar
    }

    private func shown(_ bar: PathBarRowView) -> [String] {
        var parts: [String] = []
        if !bar.sidecarControl.isHidden { parts.append("sidecars") }
        if !bar.previewControls.isHidden, bar.previewControls.showsCaptions { parts.append("captions") }
        if !bar.previewControls.isHidden, bar.previewControls.showsLayout { parts.append("layout") }
        if !bar.sizeSlider.isHidden { parts.append("slider") }
        if !bar.status.isHidden, !bar.status.stringValue.isEmpty { parts.append(bar.status.stringValue) }
        return parts
    }

    // Wide, everything shows; narrower, the sidecars' button goes first, then the captions, the layout and the
    // slider, then the status text's details, then the status text; the path keeps its room throughout, and nothing
    // overlaps it.
    @Test func controlsGiveWayInOrderBeforeThePathAndTheCount() {
        let full = "3 of 120 selected · 24.6 MB"
        let all = ["sidecars", "captions", "layout", "slider", full]
        #expect(shown(bar(width: 1400)) == all)
        var seen: [[String]] = []
        for width in stride(from: 1400.0, through: 120, by: -10) {
            let bar = bar(width: width)
            let now = shown(bar)
            if seen.last != now { seen.append(now) }
            // Nothing is drawn over the path.
            for view in [bar.sizeSlider, bar.previewControls, bar.sidecarControl] as [NSView] where !view.isHidden {
                #expect(view.frame.minX >= bar.pathBar.frame.maxX, "\(width)")
            }
        }
        #expect(
            seen == [
                all, ["captions", "layout", "slider", full], ["layout", "slider", full], ["slider", full], [full],
                ["3 of 120 selected"], [],
            ])
    }

    // The status text the pane gives is kept whole: widened again, the bar shows it whole again, and the size the
    // slider would show doesn't show while the slider has given way.
    @Test func theStatusTextComesBackWholeAndTheSizeWaitsForItsSlider() {
        let bar = bar(width: 300)
        #expect(bar.sizeSlider.isHidden && bar.sliderGaveWay)
        bar.flashSizeValue()
        #expect(bar.sizeLabel.isHidden)
        bar.setFrameSize(NSSize(width: 1400, height: 28))
        bar.layoutSubtreeIfNeeded()
        #expect(bar.status.stringValue == "3 of 120 selected · 24.6 MB" && !bar.sizeSlider.isHidden)
        bar.statusText = "120 items"
        bar.layoutSubtreeIfNeeded()
        #expect(bar.status.stringValue == "120 items")
    }

    // One button each: the sidecars' is pressed while they fold, and a click turns it; the layout's shows the layout
    // and a click gives the other.
    @Test func theSidecarsAndTheLayoutAreOneButtonEach() {
        let bar = bar(width: 1400)
        var chosen: [SidecarMode] = []
        bar.sidecarControl.onChange = { chosen.append($0) }
        #expect(bar.sidecarControl.segments.segmentCount == 1 && bar.sidecarControl.isFolded)
        bar.sidecarControl.toggle()
        #expect(chosen == [.files])
        bar.sidecarMode = .files
        #expect(!bar.sidecarControl.isFolded)
        var looks: [PreviewLook] = []
        bar.previewControls.onChange = { looks.append($0) }
        #expect(bar.previewControls.layoutControl.segmentCount == 1)
        bar.previewControls.toggleLayout()
        #expect(looks.map(\.layout) == [PreviewLook.defaults.layout == .grid ? .rows : .grid])
    }
}
