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

    private func frame(_ id: String, in header: ViewerHeaderView) throws -> NSRect {
        try #require(header.subviews.first { $0.accessibilityIdentifier() == id && !$0.isHidden }, "\(id) shown").frame
    }

    private func closeButton(in header: ViewerHeaderView) throws -> NSButton {
        try #require(header.subviews.first { $0.accessibilityIdentifier() == "textViewer.close" } as? NSButton)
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
        picture.keys.tools = [.viewerHistogram: "H", .viewerCompare: "C"]
        picture.filmstrip = .init(enabled: true, on: true)
        picture.tools = [
            .viewerHistogram: .init(enabled: true, on: true), .viewerRawPreview: .init(enabled: true, on: false),
        ]
        header.update(picture)
        header.layoutSubtreeIfNeeded()
        let tools = try PictureTool.allCases.map { try frame("textViewer.tool.\($0.rawValue)", in: header) }
        for (left, right) in zip(tools, tools.dropFirst()) { #expect(left.maxX + 4 == right.minX) }
        #expect(try tools.last!.maxX <= frame("textViewer.menu", in: header).minX)
        #expect(try frame("textViewer.name", in: header).maxX <= frame("textViewer.badge", in: header).minX)
        let histogram = try #require(
            header.subviews.first { $0.accessibilityIdentifier() == "textViewer.tool.histogram" } as? NSButton)
        #expect(histogram.state == .on && histogram.toolTip == "Histogram (H)")
        let menu = try #require(
            (header.subviews.first { $0.accessibilityIdentifier() == "textViewer.menu" } as? NSPopUpButton)?.menu)
        let titles = menu.items.map { $0.attributedTitle?.string ?? $0.title }
        #expect(titles.contains("Histogram\tH") && titles.contains("Filmstrip"))
        func item(_ title: String) -> NSMenuItem? {
            menu.items.first { ($0.attributedTitle?.string ?? $0.title).hasPrefix(title) }
        }
        #expect(item("Compare")?.isEnabled == false)
        #expect(item("Histogram")?.state == .on && item("Histogram")?.isEnabled == true)
        #expect(item("Pictures")?.submenu?.items.map(\.title).contains("Embedded JPEG, Then RAW") == true)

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
