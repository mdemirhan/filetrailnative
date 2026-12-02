// Checks that a row's box draws again when its cell is given another row
import AppKit
import FTFoundation
import Testing

@testable import FTAppKit

@MainActor
@Suite struct SidebarRowBoxTests {
    // The list hands a cell to another row as it scrolls: the box has its own layer, and keeps a selection's fill until
    // told, which left rows highlighted that weren't selected. A layer's view always says it has nothing to draw, so the
    // layer is asked.
    @Test func aCellGivenAnotherRowDrawsItsBoxAgain() throws {
        let item = TreePresentationItem(
            id: .filesystem("/x"), kind: .filesystem, label: "Row", depth: 0, path: "/x", parentID: nil,
            expanded: false, canExpand: false)
        var state = SidebarRowState(
            item: item, subview: .tree, selection: .focused, menuTarget: false, drop: nil, ejecting: false,
            dragging: false, dropLine: nil, showsLoading: false, density: .standard, hasDisclosure: true)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 240, height: 26), styleMask: [], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let cell = SidebarItemCell(frame: NSRect(x: 0, y: 0, width: 240, height: 26))
        window.contentView = cell
        cell.configure(state, width: 240)
        cell.layoutSubtreeIfNeeded()
        // A window never shown makes no layers, so the box is given the one it has on screen.
        cell.box.wantsLayer = true
        let layer = try #require(cell.box.layer)
        layer.displayIfNeeded()
        #expect(!layer.needsDisplay())

        state.selection = .none
        cell.configure(state, width: 240)
        #expect(layer.needsDisplay())
    }

    /// A folded row with a trail is told as folded; one with none, drawn as a closed row, is told as one.
    @Test func aFoldedRowWithNoTrailIsToldAsAClosedRow() {
        func chevronTip(_ cell: SidebarItemCell) -> String? {
            cell.box.subviews.first { $0.accessibilityIdentifier() == "sidebar.row.chevron" }?.toolTip
        }
        func cell(trail: [String]?) -> SidebarItemCell {
            var item = TreePresentationItem(
                id: .filesystem("/x"), kind: .filesystem, label: "Row", depth: 1, path: "/x", parentID: nil,
                expanded: false, canExpand: true)
            item.folded = true
            item.trail = trail
            let state = SidebarRowState(
                item: item, subview: .tree, selection: .none, menuTarget: false, drop: nil, ejecting: false,
                dragging: false, dropLine: nil, showsLoading: false, density: .standard, hasDisclosure: true)
            let cell = SidebarItemCell(frame: NSRect(x: 0, y: 0, width: 240, height: 26))
            cell.configure(state, width: 240)
            return cell
        }
        let withTrail = cell(trail: ["a", "b"])
        #expect(chevronTip(withTrail) == "Unfold: bring back the folders that were open here")
        #expect(withTrail.box.toolTip?.contains("Folded") == true)
        let noTrail = cell(trail: nil)
        #expect(chevronTip(noTrail) == "Expand Folder")
        #expect(noTrail.box.toolTip == "/x")
    }

    @Test func aHiddenFoldersIconIsFadedAndItsNameIsNot() {
        func cell(hidden: Bool) -> SidebarItemCell {
            let item = TreePresentationItem(
                id: .filesystem("/x"), kind: .filesystem, label: "Row", depth: 0, path: "/x", parentID: nil,
                expanded: false, canExpand: false, isHidden: hidden)
            let state = SidebarRowState(
                item: item, subview: .tree, selection: .none, menuTarget: false, drop: nil, ejecting: false,
                dragging: false, dropLine: nil, showsLoading: false, density: .standard, hasDisclosure: true)
            let cell = SidebarItemCell(frame: NSRect(x: 0, y: 0, width: 240, height: 26))
            cell.configure(state, width: 240)
            return cell
        }
        #expect(cell(hidden: true).icon.alphaValue == CGFloat(HiddenItemLook.iconAlpha))
        #expect(cell(hidden: true).label.alphaValue == 1)
        #expect(cell(hidden: false).icon.alphaValue == 1)
    }
}
