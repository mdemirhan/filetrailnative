// Undo and Redo on a real disk, through the write coordinator as the app runs them: each operation's round trip,
// chains, and what happens when things changed in between.
import Darwin
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTOperations

@MainActor
@Suite(.serialized, .localOperationHang)
struct UndoExecutionTests {
    private func items(_ end: WriteOperationEvent) -> [WriteOperationItem] { end.result?.items ?? [] }

    // MARK: Round trips

    @Test func renamesBackAndAgainOnRedo() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/a.txt", "a")
            let t = UndoTest(root: root, trashDir: trashDir)
            let before = t.snapshot()
            try await t.rename("\(root)/a.txt", "b.txt")
            let after = t.snapshot()
            #expect(try await t.undo().status == .completed)
            #expect(t.snapshot() == before)
            #expect(t.history.menu() == UndoMenuLabels(undo: nil, redo: "Rename", cantUndo: false))
            #expect(try await t.undo(.redo).status == .completed)
            #expect(t.snapshot() == after)
            #expect(t.history.menu() == UndoMenuLabels(undo: "Rename", redo: nil, cantUndo: false))
            await t.shutDown()
        }
    }

    @Test func movesANewFolderToTheTrashAndPutsItBackOnRedo() async throws {
        try await withUndoFolder { root, trashDir in
            let t = UndoTest(root: root, trashDir: trashDir)
            let before = t.snapshot()
            try await t.newFolder(root, "New")
            let after = t.snapshot()
            try await t.undo()
            #expect(t.snapshot() == before)
            #expect(t.inTrash() == ["1-New"])
            try await t.undo(.redo)
            #expect(t.snapshot() == after)
            #expect(t.inTrash() == [])
            await t.shutDown()
        }
    }

    @Test func putsItemsBackFromTheTrashAndMovesThemThereAgainOnRedo() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/a.txt", "a")
            try UndoDisk.mkdir("\(root)/Folder")
            try UndoDisk.write("\(root)/Folder/inside.txt", "inside")
            let t = UndoTest(root: root, trashDir: trashDir)
            let before = t.snapshot()
            try await t.trash("\(root)/a.txt", "\(root)/Folder")
            #expect(t.history.menu().undo == "Move to Trash of 2 Items")
            let undone = try await t.undo()
            #expect(t.snapshot() == before)
            #expect(t.inTrash() == [])
            // A put back reads as a move out of the Trash.
            #expect(
                items(undone).contains {
                    $0.sourcePath == "\(trashDir)/1-a.txt" && $0.destinationPath == "\(root)/a.txt"
                        && $0.status == .completed
                })
            try await t.undo(.redo)
            #expect(!UndoDisk.exists("\(root)/a.txt"))
            #expect(t.inTrash().count == 2)
            try await t.undo()
            #expect(t.snapshot() == before)
            await t.shutDown()
        }
    }

    @Test func renamesABatchBackSwapsAndAFolderWithItemsInItIncluded() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/a.txt", "a")
            try UndoDisk.write("\(root)/b.txt", "b")
            try UndoDisk.mkdir("\(root)/F")
            try UndoDisk.write("\(root)/F/c.txt", "c")
            let t = UndoTest(root: root, trashDir: trashDir)
            let before = t.snapshot()
            try await t.batchRename([
                ("\(root)/a.txt", "b.txt", false), ("\(root)/b.txt", "a.txt", false), ("\(root)/F", "G", true),
                ("\(root)/F/c.txt", "d.txt", false),
            ])
            let after = t.snapshot()
            #expect(try UndoDisk.read("\(root)/G/d.txt") == "c")
            try await t.undo()
            #expect(t.snapshot() == before)
            try await t.undo(.redo)
            #expect(t.snapshot() == after)
            await t.shutDown()
        }
    }

    @Test func movesCopiesToTheTrashAndPutsThemBackOnRedo() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.mkdir("\(root)/src")
            try UndoDisk.mkdir("\(root)/dst")
            try UndoDisk.write("\(root)/src/a.txt", "a")
            try UndoDisk.mkdir("\(root)/src/Folder")
            let t = UndoTest(root: root, trashDir: trashDir)
            let before = t.snapshot()
            try await t.paste(.copy, ["\(root)/src/a.txt", "\(root)/src/Folder"], into: "\(root)/dst")
            let after = t.snapshot()
            #expect(t.history.menu().undo == "Copy of 2 Items")
            try await t.undo()
            #expect(t.snapshot() == before)
            #expect(t.inTrash() == ["1-Folder", "2-a.txt"])
            try await t.undo(.redo)
            #expect(t.snapshot() == after)
            await t.shutDown()
        }
    }

    @Test func movesMovedItemsBack() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.mkdir("\(root)/src")
            try UndoDisk.mkdir("\(root)/dst")
            try UndoDisk.write("\(root)/src/a.txt", "a")
            let t = UndoTest(root: root, trashDir: trashDir)
            let before = t.snapshot()
            try await t.paste(.cut, ["\(root)/src/a.txt"], into: "\(root)/dst")
            let after = t.snapshot()
            try await t.undo()
            #expect(t.snapshot() == before)
            try await t.undo(.redo)
            #expect(t.snapshot() == after)
            await t.shutDown()
        }
    }

    @Test(arguments: [CopyPasteMode.copy, .cut])
    func takesBackAReplaceTheNewItemAwayTheOldOneBackInItsPlace(mode: CopyPasteMode) async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.mkdir("\(root)/src")
            try UndoDisk.mkdir("\(root)/dst")
            try UndoDisk.write("\(root)/src/a.txt", "new")
            try UndoDisk.write("\(root)/dst/a.txt", "old")
            let pasteTrash = "\(root)/paste-trash"
            try UndoDisk.mkdir(pasteTrash)
            let t = UndoTest(root: root, trashDir: trashDir)
            let before = t.snapshot().filter { !$0.hasPrefix("paste-trash") }
            try await t.paste(
                mode, ["\(root)/src/a.txt"], into: "\(root)/dst", policy: NativePaste.replaceAll,
                fileSystem: NativePaste.withTrash(pasteTrash))
            #expect(try UndoDisk.read("\(root)/dst/a.txt") == "new")
            #expect(try await t.undo().status == .completed)
            #expect(t.snapshot().filter { !$0.hasPrefix("paste-trash") } == before)
            #expect(try UndoDisk.read("\(root)/dst/a.txt") == "old")
            #expect(UndoDisk.names(pasteTrash) == [])
            // And done again.
            try await t.undo(.redo)
            #expect(try UndoDisk.read("\(root)/dst/a.txt") == "new")
            #expect(UndoDisk.exists("\(root)/src/a.txt") == (mode == .copy))
            await t.shutDown()
        }
    }

    // MARK: New Folder with Selection

    @Test func putsTheItemsInANewFolderAndOneUndoPutsThemBack() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/a.txt", "a")
            try UndoDisk.write("\(root)/b.txt", "b")
            try UndoDisk.write("\(root)/c.txt", "c")
            try UndoDisk.mkdir("\(root)/untitled folder")
            let t = UndoTest(root: root, trashDir: trashDir)
            let before = t.snapshot()
            let made = try await t.newFolderWithSelection(root, ["\(root)/a.txt", "\(root)/b.txt"])
            #expect(made.status == .completed)
            // "untitled folder" was taken: the next free name.
            #expect(made.result?.targetPath == "\(root)/untitled folder 2")
            #expect(UndoDisk.names("\(root)/untitled folder 2") == ["a.txt", "b.txt"])
            #expect(UndoDisk.exists("\(root)/c.txt"))
            #expect(t.history.menu() == UndoMenuLabels(undo: "New Folder with Selection", redo: nil, cantUndo: false))
            let after = t.snapshot()
            // The folder holds what it was made with: nothing to ask.
            let prepared = try await t.prepare()
            #expect(prepared.changed.isEmpty)
            #expect(prepared.nameTaken.isEmpty)
            #expect(try await t.undo().status == .completed)
            #expect(t.snapshot() == before)
            #expect(t.history.menu() == UndoMenuLabels(undo: nil, redo: "New Folder with Selection", cantUndo: false))
            #expect(try await t.undo(.redo).status == .completed)
            #expect(t.snapshot() == after)
            await t.shutDown()
        }
    }

    // A file copied into the new folder beside the items moved (a sidecar a picture left outside shares) is one step
    // of Undo with them: Undo takes the copy away and the folder, the original untouched; Redo puts it all back.
    @Test func copiesIntoTheNewFolderAndOneUndoTakesTheCopyAway() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/IMG_1.JPG", "jpeg")
            try UndoDisk.write("\(root)/IMG_1.ARW", "raw")
            try UndoDisk.write("\(root)/IMG_1.xmp", "edits")
            let t = UndoTest(root: root, trashDir: trashDir)
            let before = t.snapshot()
            let made = try await t.finish(
                t.coordinator.newFolderWithSelection(
                    parentDirectoryPath: root, itemPaths: ["\(root)/IMG_1.JPG"],
                    copies: [.init(path: "\(root)/IMG_1.xmp")],
                    folderName: "untitled folder", window: t.window))
            #expect(made.status == .completed)
            #expect(made.result?.items.map(\.mode) == [nil, .copy])
            #expect(UndoDisk.names("\(root)/untitled folder") == ["IMG_1.JPG", "IMG_1.xmp"])
            #expect(try UndoDisk.read("\(root)/untitled folder/IMG_1.xmp") == "edits")
            #expect(try UndoDisk.read("\(root)/IMG_1.xmp") == "edits")
            #expect(UndoDisk.exists("\(root)/IMG_1.ARW"))
            let after = t.snapshot()
            #expect(try await t.prepare().changed.isEmpty)
            #expect(try await t.undo().status == .completed)
            #expect(t.snapshot() == before)
            #expect(try await t.undo(.redo).status == .completed)
            #expect(t.snapshot() == after)
            await t.shutDown()
        }
    }

    // A copy goes in only with a picture of its: one whose picture couldn't be moved isn't made, while the rest go
    // in as asked, and one Undo takes back what was done.
    @Test func aCopyGoesInOnlyWithItsPicture() async throws {
        try await withUndoFolder { root, trashDir in
            for name in ["IMG_1.JPG", "IMG_1.ARW", "IMG_1.xmp", "IMG_2.JPG", "IMG_2.ARW", "IMG_2.xmp"] {
                try UndoDisk.write("\(root)/\(name)", name)
            }
            let disk = NativeWriteFileSystem()
            let t = UndoTest(root: root, trashDir: trashDir) { fileSystem in
                fileSystem.renameExclusiveImpl = { from, to in
                    if from.hasSuffix("/IMG_1.JPG") { throw codedError(.errno(EACCES), "EACCES: permission denied") }
                    try disk.renameExclusive(from, to)
                }
            }
            let before = t.snapshot()
            let made = try await t.finish(
                t.coordinator.newFolderWithSelection(
                    parentDirectoryPath: root, itemPaths: ["\(root)/IMG_1.JPG", "\(root)/IMG_2.JPG"],
                    copies: [
                        .init(path: "\(root)/IMG_1.xmp", pictures: ["\(root)/IMG_1.JPG"]),
                        .init(path: "\(root)/IMG_2.xmp", pictures: ["\(root)/IMG_2.JPG"]),
                    ],
                    folderName: "untitled folder", window: t.window))
            #expect(made.status == .partial)
            #expect(UndoDisk.names("\(root)/untitled folder") == ["IMG_2.JPG", "IMG_2.xmp"])
            #expect(made.result?.items.map(\.status) == [.failed, .completed, .skipped, .completed])
            #expect(try await t.undo().status == .completed)
            #expect(t.snapshot() == before)
            await t.shutDown()
        }
    }

    // A folder that can't be made makes nothing: the copies are said not begun with the items.
    @Test func aFolderThatCantBeMadeSaysItsCopiesNotBegunToo() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/IMG_1.JPG", "jpeg")
            try UndoDisk.write("\(root)/IMG_1.xmp", "edits")
            let t = UndoTest(root: root, trashDir: trashDir) { fileSystem in
                fileSystem.mkdirImpl = { _ in throw codedError(.errno(EACCES), "EACCES: permission denied") }
            }
            let made = try await t.finish(
                t.coordinator.newFolderWithSelection(
                    parentDirectoryPath: root, itemPaths: ["\(root)/IMG_1.JPG"],
                    copies: [.init(path: "\(root)/IMG_1.xmp", pictures: ["\(root)/IMG_1.JPG"])],
                    folderName: "untitled folder", window: t.window))
            #expect(made.status == .failed)
            #expect(made.result?.items.map(\.sourcePath) == ["\(root)/IMG_1.JPG", "\(root)/IMG_1.xmp"])
            #expect(made.result?.items.last?.mode == .copy)
            await t.shutDown()
        }
    }

    // Nothing moved in: no copy is made, each said left out with why, and the empty folder goes.
    @Test func makesNoCopyWhenNothingWentIntoTheNewFolder() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/IMG_1.JPG", "jpeg")
            try UndoDisk.write("\(root)/IMG_1.xmp", "edits")
            try UndoDisk.write("\(root)/notes.txt", "notes")
            let t = UndoTest(root: root, trashDir: trashDir) { fileSystem in
                fileSystem.renameExclusiveImpl = { _, _ in
                    throw codedError(.errno(EACCES), "EACCES: permission denied")
                }
            }
            let before = t.snapshot()
            let made = try await t.finish(
                t.coordinator.newFolderWithSelection(
                    parentDirectoryPath: root, itemPaths: ["\(root)/IMG_1.JPG"],
                    copies: [
                        .init(path: "\(root)/IMG_1.xmp", pictures: ["\(root)/IMG_1.JPG"]),
                        .init(path: "\(root)/notes.txt"),
                    ],
                    folderName: "untitled folder", window: t.window))
            #expect(made.status == .failed)
            let said = try #require(made.result?.items)
            #expect(said.count == made.totalItemCount)
            #expect(said.map(\.sourcePath) == ["\(root)/IMG_1.JPG", "\(root)/IMG_1.xmp", "\(root)/notes.txt"])
            #expect(said.map(\.status) == [.failed, .skipped, .skipped])
            #expect(said.map(\.mode) == [nil, .copy, .copy])
            #expect(
                said.dropFirst().map(\.error) == [
                    "Not made: \u{201C}IMG_1.JPG\u{201D} didn\u{2019}t go.", "Not made: nothing went in.",
                ])
            #expect(t.snapshot() == before)
            await t.shutDown()
        }
    }

    @Test func asksBeforeUndoingANewFolderWithSelectionSomethingElseWasPutIn() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/a.txt", "a")
            let t = UndoTest(root: root, trashDir: trashDir)
            try await t.newFolderWithSelection(root, ["\(root)/a.txt"])
            try UndoDisk.write("\(root)/untitled folder/notes.txt", "mine")
            let prepared = try await t.prepare()
            #expect(
                prepared.changed
                    == [UndoQuestion.ChangedItem(name: "untitled folder", putBack: false, replaced: false)])
            await t.shutDown()
        }
    }

    @Test func movesInWhatItCanAndUndoesThat() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/a.txt", "a")
            try UndoDisk.write("\(root)/b.txt", "b")
            let t = UndoTest(root: root, trashDir: trashDir) { fileSystem in
                fileSystem.renameExclusiveImpl = { from, to in
                    if from.hasSuffix("/b.txt") { throw codedError(.errno(EACCES), "EACCES: permission denied") }
                    try fileSystem.base.renameExclusive(from, to)
                }
            }
            let before = t.snapshot()
            let made = try await t.newFolderWithSelection(root, ["\(root)/a.txt", "\(root)/b.txt"])
            #expect(made.status == .partial)
            #expect(made.result?.items.map(\.status) == [.completed, .failed])
            #expect(UndoDisk.names("\(root)/untitled folder") == ["a.txt"])
            t.fileSystem.renameExclusiveImpl = nil
            #expect(try await t.undo().status == .completed)
            #expect(t.snapshot() == before)
            await t.shutDown()
        }
    }

    @Test func leavesNoFolderWhenNothingCouldGoIn() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/a.txt", "a")
            let t = UndoTest(root: root, trashDir: trashDir) { fileSystem in
                fileSystem.renameExclusiveImpl = { _, _ in
                    throw codedError(.errno(EACCES), "EACCES: permission denied")
                }
            }
            let before = t.snapshot()
            let made = try await t.newFolderWithSelection(root, ["\(root)/a.txt"])
            #expect(made.status == .failed)
            #expect(t.snapshot() == before)
            #expect(t.history.menu() == UndoMenuLabels(undo: nil, redo: nil, cantUndo: false))
            await t.shutDown()
        }
    }

    @Test func refusesItemsFromAnotherFolder() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.mkdir("\(root)/sub")
            try UndoDisk.write("\(root)/sub/a.txt", "a")
            let t = UndoTest(root: root, trashDir: trashDir)
            await #expect(throws: WriteCoordinatorError.self) {
                try await t.coordinator.newFolderWithSelection(
                    parentDirectoryPath: root, itemPaths: ["\(root)/sub/a.txt"], folderName: "untitled folder",
                    window: t.window)
            }
            #expect(!UndoDisk.exists("\(root)/untitled folder"))
            await t.shutDown()
        }
    }

    @Test func doesntAskAboutANewFolderAnItemWasMovedIntoAndBackOutOf() async throws {
        // A folder's date changes with every item in or out, so it must not count as a change.
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/a.txt", "a")
            let t = UndoTest(root: root, trashDir: trashDir)
            try await t.newFolder(root, "F")
            try await t.paste(.cut, ["\(root)/a.txt"], into: "\(root)/F")
            try await t.undo()
            let prepared = try await t.prepare()
            #expect(prepared.nameTaken.isEmpty)
            #expect(prepared.changed.isEmpty)
            await t.shutDown()
        }
    }

    @Test func doesntAskAboutANewFolderFinderWroteItsViewSettingsInto() async throws {
        try await withUndoFolder { root, trashDir in
            let t = UndoTest(root: root, trashDir: trashDir)
            try await t.newFolder(root, "F")
            try UndoDisk.write("\(root)/F/.DS_Store", "Finder")
            let prepared = try await t.prepare()
            #expect(prepared.nameTaken.isEmpty)
            #expect(prepared.changed.isEmpty)
            #expect(try await t.undo().status == .completed)
            #expect(!UndoDisk.exists("\(root)/F"))
            await t.shutDown()
        }
    }

    @Test func undoesAChainOfOperationsOneByOneBackToTheStart() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/a.txt", "a")
            let t = UndoTest(root: root, trashDir: trashDir)
            let before = t.snapshot()
            try await t.rename("\(root)/a.txt", "b.txt")
            try await t.newFolder(root, "F")
            try await t.paste(.cut, ["\(root)/b.txt"], into: "\(root)/F")
            try await t.trash("\(root)/F")
            for _ in 0..<4 {
                #expect(try await t.undo().status == .completed)
            }
            #expect(t.snapshot() == before)
            #expect(t.history.menu().undo == nil)
            await t.shutDown()
        }
    }

    // MARK: Changes made outside the app

    @Test func skipsAnItemThatIsGoneSaysSoAndForgetsTheOperation() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/a.txt", "a")
            let t = UndoTest(root: root, trashDir: trashDir)
            try await t.rename("\(root)/a.txt", "b.txt")
            try UndoDisk.remove("\(root)/b.txt")
            let undone = try await t.undo()
            #expect(undone.status == .failed)
            #expect(items(undone).map(\.status) == [.skipped])
            #expect(items(undone).first?.error == "“b.txt” is no longer in “\(NodePath.basename(root))”.")
            #expect(t.history.menu() == UndoMenuLabels(undo: nil, redo: nil, cantUndo: false))
            await t.shutDown()
        }
    }

    @Test func asksWhenAnOldNameIsTakenThenPutsTheItemBackWithANumber() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/a.txt", "a")
            try UndoDisk.write("\(root)/b.txt", "b")
            let t = UndoTest(root: root, trashDir: trashDir)
            try await t.trash("\(root)/a.txt", "\(root)/b.txt")
            try UndoDisk.write("\(root)/a.txt", "someone else's")
            let prepared = try await t.prepare()
            #expect(prepared.nameTaken == ["a.txt"])
            #expect(prepared.changed.isEmpty)
            #expect(try await t.undo().status == .completed)
            #expect(try UndoDisk.read("\(root)/a.txt") == "someone else's")
            #expect(try UndoDisk.read("\(root)/a 2.txt") == "a")
            #expect(try UndoDisk.read("\(root)/b.txt") == "b")
            // Redo moves the very item back to the Trash, under whatever name it has now.
            try await t.undo(.redo)
            #expect(!UndoDisk.exists("\(root)/a 2.txt"))
            await t.shutDown()
        }
    }

    @Test func putsAnItemBackWithANumberInAFolderWhoseNameIsTaken() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.mkdir("\(root)/F")
            let t = UndoTest(root: root, trashDir: trashDir)
            try await t.trash("\(root)/F")
            try UndoDisk.mkdir("\(root)/F")
            try await t.undo()
            #expect(UndoDisk.isDirectory("\(root)/F 2"))
            await t.shutDown()
        }
    }

    @Test func asksBeforeMovingACopyThatChangedToTheTrashSayingItIsADuplicate() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.mkdir("\(root)/src")
            try UndoDisk.write("\(root)/src/a.txt", "a")
            let t = UndoTest(root: root, trashDir: trashDir)
            try await t.paste(.copy, ["\(root)/src/a.txt"], into: "\(root)/src", action: .duplicate)
            try UndoDisk.write("\(root)/src/a copy.txt", "edited since")
            let prepared = try await t.prepare()
            #expect(prepared.action == .duplicate)
            #expect(prepared.nameTaken.isEmpty)
            #expect(prepared.changed == [UndoQuestion.ChangedItem(name: "a copy.txt", putBack: false, replaced: false)])
            try await t.undo()
            #expect(!UndoDisk.exists("\(root)/src/a copy.txt"))
            // The edits went to the Trash with it, and come back with Redo.
            try await t.undo(.redo)
            #expect(try UndoDisk.read("\(root)/src/a copy.txt") == "edited since")
            await t.shutDown()
        }
    }

    @Test func movesACopiedFolderSomethingWasAddedToTheTrashOnceAgreed() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.mkdir("\(root)/src/Folder")
            let t = UndoTest(root: root, trashDir: trashDir)
            try await t.paste(.copy, ["\(root)/src/Folder"], into: "\(root)/src", action: .duplicate)
            // An item added right inside the copied folder.
            try UndoDisk.write("\(root)/src/Folder copy/added.txt", "added")
            #expect(
                try await t.prepare().changed
                    == [UndoQuestion.ChangedItem(name: "Folder copy", putBack: false, replaced: false)])
            try await t.undo()
            #expect(!UndoDisk.exists("\(root)/src/Folder copy"))
            #expect(t.inTrash() == ["1-Folder copy"])
            await t.shutDown()
        }
    }

    @Test func neverMovesAnotherItemThatTookACopysNameToTheTrash() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.mkdir("\(root)/src")
            try UndoDisk.write("\(root)/src/a.txt", "a")
            let t = UndoTest(root: root, trashDir: trashDir)
            try await t.paste(.copy, ["\(root)/src/a.txt"], into: "\(root)/src", action: .duplicate)
            try UndoDisk.remove("\(root)/src/a copy.txt")
            try UndoDisk.mkdir("\(root)/src/a copy.txt")
            let undone = try await t.undo()
            #expect(items(undone).map(\.status) == [.skipped])
            #expect(items(undone).first?.error == "The “a copy.txt” in “src” is another item now.")
            #expect(UndoDisk.exists("\(root)/src/a copy.txt"))
            #expect(t.inTrash() == [])
            await t.shutDown()
        }
    }

    @Test func stillRenamesBackAFileAnAppSavedUnderANewId() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/a.txt", "a")
            let t = UndoTest(root: root, trashDir: trashDir)
            try await t.rename("\(root)/a.txt", "b.txt")
            // Saved the way many apps save: a new file takes the old one's place.
            try UndoDisk.write("\(root)/b.tmp", "saved")
            try UndoDisk.move("\(root)/b.tmp", "\(root)/b.txt")
            #expect(try await t.undo().status == .completed)
            #expect(try UndoDisk.read("\(root)/a.txt") == "saved")
            await t.shutDown()
        }
    }

    @Test func doesntMoveAnItemBackIntoAFolderThatIsGoneOrWasReplaced() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.mkdir("\(root)/src")
            try UndoDisk.mkdir("\(root)/dst")
            try UndoDisk.write("\(root)/src/a.txt", "a")
            let t = UndoTest(root: root, trashDir: trashDir)
            try await t.paste(.cut, ["\(root)/src/a.txt"], into: "\(root)/dst")
            try UndoDisk.remove("\(root)/src")
            let gone = try await t.undo()
            #expect(items(gone).map(\.status) == [.skipped])
            #expect(items(gone).first?.error == "Its folder “src” no longer exists.")
            try await t.paste(.cut, ["\(root)/dst/a.txt"], into: root)
            try UndoDisk.remove("\(root)/dst")
            try UndoDisk.mkdir("\(root)/dst")
            let replaced = try await t.undo()
            #expect(items(replaced).map(\.status) == [.skipped])
            #expect(items(replaced).first?.error == "Its folder “dst” was replaced by another folder.")
            #expect(UndoDisk.exists("\(root)/a.txt"))
            await t.shutDown()
        }
    }

    @Test func skipsAnItemEmptiedFromTheTrash() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/a.txt", "a")
            let t = UndoTest(root: root, trashDir: trashDir)
            try await t.trash("\(root)/a.txt")
            try UndoDisk.remove("\(trashDir)/1-a.txt")
            let undone = try await t.undo()
            #expect(items(undone).map(\.status) == [.skipped])
            #expect(items(undone).first?.error == "“a.txt” isn’t in the Trash any more.")
            await t.shutDown()
        }
    }

    private func pasteReplacing(_ t: UndoTest, _ root: String, mode: CopyPasteMode = .copy) async throws -> String {
        try UndoDisk.mkdir("\(root)/src")
        try UndoDisk.mkdir("\(root)/dst")
        try UndoDisk.write("\(root)/src/a.txt", "new")
        try UndoDisk.write("\(root)/dst/a.txt", "old")
        let pasteTrash = "\(root)/paste-trash"
        try UndoDisk.mkdir(pasteTrash)
        try await t.paste(
            mode, ["\(root)/src/a.txt"], into: "\(root)/dst", policy: NativePaste.replaceAll,
            fileSystem: NativePaste.withTrash(pasteTrash))
        return pasteTrash
    }

    @Test func putsAReplacedItemBackEvenWhenTheNewOneIsGoneAlready() async throws {
        try await withUndoFolder { root, trashDir in
            let t = UndoTest(root: root, trashDir: trashDir)
            _ = try await pasteReplacing(t, root)
            try UndoDisk.remove("\(root)/dst/a.txt")
            try await t.undo()
            #expect(try UndoDisk.read("\(root)/dst/a.txt") == "old")
            await t.shutDown()
        }
    }

    // The old item of a moving Replace comes back to its place outside the app (Finder's Put Back, replacing the new
    // one): it is not taken for the new one, an app's save of it, and stays where it is.
    @Test func leavesAReplacedItemPutBackOutsideTheAppWhereItIs() async throws {
        try await withUndoFolder { root, trashDir in
            let t = UndoTest(root: root, trashDir: trashDir)
            let pasteTrash = try await pasteReplacing(t, root, mode: .cut)
            let inTrash = try #require(UndoDisk.names(pasteTrash).first)
            try UndoDisk.remove("\(root)/dst/a.txt")
            try UndoDisk.move("\(pasteTrash)/\(inTrash)", "\(root)/dst/a.txt")
            let undone = try await t.undo()
            #expect(items(undone).first?.status == .skipped)
            #expect(try UndoDisk.read("\(root)/dst/a.txt") == "old")
            #expect(!UndoDisk.exists("\(root)/src/a.txt"))
            await t.shutDown()
        }
    }

    @Test func leavesAReplacedItemInTheTrashWhileTheNewOneCantBeMovedAway() async throws {
        try await withUndoFolder { root, trashDir in
            let t = UndoTest(root: root, trashDir: trashDir)
            let pasteTrash = try await pasteReplacing(t, root)
            // Another item takes the new one's place before Undo.
            try UndoDisk.remove("\(root)/dst/a.txt")
            try UndoDisk.mkdir("\(root)/dst/a.txt")
            let prepared = try await t.prepare()
            #expect(prepared.nameTaken.isEmpty)
            #expect(prepared.changed.isEmpty)
            let undone = try await t.undo()
            #expect(UndoDisk.isDirectory("\(root)/dst/a.txt"))
            #expect(UndoDisk.names(pasteTrash) == ["1-a.txt"])
            #expect(items(undone).map(\.status) == [.skipped, .skipped])
            #expect(
                items(undone).last?.error
                    == "“a.txt” was left in the Trash, because the item in its place couldn’t be moved away.")
            await t.shutDown()
        }
    }

    // MARK: Running an Undo

    @Test func hasNothingToUndoOrRedoAtFirst() async throws {
        try await withUndoFolder { root, trashDir in
            let t = UndoTest(root: root, trashDir: trashDir)
            let prepared = try await t.prepare()
            let redo = try await t.prepare(.redo)
            #expect(
                prepared
                    == UndoPrepared(ticket: nil, refusal: .nothing, label: nil, action: nil, nameTaken: [], changed: [])
            )
            #expect(redo.refusal == .nothing)
            await t.shutDown()
        }
    }

    @Test func isRefusedWhileAnotherOperationHoldsTheWriteSlot() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/a.txt", "a")
            let t = UndoTest(root: root, trashDir: trashDir)
            try await t.rename("\(root)/a.txt", "b.txt")
            let held = HeldCall()
            let coordinator = t.coordinator
            DispatchQueue.global().async { _ = coordinator.runWriteAlone { held.hold() } }
            _ = try await Coordinators.waitFor { held.hasBegun ? true : nil }
            let busy = try await t.prepare()
            #expect(busy.ticket == nil)
            #expect(busy.refusal == .busy)
            held.release()
            _ = try await Coordinators.waitFor { coordinator.slotHolder == nil ? true : nil }
            #expect(try await t.prepare().ticket != nil)
            await t.shutDown()
        }
    }

    @Test func saysOnceThatAnOperationCantBeUndoneThenUndoesTheOneBeforeIt() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/a.txt", "a")
            try UndoDisk.write("\(trashDir)/gone.txt", "gone")
            let t = UndoTest(root: root, trashDir: trashDir)
            try await t.rename("\(root)/a.txt", "b.txt")
            _ = try await t.finish(
                t.coordinator.deleteImmediately(paths: ["\(trashDir)/gone.txt"], window: t.window))
            // The rename is kept, behind the delete: Undo doesn't reach past it without a word.
            #expect(t.history.menu() == UndoMenuLabels(undo: nil, redo: nil, cantUndo: true))
            let prepared = try await t.prepare()
            #expect(prepared.ticket == nil)
            #expect(prepared.refusal == .cantUndo)
            #expect(prepared.cantUndo?.action == .write(.deleteImmediately))
            #expect(prepared.cantUndo?.reason == .deletedForGood)
            #expect(UndoDisk.exists("\(root)/b.txt"))
            #expect(try await t.prepare(.redo).refusal == .nothing)
            // Said, it is passed: the next Undo is the rename's.
            #expect(t.history.menu() == UndoMenuLabels(undo: "Rename", redo: nil, cantUndo: false))
            #expect(try await t.undo().status == .completed)
            #expect(UndoDisk.exists("\(root)/a.txt"))
            #expect(!UndoDisk.exists("\(root)/b.txt"))
            // With nothing left before it, Undo has nothing to do, and says nothing more.
            let nothing = try await t.prepare()
            #expect(nothing.refusal == .nothing)
            #expect(nothing.cantUndo == nil)
            #expect(t.history.undoItems().count == 1)
            await t.shutDown()
        }
    }

    /// A report moved from Downloads to Documents, taken to another disk, and another report of that name brought
    /// into Documents: `between` is what the history holds of the last two.
    private func anotherReportInItsPlace(
        _ root: String, _ trashDir: String, between: [FinishedWrite]
    ) async throws -> UndoTest {
        for folder in ["Downloads", "Documents", "Other"] { try UndoDisk.mkdir("\(root)/\(folder)") }
        try UndoDisk.write("\(root)/Downloads/report.pdf", "mine")
        let t = UndoTest(root: root, trashDir: trashDir)
        try await t.paste(.cut, ["\(root)/Downloads/report.pdf"], into: "\(root)/Documents", action: .moveTo)
        try UndoDisk.move("\(root)/Documents/report.pdf", "\(root)/Other/report.pdf")
        try UndoDisk.write("\(root)/Documents/report.pdf", "another report")
        for write in between { t.history.record(write) }
        return t
    }

    @Test func leavesAnotherItemOfTheSameNameWhereItIsWhenUndoingPastAnOperationThatCantBeUndone() async throws {
        try await withUndoFolder { root, trashDir in
            let moveToAnotherDisk = FinishedWrite(
                action: .write(.moveTo), log: .notUndoable(reason: .otherDiskMove), items: [])
            let t = try await anotherReportInItsPlace(
                root, trashDir, between: [moveToAnotherDisk, moveToAnotherDisk])
            #expect(try await t.prepare().cantUndo?.reason == .otherDiskMove)
            #expect(try await t.prepare().refusal == .cantUndo)
            // The move before them is next, and the report in Documents isn't the one it moved: it stays.
            #expect(t.history.menu().undo == "Move of “report.pdf”")
            let prepared = try await t.prepare()
            #expect(prepared.nameTaken.isEmpty && prepared.changed.isEmpty)
            let undone = try await t.undo()
            let items = undone.result?.items ?? []
            #expect(items.map(\.status) == [.skipped])
            #expect(items.first?.error == "The “report.pdf” in “Documents” is another item now.")
            #expect(try UndoDisk.read("\(root)/Documents/report.pdf") == "another report")
            #expect(!UndoDisk.exists("\(root)/Downloads/report.pdf"))
            #expect(try UndoDisk.read("\(root)/Other/report.pdf") == "mine")
            #expect(t.history.menu() == UndoMenuLabels(undo: nil, redo: nil, cantUndo: false))
            await t.shutDown()
        }
    }

    // With no operation that can't be undone since, a file of the same name is taken for the one moved, as one a
    // document's app saved in its place is.
    @Test func takesAnItemOfTheSameNameForTheOneMovedWhenNothingSinceCantBeUndone() async throws {
        try await withUndoFolder { root, trashDir in
            let t = try await anotherReportInItsPlace(root, trashDir, between: [])
            #expect(try await t.undo().status == .completed)
            #expect(try UndoDisk.read("\(root)/Downloads/report.pdf") == "another report")
            #expect(!UndoDisk.exists("\(root)/Documents/report.pdf"))
            await t.shutDown()
        }
    }

    // MARK: A rename that copies

    // A rename that copies a file beside it under a new name (a sidecar the picture renamed shares with one that
    // isn't) makes the copy first, and is one step of Undo: Undo takes the copy away and the old name back, the
    // original untouched; Redo makes it all again.
    @Test func aRenameThatCopiesIsOneStepOfUndo() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/IMG_1.ARW", "raw")
            try UndoDisk.write("\(root)/IMG_1.JPG", "jpeg")
            try UndoDisk.write("\(root)/IMG_1.xmp", "edits")
            let t = UndoTest(root: root, trashDir: trashDir)
            let before = t.snapshot()
            let renamed = try await t.batchRename(
                BatchRenameRequest(
                    items: [.init(sourcePath: "\(root)/IMG_1.ARW", destinationName: "Trip.ARW", isFolder: false)],
                    onConflict: .block,
                    copies: [.init(sourcePath: "\(root)/IMG_1.xmp", destinationName: "Trip.xmp")]))
            #expect(renamed.status == .completed)
            #expect(renamed.completedItemCount == 2)
            #expect(items(renamed).map(\.mode) == [nil, .copy])
            #expect(
                UndoDisk.names(root).filter { !$0.hasPrefix(".") } == [
                    "IMG_1.JPG", "IMG_1.xmp", "Trip.ARW", "Trip.xmp",
                ])
            #expect(try UndoDisk.read("\(root)/Trip.xmp") == "edits")
            // The copy is counted with the rename, as a sidecar renamed is.
            #expect(t.history.menu() == UndoMenuLabels(undo: "Rename of 2 Items", redo: nil, cantUndo: false))
            let after = t.snapshot()
            #expect(try await t.undo().status == .completed)
            #expect(t.snapshot() == before)
            #expect(try await t.undo(.redo).status == .completed)
            #expect(t.snapshot() == after)
            await t.shutDown()
        }
    }

    // A copy made for a picture whose own rename then fails is taken away again: no copy is left under a name no
    // picture has, and nothing is left for Undo to do of it. A copy for a picture renamed is kept.
    @Test func aCopyWhosePictureWasntRenamedIsTakenAway() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/IMG_1.ARW", "raw")
            try UndoDisk.write("\(root)/IMG_1.JPG", "jpeg")
            try UndoDisk.write("\(root)/IMG_1.xmp", "edits")
            try UndoDisk.write("\(root)/IMG_2.ARW", "raw")
            try UndoDisk.write("\(root)/IMG_2.JPG", "jpeg")
            try UndoDisk.write("\(root)/IMG_2.xmp", "edits")
            let disk = NativeWriteFileSystem()
            let t = UndoTest(root: root, trashDir: trashDir) { fileSystem in
                fileSystem.renameExclusiveImpl = { from, to in
                    if from.hasSuffix("/IMG_1.ARW") { throw codedError(.errno(EACCES), "EACCES: permission denied") }
                    try disk.renameExclusive(from, to)
                }
            }
            let renamed = try await t.batchRename(
                BatchRenameRequest(
                    items: [
                        .init(sourcePath: "\(root)/IMG_1.ARW", destinationName: "Trip.ARW", isFolder: false),
                        .init(sourcePath: "\(root)/IMG_2.ARW", destinationName: "Walk.ARW", isFolder: false),
                    ],
                    onConflict: .block,
                    copies: [
                        .init(
                            sourcePath: "\(root)/IMG_1.xmp", destinationName: "Trip.xmp",
                            picturePaths: ["\(root)/IMG_1.ARW"]),
                        .init(
                            sourcePath: "\(root)/IMG_2.xmp", destinationName: "Walk.xmp",
                            picturePaths: ["\(root)/IMG_2.ARW"]),
                    ]))
            #expect(items(renamed).map(\.status) == [.failed, .completed, .skipped, .completed])
            #expect(items(renamed)[2].error == "Not made: \u{201C}IMG_1.ARW\u{201D} wasn\u{2019}t renamed.")
            #expect(!UndoDisk.exists("\(root)/Trip.xmp") && UndoDisk.exists("\(root)/IMG_1.ARW"))
            #expect(UndoDisk.exists("\(root)/Walk.xmp") && UndoDisk.exists("\(root)/Walk.ARW"))
            #expect(try await t.undo().status == .completed)
            #expect(
                UndoDisk.names(root).filter { !$0.hasPrefix(".") } == [
                    "IMG_1.ARW", "IMG_1.JPG", "IMG_1.xmp", "IMG_2.ARW", "IMG_2.JPG", "IMG_2.xmp",
                ])
            await t.shutDown()
        }
    }

    // A copy two renamed pictures give one name is kept while either of them was renamed: the last one's rename
    // failing leaves it for the first.
    @Test func aCopyTwoPicturesShareStaysWhenOneOfThemIsRenamed() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/IMG.ARW", "raw")
            try UndoDisk.write("\(root)/IMG.JPG", "jpeg")
            try UndoDisk.write("\(root)/IMG.HEIC", "heic")
            try UndoDisk.write("\(root)/IMG.xmp", "edits")
            let disk = NativeWriteFileSystem()
            let t = UndoTest(root: root, trashDir: trashDir) { fileSystem in
                fileSystem.renameExclusiveImpl = { from, to in
                    if from.hasSuffix("/IMG.JPG") { throw codedError(.errno(EACCES), "EACCES: permission denied") }
                    try disk.renameExclusive(from, to)
                }
            }
            let renamed = try await t.batchRename(
                BatchRenameRequest(
                    items: [
                        .init(sourcePath: "\(root)/IMG.ARW", destinationName: "Trip.ARW", isFolder: false),
                        .init(sourcePath: "\(root)/IMG.JPG", destinationName: "Trip.JPG", isFolder: false),
                    ],
                    onConflict: .block,
                    copies: [
                        .init(
                            sourcePath: "\(root)/IMG.xmp", destinationName: "Trip.xmp",
                            picturePaths: ["\(root)/IMG.ARW", "\(root)/IMG.JPG"])
                    ]))
            #expect(items(renamed).map(\.status) == [.completed, .failed, .completed])
            #expect(UndoDisk.exists("\(root)/Trip.ARW") && UndoDisk.exists("\(root)/IMG.JPG"))
            #expect(try UndoDisk.read("\(root)/Trip.xmp") == "edits")
            #expect(try UndoDisk.read("\(root)/IMG.xmp") == "edits")
            await t.shutDown()
        }
    }

    // A copy whose name is taken is left out and said; nothing is replaced, the rename goes on, and Undo takes back
    // what was done.
    @Test func aCopyWhoseNameIsTakenIsLeftOutAndSaid() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/IMG_1.ARW", "raw")
            try UndoDisk.write("\(root)/IMG_1.xmp", "edits")
            try UndoDisk.write("\(root)/Trip.xmp", "another")
            let t = UndoTest(root: root, trashDir: trashDir)
            let before = t.snapshot()
            let renamed = try await t.batchRename(
                BatchRenameRequest(
                    items: [.init(sourcePath: "\(root)/IMG_1.ARW", destinationName: "Trip.ARW", isFolder: false)],
                    copies: [.init(sourcePath: "\(root)/IMG_1.xmp", destinationName: "Trip.xmp")]))
            #expect(renamed.status == .partial)
            #expect(items(renamed).map(\.status) == [.completed, .failed])
            #expect(items(renamed).last?.error == "An item named \u{201C}Trip.xmp\u{201D} already exists.")
            #expect(try UndoDisk.read("\(root)/Trip.xmp") == "another")
            #expect(UndoDisk.exists("\(root)/Trip.ARW") && UndoDisk.exists("\(root)/IMG_1.xmp"))
            #expect(try await t.undo().status == .completed)
            #expect(t.snapshot() == before)
            await t.shutDown()
        }
    }

    // A copy under its file's own name is nothing, and left out.
    @Test func aCopyUnderItsOwnNameIsLeftOut() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/IMG_1.ARW", "raw")
            try UndoDisk.write("\(root)/IMG_1.xmp", "edits")
            let t = UndoTest(root: root, trashDir: trashDir)
            let renamed = try await t.batchRename(
                BatchRenameRequest(
                    items: [.init(sourcePath: "\(root)/IMG_1.ARW", destinationName: "IMG_1.dng", isFolder: false)],
                    copies: [.init(sourcePath: "\(root)/IMG_1.xmp", destinationName: "IMG_1.xmp")]))
            #expect(renamed.status == .completed)
            #expect(items(renamed).count == 1)
            await t.shutDown()
        }
    }

    @Test func renamesBackOnlyTheVeryItemsOfABatchPastAnOperationThatCantBeUndone() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/a.txt", "a")
            try UndoDisk.write("\(root)/b.txt", "b")
            let t = UndoTest(root: root, trashDir: trashDir)
            try await t.batchRename([("\(root)/a.txt", "a2.txt"), ("\(root)/b.txt", "b2.txt")])
            // Another file takes the place of one of them.
            try UndoDisk.remove("\(root)/a2.txt")
            try UndoDisk.write("\(root)/a2.txt", "another")
            t.history.record(
                FinishedWrite(action: .write(.paste), log: .notUndoable(reason: .otherDiskMove), items: []))
            #expect(try await t.prepare().refusal == .cantUndo)
            let undone = try await t.undo()
            let items = undone.result?.items ?? []
            let folder = NodePath.basename(root)
            #expect(
                items.filter { $0.status == .skipped }.map(\.error)
                    == ["The “a2.txt” in “\(folder)” is another item now."])
            #expect(try UndoDisk.read("\(root)/a2.txt") == "another")
            #expect(UndoDisk.exists("\(root)/b.txt"))
            #expect(!UndoDisk.exists("\(root)/a.txt"))
            await t.shutDown()
        }
    }

    @Test func leavesAnItemTheOperationThatCantBeUndoneTookAwayAndSaysWhy() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/a.txt", "a")
            try UndoDisk.write("\(root)/keep.txt", "keep")
            let t = UndoTest(root: root, trashDir: trashDir)
            try await t.rename("\(root)/keep.txt", "kept.txt")
            try await t.trash("\(root)/a.txt")
            // The file is deleted from the Trash for good: the Move to Trash before it has nothing left to put back.
            let inTrash = try #require(t.inTrash().first)
            _ = try await t.finish(
                t.coordinator.deleteImmediately(paths: ["\(trashDir)/\(inTrash)"], window: t.window))
            #expect(t.inTrash().isEmpty)
            #expect(try await t.prepare().refusal == .cantUndo)
            #expect(t.history.menu().undo == "Move to Trash of “a.txt”")
            let undone = try await t.undo()
            let items = undone.result?.items ?? []
            #expect(items.map(\.status) == [.skipped])
            #expect(items.first?.error == "“a.txt” isn’t in the Trash any more.")
            #expect(!UndoDisk.exists("\(root)/a.txt"))
            // The operation before that one is untouched by it, and undone as ever.
            #expect(t.history.menu().undo == "Rename")
            #expect(try await t.undo().status == .completed)
            #expect(UndoDisk.exists("\(root)/keep.txt"))
            await t.shutDown()
        }
    }

    @Test func refusesToStartFromAQuestionAskedBeforeTheHistoryChanged() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/a.txt", "a")
            let t = UndoTest(root: root, trashDir: trashDir)
            try await t.rename("\(root)/a.txt", "b.txt")
            let prepared = try await t.prepare()
            try await t.newFolder(root, "F")
            let changed = WriteCoordinatorError("Something changed since Undo was chosen. Choose it again.")
            await #expect(throws: changed) {
                try await t.coordinator.startUndo(ticket: prepared.ticket ?? "", window: t.window)
            }
            await #expect(throws: changed) {
                try await t.coordinator.startUndo(ticket: "sideways:1:1", window: t.window)
            }
            await t.shutDown()
        }
    }

    @Test func stopsBetweenItemsWhenToldToAndGoesOnFromThereNextTime() async throws {
        try await withUndoFolder { root, trashDir in
            for name in ["a.txt", "b.txt", "c.txt"] {
                try UndoDisk.write("\(root)/\(name)", name)
            }
            let held = HeldCall()
            let renames = Counter()
            let t = UndoTest(root: root, trashDir: trashDir) { fileSystem in
                fileSystem.renameExclusiveImpl = { from, to in
                    if renames.next() == 1 { held.hold() }
                    try UndoDisk.move(from, to)
                }
            }
            let before = t.snapshot()
            try await t.trash("\(root)/a.txt", "\(root)/b.txt", "\(root)/c.txt")
            let prepared = try await t.prepare()
            let handle = try await t.coordinator.startUndo(ticket: prepared.ticket ?? "", window: t.window)
            _ = try await Coordinators.waitFor { held.hasBegun ? true : nil }
            t.coordinator.cancel(handle.operationId, window: t.window)
            held.release()
            let stopped = try await t.finish(handle)
            #expect(stopped.status == .partial)
            #expect(stopped.result?.error == "Stopped after 1 item was undone.")
            #expect(UndoDisk.exists("\(root)/c.txt"))
            #expect(!UndoDisk.exists("\(root)/a.txt"))
            #expect(t.history.menu().undo == "Move to Trash of 2 Items")
            #expect(t.history.menu().redo == "Move to Trash of “c.txt”")
            try await t.undo()
            #expect(t.snapshot() == before)
            await t.shutDown()
        }
    }

    // MARK: The rarer paths

    @Test func numbersTheNameWhenAnotherItemTakesItJustAsTheItemGoesBack() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/a.txt", "a")
            let raced = Counter()
            let t = UndoTest(root: root, trashDir: trashDir) { fileSystem in
                fileSystem.renameExclusiveImpl = { from, to in
                    // Another app takes the name between the check and the move, once.
                    if to == "\(root)/a.txt", raced.next() == 1 {
                        try UndoDisk.write(to, "someone else's")
                        throw codedError(.errno(EEXIST), "EEXIST: file exists")
                    }
                    try UndoDisk.move(from, to)
                }
            }
            try await t.trash("\(root)/a.txt")
            try await t.undo()
            #expect(try UndoDisk.read("\(root)/a.txt") == "someone else's")
            #expect(try UndoDisk.read("\(root)/a 2.txt") == "a")
            await t.shutDown()
        }
    }

    // The Trash is emptied between the look and the move back: the item is told by its own name, not the Trash's.
    @Test func tellsAnItemEmptiedFromTheTrashJustAsItGoesBackByItsOwnName() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/a.txt", "a")
            let t = UndoTest(root: root, trashDir: trashDir) { fileSystem in
                fileSystem.renameExclusiveImpl = { from, to in
                    if to == "\(root)/a.txt" {
                        try UndoDisk.remove(from)
                        throw codedError(.errno(ENOENT), "ENOENT: no such file or directory")
                    }
                    try UndoDisk.move(from, to)
                }
            }
            try await t.trash("\(root)/a.txt")
            let undone = try await t.undo()
            #expect(items(undone).map(\.status) == [.skipped])
            #expect(items(undone).first?.error == "“a.txt” isn’t in the Trash any more.")
            await t.shutDown()
        }
    }

    // The item's folder goes between the look and the move back: that is what is told, and the item stays in the
    // Trash.
    @Test func tellsOfTheFolderGoneJustAsTheItemGoesBack() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.mkdir("\(root)/dst")
            try UndoDisk.write("\(root)/dst/a.txt", "a")
            let t = UndoTest(root: root, trashDir: trashDir) { fileSystem in
                fileSystem.renameExclusiveImpl = { from, to in
                    if to == "\(root)/dst/a.txt" {
                        try UndoDisk.remove("\(root)/dst")
                        throw codedError(.errno(ENOENT), "ENOENT: no such file or directory")
                    }
                    try UndoDisk.move(from, to)
                }
            }
            try await t.trash("\(root)/dst/a.txt")
            let undone = try await t.undo()
            #expect(items(undone).map(\.status) == [.skipped])
            #expect(items(undone).first?.error == "Its folder “dst” no longer exists.")
            #expect(t.inTrash() == ["1-a.txt"])
            await t.shutDown()
        }
    }

    @Test func leavesTheItemWhereItIsWhenEveryNameItTriesIsTakenJustThen() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/a.txt", "a")
            let t = UndoTest(root: root, trashDir: trashDir) { fileSystem in
                fileSystem.renameExclusiveImpl = { from, to in
                    if to.hasPrefix("\(root)/a") {
                        try UndoDisk.write(to, "someone else's")
                        throw codedError(.errno(EEXIST), "EEXIST: file exists")
                    }
                    try UndoDisk.move(from, to)
                }
            }
            try await t.trash("\(root)/a.txt")
            let undone = try await t.undo()
            #expect(items(undone).map(\.status) == [.skipped])
            #expect(
                items(undone).first?.error == "An item named “a 3.txt” is already in “\(NodePath.basename(root))”.")
            #expect(t.inTrash() == ["1-a.txt"])
            await t.shutDown()
        }
    }

    @Test func reportsACopyTheTrashRefusedAndLeavesIt() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.mkdir("\(root)/src")
            try UndoDisk.write("\(root)/src/a.txt", "a")
            let t = UndoTest(root: root, trashDir: trashDir) { fileSystem in
                fileSystem.trashImpl = { _ in throw codedError(.errno(EPERM), "EPERM: operation not permitted") }
            }
            try await t.paste(.copy, ["\(root)/src/a.txt"], into: "\(root)/src", action: .duplicate)
            let undone = try await t.undo()
            #expect(undone.status == .failed)
            #expect(items(undone).map(\.status) == [.failed])
            #expect(items(undone).first?.error == "You don’t have permission to access this item.")
            #expect(UndoDisk.exists("\(root)/src/a copy.txt"))
            await t.shutDown()
        }
    }

    @Test func renamesBackEveryItemOfABatchNumberingOneWhoseOldNameIsTaken() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/a.txt", "a")
            try UndoDisk.write("\(root)/b.txt", "b")
            let t = UndoTest(root: root, trashDir: trashDir)
            try await t.batchRename([("\(root)/a.txt", "x.txt"), ("\(root)/b.txt", "y.txt")])
            try UndoDisk.write("\(root)/a.txt", "someone else's")
            #expect(try await t.prepare().nameTaken == ["a.txt"])
            let undone = try await t.undo()
            #expect(undone.status == .completed)
            #expect(try UndoDisk.read("\(root)/b.txt") == "b")
            #expect(try UndoDisk.read("\(root)/a 2.txt") == "a")
            #expect(try UndoDisk.read("\(root)/a.txt") == "someone else's")
            await t.shutDown()
        }
    }

    @Test func doesNothingToABatchNoneOfWhoseItemsAreWhereTheyWere() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/a.txt", "a")
            let t = UndoTest(root: root, trashDir: trashDir)
            try await t.batchRename([("\(root)/a.txt", "x.txt")])
            try UndoDisk.remove("\(root)/x.txt")
            let undone = try await t.undo()
            #expect(undone.status == .failed)
            #expect(t.history.menu() == UndoMenuLabels(undo: nil, redo: nil, cantUndo: false))
            await t.shutDown()
        }
    }

    @Test func stopsABatchPartWayWhenToldToAndGoesOnFromThereNextTime() async throws {
        try await withUndoFolder { root, trashDir in
            for name in ["a", "b", "c"] {
                try UndoDisk.write("\(root)/\(name).txt", name)
            }
            let before = UndoDisk.snapshot(root, skipping: trashDir)
            let t = UndoTest(root: root, trashDir: trashDir)
            try await t.batchRename([
                ("\(root)/a.txt", "x.txt"), ("\(root)/b.txt", "y.txt"), ("\(root)/c.txt", "z.txt"),
            ])
            let renames = Counter()
            let stop = StopButton()
            let stopping = UndoTest(root: root, trashDir: trashDir) { fileSystem in
                fileSystem.renameExclusiveImpl = { from, to in
                    let count = renames.next()
                    try UndoDisk.move(from, to)
                    if count == 1 { stop.press() }
                }
            }
            stop.test = stopping
            stopping.history.record(
                FinishedWrite(
                    action: .write(.batchRename), log: .undoable(units: t.history.top(.undo)?.units ?? []),
                    items: []))
            let stopped = try await stopping.undo()
            #expect(stopped.status == .partial)
            #expect(renames.count == 1)
            #expect(
                stopping.history.menu() == UndoMenuLabels(undo: "Rename of 2 Items", redo: "Rename", cantUndo: false))
            try await stopping.undo()
            #expect(t.snapshot() == before)
            await t.shutDown()
            await stopping.shutDown()
        }
    }

    @Test(arguments: [
        (CopyPasteMode.copy, "“a.txt” was left in the Trash"),
        (CopyPasteMode.cut, "“a.txt” was left as it is, because the step before it couldn’t be redone."),
    ])
    func doesntRedoAReplacesSecondStepWhenItsFirstCantBe(mode: CopyPasteMode, message: String) async throws {
        try await withUndoFolder { root, trashDir in
            let t = UndoTest(root: root, trashDir: trashDir)
            _ = try await pasteReplacing(t, root, mode: mode)
            try await t.undo()
            // The old item, back in its place, is replaced by another one before Redo.
            try UndoDisk.remove("\(root)/dst/a.txt")
            try UndoDisk.mkdir("\(root)/dst/a.txt")
            let redone = try await t.undo(.redo)
            #expect(items(redone).map(\.status) == [.skipped, .skipped])
            #expect(items(redone).first?.error == "The “a.txt” in “dst” is another item now.")
            #expect(items(redone).last?.error?.contains(message) == true)
            await t.shutDown()
        }
    }

    @Test func doesntMoveALaterStepsItemToTheTrashOnceAnEarlierOneCouldntBeUndone() async throws {
        try await withUndoFolder { root, trashDir in
            try UndoDisk.write("\(root)/made.txt", "made")
            try UndoDisk.write("\(root)/b.txt", "b")
            let t = UndoTest(root: root, trashDir: trashDir)
            let made = try PosixFileSystem().lstat("\(root)/made.txt")
            let moved = try PosixFileSystem().lstat("\(root)/b.txt")
            t.history.record(
                FinishedWrite(
                    action: .write(.paste),
                    log: .undoable(units: [
                        UndoUnit(steps: [
                            .created(path: "\(root)/made.txt", id: itemIdOf(made), stamp: nil),
                            .moved(
                                UndoStep.Moved(
                                    from: "\(root)/a.txt", to: "\(root)/b.txt",
                                    // Another item than the one moved: a file where a folder was.
                                    id: ItemId(dev: moved.dev ?? 0, ino: (moved.ino ?? 0) + 1_000_000),
                                    itemKind: .directory, parentId: nil)),
                        ])
                    ]), items: []))
            let undone = try await t.undo()
            #expect(items(undone).map(\.status) == [.skipped, .skipped])
            #expect(
                items(undone).last?.error
                    == "“made.txt” was left as it is, because the step before it couldn’t be undone.")
            #expect(UndoDisk.exists("\(root)/made.txt"))
            await t.shutDown()
        }
    }
}

/// A count the disk threads of a test go up, one call at a time.
final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0

    /// The count after this call (1 for the first).
    func next() -> Int {
        lock.withLock {
            value += 1
            return value
        }
    }

    var count: Int { lock.withLock { value } }
}
