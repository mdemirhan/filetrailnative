// The popovers that take the keyboard (Tags…, a filter group's choices, Permissions, All Metadata…) give it back,
// closed by Escape, to the pane that had it before they opened
import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct PopoverKeyboardTests {
        /// A tab with the tree holding the keyboard: the list has it on its own, so the tree shows the pane that had
        /// it is the one that has it back.
        private func treeFocused() async throws -> (ExplorerHarness, MainWindowController, NSView) {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            tab.perform(.focusTreePane)
            #expect(tab.focusedPane == .tree)
            return (harness, tab, try #require(tab.window?.contentView))
        }

        /// The popover, open, has the window's keyboard: here it is let go of to stand for that.
        private func popoverTakesTheKeyboard(_ tab: MainWindowController) {
            tab.window?.makeFirstResponder(nil)
            #expect(tab.focusedPane == nil)
        }

        private let escape = #selector(NSResponder.cancelOperation(_:))

        @Test func tagsClosedByEscapeGiveTheKeyboardBack() async throws {
            let (harness, tab, anchor) = try await treeFocused()
            let popover = TagsPopover(
                paths: ["/tmp/a"], items: FinderTagsOnItems(itemCount: 1, tags: [], counts: [:], failures: []),
                title: "Tags"
            ) { _, _ in nil }
            popover.show(relativeTo: anchor.bounds, of: anchor)
            popoverTakesTheKeyboard(tab)
            _ = popover.view.control(popover.view.filter, textView: NSTextView(), doCommandBy: escape)
            #expect(tab.focusedPane == .tree)
            await harness.close()
        }

        @Test func filterChoicesClosedByEscapeGiveTheKeyboardBack() async throws {
            let (harness, tab, anchor) = try await treeFocused()
            let popover = FilterChoicesPopover(group: .category, rows: { [] }, onToggle: { _ in }, onClearGroup: {})
            popover.show(from: anchor)
            popoverTakesTheKeyboard(tab)
            _ = popover.view.control(popover.view.filter, textView: NSTextView(), doCommandBy: escape)
            #expect(tab.focusedPane == .tree)
            await harness.close()
        }

        @Test func permissionsClosedByEscapeGiveTheKeyboardBack() async throws {
            let (harness, tab, anchor) = try await treeFocused()
            let read = PermissionsRead(
                checklist: PermissionsChecklist(items: [
                    PermissionsItem(
                        path: "/tmp/a.txt", mode: 0o644, locked: false, hidden: false, isFolder: false,
                        owner: "me", group: "staff", isYours: true)
                ]), refusal: nil)
            let popover = PermissionsPopover(
                paths: ["/tmp/a.txt"], read: read, title: "a.txt", change: { _, _, _ in nil }, readAgain: { _ in read })
            popover.show(relativeTo: anchor.bounds, of: anchor)
            popoverTakesTheKeyboard(tab)
            popover.view.cancelOperation(nil)
            #expect(tab.focusedPane == .tree)
            // From the Mode field too.
            popoverTakesTheKeyboard(tab)
            _ = popover.view.control(popover.view.modeField, textView: NSTextView(), doCommandBy: escape)
            #expect(tab.focusedPane == .tree)
            await harness.close()
        }

        @Test func allMetadataClosedByEscapeGivesTheKeyboardBack() async throws {
            let (harness, tab, anchor) = try await treeFocused()
            let popover = ImageMetadataPopover(path: "/tmp/a.jpg", metadata: nil) { _, _ in }
            popover.show(relativeTo: anchor.bounds, of: anchor)
            popoverTakesTheKeyboard(tab)
            popover.view.cancelOperation(nil)
            #expect(tab.focusedPane == .tree)
            await harness.close()
        }
    }
}
