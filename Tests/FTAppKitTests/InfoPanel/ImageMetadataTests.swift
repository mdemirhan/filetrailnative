// A picture in the Info panel: its section after Dates, All Metadata… at its end, and the popover it opens, with every
// field under its group and each one's Copy, on windows that are never shown
import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

@MainActor
@Suite struct ImageMetadataPanelTests {
    static let picture = InfoItem(
        path: "/Users/demo/Pictures/DSCF0001.RAF", name: "DSCF0001.RAF", fileExtension: "RAF", kind: .file,
        kindLabel: "Fujifilm raw image", createdAt: Date(timeIntervalSince1970: 1_700_000_000),
        modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), sizeBytes: 50_000_000, sizeStatus: .ready,
        permissionMode: 0o644)

    static func details(read: Bool = true) -> InfoDetails {
        var image = InfoDetails.Image()
        image.width = 7728
        image.height = 5152
        image.colorProfile = "Display P3"
        image.camera = "FUJIFILM X-T5"
        image.lens = "XF35mmF1.4 R"
        image.exposureSeconds = 0.004
        image.fNumber = 8
        image.iso = 200
        image.isRaw = true
        image.embedded = .init(width: 7728, height: 5152)
        image.readFromFile = read
        var details = InfoDetails()
        details.image = image
        return details
    }

    func panel(_ details: InfoDetails?) -> InfoPanelView {
        let content = InfoPanelModel.itemContent(
            item: Self.picture, pending: false, volume: nil, isVolumeRoot: false, hasFolderSize: false,
            folderSize: nil, opensWith: .available,
            dates: DateText(locale: Locale(identifier: "en_US"), timeZone: .gmt),
            details: details.map { .read($0) } ?? .pending)
        let view = InfoPanelView()
        view.show(
            InfoPanelDisplay(
                body: .item(.init(item: Self.picture, content: content, folderSize: nil, openApp: nil)),
                wantsSpinner: false))
        return laidOut(view, width: 320, height: 1400)
    }

    // Image comes after Dates; All Metadata… ends it, under its last row and over Sharing & Permissions, its right edge
    // where the values end.
    @Test func allMetadataEndsTheImageSection() throws {
        let view = panel(Self.details())
        let titles = findViews("infoPanel.section.title", in: view).map(fieldText)
        #expect(titles == ["General", "Dates", "Image", "Sharing & Permissions", "More"])
        let button = try #require(findViews("infoPanel.allMetadata", in: view).first as? NSButton)
        #expect(button.title == "All Metadata\u{2026}")
        #expect(button.controlSize == .small)
        let labels = findViews("infoPanel.row.label", in: view).compactMap { $0 as? NSTextField }
        let previews = try #require(labels.first { $0.stringValue == "Previews" })
        let owner = try #require(labels.first { $0.stringValue == "Owner" })
        let sharing = try #require(findViews("infoPanel.section.permissions", in: view).first)
        // In the panel's own coordinates, which run down.
        func frame(_ part: NSView) -> NSRect { view.convert(part.bounds, from: part) }
        #expect(frame(button).minY >= frame(previews).maxY)
        #expect(frame(sharing).minY >= frame(button).maxY)
        #expect(frame(owner).minY >= frame(sharing).maxY)
        let value = try #require(
            findViews("infoPanel.row.value", in: view).compactMap { $0 as? NSTextField }
                .first { $0.stringValue.hasSuffix("· RAW") })
        #expect(abs(frame(button).maxX - frame(value).maxX) <= 3)
        var asked: NSView?
        view.onShowAllMetadata = { asked = $0 }
        button.performClick(nil)
        #expect(asked === button)
    }

    // No All Metadata… before the picture is read, for one ImageIO couldn't read, nor with Image folded.
    @Test func allMetadataIsThereOnlyForAPictureRead() throws {
        #expect(findViews("infoPanel.allMetadata", in: panel(nil)).isEmpty)
        #expect(findViews("infoPanel.allMetadata", in: panel(Self.details(read: false))).isEmpty)
        // Folded in no one's preferences.
        let kept = InfoSectionFolds.channel
        InfoSectionFolds.channel = { nil }
        InfoSectionFolds.reset()
        defer {
            InfoSectionFolds.channel = kept
            InfoSectionFolds.reset()
        }
        if !InfoSectionFolds.isFolded(.image) { InfoSectionFolds.toggle(.image) }
        let folded = panel(Self.details())
        #expect(findViews("infoPanel.allMetadata", in: folded).isEmpty)
        #expect(!findViews("infoPanel.row.label", in: folded).map(fieldText).contains("Camera"))
    }
}

