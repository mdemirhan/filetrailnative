// Checks the sidebar's system symbols and colors, which follow Finder, on rows that are never shown
import AppKit
import FTFoundation
import FTTestSupport
import Testing

@testable import FTAppKit

@MainActor
@Suite struct SidebarSymbolTests {
    private func cell(
        _ kind: TreeItemKind, id: TreeItemID, icon: FavoriteIconID?, path: String?,
        selection: SidebarRowState.Selection = .none
    ) -> SidebarItemCell {
        let item = TreePresentationItem(
            id: id, kind: kind, label: "Row", depth: 0, path: path, parentID: nil, expanded: false, canExpand: false,
            icon: icon)
        let state = SidebarRowState(
            item: item, subview: .favorites, selection: selection, menuTarget: false, drop: nil, ejecting: false,
            dragging: false, dropLine: nil, showsLoading: false, hasDisclosure: false)
        let cell = SidebarItemCell(frame: NSRect(x: 0, y: 0, width: 240, height: 26))
        cell.configure(state, width: 240)
        cell.layoutSubtreeIfNeeded()
        return cell
    }

    private func iconView(_ cell: SidebarItemCell) throws -> SidebarIconView {
        try #require(cell.box.subviews.compactMap { $0 as? SidebarIconView }.first)
    }

    private func favorite(_ icon: FavoriteIconID) -> SidebarItemCell {
        cell(.favorite, id: .favorite("/x"), icon: icon, path: "/x")
    }

    private func location(_ icon: FavoriteIconID, _ path: String) -> SidebarItemCell {
        cell(.location, id: .location(path), icon: icon, path: path)
    }

    private func symbol(_ cell: SidebarItemCell) throws -> (name: String, pointSize: Double, color: NSColor) {
        guard case .symbol(let name, let pointSize, let color) = try iconView(cell).content else {
            Issue.record("no symbol")
            return ("", 0, .clear)
        }
        return (name, pointSize, color)
    }

    // The icons a file names from before any symbol could be chosen have the symbols the user approved; every symbol
    // a favorite can be given is there on this system.
    @Test func everyIconHasItsSymbol() {
        let approved: [String: String] = [
            "home": "house", "applications": "square.grid.2x2", "desktop": "menubar.dock.rectangle",
            "documents": "doc", "downloads": "arrow.down.circle", "trash": "trash", "folder": "folder", "star": "star",
            "drive": "externaldrive", "code": "chevron.left.forwardslash.chevron.right", "terminal": "terminal",
            "globe": "globe", "music": "music.note", "photos": "photo", "videos": "film", "archive": "archivebox",
            "cloud": "icloud", "server": "server.rack", "projects": "square.stack.3d.up", "books": "books.vertical",
            "camera": "camera", "toolbox": "wrench.and.screwdriver", "network": "network",
        ]
        for (name, symbol) in approved {
            let icon = FavoriteIconID(savedName: name)
            #expect(icon?.symbolName == symbol, "\(name)")
            #expect(icon?.savedName == name, "\(name)")
            #expect(FavoriteSymbols.symbol(named: symbol) != nil, "\(symbol)")
        }
        for symbol in FavoriteSymbols.all {
            #expect(SidebarIcons.symbol(symbol.icon.symbolName, pointSize: 16) != nil, "\(symbol.icon.symbolName)")
        }
        #expect(SidebarIcons.symbol("internaldrive", pointSize: 16) != nil)
    }

    // A favorite whose symbol the running macOS hasn't (saved on a later release) draws a folder, never nothing; one
    // it has draws its own.
    @Test func aFavoriteWhoseSymbolMacOSLacksIsAFolder() throws {
        #expect(SidebarIcons.favoriteSymbolName(for: FavoriteIconID("no.such.symbol")) == "folder")
        #expect(SidebarIcons.favoriteSymbolName(for: .music) == "music.note")
        #expect(SidebarIcons.favoriteSymbolName(for: nil) == "folder")
        #expect(SidebarIcons.favoriteSymbolName(for: .music, exists: { $0 != "music.note" }) == "folder")
        #expect(try symbol(favorite(FavoriteIconID("no.such.symbol"))).name == "folder")
        #expect(SymbolGlyph.exists("folder") && !SymbolGlyph.exists("no.such.symbol"))
    }

