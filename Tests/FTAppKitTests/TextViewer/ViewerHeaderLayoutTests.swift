import AppKit
import FTFoundation
import Testing

@testable import FTAppKit

/// The bar over a file in the Viewer view.
@MainActor
struct ViewerHeaderLayoutTests {
    private func state(_ name: String, _ index: Int, of count: Int) -> ViewerHeaderView.State {
        ViewerHeaderView.State(
            name: name, isText: true, isEditing: false, isDirty: false, hasPreview: false,
            showsPreview: false, languageID: "plain", position: .init(index: index, count: count),
            settings: .defaults)
    }

    /// Two places on screen that are the same, whatever CGFloat and Double each made of the sum.
    private func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.01 }

    private func frame(_ id: String, in header: ViewerHeaderView) throws -> NSRect {
        try #require(header.subviews.first { $0.accessibilityIdentifier() == id && !$0.isHidden }, "\(id) shown").frame
    }

    private func shownTool(_ tool: PictureTool, in header: ViewerHeaderView) -> Bool {
        header.subviews.contains { $0.accessibilityIdentifier() == "textViewer.tool.\(tool.rawValue)" && !$0.isHidden }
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

    // Over a picture the bar shows the tools' symbols, in one group before the menus, each key in its tooltip, and the
    // RAW's badge after the name; a narrow bar leaves them out before the steps to the other files, and the Picture
    // menu lists every tool, dimmed where it doesn't apply, the filmstrip staying in ⋯.
    @Test func thePicturesToolsSitBeforeTheMenuAndGoFirstFromANarrowBar() throws {
        let header = ViewerHeaderView(frame: NSRect(x: 0, y: 0, width: 1000, height: ViewerHeaderView.height))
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
        // Sync Pictures stays in its place over one picture, dimmed, so the bar doesn't move as Compare begins.
        #expect(shownTool(.sync, in: header) && (view("tool.sync", in: header) as? NSButton)?.isEnabled == false)
        // Scores is Show in Toolbar's to tick (the owner, 2026-12-05): not on the default bar.
        #expect(!shownTool(.scores, in: header))
        let tools = try PictureTool.allCases.filter { $0 != .scores }.map {
            try frame("textViewer.tool.\($0.rawValue)", in: header)
        }
        // Histogram, Warnings, Focus Peaking, Focus Point and Info together; the pointer tools, Zoom, Select Area and
        // Live Text, together, as one turning the others off (the owner, 2026-12-06); Compare and Sync Pictures
        // together; a group's gap apart. The filmstrip is every file's, last, after the turn.
        let style = ViewerBarStyle.current
        #expect(
            near(tools[0].maxX + style.inGroupGap, tools[1].minX)
                && near(tools[1].maxX + style.inGroupGap, tools[2].minX)
                && near(tools[2].maxX + style.inGroupGap, tools[3].minX)
                && near(tools[3].maxX + style.inGroupGap, tools[4].minX))
        #expect(near(tools[4].maxX + style.groupGap, tools[5].minX))
        #expect(
            near(tools[5].maxX + style.inGroupGap, tools[6].minX)
                && near(tools[6].maxX + style.inGroupGap, tools[7].minX))
        #expect(near(tools[7].maxX + style.groupGap, tools[8].minX))
        #expect(near(tools[8].maxX + style.inGroupGap, tools[9].minX))
        #expect(try frame("textViewer.rotateRight", in: header).maxX + style.groupGap <= tools[10].minX + 0.01)
        #expect(try tools.last!.maxX <= frame("textViewer.pictureMenu", in: header).minX)
        #expect(try frame("textViewer.name", in: header).maxX <= frame("textViewer.badge", in: header).minX)
        let histogram = try #require(
            header.subviews.first { $0.accessibilityIdentifier() == "textViewer.tool.histogram" } as? NSButton)
        #expect(histogram.state == .on && histogram.toolTip == "Histogram (H)")
        // A group's buttons draw no bezel of their own, their group's shape behind them, but one that is on keeps the
        // accent's; the steps and the menus keep theirs.
        #expect(histogram.isBordered)
        for id in ["tool.exposureWarnings", "tool.compare", "zoomLevel", "zoomIn", "rotateLeft"] {
            #expect((view(id, in: header) as? NSButton)?.isBordered == false, "\(id)")
        }
        for id in ["next", "pictureMenu", "menu", "close"] {
            #expect((view(id, in: header) as? NSButton)?.isBordered == true, "\(id)")
        }
        let menu = try #require(
            (header.subviews.first { $0.accessibilityIdentifier() == "textViewer.pictureMenu" } as? NSPopUpButton)?
                .menu)
        let titles = menu.items.map { $0.attributedTitle?.string ?? $0.title }
        #expect(titles.contains("Histogram") && !titles.contains("Filmstrip"))
        #expect(header.menuTitles.contains("Filmstrip") && !header.menuTitles.contains("Histogram"))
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
        // What a RAW shows is in the menu itself, under its heading, the choice checked, then the two switches; no
        // Pictures submenu.
        #expect(item("Pictures") == nil)
        #expect(item("RAW Files") != nil && item("Embedded JPEG, Then RAW")?.state == .on)
        #expect(item("Use Saved Edits") != nil && item("Auto-Adjust") != nil)
        #expect(item("RAW Only")?.state == .off && item("RAW Only")?.submenu == nil)

        // Focus Peaking's button is the first left out as the bar narrows, before Rotate: ⌃P and the menu have it.
        func hidden(_ id: String) -> Bool? { header.subviews.first { $0.accessibilityIdentifier() == id }?.isHidden }
        var width = 1000.0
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

    // Over a picture: Zoom to Next Face, Zoom Out, the zoom and Zoom In, then Rotate, after the tools and before ⋯; the
    // zoom's click sets 100%, or fit at 100%, and the faces' click goes to the next face. A narrow bar leaves out Rotate
    // first, then the zoom's steps, then the faces, then the zoom. A zoom changing alone writes the zoom and doesn't
    // make the menu again; it is made as it opens.
    @Test func theZoomAndRotateGroupsSitBeforeTheMenuAndGoFirst() throws {
        let header = ViewerHeaderView(frame: NSRect(x: 0, y: 0, width: 1000, height: ViewerHeaderView.height))
        var picture = state("IMG_0001.JPG", 3, of: 40)
        picture.isText = false
        picture.pictureBar = .init(on: [], enabled: Set(PictureTool.allCases), badge: nil, rendering: false)
        picture.pictureMenu = true
        picture.filmstrip = .init(enabled: true, on: false)
        picture.zoom = [.zoomIn, .actualSize]
        picture.zoomPercent = 39
        picture.kind = .picture
        picture.keys.tools = [
            .viewerZoom: "Z", .viewerZoomActual: "⌃Z", .viewerRotateRight: "R", .viewerZoomToFace: "⇧Z",
        ]
        picture.keys.zoom = [.actualSize: "⌘0", .fit: "⌘9"]
        picture.tools = [.viewerZoomToFace: .init(enabled: true, on: false)]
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
        let faces = try frame("textViewer.zoomToFace", in: header)
        let zoomOut = try frame("textViewer.zoomOut", in: header)
        let level = try frame("textViewer.zoomLevel", in: header)
        let zoomIn = try frame("textViewer.zoomIn", in: header)
        let left = try frame("textViewer.rotateLeft", in: header)
        let right = try frame("textViewer.rotateRight", in: header)
        #expect(near(faces.maxX + style.inGroupGap, zoomOut.minX))
        #expect(near(zoomOut.maxX + style.inGroupGap, level.minX) && near(level.maxX + style.inGroupGap, zoomIn.minX))
        #expect(near(zoomIn.maxX + style.groupGap, left.minX) && near(left.maxX + style.inGroupGap, right.minX))
        // The filmstrip is every file's, last, after the turn.
        #expect(near(right.maxX + style.groupGap, filmstrip.minX))
        #expect(try filmstrip.maxX <= frame("textViewer.pictureMenu", in: header).minX)
        func button(_ id: String) -> NSButton? {
            header.subviews.first { $0.accessibilityIdentifier() == "textViewer.\(id)" } as? NSButton
        }
        // The zoom's tooltip names the key that does what its click does: over a picture Zoom to 100% or to Fit, not Z,
        // which goes to the zoom last chosen.
        #expect(button("zoomLevel")?.title == "39%" && button("zoomLevel")?.toolTip == "Actual Size (100%) (⌃Z)")
        #expect(button("zoomOut")?.isEnabled == false && button("zoomIn")?.isEnabled == true)
        #expect(button("rotateRight")?.toolTip == "Rotate Right (R)")
        #expect(
            button("zoomToFace")?.toolTip == "Zoom to Next Face or Subject (⇧Z); Option-click for the previous one"
                && button("zoomToFace")?.isEnabled == true)
        button("zoomLevel")?.performClick(nil)
        button("rotateRight")?.performClick(nil)
        button("zoomToFace")?.performClick(nil)
        #expect(actions == ["zoom actualSize", "viewerRotateRight", "viewerZoomToFace"])

        // Only the zoom changed: its level is written, the menu kept as it is until it opens.
        let menu = try #require(
            (header.subviews.first { $0.accessibilityIdentifier() == "textViewer.menu" } as? NSPopUpButton)?.menu)
        picture.zoomPercent = 100
        picture.zoom = [.zoomIn, .zoomOut, .fit]
        header.update(picture)
        #expect(button("zoomLevel")?.title == "100%" && button("zoomLevel")?.toolTip == "Zoom to Fit (⌃Z)")
        #expect(
            (header.subviews.first { $0.accessibilityIdentifier() == "textViewer.menu" } as? NSPopUpButton)?.menu
                === menu)
        #expect(button("zoomOut")?.isEnabled == true)
        // A PDF or a document: View's Actual Size and Zoom to Fit, which Z and ⌃Z don't act on.
        var document = picture
        document.kind = .pdf
        header.update(document)
        #expect(button("zoomLevel")?.toolTip == "Zoom to Fit (⌘9)")
        document.zoom = [.zoomIn, .zoomOut, .actualSize]
        header.update(document)
        #expect(button("zoomLevel")?.toolTip == "Actual Size (100%) (⌘0)")
        header.update(picture)
        // Nothing beside the zoom moves as its level gets longer.
        for percent in [100, 1600, 2] {
            picture.zoomPercent = percent
            header.update(picture)
            header.layoutSubtreeIfNeeded()
            let now = try frame("textViewer.zoomLevel", in: header)
            #expect(now == level, "\(percent)")
            #expect(try frame("textViewer.zoomIn", in: header) == zoomIn)
        }
        #expect(button("zoomLevel")?.title == "2%")

        // Narrower: Rotate goes first, then the zoom's steps, then the zoom; the tools stay longest.
        var gone: [String] = []
        for width in stride(from: 1000.0, through: 300, by: -20) {
            header.setFrameSize(NSSize(width: width, height: ViewerHeaderView.height))
            header.layoutSubtreeIfNeeded()
            for id in ["rotateRight", "zoomIn", "zoomToFace", "zoomLevel", "tool.histogram"]
            where button(id)?.isHidden == true && !gone.contains(id) {
                gone.append(id)
            }
        }
        #expect(gone == ["rotateRight", "zoomIn", "zoomToFace", "zoomLevel", "tool.histogram"])

        // Text has no zoom group: its size is in the ⋯ menu.
        header.setFrameSize(NSSize(width: 1000, height: ViewerHeaderView.height))
        var text = state("notes.txt", 0, of: 1)
        text.zoom = [.zoomIn]
        header.update(text)
        header.layoutSubtreeIfNeeded()
        #expect(button("zoomLevel")?.isHidden == true && button("rotateLeft")?.isHidden == true)
        #expect(button("zoomToFace")?.isHidden == true)

        // A PDF zooms, with no faces: they are a picture's.
        var pdf = state("guide.pdf", 0, of: 1)
        pdf.isText = false
        pdf.kind = .pdf
        pdf.zoom = [.zoomIn, .zoomOut]
        header.update(pdf)
        header.layoutSubtreeIfNeeded()
        #expect(button("zoomIn")?.isHidden == false && button("zoomToFace")?.isHidden == true)
    }

    // The steps stop at the ends of the files: Previous is dimmed at the first, Next at the last, in the bar and in
    // the ⋯ menu.
    @Test func previousAndNextAreDimmedAtTheEnds() throws {
        let header = ViewerHeaderView(frame: NSRect(x: 0, y: 0, width: 900, height: ViewerHeaderView.height))
        func button(_ id: String) -> NSButton? {
            header.subviews.first { $0.accessibilityIdentifier() == "textViewer.\(id)" } as? NSButton
        }
        func item(_ title: String) -> NSMenuItem? {
            (header.subviews.first { $0.accessibilityIdentifier() == "textViewer.menu" } as? NSPopUpButton)?.menu?.items
                .first {
                    $0.title == title
                }
        }
        for (index, previous, next) in [(0, false, true), (5, true, true), (39, true, false)] {
            header.update(state("abc.txt", index, of: 40))
            #expect(button("previous")?.isEnabled == previous && button("next")?.isEnabled == next)
            #expect(item("Previous Item")?.isEnabled == previous && item("Next Item")?.isEnabled == next)
        }
    }

    /// A picture shown in place, its tools usable, as the viewer gives it.
    private func picture(_ name: String = "IMG_0001.JPG") -> ViewerHeaderView.State {
        var picture = state(name, 3, of: 40)
        picture.isText = false
        picture.kind = .picture
        picture.pictureBar = .init(on: [], enabled: Set(PictureTool.allCases), badge: nil, rendering: false)
        picture.pictureMenu = true
        picture.filmstrip = .init(enabled: true, on: false)
        picture.zoom = [.zoomIn, .actualSize]
        picture.tools = Dictionary(
            uniqueKeysWithValues: ViewerHeaderView.menuTools.map {
                ($0, ViewerHeaderView.Tool(enabled: true, on: false))
            })
        return picture
    }

    /// `titles`, without Live Text where this Mac reads no text in pictures, as its menus leave it out.
    private func withoutLiveTextWhereUnsupported(_ titles: [String]) -> [String] {
        PictureTextReader.isSupported ? titles : titles.filter { $0 != "Live Text" }
    }

    private func view(_ id: String, in header: ViewerHeaderView) -> NSView? {
        header.subviews.first { $0.accessibilityIdentifier() == "textViewer.\(id)" }
    }

    private func shown(_ id: String, in header: ViewerHeaderView) -> Bool { view(id, in: header)?.isHidden == false }

    /// The settings after the item called `title` of `menu` is chosen, from `settings`.
    private func choosing(
        _ title: String, in menu: NSMenu?, of header: ViewerHeaderView, from settings: TextViewerSettings
    ) throws -> TextViewerSettings {
        let item = try #require(menu?.items.first { $0.title == title }, "\(title)")
        var next = settings
        header.onAction = { if case .settings(let change) = $0 { change(&next) } }
        _ = (item.target as? NSObject)?.perform(item.action, with: item)
        return next
    }

    // The Picture menu and ⋯ are two pull-downs side by side at the right end, before ✕: each shows its symbol and a
    // small chevron as one centered face, with no arrow of the pop-up's own at its edge. The Picture menu is only over
    // a picture, several shown together too.
    @Test func thePictureMenuSitsBesideTheMenuOverAPicture() throws {
        let header = ViewerHeaderView(frame: NSRect(x: 0, y: 0, width: 1100, height: ViewerHeaderView.height))
        header.update(picture())
        header.layoutSubtreeIfNeeded()
        let style = ViewerBarStyle.current
        let picture = try frame("textViewer.pictureMenu", in: header)
        let menu = try frame("textViewer.menu", in: header)
        let close = try frame("textViewer.close", in: header)
        #expect(near(picture.maxX + style.inGroupGap, menu.minX) && menu.maxX <= close.minX)
        #expect(picture.width == style.menuWidth && menu.width == style.menuWidth)
        #expect(try frame("textViewer.rotateRight", in: header).maxX + style.groupGap <= picture.minX + 0.01)
        for id in ["pictureMenu", "menu"] {
            let button = try #require(view(id, in: header) as? NSPopUpButton)
            #expect((button.cell as? NSPopUpButtonCell)?.arrowPosition == .noArrow)
            #expect(button.imagePosition == .imageOnly)
            let face = try #require(button.menu?.items.first?.image)
            #expect(face.isTemplate && face.size.width > face.size.height, "the symbol and the chevron beside it")
        }
        #expect(view("pictureMenu", in: header)?.accessibilityLabel() == "Picture")
        #expect(header.pictureMenuTitles.contains("Rotate Right") && !header.menuTitles.contains("Rotate Right"))
        #expect(
            header.menuTitles.contains("Zoom to Next Face or Subject") && !header.pictureMenuTitles.contains("Zoom In"))

        // Several shown together: the menus, the faces, the zoom, the warnings and focus peaking; the histogram and the
        // info, which are off there (the owner, 2026-12-05), stay in their places dimmed, so the bar doesn't move.
        var several = self.picture()
        several.pictureBar = .init(on: [], enabled: [.exposureWarnings, .focusPeaking], badge: nil, rendering: false)
        several.position = nil
        header.update(several)
        header.layoutSubtreeIfNeeded()
        #expect(shown("pictureMenu", in: header) && shown("menu", in: header))
        for id in ["tool.histogram", "tool.info"] {
            #expect(shown(id, in: header) && (view(id, in: header) as? NSButton)?.isEnabled == false, "\(id)")
        }
        #expect(shown("tool.exposureWarnings", in: header) && shown("tool.focusPeaking", in: header))
        #expect(shown("zoomToFace", in: header) && shown("zoomIn", in: header))
        // What acts on several shows there, ticked: the turn by default, and Sync and Extend Selection.
        #expect(shown("rotateLeft", in: header) && shown("rotateRight", in: header))
        #expect(!shown("item.extendSelection.right", in: header))
        #expect(shown("tool.compare", in: header), "C begins Compare from several")
        several.settings.toolbarItems = [.navigator, .sync, .extendSelection, .histogram, .makeSelect, .swapCompare]
        several.tools[.viewerSyncPictures] = .init(enabled: true, on: true)
        several.tools[.viewerMakeSelect] = .init(enabled: false, on: false)
        several.tools[.viewerSwapCompare] = .init(enabled: false, on: false)
        header.update(several)
        header.layoutSubtreeIfNeeded()
        for id in ["item.navigator", "tool.sync", "item.extendSelection.left", "item.extendSelection.right"] {
            #expect(shown(id, in: header), "\(id)")
        }
        #expect(shown("tool.histogram", in: header) && !shown("rotateLeft", in: header))
        // Compare's moves are Compare's alone: dimmed in their places.
        for id in ["item.makeSelect", "item.swapCompare"] {
            #expect(shown(id, in: header) && (view(id, in: header) as? NSButton)?.isEnabled == false, "\(id)")
        }
        #expect(header.menuTitles.contains("Zoom to Fit or Last Zoom") && header.menuTitles.contains("Zoom In"))

        // Text has ⋯ alone.
        header.update(state("notes.txt", 0, of: 1))
        header.layoutSubtreeIfNeeded()
        #expect(!shown("pictureMenu", in: header) && header.pictureMenuTitles.isEmpty)
        #expect(
            near(
                try frame("textViewer.menu", in: header).maxX + style.gap,
                try frame("textViewer.close", in: header).minX))
    }

    // The bar shows what Show in Toolbar has ticked where it applies, each in its place: unticked, Focus Peaking and
    // Rotate go; ticked, the Navigator comes after Info, and text's Find and Wrap Lines after Read or Edit. A button that
    // is on or off says what the viewer says.
    @Test func theBarShowsWhatShowInToolbarTicked() throws {
        let header = ViewerHeaderView(frame: NSRect(x: 0, y: 0, width: 1200, height: ViewerHeaderView.height))
        var custom = picture()
        custom.settings.toolbarItems = ViewerToolbar.setting(
            .navigator, shown: true,
            in: ViewerToolbar.setting(
                .rotate, shown: false, in: ViewerToolbar.setting(.focusPeaking, shown: false, in: nil)))
        custom.tools[.viewerNavigator] = .init(enabled: true, on: true)
        custom.keys.tools = [.viewerNavigator: "N"]
        header.update(custom)
        header.layoutSubtreeIfNeeded()
        #expect(!shown("tool.focusPeaking", in: header) && !shown("rotateLeft", in: header))
        #expect(!shown("rotateRight", in: header))
        let style = ViewerBarStyle.current
        let info = try frame("textViewer.tool.info", in: header)
        let navigator = try frame("textViewer.item.navigator", in: header)
        #expect(near(info.maxX + style.inGroupGap, navigator.minX))
        #expect(near(navigator.maxX + style.groupGap, try frame("textViewer.tool.zoomTool", in: header).minX))
        let button = try #require(view("item.navigator", in: header) as? NSButton)
        #expect(button.state == .on && button.toolTip == "Navigator (N)")
        // Ticked, a button that doesn't apply to the file shown stays off the bar: Find, under a picture.
        custom.settings.toolbarItems = ViewerToolbar.setting(.find, shown: true, in: custom.settings.toolbarItems)
        header.update(custom)
        header.layoutSubtreeIfNeeded()
        #expect(!shown("item.find", in: header))

        var text = state("notes.txt", 0, of: 1)
        text.kind = .text
        text.canFind = true
        text.filmstrip = .init(enabled: true, on: true)
        text.settings.toolbarItems = [.find, .wrapLines, .filmstrip]
        header.update(text)
        header.layoutSubtreeIfNeeded()
        let edit = try frame("textViewer.edit", in: header)
        let find = try frame("textViewer.item.find", in: header)
        let wrap = try frame("textViewer.item.wrapLines", in: header)
        #expect(edit.maxX <= find.minX && near(find.maxX + style.inGroupGap, wrap.minX))
        #expect(near(wrap.maxX + style.groupGap, try frame("textViewer.tool.filmstrip", in: header).minX))
        #expect((view("item.wrapLines", in: header) as? NSButton)?.state == .on)
        #expect(!shown("item.lineNumbers", in: header) && !shown("item.textSize.bigger", in: header))
        // Every button off: the bar keeps what the file's state shows, the menu and ✕.
        text.settings.toolbarItems = []
        header.update(text)
        header.layoutSubtreeIfNeeded()
        #expect(!shown("tool.filmstrip", in: header) && !shown("item.find", in: header))
        #expect(shown("edit", in: header) && shown("menu", in: header) && shown("close", in: header))
    }

    // Each new button asks the viewer what its menu item does; one that is on or off keeps showing what the viewer
    // says until the viewer's next state, and one that can't act now is dimmed.
    @Test func theNewButtonsActAsTheirMenuItems() throws {
        let header = ViewerHeaderView(frame: NSRect(x: 0, y: 0, width: 1400, height: ViewerHeaderView.height))
        var custom = picture()
        custom.settings.toolbarItems = [
            .makeSelect, .swapCompare, .sync, .extendSelection, .rawPreview, .useSavedEdits, .autoAdjust,
            .nextAfterTagKey,
        ]
        custom.tools[.viewerMakeSelect] = .init(enabled: false, on: false)
        custom.tools[.viewerUseSavedEdits] = .init(enabled: true, on: true)
        // Dimmed under Embedded JPEG Only, still ticked.
        custom.tools[.viewerAutoAdjust] = .init(enabled: false, on: true)
        custom.tools[.viewerSyncPictures] = .init(enabled: true, on: true)
        header.update(custom)
        header.layoutSubtreeIfNeeded()
        var asked: [String] = []
        header.onAction = { action in
            switch action {
            case .tool(let command): asked.append(command.rawValue)
            case .nextAfterTagKey(let on): asked.append("next \(on)")
            default: break
            }
        }
        #expect((view("item.makeSelect", in: header) as? NSButton)?.isEnabled == false)
        let autoAdjust = view("item.autoAdjust", in: header) as? NSButton
        #expect(autoAdjust?.isEnabled == false && autoAdjust?.state == .on)
        for id in [
            "item.swapCompare", "tool.sync", "item.extendSelection.left", "item.extendSelection.right",
            "item.rawPreview", "item.useSavedEdits",
            "item.nextAfterTagKey",
        ] {
            (view(id, in: header) as? NSButton)?.performClick(nil)
        }
        #expect(
            asked == [
                "viewerSwapCompare", "viewerSyncPictures", "viewerExtendSelectionLeft", "viewerExtendSelectionRight",
                "viewerRawPreview", "viewerUseSavedEdits", "next true",
            ])
        // The viewer hasn't said it changed: the toggles show what they showed.
        #expect((view("item.rawPreview", in: header) as? NSButton)?.state == .off)
        #expect((view("item.useSavedEdits", in: header) as? NSButton)?.state == .on)
        #expect((view("item.nextAfterTagKey", in: header) as? NSButton)?.state == .off)
        #expect((view("tool.sync", in: header) as? NSButton)?.state == .on)

        var text = state("notes.txt", 0, of: 1)
        text.kind = .text
        text.opensInEditor = true
        text.settings.fontSize = TextViewerSettings.fontSizes.lowerBound
        text.settings.toolbarItems = [.textSize, .lineNumbers, .openInEditor]
        header.update(text)
        header.layoutSubtreeIfNeeded()
        #expect((view("item.textSize.smaller", in: header) as? NSButton)?.isEnabled == false)
        var settings = text.settings
        var opened = false
        header.onAction = { action in
            if case .settings(let change) = action { change(&settings) }
            if case .openInEditor = action { opened = true }
        }
        (view("item.textSize.bigger", in: header) as? NSButton)?.performClick(nil)
        (view("item.lineNumbers", in: header) as? NSButton)?.performClick(nil)
        (view("item.openInEditor", in: header) as? NSButton)?.performClick(nil)
        #expect(settings.fontSize == TextViewerSettings.fontSizes.lowerBound + 1 && !settings.lineNumbers && opened)
    }

    // A right-click anywhere on the bar shows Show in Toolbar for the kind of file shown: its sections' headings, each
    // button checked while ticked, and Restore Default Toolbar while the bar isn't the default. A choice ticks or
    // unticks for the app; ⋯ has the same list as its Toolbar submenu.
    @Test func aRightClickOnTheBarShowsShowInToolbar() throws {
        let header = ViewerHeaderView(frame: NSRect(x: 0, y: 0, width: 1100, height: ViewerHeaderView.height))
        let shown = picture()
        header.update(shown)
        let event = try #require(
            NSEvent.mouseEvent(
                with: .rightMouseDown, location: NSPoint(x: 300, y: 20), modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        let menu = try #require(header.menu(for: event))
        #expect(
            menu.items.map(\.title)
                == withoutLiveTextWhereUnsupported([
                    "Picture Tools", "Histogram", "Exposure Warnings", "Focus Peaking", "Focus Point", "Scores",
                    "Info over Picture", "Navigator", "Embedded JPEG", "Use Saved Edits", "Auto-Adjust",
                    "Pointer Tools", "Zoom Tool", "Select Area",
                    "Live Text", "Compare, Sync and Selection", "Compare",
                    "Make Select",
                    "Swap Select and Candidate",
                    "Sync Pictures", "Extend Selection", "Zoom and Turn", "Zoom to Faces and Subjects",
                    "Zoom to Focus Point",
                    "Zoom", "Rotate",
                    "Every File", "Filmstrip", "Show Next File After a Tag Key", "", "Restore Default Toolbar",
                ]))
        func checked(_ menu: NSMenu) -> [String] { menu.items.filter { $0.state == .on }.map(\.title) }
        #expect(
            checked(menu)
                == withoutLiveTextWhereUnsupported([
                    "Histogram", "Exposure Warnings", "Focus Peaking", "Focus Point", "Info over Picture", "Zoom Tool",
                    "Select Area", "Live Text", "Compare", "Sync Pictures", "Zoom to Faces and Subjects", "Zoom",
                    "Rotate", "Filmstrip",
                ]))
        #expect(menu.items.last?.isEnabled == false)
        let unticked = try choosing("Rotate", in: menu, of: header, from: shown.settings)
        #expect(unticked.toolbarItems?.contains(.rotate) == false && unticked.toolbarItems?.contains(.zoom) == true)
        let ticked = try choosing("Navigator", in: menu, of: header, from: shown.settings)
        #expect(ViewerToolbar.shown(ticked.toolbarItems) == ViewerToolbarItem.defaults.union([.navigator]))

        // The ticks the viewer then gives the bar: Rotate unchecked, Restore Default Toolbar there to choose.
        var changed = shown
        changed.settings = unticked
        header.update(changed)
        let again = try #require(header.menu(for: event))
        #expect(!checked(again).contains("Rotate") && again.items.last?.isEnabled == true)
        #expect(try choosing("Restore Default Toolbar", in: again, of: header, from: unticked).toolbarItems == nil)

        // A right-click on the menus shows the same rather than their own menu; a button has no menu of its own, so the
        // right-click goes on to the bar.
        for id in ["menu", "pictureMenu"] {
            let button = try #require(view(id, in: header))
            #expect(button.menu(for: event)?.items.map(\.title) == again.items.map(\.title), "\(id)")
        }
        for id in ["tool.histogram", "zoomLevel", "rotateLeft"] {
            #expect(try #require(view(id, in: header)).menu(for: event) == nil, "\(id)")
        }
        // ⋯'s Toolbar submenu lists the same, before Close Viewer.
        let menuButton = try #require(view("menu", in: header) as? NSPopUpButton)
        let toolbar = try #require(menuButton.menu?.items.first { $0.title == "Toolbar" }?.submenu)
        #expect(toolbar.items.map(\.title) == again.items.map(\.title) && checked(toolbar) == checked(again))
        #expect(header.menuTitles.filter { !$0.isEmpty }.suffix(2) == ["Toolbar", "Close Viewer"])

        // A text file lists text's buttons.
        var text = state("notes.md", 0, of: 1)
        text.kind = .text
        header.update(text)
        #expect(
            try #require(header.menu(for: event)).items.map(\.title) == [
                "Text", "Find", "Wrap Lines", "Line Numbers", "Text Size", "Edit in Text Editor", "Every File",
                "Filmstrip", "Show Next File After a Tag Key", "", "Restore Default Toolbar",
            ])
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
