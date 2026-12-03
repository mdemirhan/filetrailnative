// What the status bar lets go of where the pane is narrow, and in what order
import AppKit
import FTFoundation
import Testing

@testable import FTAppKit

@MainActor
struct StatusBarGiveWayTests {
    /// A status bar of Preview Grid in a folder with sidecars, at `width`, laid out.
    private func bar(width: Double, available: String? = nil) -> PathBarRowView {
        let bar = PathBarRowView(frame: NSRect(x: 0, y: 0, width: width, height: 28))
        bar.path = "/Users/someone/Pictures/2026 Shoot"
        bar.showsSizeSlider = true
        bar.previewLook = PreviewLooks.defaults.grid
        bar.sidecarMode = .fold
        bar.sidecarsOffered = true
        bar.statusLine = .init(
            text: "3 of 120 selected", size: .size(sizeBytes: 2_400_000, canRefresh: true), available: available)
        bar.layoutSubtreeIfNeeded()
        return bar
    }

    private func shown(_ bar: PathBarRowView) -> [String] {
        var parts: [String] = []
        if !bar.previewOptions.isHidden { parts.append("options") }
        if !bar.sizeSlider.isHidden { parts.append("slider") }
        if !bar.status.isHidden, !bar.status.stringValue.isEmpty { parts.append(bar.status.stringValue) }
        if !bar.refreshButton.isHidden { parts.append("refresh") }
        if !bar.availableField.isHidden { parts.append("available") }
        return parts
    }

