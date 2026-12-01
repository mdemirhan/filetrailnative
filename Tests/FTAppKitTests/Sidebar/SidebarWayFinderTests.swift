// What is drawn over the folder tree's rows (the pinned parents, the button back) and the row a click keeps in place
import AppKit
import FTFileSystem
import FTFoundation
import Foundation
import Testing

@testable import FTAppKit

/// A sidebar laid out on its own, in no window, over a disk by hand: a folder of 60 subfolders two levels down.
@MainActor
private func scrolledSidebar() async -> SidebarViewController {
    let top = "/Volumes/Probe"
    let controller = SidebarViewController()
    controller.view.frame = NSRect(x: 0, y: 0, width: 260, height: 400)
    // Pinned parents and the button back, which are off at first.
    var options = FolderTreeOptions.defaults
    options.pinsParents = true
    options.showsBackButton = true
    controller.model.options = options
    controller.wayFinder.options = options
    var folders: [DiskPath: [TreePaths.Child]] = [:]
    func folder(_ path: String, _ names: [String]) {
        folders[DiskPath(path)] = names.map {
            TreePaths.Child(path: path + "/" + $0, name: $0, isHidden: false, isSymlink: false)
        }
    }
    folder(top, ["a", "z"])
    folder(top + "/a", ["b"])
    folder(top + "/a/b", (1...60).map { String(format: "n%02d", $0) })
    let listed = folders
    controller.model.readChildren = { path, _ in listed[DiskPath(path)] ?? [] }
    controller.model.hasHiddenFlag = { _ in false }
    await controller.model.folderOpened(top + "/a/b/n01", .other)
    await controller.model.loadChildren(top + "/a/b", expandOnSuccess: true)
    controller.view.layoutSubtreeIfNeeded()
    controller.tree.scrollTop = 600
    controller.wayFinder.update()
    return controller
}

struct SidebarWayFinderTests {
    /// A selected "N more" is brought into view below the parents pinned over it, as a folder beside it is.
    @Test @MainActor func aMoreRowIsBroughtBelowThePinnedParents() async throws {
        let controller = await scrolledSidebar()
        var options = controller.model.options
        options.shortensLongFolders = true
        controller.model.options = options
        await controller.model.folderOpened("/Volumes/Probe/a/b/n30", .other)
        await controller.model.folderOpened("/Volumes/Probe/z", .other)
        controller.refresh()
        let more = try #require(controller.tree.index(ofItem: .more(parent: "/Volumes/Probe/a/b", first: 0)))
        let folder = try #require(controller.tree.index(ofItem: .filesystem("/Volumes/Probe/a/b/n30")))
        #expect(controller.tree.coveredTop(more) == controller.tree.coveredTop(folder))
        #expect(controller.tree.coveredTop(more) > 0)
    }

    /// Page Down in the tree is a step of the keyboard, as an arrow's: nothing folds for it.
    @Test @MainActor func aPageOfRowsFoldsNothing() async throws {
        let controller = await scrolledSidebar()
        var options = controller.model.options
        options.foldsLeftFolders = true
        controller.model.options = options
        var asked: [(String, SidebarOpen)] = []
        controller.model.openFolder = { path, open in asked.append((path, open)) }
        let moves = controller.model.tidy.moves
        _ = controller.movePage(forward: true, size: .full)
        let (path, open) = try #require(asked.last)
        #expect(open.isArrowStep)
        await controller.model.folderOpened(path, open)
        #expect(controller.model.tidy.moves == moves)
    }
    /// The bar under the tree names the Trash while it is on screen, though the tree stays where it was, and the
    /// tree's top again once the Trash is left.
    @Test @MainActor func theBarNamesTheTrashWhileItIsOnScreen() async {
        let controller = SidebarViewController()
        controller.view.frame = NSRect(x: 0, y: 0, width: 260, height: 400)
        controller.model.homePath = "/Users/demo"
        controller.model.readChildren = { _, _ in [] }
        controller.model.hasHiddenFlag = { _ in false }
        await controller.model.folderOpened("/Users/demo/Documents", .other)
        #expect(controller.optionsBar.rootButton.title == "demo")
        await controller.model.folderOpened(
            "/Users/demo/.Trash", SidebarOpen(origin: .location(.location("/Users/demo/.Trash"))))
        #expect(controller.model.rootPath == "/Users/demo")
        #expect(controller.optionsBar.rootButton.title == "Trash")
        #expect(controller.optionsBar.rootButton.symbol == "trash")
        await controller.model.folderOpened("/Users/demo/Documents", .other)
        #expect(controller.optionsBar.rootButton.title == "demo")
    }

    @Test @MainActor func aWheelOverThePinnedParentsScrollsTheTree() async throws {
        let controller = await scrolledSidebar()
        let tree = controller.tree
        let parents = controller.wayFinder.parents
        #expect(!parents.isHidden)
        let point = NSPoint(x: 60, y: parents.frame.minY + 14)
        let hit = try #require(tree.hitTest(tree.superview?.convert(point, from: tree) ?? point))
        #expect(hit === parents)
        var scrolled = 0
        tree.scroll.onScrollByHand = { scrolled += 1 }
        // An event made here and handed to the view, never posted.
        let wheel = try #require(
            CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: -30, wheel2: 0, wheel3: 0)
                .flatMap { NSEvent(cgEvent: $0) })
        hit.scrollWheel(with: wheel)
        #expect(scrolled == 1)
    }

    @Test @MainActor func filesDroppedOnAPinnedParentGoIntoItsFolder() async throws {
        let controller = await scrolledSidebar()
        let tree = controller.tree
        let parents = controller.wayFinder.parents
        // The second pinned row: "a", over a row of "b"'s subfolders.
        let point = NSPoint(x: 60, y: parents.frame.minY + 1.5 * (tree.itemRowHeight ?? 28))
        let row = tree.dropRow(at: tree.outline.convert(point, from: tree))
        #expect(row?.item.path == "/Volumes/Probe/a")
    }

    @Test @MainActor func aClickedRowIsLetGoOnceTheTreeIsScrolledOtherwise() async throws {
        let controller = await scrolledSidebar()
        let tree = controller.tree
        tree.scrollTop = 0
        controller.refresh()
        let id = TreeItemID.filesystem("/Volumes/Probe/a/b/n03")
        let offset = try #require(tree.offsetInView(ofItem: id))
        controller.clickedRow = (id, offset)
        controller.drawnScrollTop = tree.scrollTop
        // Its scroll bar dragged, a mark or the button back clicked: none is a wheel.
        tree.scrollTop = 900
        let scrolled = tree.scrollTop
        controller.refresh()
        #expect(tree.scrollTop == scrolled)
        #expect(controller.clickedRow == nil)
    }
}