    // Change Icon… offers only the symbols the running macOS has: one it lacks is no blank cell, nor found by a word.
    @Test func thePickerOffersOnlyTheSymbolsMacOSHas() {
        let lacking: Set<String> = ["music.note", "wifi"]
        let picker = FavoriteIconPopover(
            name: "Box", current: .folder, symbolExists: { !lacking.contains($0) }, choose: { _ in })
        #expect(!picker.symbols.contains { lacking.contains($0.icon.symbolName) })
        #expect(picker.symbols.count == FavoriteSymbols.all.count - lacking.count)
        picker.view.filter.stringValue = "wi"
        picker.filterChanged()
        #expect(!picker.symbols.contains { $0.icon.symbolName == "wifi" })
    }

    // The disclosure chevron turns over 120 ms, ending where the row is.
    @Test func theChevronTurnsToWhereItIs() async {
        let chevron = SidebarChevronView()
        chevron.expanded = true
        #expect(chevron.rotation == .pi / 2)
        chevron.turnToWhereItIs()
        #expect(chevron.isTurning)
        #expect(chevron.rotation == 0)
        #expect(await waitUntil { !chevron.isTurning })
        #expect(chevron.rotation == .pi / 2)
        chevron.turnToWhereItIs()
        chevron.expanded = false
        #expect(!chevron.isTurning)
        #expect(chevron.rotation == 0)
    }

    // A chevron that goes away while it turns (its row removed) stops its timer, which would otherwise fire 60 times a
    // second until the app quits.
    @Test func aChevronGoneWhileItTurnsStopsItsTimer() async throws {
        var chevron: SidebarChevronView? = SidebarChevronView()
        chevron?.expanded = true
        chevron?.turnToWhereItIs()
        let timer = try #require(chevron?.turnTimer)
        weak let gone = chevron
        chevron = nil
        #expect(gone == nil)
        #expect(await waitUntil { !timer.isValid })
    }

    @Test func locationsHaveTheirOwnDiskAndNetworkSymbols() throws {
        #expect(try symbol(location(.drive, "/")).name == "internaldrive")
        #expect(try symbol(location(.drive, "/Volumes/Disk")).name == "externaldrive")
        #expect(try symbol(location(.server, "/Volumes/Share")).name == "network")
        #expect(try symbol(location(.home, "/Users/me")).name == "house")
        #expect(try symbol(location(.trash, "/Users/me/.Trash")).name == "trash")
        // A favorite on a disk's root is what its saved icon says.
        #expect(try symbol(favorite(.drive)).name == "externaldrive")
        #expect(try symbol(favorite(.server)).name == "server.rack")
    }

    @Test func aSymbolIsTheRowsIconSizeAsItsPointSize() throws {
        #expect(try symbol(favorite(.folder)).pointSize == 16)
        #expect(try symbol(favorite(FavoriteIconID("leaf"))).name == "leaf")
        // Centered over the 16 pt box, which keeps its size.
        let row = location(.drive, "/")
        let view = try iconView(row)
        #expect(view.frame.width == 16)
        let shown = try #require(view.subviews.compactMap { $0 as? NSImageView }.first)
        #expect(!shown.isHidden)
        #expect(shown.frame.width > 16)
        #expect(abs(shown.frame.midX - view.bounds.midX) <= 0.5)
        #expect(abs(shown.frame.midY - view.bounds.midY) <= 0.5)
        // Its ink isn't cut at the box's edge.
        let box = view.convert(view.bounds, to: row)
        let left = NSRect(x: box.minX - 3, y: box.minY, width: 3, height: box.height)
        #expect(InkScan.ink(row, in: left) != nil)
    }

    @Test func favoritesTakeTheAppsAccentAndLocationsTheSystemsGray() throws {
        let row = favorite(.folder)
        #expect(try symbol(row).color == ChromeColors.color(SidebarColors.theme(for: row).accent.solid))
        #expect(try symbol(location(.home, "/Users/me")).color == .secondaryLabelColor)
        // On the focused selection they take its ink, as before.
        let selected = cell(.favorite, id: .favorite("/x"), icon: .folder, path: "/x", selection: .focused)
        let onSelection = ChromeColors.color(SidebarColors.theme(for: selected).accent.onSelection)
        #expect(try symbol(selected).color == onSelection)
    }

