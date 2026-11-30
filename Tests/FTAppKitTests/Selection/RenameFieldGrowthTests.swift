// The rename field growing with the name typed into it, in every view, the whole name in view to its last letter
import AppKit
import FTFileSystem
import FTFoundation
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct RenameFieldGrowthTests {
        static let long = "Dự báo thời tiết widget cho màn hình chính của điện thoại.jsx"
        nonisolated static let views: [AppCommand] = [.viewAsIcons, .viewAsList, .viewAsDetails, .viewAsPreviewGrid]

        private func open(_ view: AppCommand) async throws -> (ExplorerHarness, MainWindowController) {
            let harness = try ExplorerHarness.windowless()
            for name in ["a.txt", "b.txt", Self.long, "c.txt", "d.txt", "e.txt"] {
                try Data().write(to: harness.folder.appending(name))
            }
            let tab = try await harness.open()
            tab.perform(view)
            #expect(
                await waitUntil {
                    tab.content.pane != nil && tab.content.entries.contains { $0.name == Self.long }
                })
            harness.layout(tab)
            return (harness, tab)
        }

        private func rename(_ name: String, _ tab: MainWindowController) throws -> InlineRenameField {
            let entry = try #require(tab.content.entries.first { $0.name == name })
            tab.content.select(paths: [entry.path])
            #expect(tab.content.beginRename(path: entry.path))
            return try #require(identified("rename.field", in: tab.window?.contentView).first as? InlineRenameField)
        }

        /// Where the editor shows the letters `range` of the name, in its clip view's coordinates.
        private func shown(_ range: NSRange, _ editor: NSTextView) throws -> NSRect {
            let layout = try #require(editor.layoutManager)
            let container = try #require(editor.textContainer)
            let glyphs = layout.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            let rect = layout.boundingRect(forGlyphRange: glyphs, in: container)
                .offsetBy(dx: editor.textContainerOrigin.x, dy: editor.textContainerOrigin.y)
            return try #require(editor.superview).convert(rect, from: editor)
        }

        /// The first and the last letter are both in the part of the editor shown.
        private func wholeNameIsShown(_ field: InlineRenameField) throws -> Bool {
            let editor = try #require(field.currentEditor() as? NSTextView)
            let visible = try #require(editor.superview).bounds.insetBy(dx: -0.5, dy: -0.5)
            let length = (editor.string as NSString).length
            let first = try shown(NSRange(location: 0, length: 1), editor)
            let last = try shown(NSRange(location: length - 1, length: 1), editor)
            return visible.contains(first) && visible.contains(last)
        }

        // A name longer than its place is shown whole, from its first letter to its last, as it opens and as it is
        // typed into: the field grows with it.
        @Test(arguments: views)
        func aLongNameIsShownWholeAndTheFieldGrowsWithIt(_ view: AppCommand) async throws {
            let (harness, tab) = try await open(view)
            let field = try rename(Self.long, tab)
            let placement = try #require(field.placement)
            #expect(try wholeNameIsShown(field))

            let editor = try #require(field.currentEditor() as? NSTextView)
            let before = field.frame
            editor.setSelectedRange(NSRange(location: (editor.string as NSString).length, length: 0))
            editor.insertText(" và máy tính bảng của tôi nữa", replacementRange: editor.selectedRange())
            #expect(field.frame.width > before.width || field.frame.height > before.height)
            #expect(try wholeNameIsShown(field))
            // The editor is where the text is drawn, 5 in from the field's left edge.
            let first = try shown(NSRange(location: 0, length: 1), editor)
            let clip = try #require(editor.superview)
            if case .right = placement.growth {
                let inset = field.convert(first, from: clip).minX
                #expect(abs(inset - CGFloat(SelectionLayout.Rename.paddingInline)) < 0.5)
            }

            // Taken back out, it shrinks again, never below the name's own place.
            editor.selectAll(nil)
            editor.insertText("x", replacementRange: editor.selectedRange())
            #expect(field.frame.size == placement.base.size)
            tab.content.renameCancelled()
            await harness.close()
        }

        // In the Compact List a long name wraps in its own column, lined up with the name, never over the next column.
        @Test func theCompactListFieldWrapsInItsColumn() async throws {
            let (harness, tab) = try await open(.viewAsList)
            let field = try rename(Self.long, tab)
            let placement = try #require(field.placement)
            #expect(field.frame.minX == placement.base.minX && field.frame.width == placement.base.width)
            #expect(field.frame.height > placement.base.height)
            #expect(field.alignment == .left)
            #expect(try wholeNameIsShown(field))
            tab.content.renameCancelled()
            await harness.close()
        }

        // Scrolled out of view, the item takes its field with it: the field isn't left at the pane's edge over another
        // item.
        @Test(arguments: [AppCommand.viewAsIcons, .viewAsList])
        func aFieldScrolledOutOfViewGoesWithItsItem(_ view: AppCommand) async throws {
            let harness = try ExplorerHarness.windowless()
            let path = try harness.makeFolder(named: "Many", files: 600).path
            let tab = try await harness.open(path)
            tab.perform(view)
            #expect(await waitUntil { tab.content.pane != nil && tab.content.entries.count == 600 })
            harness.layout(tab)
            let grid = try #require(tab.content.pane as? ItemGridPane)
            #expect(tab.content.beginRename(path: tab.content.entries[0].path))
            let field = try #require(grid.renameField)
            let placed = field.frame
            #expect(grid.scroll(by: 4000))
            // A scroll lays the pane out again, which places the field for what is in view now.
            grid.layoutPane()
            let placement = try #require(field.placement)
            #expect(!placement.base.intersects(placement.room))
            #expect(field.frame == placed)
            #expect(!field.frame.intersects(grid.collection.visibleRect))
            tab.content.renameCancelled()
            await harness.close()
        }

        // A short name's field is where it always was.
        @Test(arguments: views)
        func aShortNameKeepsItsPlace(_ view: AppCommand) async throws {
            let (harness, tab) = try await open(view)
            let field = try rename("b.txt", tab)
            #expect(field.frame == field.placement?.base)
            #expect(try wholeNameIsShown(field))
            tab.content.renameCancelled()
            await harness.close()
        }

        // A name has no line breaks, in a field that wraps too: one pasted in becomes a space.
        @Test func aLineBreakPastedIntoAFieldThatWrapsBecomesASpace() async throws {
            let (harness, tab) = try await open(.viewAsIcons)
            let field = try rename("b.txt", tab)
            let editor = try #require(field.currentEditor() as? NSTextView)
            editor.insertText("one\ntwo\r\nthree", replacementRange: NSRange(location: 0, length: 1))
            #expect(field.stringValue == "one two  three.txt")
            tab.content.renameCancelled()
            await harness.close()
        }
    }
}