    // Wide, everything shows; narrower, the options go first, then the slider, then the status text's details (the size
    // and its refresh button among them), then the status text; the path keeps its room throughout, and nothing
    // overlaps it.
    @Test func controlsGiveWayInOrderBeforeThePathAndTheCount() {
        let full = "3 of 120 selected · 2.4 MB"
        let all = ["options", "slider", full, "refresh"]
        #expect(shown(bar(width: 1400)) == all)
        var seen: [[String]] = []
        for width in stride(from: 1400.0, through: 120, by: -10) {
            let bar = bar(width: width)
            let now = shown(bar)
            if seen.last != now { seen.append(now) }
            // Nothing is drawn over the path.
            for view in [bar.sizeSlider, bar.previewOptions, bar.refreshButton] as [NSView] where !view.isHidden {
                #expect(view.frame.minX >= bar.pathBar.frame.maxX, "\(width)")
            }
            // The refresh button is right after the size, short of the controls at the right.
            if !bar.refreshButton.isHidden {
                #expect(bar.refreshButton.frame.minX >= bar.status.frame.maxX, "\(width)")
                for view in [bar.sizeSlider, bar.previewOptions] as [NSView] where !view.isHidden {
                    #expect(bar.refreshButton.frame.maxX <= view.frame.minX, "\(width)")
                }
            }
        }
        #expect(
            seen == [
                all, ["slider", full, "refresh"], [full, "refresh"], ["3 of 120 selected"], [],
            ])
    }

    // The room left on the disk goes first of the details, before the size and its refresh button; whatever shows is
    // never cut short: the text the give-way let stay whole has its whole width.
    @Test func theRoomLeftGoesFirstAndWhatShowsIsWhole() {
        let full = "3 of 120 selected · 2.4 MB"
        var seen: [[String]] = []
        for width in stride(from: 1400.0, through: 120, by: -5) {
            let bar = bar(width: width, available: "1.3 TB available")
            let now = shown(bar)
            if seen.last != now { seen.append(now) }
            if !bar.status.isHidden, !bar.status.stringValue.isEmpty {
                let text = textExtent(bar.status.stringValue, bar.status.font)
                #expect(bar.status.frame.width >= text - 0.5, "\(width): \(bar.status.stringValue)")
            }
            if !bar.availableField.isHidden {
                #expect(bar.availableField.frame.minX >= bar.refreshButton.frame.maxX, "\(width)")
            }
        }
        #expect(
            seen == [
                ["options", "slider", full, "refresh", "available"], ["slider", full, "refresh", "available"],
                [full, "refresh", "available"], [full, "refresh"], ["3 of 120 selected"], [],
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
        #expect(bar.status.stringValue == "3 of 120 selected · 2.4 MB" && !bar.sizeSlider.isHidden)
        bar.statusLine = .init(text: "120 items")
        bar.layoutSubtreeIfNeeded()
        #expect(bar.status.stringValue == "120 items" && bar.refreshButton.isHidden)
    }

    // The size's place: Calculate size after the count's dot, the refresh button after a size a folder in it was
    // measured for, none after one that wasn't; each runs its action and gives the keyboard back to the list.
    @Test func theSizePlaceOffersCalculateAndRefresh() {
        let bar = bar(width: 1400)
        var asked: [String] = []
        bar.onCalculateSize = { asked.append("calculate") }
        bar.onRecalculateSize = { asked.append("recalculate") }
        bar.onStopSize = { asked.append("stop") }
        bar.onFocusContent = { asked.append("focus") }
        bar.statusLine = .init(
            text: "120 items", size: .calculate(failure: nil), calculateTooltip: "Calculate the Size")
        bar.layoutSubtreeIfNeeded()
        #expect(bar.status.stringValue == "120 items ·")
        #expect(!bar.calculateLink.isHidden && bar.calculateLink.text == "Calculate size")
        #expect(bar.calculateLink.frame.minX > bar.status.frame.maxX)
        #expect(bar.calculateLink.toolTip == "Calculate the Size")
        #expect(bar.refreshButton.isHidden && bar.stopButton.isHidden)
        bar.calculateLink.onClick?()
        bar.statusLine = .init(text: "120 items", size: .calculate(failure: "EIO"))
        #expect(bar.calculateLink.toolTip == "Couldn\u{2019}t calculate: EIO")
        bar.statusLine = .init(text: "120 items", size: .size(sizeBytes: 3000, canRefresh: true))
        bar.layoutSubtreeIfNeeded()
        #expect(bar.status.stringValue == "120 items · 3.0 KB" && bar.calculateLink.isHidden)
        #expect(!bar.refreshButton.isHidden && bar.refreshButton.frame.minX >= bar.status.frame.maxX)
        bar.refreshButton.onClick?()
        bar.statusLine = .init(text: "120 items", size: .size(sizeBytes: 3000, canRefresh: false))
        bar.layoutSubtreeIfNeeded()
        #expect(bar.status.stringValue == "120 items · 3.0 KB" && bar.refreshButton.isHidden)
        #expect(asked == ["calculate", "focus", "recalculate", "focus"])
        // The bar's controls never take the keyboard.
        #expect(bar.stopButton.refusesFirstResponder && !bar.stopButton.acceptsFirstResponder)
        #expect(!bar.calculateLink.acceptsFirstResponder && !bar.refreshButton.acceptsFirstResponder)
    }

    // A measurement shows, "Calculating…" with Stop, only once it has run a moment, so a quick one shows only its
    // size; Stop runs its action, and says what it stops.
    @Test func aMeasurementShowsWithStopAfterAMoment() async {
        let bar = bar(width: 1400)
        var asked: [String] = []
        bar.onStopSize = { asked.append("stop") }
        // Other items than the size shown before (`sizeOf`): nothing of theirs stood there, so nothing stays.
        bar.statusLine = .init(text: "120 items", size: .calculating(waiting: false), sizeOf: 1)
        bar.layoutSubtreeIfNeeded()
        #expect(bar.status.stringValue == "120 items" && bar.stopButton.isHidden)
        #expect(
            await waitUntil {
                bar.layoutSubtreeIfNeeded()
                return bar.status.stringValue == "120 items · Calculating…" && !bar.stopButton.isHidden
            })
        #expect(bar.stopButton.frame.minX >= bar.status.frame.maxX)
        #expect(bar.stopButton.toolTip == "Stop Calculating")
        bar.stopButton.sendAction(bar.stopButton.action, to: bar.stopButton.target)
        #expect(asked == ["stop"])
        bar.statusLine = .init(text: "120 items", size: .calculating(waiting: true))
        bar.layoutSubtreeIfNeeded()
        #expect(bar.status.stringValue == "120 items · Waiting…" && bar.stopButton.toolTip == "Stop Waiting")
        bar.statusLine = .init(text: "120 items", size: .size(sizeBytes: 3000, canRefresh: true))
        bar.layoutSubtreeIfNeeded()
        #expect(bar.stopButton.isHidden && !bar.refreshButton.isHidden)
    }

    // Measured again, the same items keep what stood in the size's place until the measurement shows, so the line
    // stays still: the size without its refresh button, or Calculate size as plain text, neither of which can be
    // clicked meanwhile.
    @Test func whatStoodThereStaysUntilTheMeasurementShows() async {
        let bar = bar(width: 1400)
        bar.statusLine = .init(text: "120 items", size: .size(sizeBytes: 3000, canRefresh: true), sizeOf: 7)
        bar.layoutSubtreeIfNeeded()
        #expect(bar.status.stringValue == "120 items · 3.0 KB" && !bar.refreshButton.isHidden)
        bar.statusLine = .init(text: "120 items", size: .calculating(waiting: false), sizeOf: 7)
        bar.layoutSubtreeIfNeeded()
        #expect(bar.status.stringValue == "120 items · 3.0 KB")
        #expect(bar.refreshButton.isHidden && bar.stopButton.isHidden)
        #expect(
            await waitUntil {
                bar.layoutSubtreeIfNeeded()
                return bar.status.stringValue == "120 items · Calculating…" && !bar.stopButton.isHidden
            })
        // A folder not measured yet: Calculate size stays, as text, until the measurement shows.
        bar.statusLine = .init(text: "4 items", size: .calculate(failure: nil), sizeOf: 8)
        bar.layoutSubtreeIfNeeded()
        #expect(!bar.calculateLink.isHidden)
        bar.statusLine = .init(text: "4 items", size: .calculating(waiting: false), sizeOf: 8)
        bar.layoutSubtreeIfNeeded()
        #expect(bar.status.stringValue == "4 items · Calculate size")
        #expect(bar.calculateLink.isHidden && bar.stopButton.isHidden)
        #expect(
            await waitUntil {
                bar.layoutSubtreeIfNeeded()
                return bar.status.stringValue == "4 items · Calculating…"
            })
    }

    // One menu: the view's captions and how it shows sidecars, under headings as the toolbar's view menu has them,
    // what the pane shows checked. Choosing what is already chosen does nothing.
    @Test func theOptionsAreOneMenu() throws {
        let bar = bar(width: 1400)
        let options = bar.previewOptions
        var looks: [PreviewLook] = []
        var modes: [SidecarMode] = []
        options.onLook = { looks.append($0) }
        options.onSidecarMode = { modes.append($0) }
        #expect(options.button.pullsDown && options.button.menu?.items.first?.image != nil)
        #expect(options.headings == ["Captions", "Background", "Sidecar Files"])
        #expect(options.checkedTitles == ["Name", "Below", "Window", "Fold into Pictures"])
        try options.choose("Name")
        try options.choose("Fold into Pictures")
        #expect(looks.isEmpty && modes.isEmpty)
        try options.choose("Details")
        try options.choose("Show as Files")
        #expect(looks.map(\.caption) == [.details] && modes == [.files])
        // Over search results, Sidecar Files is still listed, dimmed, the pane's choice checked, and does nothing.
        bar.sidecarMode = .files
        bar.sidecarsOffered = false
        #expect(options.headings == ["Captions", "Background", "Sidecar Files"])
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