    // The headings aren't among the rows the user chose: their line icons stay, in the accent the app is set to.
    @Test func headingsKeepTheirLineIconsInTheAppsAccent() throws {
        let headings = [
            cell(.favoritesRoot, id: .favoritesRoot, icon: .star, path: nil),
            cell(.locationsRoot, id: .locationsRoot, icon: .drive, path: nil),
        ]
        for row in headings {
            let view = try iconView(row)
            guard case .heading(_, let color) = view.content else {
                Issue.record("a heading has no line icon")
                continue
            }
            #expect(color == ChromeColors.color(SidebarColors.theme(for: row).accent.solid))
            #expect(view.subviews.compactMap { $0 as? NSImageView }.first?.isHidden == true)
            #expect(InkScan.ink(view) != nil)
        }
        // The headings' line icons keep their SVG paths.
        #expect(SidebarIcons.Heading.favorites.path.hasPrefix("M12 4.5l2.2 4.45"))
        #expect(SidebarIcons.Heading.locations.path.hasPrefix("M5 7.5h14l1.5 4.5H3.5z"))
    }

    @Test func aFolderRowKeepsItsOwnIcon() throws {
        let row = cell(.filesystem, id: .filesystem("/x"), icon: nil, path: "/x")
        guard case .folder = try iconView(row).content else {
            Issue.record("not a folder's icon")
            return
        }
        #expect(try iconView(row).subviews.compactMap { $0 as? NSImageView }.first?.isHidden == true)
    }

    // The tree's rows are the same row. Finder's gray: the system's fill in light mode, a little lighter in dark.
    @Test func theGraySelectionIsFinders() throws {
        for (kind, id) in [(TreeItemKind.favorite, TreeItemID.favorite("/x")), (.filesystem, .filesystem("/x"))] {
            let inactive = cell(kind, id: id, icon: nil, path: "/x", selection: .inactive)
            let fill = try #require(inactive.box.fill)
            func resolved(_ color: NSColor, _ name: NSAppearance.Name) -> NSColor? {
                var result: NSColor?
                NSAppearance(named: name)?.performAsCurrentDrawingAppearance {
                    result = color.usingColorSpace(.sRGB)
                }
                return result
            }
            #expect(resolved(fill, .aqua) == resolved(.systemFill, .aqua))
            let dark = try #require(resolved(fill, .darkAqua))
            #expect(dark.redComponent == 1 && dark.greenComponent == 1 && dark.blueComponent == 1)
            #expect(abs(dark.alphaComponent - 0.135) < 0.001)
            let focused = cell(kind, id: id, icon: nil, path: "/x", selection: .focused)
            #expect(focused.box.fill == ChromeColors.color(SidebarColors.theme(for: focused).accent.selectionBg))
        }
    }

    // The icon picker's cells hold every symbol whole, inside the 18 point box at their middle.
    @Test func thePickersSymbolsFitTheirBoxes() throws {
        let side = FavoriteIconGridView.cell
        let inset = (side - FavoriteIconGridView.symbolSize) / 2 - 0.5
        for symbol in FavoriteSymbols.all {
            let cell = FavoriteIconCell(symbol: symbol, isCurrent: false)
            cell.frame = NSRect(x: 0, y: 0, width: side, height: side)
            let ink = try #require(InkScan.ink(cell), "no ink for \(symbol.icon.symbolName)")
            #expect(
                ink.minX >= inset && ink.maxX <= side - inset && ink.minY >= inset && ink.maxY <= side - inset,
                "\(symbol.icon.symbolName): \(ink)")
        }
    }

    private func shownFolder(_ cell: SidebarItemCell) throws -> NSImage? {
        guard case .folder(let image) = try iconView(cell).content else {
            Issue.record("no folder icon")
            return nil
        }
        return image
    }

    // A folder row whose icon isn't known yet shows the stand-in, then the folder's own icon once it arrives.
    @Test func aFolderRowDrawsItsIconOnceItArrives() async throws {
        try await withTemporaryDirectory(prefix: "sidebar-icon") { folder in
            // An alias row's icon goes with its own path, so nothing has asked for it before.
            let item = TreePresentationItem(
                id: .filesystem(folder.path), kind: .filesystem, label: "Row", depth: 0, path: folder.path,
                parentID: nil, expanded: false, canExpand: false, isSymlink: true)
            let state = SidebarRowState(
                item: item, subview: .tree, selection: .none, menuTarget: false, drop: nil, ejecting: false,
                dragging: false, dropLine: nil, showsLoading: false, hasDisclosure: false)
            let cell = SidebarItemCell(frame: NSRect(x: 0, y: 0, width: 240, height: 26))
            cell.configure(state, width: 240)
            let before = try shownFolder(cell)
            #expect(before == nil)
            #expect(await waitUntil { ((try? shownFolder(cell)) ?? nil) != nil })
        }
    }
}