/// Where the field goes for a name, by the placement a view gives it.
@MainActor
struct RenameFieldFrameTests {
    let font = NSFont.systemFont(ofSize: 13)
    let long = String(repeating: "word ", count: 30) + "end.txt"

    // One line grows to the right as far as the room, then is moved left over what is before it.
    @Test func oneLineGrowsRightThenMovesLeftAtTheEdge() {
        let base = NSRect(x: 100, y: 40, width: 120, height: 20)
        let room = NSRect(x: 6, y: 0, width: 588, height: 400)
        let short = InlineRenameField.frame(for: "a.txt", font: font, in: .init(base: base, growth: .right, room: room))
        #expect(short == base)

        let middle = "A name somewhat longer than its column.txt"
        let grown = InlineRenameField.frame(for: middle, font: font, in: .init(base: base, growth: .right, room: room))
        #expect(grown.minX == base.minX && grown.width > base.width && grown.height == base.height)

        let atEdge = NSRect(x: 480, y: 40, width: 110, height: 20)
        let moved = InlineRenameField.frame(
            for: middle, font: font, in: .init(base: atEdge, growth: .right, room: room))
        #expect(moved.maxX == room.maxX && moved.minX < atEdge.minX && moved.width == grown.width)

        let full = InlineRenameField.frame(for: long, font: font, in: .init(base: base, growth: .right, room: room))
        #expect(full.minX == room.minX && full.width == room.width)
    }

    // Wrapped, the field is centered on the name's place, wider up to its limit, then taller a line at a time up to
    // the most lines, inside the room and moved up where the room ends below it.
    @Test func wrappedGrowsWiderThenTallerInsideTheRoom() {
        let base = NSRect(x: 200, y: 100, width: 90, height: 20)
        let room = NSRect(x: 6, y: 6, width: 588, height: 388)
        let wrap = RenamePlacement.Growth.wrap(maxWidth: 160, maxLines: 8)
        let one = InlineRenameField.frame(for: "a.txt", font: font, in: .init(base: base, growth: wrap, room: room))
        #expect(one == base)

        let line = RenameText.lineHeight(font)
        let two = InlineRenameField.frame(
            for: "A name too long for one line.txt", font: font, in: .init(base: base, growth: wrap, room: room))
        #expect(two.width == 160 && two.midX == base.midX && two.minY == base.minY)
        #expect(two.height == base.height + line)

        let most = InlineRenameField.frame(for: long, font: font, in: .init(base: base, growth: wrap, room: room))
        #expect(most.height == base.height + 7 * line)

        let low = NSRect(x: 200, y: 360, width: 90, height: 20)
        let up = InlineRenameField.frame(for: long, font: font, in: .init(base: low, growth: wrap, room: room))
        #expect(up.maxY == room.maxY && up.height == most.height)

        // A room shorter than the most lines takes as many as fit, the rest scrolled to.
        let short = NSRect(x: 6, y: 6, width: 588, height: 70)
        let top = NSRect(x: 200, y: 10, width: 90, height: 20)
        let fitted = InlineRenameField.frame(for: long, font: font, in: .init(base: top, growth: wrap, room: short))
        #expect(fitted.height <= short.height && fitted.height > short.height - line && fitted.minY >= short.minY)

        // A place out of the room (its item scrolled away) keeps the field on it, unmoved.
        let away = NSRect(x: 200, y: 900, width: 90, height: 20)
        let gone = InlineRenameField.frame(for: long, font: font, in: .init(base: away, growth: wrap, room: room))
        #expect(gone.minY == away.minY && gone.midX == away.midX && gone.height == most.height)

        let left = NSRect(x: 0, y: 100, width: 90, height: 20)
        let kept = InlineRenameField.frame(for: long, font: font, in: .init(base: left, growth: wrap, room: room))
        #expect(kept.minX == room.minX)
    }
}