@MainActor
@Suite struct ImageMetadataPopoverTests {
    static var metadata: ImageMetadata {
        ImageMetadata(groups: [
            .init(
                name: "EXIF",
                fields: [
                    .init(key: "ExposureTime", name: "Exposure Time", value: "1/250 s"),
                    .init(key: "FNumber", name: "F-Number", value: "f/8"),
                ]),
            .init(name: "TIFF", fields: [.init(key: "Model", name: "Model", value: "X-T5")]),
        ])
    }

    // Each group's name, then its fields: the name in grey with ImageIO's own as its tooltip, the value with its whole
    // text as its own.
    @Test func theFieldsAreListedUnderTheirGroups() throws {
        let view = ImageMetadataView(title: "DSCF0001.RAF", metadata: Self.metadata)
        #expect(view.title.stringValue == "DSCF0001.RAF")
        #expect(view.subtitle.stringValue == "3 fields")
        #expect(
            view.lines == [
                .group(0), .field(group: 0, field: 0), .field(group: 0, field: 1), .group(1),
                .field(group: 1, field: 0),
            ])
        #expect(view.table.numberOfRows == 5)
        #expect(view.tableView(view.table, isGroupRow: 0) && !view.tableView(view.table, isGroupRow: 1))
        #expect(!view.tableView(view.table, shouldSelectRow: 3) && view.tableView(view.table, shouldSelectRow: 4))
        let columns = view.table.tableColumns
        func text(_ column: NSTableColumn?, _ row: Int) -> NSTextField? {
            (view.tableView(view.table, viewFor: column, row: row) as? NSTableCellView)?.textField
        }
        #expect(text(nil, 0)?.stringValue == "EXIF")
        #expect(text(columns[0], 1)?.stringValue == "Exposure Time")
        #expect(text(columns[0], 1)?.toolTip == "ExposureTime")
        #expect(text(columns[1], 1)?.stringValue == "1/250 s")
        #expect(text(columns[1], 2)?.toolTip == "f/8")
        #expect(!view.scroll.isHidden && view.empty.isHidden)
        #expect(view.frame.width == ImageMetadataView.width)
        #expect(view.frame.height == ImageMetadataView.height(lines: 5))
    }

    // A long list scrolls in a table of a bounded height.
    @Test func aLongListScrolls() {
        let fields = (0..<200).map { ImageMetadata.Field(key: "K\($0)", name: "Field \($0)", value: "\($0)") }
        let view = ImageMetadataView(
            title: "a.jpg", metadata: ImageMetadata(groups: [.init(name: "EXIF", fields: fields)]))
        #expect(view.frame.height == ImageMetadataView.height(lines: 201))
        #expect(view.frame.height < 600)
    }

    // A picture of which nothing could be read says so.
    @Test func nothingReadSaysSo() {
        let view = ImageMetadataView(title: "a.jpg", metadata: nil)
        #expect(view.lines.isEmpty && view.scroll.isHidden && !view.empty.isHidden)
        #expect(view.subtitle.stringValue.isEmpty)
        #expect(view.copyText(rows: IndexSet(integer: 0)) == nil)
    }

    // A field's Copy copies its value; a group's its fields, a line each; several fields selected, theirs.
    @Test func eachFieldAndGroupCopies() throws {
        let view = ImageMetadataView(title: "a.jpg", metadata: Self.metadata)
        var copied: [(String, String)] = []
        view.onCopy = { copied.append(($0, $1)) }
        #expect(view.copyText(rows: IndexSet(integer: 1))! == ("1/250 s", "Exposure Time"))
        #expect(view.copyText(rows: IndexSet(integer: 0))! == ("Exposure Time: 1/250 s\nF-Number: f/8", "EXIF"))
        #expect(view.copyText(rows: IndexSet([1, 4]))! == ("Exposure Time: 1/250 s\nModel: X-T5", "Fields"))
        // The right-click menu: the line's own Copy, or the selection's where the line is one of those selected.
        #expect(view.menu(forRow: 2)?.items.map(\.title) == ["Copy F-Number"])
        #expect(view.menu(forRow: 3)?.items.map(\.title) == ["Copy TIFF"])
        view.table.selectRowIndexes(IndexSet([1, 2]), byExtendingSelection: false)
        #expect(view.menu(forRow: 2)?.items.map(\.title) == ["Copy 2 Fields"])
        #expect(view.menu(forRow: 4)?.items.map(\.title) == ["Copy Model"])
        #expect(view.menu(forRow: 9) == nil)
        let item = try #require(view.menu(forRow: 4)?.items.first)
        _ = (item.target as? NSObject)?.perform(item.action, with: item)
        #expect(copied.last.map { $0 == ("X-T5", "Model") } == true)
        // ⌘C: the fields selected.
        #expect(view.copySelection())
        #expect(copied.last.map { $0 == ("Exposure Time: 1/250 s\nF-Number: f/8", "Fields") } == true)
        view.table.deselectAll(nil)
        #expect(!view.copySelection())
    }

    // The filter narrows the table to the fields its words find, under their groups, the popover keeping its size;
    // nothing found says so; a group's Copy copies what it shows.
    @Test func theFilterNarrowsTheFields() throws {
        let view = ImageMetadataView(title: "a.jpg", metadata: Self.metadata)
        let size = view.frame.size
        #expect(!view.filter.isHidden && view.filter.placeholderString == "Filter Fields")
        view.filter.stringValue = "number"
        view.applyFilter()
        #expect(view.lines == [.group(0), .field(group: 0, field: 0)])
        #expect(view.table.numberOfRows == 2)
        // The subtitle says what shows, of how many.
        #expect(view.subtitle.stringValue == "1 of 3 fields")
        func text(_ column: Int, _ row: Int) -> String? {
            (view.tableView(view.table, viewFor: view.table.tableColumns[column], row: row) as? NSTableCellView)?
                .textField?.stringValue
        }
        #expect(text(0, 1) == "F-Number")
        #expect(view.copyText(rows: IndexSet(integer: 0))! == ("F-Number: f/8", "EXIF"))
        #expect(view.frame.size == size)
        #expect(!view.scroll.isHidden && view.noMatch.isHidden)

        view.filter.stringValue = "nothing like this"
        view.applyFilter()
        #expect(view.lines.isEmpty && view.scroll.isHidden && !view.noMatch.isHidden)
        #expect(view.noMatch.stringValue == "No Fields Match")
        #expect(view.subtitle.stringValue == "0 of 3 fields")
        #expect(view.copyText(rows: IndexSet(integer: 0)) == nil)
        view.filter.stringValue = ""
        view.applyFilter()
        #expect(view.subtitle.stringValue == "3 fields")
    }

    // Esc empties the filter first, every field back; ↓ in the filter goes to the first field, selected.
    @Test func escapeEmptiesTheFilterAndDownGoesToTheFields() throws {
        let view = ImageMetadataView(title: "a.jpg", metadata: Self.metadata)
        view.filter.stringValue = "model"
        view.applyFilter()
        #expect(view.lines.count == 2)
        view.cancelOperation(nil)
        #expect(view.filter.stringValue.isEmpty && view.lines.count == 5)
        let window = NSWindow(contentRect: view.frame, styleMask: [], backing: .buffered, defer: true)
        window.contentView = view
        #expect(view.control(view.filter, textView: NSTextView(), doCommandBy: #selector(NSResponder.moveDown(_:))))
        #expect(window.firstResponder === view.table)
        #expect(view.table.selectedRowIndexes == IndexSet(integer: 1))
        // Esc from the fields, the filter with words: it is emptied, and has the keyboard back.
        view.filter.stringValue = "model"
        view.applyFilter()
        #expect(window.makeFirstResponder(view.table))
        view.table.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
        #expect(view.filter.stringValue.isEmpty && view.lines.count == 5)
        #expect(window.firstResponder === view.filter.currentEditor())
        // Nothing read: no filter.
        #expect(ImageMetadataView(title: "a.jpg", metadata: nil).filter.isHidden)
    }
}

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct ImageMetadataWindowTests {
        // All Metadata… in the panel of a JPEG read from the disk: the popover reads the picture once asked, and a
        // field's Copy puts its value on the clipboard.
        @Test func theInfoPanelsAllMetadataOpensThePictures() async throws {
            let harness = try ExplorerHarness.windowless()
            let file = harness.folder.appending("DSCF0001.JPG").path
            #expect(
                TestPictures.write(
                    file, type: "public.jpeg", width: 64, height: 48, properties: TestPictures.cameraProperties))
            let tab = try await harness.open()
            #expect(await waitUntil { tab.content.entries.contains { $0.name == "DSCF0001.JPG" } })
            tab.perform(.toggleInfoPanel)
            harness.layout(tab)
            tab.content.select(paths: [file])
            let root = try #require(tab.window?.contentView?.superview)
            #expect(await waitUntil { !findViews("infoPanel.allMetadata", in: root).isEmpty })
            let labels = findViews("infoPanel.row.label", in: root).map(fieldText)
            #expect(labels.contains("Lens") && labels.contains("Exposure") && labels.contains("Mode"))
            var made: ImageMetadataPopover?
            tab.shownMetadataPopover = { made = $0 }
            let button = try #require(findViews("infoPanel.allMetadata", in: root).first)
            #expect(button.accessibilityPerformPress())
            #expect(await waitUntil { made != nil })
            let popover = try #require(made)
            #expect(popover.path == file)
            #expect(popover.view.title.stringValue == "DSCF0001.JPG")
            let groups = popover.view.metadata?.groups.map(\.name) ?? []
            #expect(groups.starts(with: ["Image", "EXIF", "TIFF", "GPS", "IPTC"]))
            let board = NSPasteboard(name: .init("ImageMetadataWindowTests.\(UUID().uuidString)"))
            tab.infoController?.actions.pasteboard = board
            let row = try #require(
                popover.view.lines.firstIndex { line in
                    guard case .field(let group, let field) = line else { return false }
                    return popover.view.metadata?.groups[group].fields[field].key == "Model"
                })
            let item = try #require(popover.view.menu(forRow: row)?.items.first)
            #expect(item.title == "Copy Model")
            _ = (item.target as? NSObject)?.perform(item.action, with: item)
            #expect(board.string(forType: .string) == "X-T5")
            board.releaseGlobally()
            await harness.close()
        }

        // All Metadata… asked for a picture the panel no longer describes once it is read (the list moved on): no
        // popover opens for it, to take the keyboard from the list.
        @Test func allMetadataReadForAnItemNoLongerShownOpensNothing() async throws {
            let harness = try ExplorerHarness.windowless()
            let first = harness.folder.appending("DSCF0001.JPG").path
            let second = harness.folder.appending("DSCF0002.JPG").path
            for file in [first, second] {
                #expect(
                    TestPictures.write(
                        file, type: "public.jpeg", width: 64, height: 48, properties: TestPictures.cameraProperties))
            }
            let tab = try await harness.open()
            #expect(await waitUntil { tab.content.entries.contains { $0.name == "DSCF0002.JPG" } })
            tab.perform(.toggleInfoPanel)
            harness.layout(tab)
            tab.content.select(paths: [second])
            let root = try #require(tab.window?.contentView?.superview)
            #expect(await waitUntil { tab.infoController?.metadataPath == second })
            let anchor = try #require(findViews("infoPanel.allMetadata", in: root).first)
            var made: [ImageMetadataPopover] = []
            tab.shownMetadataPopover = { made.append($0) }
            tab.showAllMetadata(first, from: anchor)
            tab.showAllMetadata(second, from: anchor)
            #expect(await waitUntil { !made.isEmpty })
            try await Task.sleep(for: .milliseconds(300))
            #expect(made.map(\.path) == [second])
            made.first?.close()
            await harness.close()
        }
    }

    // A text written into a file can be of any length: a row shows its start and its tooltip a longer start, each cut
    // with an ellipsis; a short one is whole.
    @MainActor @Test func aLongValueIsCutInItsRowAndTooltip() {
        let long = String(repeating: "word ", count: 2_000)
        let shown = ImageMetadataView.shown(long, at: ImageMetadataView.longestShown)
        #expect(shown.count == ImageMetadataView.longestShown + 1 && shown.hasSuffix("…"))
        #expect(ImageMetadataView.shown("Canon", at: ImageMetadataView.longestShown) == "Canon")
        #expect(
            ImageMetadataView.shown(long, at: ImageMetadataView.longestTooltip).count
                == ImageMetadataView.longestTooltip + 1)
    }
}
