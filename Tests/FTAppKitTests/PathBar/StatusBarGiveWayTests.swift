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
        bar.sidecarsOffered = true
        bar.statusText = "3 of 120 selected · 24.6 MB"
        bar.layoutSubtreeIfNeeded()
        return bar
    }

    private func shown(_ bar: PathBarRowView) -> [String] {
        var parts: [String] = []
        if !bar.previewOptions.isHidden { parts.append("options") }
        if !bar.sizeSlider.isHidden { parts.append("slider") }
        if !bar.status.isHidden, !bar.status.stringValue.isEmpty { parts.append(bar.status.stringValue) }
        return parts
    }

    // Wide, everything shows; narrower, the options go first, then the slider, then the status text's details, then the status text; the path keeps its room throughout, and nothing
    // overlaps it.
    @Test func controlsGiveWayInOrderBeforeThePathAndTheCount() {
        let full = "3 of 120 selected · 24.6 MB"
        let all = ["options", "slider", full]
        #expect(shown(bar(width: 1400)) == all)
        var seen: [[String]] = []
        for width in stride(from: 1400.0, through: 120, by: -10) {
            let bar = bar(width: width)
            let now = shown(bar)
            if seen.last != now { seen.append(now) }
            // Nothing is drawn over the path.
            for view in [bar.sizeSlider, bar.previewOptions] as [NSView] where !view.isHidden {
                #expect(view.frame.minX >= bar.pathBar.frame.maxX, "\(width)")
            }
        }
        #expect(
            seen == [
                all, ["slider", full], [full], ["3 of 120 selected"], [],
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

    // One menu, the layout's symbol on it: the layout, the captions and, in a folder with sidecars, how they show,
    // under headings as the toolbar's view menu has them, what the pane shows checked. Choosing what is already
    // chosen does nothing.
    @Test func theOptionsAreOneMenu() throws {
        let bar = bar(width: 1400)
        let options = bar.previewOptions
        var looks: [PreviewLook] = []
        var modes: [SidecarMode] = []
        options.onLook = { looks.append($0) }
        options.onSidecarMode = { modes.append($0) }
        #expect(options.button.pullsDown && options.button.menu?.items.first?.image != nil)
        #expect(options.headings == ["Layout", "Captions", "Sidecar Files"])
        #expect(options.checkedTitles == ["Grid", "Name", "Below", "Fold into Pictures"])
        try options.choose("Grid")
        try options.choose("Fold into Pictures")
        #expect(looks.isEmpty && modes.isEmpty)
        try options.choose("Rows")
        try options.choose("Show as Files")
        #expect(looks.map(\.layout) == [.rows] && modes == [.files])
        // Over search results, Sidecar Files is still listed, dimmed, the pane's choice checked, and does nothing.
        bar.sidecarMode = .files
        bar.sidecarsOffered = false
        #expect(options.headings == ["Layout", "Captions", "Sidecar Files"])
        #expect(options.checkedTitles.last == "Show as Files")
        let fold = try #require(options.button.menu?.items.first { $0.title == "Fold into Pictures" })
        #expect(!fold.isEnabled)
        options.choose(.sidecarsFolded)
        #expect(modes == [.files] && !bar.previewOptions.isHidden)
    }
}

extension PreviewOptionsButton {
    /// The menu's headings, in order.
    var headings: [String] { (button.menu?.items ?? []).filter(\.isSectionHeader).map(\.title) }
    /// The titles of what the menu checks, in order.
    var checkedTitles: [String] { (button.menu?.items ?? []).filter { $0.state == .on }.map(\.title) }

    /// Chooses the item titled `title`, as a click on it in the menu does.
    func choose(_ title: String) throws {
        let menu = try #require(button.menu)
        let item = try #require(menu.items.first { $0.title == title && $0.action != nil })
        menu.performActionForItem(at: menu.index(of: item))
    }
}
