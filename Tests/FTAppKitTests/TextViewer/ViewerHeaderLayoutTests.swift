import AppKit
import FTFoundation
import Testing

@testable import FTAppKit

/// The bar over a file shown in place of its folder.
@MainActor
struct ViewerHeaderLayoutTests {
    private func state(_ name: String, _ index: Int, of count: Int) -> ViewerHeaderView.State {
        ViewerHeaderView.State(
            name: name, mode: .inPlace, isText: true, isEditing: false, isDirty: false, hasPreview: false,
            showsPreview: false, languageID: "plain", position: .init(index: index, count: count),
            settings: .defaults)
    }

    /// Two places on screen that are the same, whatever CGFloat and Double each made of the sum.
    private func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.01 }

    private func frame(_ id: String, in header: ViewerHeaderView) throws -> NSRect {
        try #require(header.subviews.first { $0.accessibilityIdentifier() == id && !$0.isHidden }, "\(id) shown").frame
    }

    private func closeButton(in header: ViewerHeaderView) throws -> NSButton {
        try #require(header.subviews.first { $0.accessibilityIdentifier() == "textViewer.close" } as? NSButton)
    }

    // Markdown's Source and Preview are in the ⋯ menu, checked as shown, so a bar too narrow for the switch still has
    // them; not while editing, nor for a file with no preview.
    @Test func theMenuHasSourceAndPreviewWhereTheBarCanLeaveThemOut() {
        let header = ViewerHeaderView(frame: NSRect(x: 0, y: 0, width: 320, height: ViewerHeaderView.height))
        var markdown = state("notes.md", 0, of: 1)
        markdown.hasPreview = true
        markdown.showsPreview = true
        header.update(markdown)
        header.layoutSubtreeIfNeeded()
        #expect(header.menuTitles.contains("Source") && header.menuTitles.contains("Preview"))
        markdown.isEditing = true
        header.update(markdown)
        #expect(!header.menuTitles.contains("Preview"))
        header.update(state("notes.txt", 0, of: 1))
        #expect(!header.menuTitles.contains("Preview"))
    }

    // Previous and Next come first, before the count and the name, and stay where they are from file to file: a
    // longer name or a count of more digits moved them when they came after the name, so the next click missed.
    @Test func thePreviousAndNextButtonsStayPutFromFileToFile() throws {
        let header = ViewerHeaderView(frame: NSRect(x: 0, y: 0, width: 640, height: ViewerHeaderView.height))
        header.update(state("abc.txt", 8, of: 26))
        header.layoutSubtreeIfNeeded()
        let previous = try frame("textViewer.previous", in: header)
        let next = try frame("textViewer.next", in: header)
        let name = try frame("textViewer.name", in: header)
        let position = try frame("textViewer.position", in: header)
        #expect(previous.maxX <= next.minX && next.maxX <= position.minX && position.maxX <= name.minX)

        header.update(state("a much longer file name than the first.markdown", 9, of: 26))
        header.layoutSubtreeIfNeeded()
        #expect(try frame("textViewer.previous", in: header) == previous)
        #expect(try frame("textViewer.next", in: header) == next)
        #expect(try frame("textViewer.name", in: header).minX > name.minX, "the name moves on for the wider count")
    }

    // The button that closes the viewer is the last at the right end, where it stays when Save comes and goes, and it
    // is never left out of a narrow bar.
    @Test func theCloseButtonStaysAtTheRightEndAndIsNeverLeftOut() throws {
        let header = ViewerHeaderView(frame: NSRect(x: 0, y: 0, width: 640, height: ViewerHeaderView.height))
        var plain = state("abc.txt", 8, of: 26)
        header.update(plain)
        header.layoutSubtreeIfNeeded()
        let close = try frame("textViewer.close", in: header)
        #expect(abs(close.maxX - (640 - 12)) < 0.5, "\(close)")
        #expect(try frame("textViewer.menu", in: header).maxX <= close.minX)
        let button = try closeButton(in: header)
        #expect(button.toolTip == "Close Viewer (Esc)")
        #expect(button.accessibilityLabel() == "Close Viewer")

        plain.isDirty = true
        plain.isEditing = true
        header.update(plain)
        header.layoutSubtreeIfNeeded()
        #expect(try frame("textViewer.save", in: header).maxX <= close.minX)
        #expect(try frame("textViewer.close", in: header) == close)

        header.setFrameSize(NSSize(width: 260, height: ViewerHeaderView.height))
        header.layoutSubtreeIfNeeded()
        #expect(abs(try frame("textViewer.close", in: header).maxX - (260 - 12)) < 0.5)
    }

    // Over a picture the bar shows the tools' symbols, in one group before the ⋯ menu, each key in its tooltip, and the
    // RAW's badge after the name; a narrow bar leaves them out before the steps to the other files, and the ⋯ menu
    // lists every tool for every file, dimmed where it doesn't apply.
    @Test func thePicturesToolsSitBeforeTheMenuAndGoFirstFromANarrowBar() throws {
        let header = ViewerHeaderView(frame: NSRect(x: 0, y: 0, width: 900, height: ViewerHeaderView.height))
        var picture = state("IMG_0001.CR3", 3, of: 40)
        picture.isText = false
        picture.pictureBar = .init(
            on: [.filmstrip, .histogram], enabled: Set(PictureTool.allCases), badge: "Embedded JPEG", rendering: true)
        picture.pictureMenu = true
        picture.keys.tools = [.viewerHistogram: "H", .viewerCompare: "C"]
        picture.filmstrip = .init(enabled: true, on: true)
        picture.tools = [
            .viewerHistogram: .init(enabled: true, on: true), .viewerRawPreview: .init(enabled: true, on: false),
        ]
        header.update(picture)
        header.layoutSubtreeIfNeeded()
        let tools = try PictureTool.allCases.map { try frame("textViewer.tool.\($0.rawValue)", in: header) }
        // Histogram, Warnings, Focus Peaking and Info together; Compare and Filmstrip together, a group's gap apart.
        let style = ViewerBarStyle.current
        #expect(
            near(tools[0].maxX + style.inGroupGap, tools[1].minX)
                && near(tools[1].maxX + style.inGroupGap, tools[2].minX)
                && near(tools[2].maxX + style.inGroupGap, tools[3].minX))
        #expect(near(tools[3].maxX + style.groupGap, tools[4].minX))
        #expect(near(tools[4].maxX + style.inGroupGap, tools[5].minX))
        #expect(try tools.last!.maxX <= frame("textViewer.menu", in: header).minX)
        #expect(try frame("textViewer.name", in: header).maxX <= frame("textViewer.badge", in: header).minX)
        let histogram = try #require(
            header.subviews.first { $0.accessibilityIdentifier() == "textViewer.tool.histogram" } as? NSButton)
        #expect(histogram.state == .on && histogram.toolTip == "Histogram (H)")
        let menu = try #require(
            (header.subviews.first { $0.accessibilityIdentifier() == "textViewer.menu" } as? NSPopUpButton)?.menu)
        let titles = menu.items.map { $0.attributedTitle?.string ?? $0.title }
        #expect(titles.contains("Histogram") && titles.contains("Filmstrip"))
        func item(_ title: String) -> NSMenuItem? {
            menu.items.first { ($0.attributedTitle?.string ?? $0.title).hasPrefix(title) }
        }
        #expect(item("Compare")?.isEnabled == false)
        #expect(item("Histogram")?.state == .on && item("Histogram")?.isEnabled == true)
        // Its keys are a menu's own while it is open, lined up as every menu's are; closed, it takes none.
        let pressedH = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                characters: "h", charactersIgnoringModifiers: "h", isARepeat: false, keyCode: 4))
        #expect(item("Histogram")?.keyEquivalent == "")
        #expect(!menu.performKeyEquivalent(with: pressedH))
        menu.delegate?.menuWillOpen?(menu)
        #expect(item("Histogram")?.keyEquivalent == "h" && item("Histogram")?.keyEquivalentModifierMask == [])
        menu.delegate?.menuDidClose?(menu)
        #expect(item("Histogram")?.keyEquivalent == "")
        // What a RAW shows is in the menu itself, under its heading, the choice checked; no Pictures submenu.
        #expect(item("Pictures") == nil)
        #expect(item("RAW Files Show") != nil && item("Embedded JPEG, Then RAW")?.state == .on)
        #expect(item("RAW Only")?.state == .off && item("RAW Only")?.submenu == nil)

        // Focus Peaking's button is the first left out as the bar narrows, before Rotate: ⌃P and the menu have it.
        func hidden(_ id: String) -> Bool? { header.subviews.first { $0.accessibilityIdentifier() == id }?.isHidden }
        var width = 900.0
        while width > 420, hidden("textViewer.tool.focusPeaking") == false {
            width -= 4
            header.setFrameSize(NSSize(width: width, height: ViewerHeaderView.height))
            header.layoutSubtreeIfNeeded()
        }
        #expect(width > 420 && hidden("textViewer.tool.focusPeaking") == true)
        #expect(hidden("textViewer.rotateRight") == false && hidden("textViewer.tool.exposureWarnings") == false)
        #expect(item("Focus Peaking") != nil)

        header.setFrameSize(NSSize(width: 420, height: ViewerHeaderView.height))
        header.layoutSubtreeIfNeeded()
        #expect(try frame("textViewer.previous", in: header).width == 28)
        #expect(header.subviews.first { $0.accessibilityIdentifier() == "textViewer.tool.histogram" }?.isHidden == true)

        // Text keeps its quiet bar.
        header.setFrameSize(NSSize(width: 900, height: ViewerHeaderView.height))
        header.update(state("abc.txt", 0, of: 1))
        header.layoutSubtreeIfNeeded()
        #expect(
            PictureTool.allCases.allSatisfy { tool in
                header.subviews.first { $0.accessibilityIdentifier() == "textViewer.tool.\(tool.rawValue)" }?.isHidden
                    == true
            })
    }

    // Over a picture: Zoom Out, the zoom and Zoom In, then Rotate, after the tools and before ⋯; the zoom's click sets
    // 100%, or fit at 100%. A narrow bar leaves out Rotate first, then the zoom's steps, then the zoom. A zoom changing
    // alone writes the zoom and doesn't make the menu again; it is made as it opens.
    @Test func theZoomAndRotateGroupsSitBeforeTheMenuAndGoFirst() throws {
        let header = ViewerHeaderView(frame: NSRect(x: 0, y: 0, width: 1000, height: ViewerHeaderView.height))
        var picture = state("IMG_0001.JPG", 3, of: 40)
        picture.isText = false
        picture.pictureBar = .init(on: [], enabled: Set(PictureTool.allCases), badge: nil, rendering: false)
        picture.filmstrip = .init(enabled: true, on: false)
        picture.zoom = [.zoomIn, .actualSize]
        picture.zoomPercent = 39
        picture.keys.tools = [.viewerZoom: "Z", .viewerRotateRight: "R"]
        var actions: [String] = []
        header.onAction = { action in
            switch action {
            case .zoom(let zoom): actions.append("zoom \(zoom)")
            case .tool(let command): actions.append(command.rawValue)
            default: break
            }
        }
        header.update(picture)
        header.layoutSubtreeIfNeeded()
        let style = ViewerBarStyle.current
        let filmstrip = try frame("textViewer.tool.filmstrip", in: header)
        let zoomOut = try frame("textViewer.zoomOut", in: header)
        let level = try frame("textViewer.zoomLevel", in: header)
        let zoomIn = try frame("textViewer.zoomIn", in: header)
        let left = try frame("textViewer.rotateLeft", in: header)
        let right = try frame("textViewer.rotateRight", in: header)
        #expect(near(filmstrip.maxX + style.groupGap, zoomOut.minX))
        #expect(near(zoomOut.maxX + style.inGroupGap, level.minX) && near(level.maxX + style.inGroupGap, zoomIn.minX))
        #expect(near(zoomIn.maxX + style.groupGap, left.minX) && near(left.maxX + style.inGroupGap, right.minX))
        #expect(try right.maxX <= frame("textViewer.menu", in: header).minX)
        func button(_ id: String) -> NSButton? {
            header.subviews.first { $0.accessibilityIdentifier() == "textViewer.\(id)" } as? NSButton
        }
        #expect(button("zoomLevel")?.title == "39%" && button("zoomLevel")?.toolTip == "Actual Size (100%) (Z)")
        #expect(button("zoomOut")?.isEnabled == false && button("zoomIn")?.isEnabled == true)
        #expect(button("rotateRight")?.toolTip == "Rotate Right (R)")
        button("zoomLevel")?.performClick(nil)
        button("rotateRight")?.performClick(nil)
        #expect(actions == ["zoom actualSize", "viewerRotateRight"])

        // Only the zoom changed: its level is written, the menu kept as it is until it opens.
        let menu = try #require((header.subviews.first { $0 is ViewerMenuButton } as? NSPopUpButton)?.menu)
        picture.zoomPercent = 100
        picture.zoom = [.zoomIn, .zoomOut, .fit]
        header.update(picture)
        #expect(button("zoomLevel")?.title == "100%")
        #expect((header.subviews.first { $0 is ViewerMenuButton } as? NSPopUpButton)?.menu === menu)
        #expect(button("zoomOut")?.isEnabled == true)
        // Nothing beside the zoom moves as its level gets longer.
        for percent in [100, 1600, 2] {
            picture.zoomPercent = percent
            header.update(picture)
            header.layoutSubtreeIfNeeded()
            #expect(try frame("textViewer.zoomLevel", in: header) == level)
            #expect(try frame("textViewer.zoomIn", in: header) == zoomIn)
        }
        #expect(button("zoomLevel")?.title == "2%")

        // Narrower: Rotate goes first, then the zoom's steps, then the zoom; the tools stay longest.
        var gone: [String] = []
        for width in stride(from: 1000.0, through: 300, by: -20) {
            header.setFrameSize(NSSize(width: width, height: ViewerHeaderView.height))
            header.layoutSubtreeIfNeeded()
            for id in ["rotateRight", "zoomIn", "zoomLevel", "tool.histogram"]
            where button(id)?.isHidden == true && !gone.contains(id) {
                gone.append(id)
            }
        }
        #expect(gone == ["rotateRight", "zoomIn", "zoomLevel", "tool.histogram"])

        // Text has no zoom group: its size is in the ⋯ menu.
        header.setFrameSize(NSSize(width: 1000, height: ViewerHeaderView.height))
        var text = state("notes.txt", 0, of: 1)
        text.zoom = [.zoomIn]
        header.update(text)
        header.layoutSubtreeIfNeeded()
        #expect(button("zoomLevel")?.isHidden == true && button("rotateLeft")?.isHidden == true)
    }

    // The steps stop at the ends of the files: Previous is dimmed at the first, Next at the last, in the bar and in
    // the ⋯ menu.
    @Test func previousAndNextAreDimmedAtTheEnds() throws {
        let header = ViewerHeaderView(frame: NSRect(x: 0, y: 0, width: 900, height: ViewerHeaderView.height))
        func button(_ id: String) -> NSButton? {
            header.subviews.first { $0.accessibilityIdentifier() == "textViewer.\(id)" } as? NSButton
        }
        func item(_ title: String) -> NSMenuItem? {
            (header.subviews.first { $0 is ViewerMenuButton } as? NSPopUpButton)?.menu?.items.first {
                $0.title == title
            }
        }
        for (index, previous, next) in [(0, false, true), (5, true, true), (39, true, false)] {
            header.update(state("abc.txt", index, of: 40))
            #expect(button("previous")?.isEnabled == previous && button("next")?.isEnabled == next)
            #expect(item("Previous File")?.isEnabled == previous && item("Next File")?.isEnabled == next)
        }
    }

    @Test func theCloseButtonAsksTheViewerToClose() throws {
        let header = ViewerHeaderView(frame: NSRect(x: 0, y: 0, width: 640, height: ViewerHeaderView.height))
        header.update(state("abc.txt", 0, of: 1))
        var closed = false
        header.onAction = { if case .close = $0 { closed = true } }
        let button = try closeButton(in: header)
        button.performClick(nil)
        #expect(closed)
    }
}
