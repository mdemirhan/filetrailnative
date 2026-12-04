// Checks that a viewer gives way only when a command sends its pane to another folder, and that it keeps to its file
// where the file is moved or renamed, and says so when the file goes
import AppKit
import FTFoundation
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct ViewerPlaceTests {
        private func real(_ harness: ExplorerHarness, _ name: String = "") -> String {
            let path = name.isEmpty ? harness.folder.path : harness.folder.path + "/" + name
            guard let resolved = realpath(path, nil) else { return path }
            defer { free(resolved) }
            return String(cString: resolved)
        }

        /// A tab on the harness's folder with two text files beside its folders, and a folder "Work" with one, read.
        private func tabWithFiles(_ harness: ExplorerHarness) async throws -> MainWindowController {
            try "let a = 1\n".write(to: harness.folder.appending("a.swift"), atomically: true, encoding: .utf8)
            try "{\"b\": 2}\n".write(to: harness.folder.appending("b.json"), atomically: true, encoding: .utf8)
            try FileManager.default.createDirectory(
                at: harness.folder.appending("Work"), withIntermediateDirectories: true)
            try "work\n".write(to: harness.folder.appending("Work/w.txt"), atomically: true, encoding: .utf8)
            let tab = try await harness.open()
            tab.perform(.refreshOrApplySearchSort)
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: real(harness, "b.json")) != nil })
            return tab
        }

        private func settled(_ pane: BrowserPane) async {
            var read = false
            pane.whenNavigationSettles { read = true }
            #expect(await waitUntil { read })
        }

        /// `pane` reads its folder again for a change on disk, as its folder's watch would have it do: the windowless
        /// harness watches no folder, and its listings are kept a moment unless a change says otherwise.
        private func readAgain(_ pane: BrowserPane, in tab: MainWindowController) {
            tab.services.directoryService.cache.clear()
            pane.reload()
        }

        private func shown(_ viewer: TextViewerController?) -> String {
            viewer?.path.map(NodePath.basename) ?? "no viewer"
        }

        // The list under a viewer beside the other pane follows its folder to a new name, then to the folder above it
        // once it is gone: the pane reads where it is, nothing sent it anywhere, and the viewer stays.
        @Test func aHiddenListFollowingItsFolderKeepsTheViewer() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            tab.openFileInOtherPane(real(harness, "Work/w.txt"))
            let pane = try #require(tab.otherPane)
            let viewer = try #require(pane.viewer)
            await settled(pane)
            #expect(pane.folderPath == real(harness, "Work"))
            tab.panes[0].content.select(paths: [real(harness, "a.swift")])
            #expect(await waitUntil { viewer.path == real(harness, "a.swift") }, "shows \(shown(viewer))")

            let renamed = harness.folder.appending("Work 2").path
            try FileManager.default.moveItem(atPath: harness.folder.appending("Work").path, toPath: renamed)
            pane.followOnScreen([PathMove(from: real(harness, "Work"), to: real(harness, "Work 2"))])
            #expect(await waitUntil { pane.folderPath == real(harness, "Work 2") && !pane.isNavigating })
            #expect(pane.viewer === viewer, "the viewer stays as its list follows its folder")

            try FileManager.default.removeItem(atPath: renamed)
            readAgain(pane, in: tab)
            #expect(
                await waitUntil { pane.folderPath == real(harness) && !pane.isNavigating },
                "in \(pane.folderPath), navigating \(pane.isNavigating)")
            #expect(pane.viewer === viewer, "the viewer stays as its list goes to the folder above one that went")
            #expect(viewer.path == real(harness, "a.swift"))
        }

        // Open in Other Pane on a file by a path through a link: the pane is known by its folder's real path once it
        // arrives, and the viewer it was sent there for stays.
        @Test func openInOtherPaneThroughALinkKeepsTheViewer() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            try FileManager.default.createSymbolicLink(
                atPath: harness.folder.appending("Link").path, withDestinationPath: real(harness, "Work"))
            tab.openFileInOtherPane(real(harness) + "/Link/w.txt")
            let pane = try #require(tab.otherPane)
            await settled(pane)
            #expect(pane.folderPath == real(harness, "Work"))
            #expect(pane.viewer != nil, "the viewer stays once its pane arrived by the folder's real path")
        }

        // A following viewer's pane closed with Two Panes, its folder deleted, then opened again: it opens the folder
        // above, on its own, and the viewer it comes back with stays.
        @Test func aPaneOpenedAgainWhereItsFolderWentKeepsTheViewer() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            tab.openFileInOtherPane(real(harness, "Work/w.txt"))
            await settled(try #require(tab.otherPane))
            tab.panes[0].content.select(paths: [real(harness, "a.swift")])
            tab.perform(.toggleTwoPanes)
            #expect(!tab.showsTwoPanes)
            try FileManager.default.removeItem(atPath: real(harness, "Work"))
            tab.services.directoryService.cache.clear()

            tab.perform(.toggleTwoPanes)
            let pane = try #require(tab.otherPane)
            #expect(pane.viewer != nil)
            await settled(pane)
            #expect(pane.folderPath == real(harness), "in \(pane.folderPath)")
            #expect(pane.viewer != nil, "the viewer stays as its pane opens the folder above")
            #expect(await waitUntil { pane.viewer?.path == real(harness, "a.swift") }, "shows \(shown(pane.viewer))")
        }

        // A command sending the pane elsewhere still closes its viewer, as before.
        @Test func aCommandSendingTheViewersPaneElsewhereClosesIt() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            tab.openFileInOtherPane(real(harness, "a.swift"))
            let pane = try #require(tab.otherPane)
            await settled(pane)
            #expect(pane.viewer != nil)
            tab.focusPane(pane)
            tab.go(to: real(harness, "Alpha"))
            #expect(await waitUntil { pane.folderPath == real(harness, "Alpha") && pane.viewer == nil })
        }

        // A file in the Viewer view with edits, its pane sent to another folder by the tree or the path bar: the edits
        // are asked about before the pane moves. Cancel leaves the pane, the file and the tree's row as they were; after
        // Don't Save and Save the pane goes where it was sent, staying in the Viewer view, a view of that folder.
        @Test func aCommandSendingAPaneWithEditsElsewhereAsksFirst() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            await settled(pane)
            func edit(_ name: String) async throws -> TextViewerController {
                pane.content.select(paths: [real(harness, name)])
                tab.perform(.viewFile)
                let viewer = try #require(pane.viewer)
                #expect(await waitUntil { viewer.isText })
                viewer.setEditing(true)
                viewer.textView.insertText("// new\n", replacementRange: NSRange(location: 0, length: 0))
                #expect(viewer.isDirty)
                return viewer
            }
            func answer(_ button: String, about name: String) async throws {
                let asked = "Save changes to \u{201C}\(name)\u{201D}?"
                #expect(await waitUntil { tab.frontAlert?.titleLabel.stringValue == asked })
                let alert = try #require(tab.frontAlert)
                try #require(alert.buttons.first { $0.title == button }).performClick(nil)
            }
            let model = tab.sidebarController.model
            let rowOnScreen = model.selected
            let alpha = real(harness, "Alpha")

            let viewer = try await edit("a.swift")
            model.selectItem(.filesystem(alpha), byClick: true)
            #expect(model.selected == .filesystem(alpha), "the row chosen shows at once")
            try await answer("Cancel", about: "a.swift")
            #expect(await waitUntil { model.selected == rowOnScreen }, "the row of the folder on screen again")
            await settled(pane)
            #expect(pane.folderPath == real(harness), "in \(pane.folderPath)")
            #expect(pane.viewer === viewer && viewer.isDirty)

            model.selectItem(.filesystem(alpha), byClick: true)
            try await answer("Don\u{2019}t Save", about: "a.swift")
            #expect(await waitUntil { pane.folderPath == alpha }, "in \(pane.folderPath)")
            #expect(pane.content.mode == .viewer && pane.viewer === viewer && !viewer.isDirty)
            #expect(try String(contentsOfFile: real(harness, "a.swift"), encoding: .utf8) == "let a = 1\n")

            tab.go(to: real(harness))
            #expect(await waitUntil { pane.content.listedEntry(at: real(harness, "b.json")) != nil })
            _ = try await edit("b.json")
            tab.go(to: real(harness, "Work"))
            try await answer("Save", about: "b.json")
            #expect(await waitUntil { pane.folderPath == real(harness, "Work") })
            #expect(pane.content.mode == .viewer && pane.viewer?.isDirty == false)
            #expect(try String(contentsOfFile: real(harness, "b.json"), encoding: .utf8) == "// new\n{\"b\": 2}\n")
        }

        // Don't Save lets the edits go also where the pane doesn't go elsewhere after all: to a folder that can't be
        // read, or to the folder on screen by another spelling of its path (a link to it). The Viewer view stays on the
        // file, as saved, and Back goes to the folder, not the file.
        @Test func dontSaveClosesTheViewerWhereverThePaneEnds() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            await settled(pane)
            try FileManager.default.createSymbolicLink(
                atPath: harness.folder.path + "/Here", withDestinationPath: real(harness))
            func edit() async throws -> TextViewerController {
                pane.content.select(paths: [real(harness, "a.swift")])
                tab.perform(.viewFile)
                let viewer = try #require(pane.viewer)
                #expect(await waitUntil { viewer.isText })
                viewer.setEditing(true)
                viewer.textView.insertText("// new\n", replacementRange: NSRange(location: 0, length: 0))
                #expect(viewer.isDirty)
                return viewer
            }
            func dontSave() async throws {
                let asked = "Save changes to \u{201C}a.swift\u{201D}?"
                #expect(await waitUntil { tab.frontAlert?.titleLabel.stringValue == asked })
                let alert = try #require(tab.frontAlert)
                try #require(alert.buttons.first { $0.title == "Don\u{2019}t Save" }).performClick(nil)
            }

            for target in [real(harness) + "/Missing", harness.folder.path + "/Here"] {
                _ = try await edit()
                tab.go(to: target)
                try await dontSave()
                #expect(await waitUntil { pane.viewer?.isDirty == false }, "\(target)")
                #expect(pane.content.mode == .viewer)
                await settled(pane)
                #expect(pane.folderPath == real(harness), "\(pane.folderPath)")
                #expect(try String(contentsOfFile: real(harness, "a.swift"), encoding: .utf8) == "let a = 1\n")
                #expect(pane.navigationHistory.current.map { samePath($0, real(harness)) } == true)
            }
        }

        // A file opened in the Viewer view from search results, edited, and the folder the search looked in chosen in the
        // tree: the pane moves from the results to the folder, so the edits are asked about first; after Don't Save the
        // folder shows, the results put away, the Viewer view going on over it.
        @Test func choosingTheFolderOfSearchResultsAsksAboutTheEdits() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            await settled(pane)
            let field = try #require(tab.searchField)
            field.stringValue = "a.swift"
            tab.search.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))
            #expect(await waitUntil { pane.content.searchDisplay?.isRunning == false })
            let found = try #require(pane.content.entries.first { $0.name == "a.swift" })
            pane.content.select(paths: [found.path])
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText })
            viewer.setEditing(true)
            viewer.textView.insertText("// new\n", replacementRange: NSRange(location: 0, length: 0))
            #expect(viewer.isDirty && samePath(pane.folderPath, real(harness)))

            tab.go(to: real(harness))
            let asked = "Save changes to \u{201C}a.swift\u{201D}?"
            #expect(await waitUntil { tab.frontAlert?.titleLabel.stringValue == asked })
            let alert = try #require(tab.frontAlert)
            try #require(alert.buttons.first { $0.title == "Don\u{2019}t Save" }).performClick(nil)
            // The folder shows, the results put away; the Viewer view stays, a view of the folder now.
            #expect(await waitUntil { pane.content.searchDisplay == nil })
            #expect(pane.content.mode == .viewer && pane.viewer?.isDirty == false)
            await settled(pane)
            #expect(pane.content.listedEntry(at: real(harness, "b.json")) != nil)
            #expect(try String(contentsOfFile: real(harness, "a.swift"), encoding: .utf8) == "let a = 1\n")
        }

        // Don't Save puts the text back as the file has it: a viewer that stays on screen never shows edits let go as
        // if they were saved.
        @Test func dontSavePutsTheTextBackAsSaved() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "a.swift")])
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText })
            viewer.setEditing(true)
            viewer.textView.insertText("// new\n", replacementRange: NSRange(location: 0, length: 0))
            let leaving = Task { await viewer.confirmLeave() }
            #expect(await waitUntil { tab.frontAlert != nil })
            let alert = try #require(tab.frontAlert)
            try #require(alert.buttons.first { $0.title == "Don\u{2019}t Save" }).performClick(nil)
            #expect(await leaving.value)
            #expect(!viewer.isDirty && viewer.textView.string == "let a = 1\n" && viewer.isEditing)
        }

        // A file in the Viewer view renamed by another app: the viewer shows it where it is, and the list read again
        // selects it under its new name. Moved to another folder, it leaves the folder shown: the list read again lets
        // go of it, and the Viewer goes on to the file that took its place, as for a file gone.
        @Test func aFileInTheViewerFollowsItsRenameAndMovesOnWhenMovedAway() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "a.swift")])
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText && viewer.position != nil })

            try FileManager.default.moveItem(atPath: real(harness, "a.swift"), toPath: real(harness) + "/c.swift")
            #expect(await waitUntil { viewer.path == real(harness, "c.swift") }, "shows \(shown(viewer))")
            #expect(viewer.isText && viewer.textView.string == "let a = 1\n")
            #expect(viewer.gone == nil)
            // The list reads its folder again (the windowless harness watches no folder): the file selected anew.
            readAgain(pane, in: tab)
            #expect(await waitUntil { pane.content.selection.paths == [real(harness, "c.swift")] })
            #expect(await waitUntil { viewer.position != nil }, "still one of its folder's files")
            #expect(viewer.path == real(harness, "c.swift"))

            try FileManager.default.moveItem(
                atPath: real(harness, "c.swift"), toPath: real(harness, "Alpha") + "/c.swift")
            #expect(await waitUntil { viewer.path == real(harness, "Alpha/c.swift") }, "shows \(shown(viewer))")
            readAgain(pane, in: tab)
            // note.txt took c.swift's place in the list.
            #expect(await waitUntil { pane.content.selection.paths == [real(harness, "note.txt")] })
            #expect(await waitUntil { viewer.path == real(harness, "note.txt") }, "shows \(shown(viewer))")
            #expect(pane.folderPath == real(harness) && tab.shownViewMode == .viewer)
        }

        // A file changed by another app and renamed just as the viewer reads it again for the change: the read finds
        // nothing where it was, and the viewer follows it to its new name rather than taking it for gone.
        @Test func aFileRenamedAsItIsReadAgainIsFollowed() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "a.swift")])
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText && viewer.position != nil })

            let old = real(harness, "a.swift")
            let new = real(harness) + "/c.swift"
            // The rename lands between the look that finds the file changed and the read it asks for.
            viewer.readFile = { path in
                if FileManager.default.fileExists(atPath: old) {
                    try? FileManager.default.moveItem(atPath: old, toPath: new)
                }
                return await ViewerFile.read(path)
            }
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSinceNow: -3600)], ofItemAtPath: old)
            #expect(await waitUntil { viewer.path == real(harness, "c.swift") }, "shows \(shown(viewer))")
            #expect(viewer.gone == nil)
            #expect(await waitUntil { viewer.isText && viewer.textView.string == "let a = 1\n" })
        }

        // A file whose identity couldn't be taken as it was read takes it at the next look, while it is still where it
        // was read: a rename after is followed rather than taken for the file gone.
        @Test func aFileReadWithoutItsIdentityTakesItAndFollowsARename() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "a.swift")])
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText && viewer.position != nil })

            viewer.readFile = { path in
                var file = await ViewerFile.read(path)
                file.identity = nil
                return file
            }
            viewer.show(viewer.path)
            #expect(await waitUntil { viewer.isText && viewer.file?.identity != nil }, "its identity, taken again")

            try FileManager.default.moveItem(atPath: real(harness, "a.swift"), toPath: real(harness) + "/c.swift")
            #expect(await waitUntil { viewer.path == real(harness, "c.swift") }, "shows \(shown(viewer))")
            #expect(viewer.gone == nil)
        }

        // The same for a file read again after another app changed it: what it is read again without its identity
        // takes one at a look made at once, and a rename after is followed.
        @Test func aFileReadAgainWithoutItsIdentityTakesItAndFollowsARename() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "a.swift")])
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText && viewer.position != nil })

            viewer.readFile = { path in
                var file = await ViewerFile.read(path)
                file.identity = nil
                return file
            }
            try "let a = 2\n".write(toFile: real(harness, "a.swift"), atomically: false, encoding: .utf8)
            #expect(await waitUntil { viewer.textView.string == "let a = 2\n" }, "read again")
            #expect(await waitUntil { viewer.file?.identity != nil }, "its identity, taken again")

            try FileManager.default.moveItem(atPath: real(harness, "a.swift"), toPath: real(harness) + "/c.swift")
            #expect(await waitUntil { viewer.path == real(harness, "c.swift") }, "shows \(shown(viewer))")
            #expect(viewer.gone == nil)
        }

        // Edits made while the file is read again after another app changed it stay, and the change is told of over
        // them, as one found while editing is.
        @Test func editsMadeWhileTheFileIsReadAgainStay() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "a.swift")])
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText && viewer.position != nil })

            viewer.setEditing(true)
            // Typed as the file is read again.
            let type: @MainActor @Sendable () -> Void = {
                viewer.textView.insertText("// mine\n", replacementRange: NSRange(location: 0, length: 0))
            }
            viewer.readFile = { path in
                await type()
                return await ViewerFile.read(path)
            }
            try "let a = 2\n".write(toFile: real(harness, "a.swift"), atomically: false, encoding: .utf8)
            #expect(await waitUntil { conflictShown(viewer) }, "the change on disk told of over the edits")
            #expect(viewer.isDirty && viewer.textView.string == "// mine\nlet a = 1\n")
        }

        private func conflictShown(_ viewer: TextViewerController) -> Bool {
            func shown(in view: NSView) -> Bool {
                (view is ViewerConflictBar && !view.isHidden) || view.subviews.contains(where: shown(in:))
            }
            return shown(in: viewer.view)
        }

        // A file in place renamed to another letter case of its name, which its old path still opens on a disk that
        // ignores case: the viewer takes the new name, keeps its place among the folder's files, and saves under it.
        @Test func aFileInPlaceFollowsARenameOfItsLetterCaseOnly() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "a.swift")])
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText && viewer.position != nil })

            let renamed = real(harness) + "/A.swift"
            try FileManager.default.moveItem(atPath: real(harness, "a.swift"), toPath: renamed)
            #expect(await waitUntil { viewer.path == renamed }, "shows \(shown(viewer))")
            #expect(viewer.gone == nil && viewer.textView.string == "let a = 1\n")
            readAgain(pane, in: tab)
            #expect(await waitUntil { pane.content.selection.paths == [renamed] }, "selected under its new name")
            #expect(await waitUntil { viewer.position != nil }, "still one of its folder's files")

            viewer.setEditing(true)
            viewer.textView.insertText("// top\n", replacementRange: NSRange(location: 0, length: 0))
            #expect(viewer.save())
            #expect(try FileManager.default.contentsOfDirectory(atPath: real(harness)).contains("A.swift"))
            #expect(try String(contentsOfFile: renamed, encoding: .utf8) == "// top\nlet a = 1\n")
        }

        // What File Trail itself renames or moves, the viewer follows by what the write says, at once and with nothing
        // asked of the disk; so too once the file was taken for gone, as on a disk that can't tell where a file went.
        @Test func aViewerFollowsWhatTheAppMovedByTheWritesWord() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "a.swift")])
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText })

            let renamed = real(harness) + "/c.swift"
            try FileManager.default.moveItem(atPath: real(harness, "a.swift"), toPath: renamed)
            tab.viewersFollow([PathMove(from: real(harness) + "/a.swift", to: renamed)])
            #expect(viewer.path == renamed && viewer.gone == nil)
            // The Viewer view's selection goes along at once, under the new name.
            #expect(pane.content.selection.paths == [renamed])

            // A folder it is in, moved: the file goes along.
            let inWork = real(harness, "Work") + "/c.swift"
            try FileManager.default.moveItem(atPath: renamed, toPath: inWork)
            #expect(await waitUntil { viewer.path == inWork })
            try FileManager.default.moveItem(atPath: real(harness, "Work"), toPath: real(harness) + "/Done")
            tab.viewersFollow([PathMove(from: real(harness) + "/Work", to: real(harness) + "/Done")])
            #expect(viewer.path == real(harness) + "/Done/c.swift")

            // Taken for gone first: the file is put where the disk's own word can't find it (a new file elsewhere),
            // then the write says where it went.
            let old = real(harness) + "/Done/c.swift"
            try FileManager.default.removeItem(atPath: old)
            #expect(await waitUntil { viewer.gone == .missing })
            let later = real(harness) + "/d.swift"
            try "let d = 4\n".write(toFile: later, atomically: true, encoding: .utf8)
            tab.viewersFollow([PathMove(from: old, to: later)])
            #expect(viewer.path == later && viewer.gone == nil)
            #expect(await waitUntil { viewer.textView.string == "let d = 4\n" })
        }

        // A following viewer with edits keeps its file where it was moved, and saves it there; one that doesn't
        // follow stays on its file wherever it goes.
        @Test func aViewerKeepsItsFileWhereItWasMoved() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            tab.panes[0].content.select(paths: [real(harness, "a.swift")])
            tab.perform(.openSelectionInOtherPane)
            let viewer = try #require(tab.otherPane?.viewer)
            #expect(await waitUntil { viewer.isText })
            viewer.setEditing(true)
            viewer.textView.insertText("// top\n", replacementRange: NSRange(location: 0, length: 0))
            #expect(viewer.isDirty)

            let moved = real(harness, "Alpha") + "/a.swift"
            try FileManager.default.moveItem(atPath: real(harness, "a.swift"), toPath: moved)
            #expect(await waitUntil { viewer.path == moved }, "shows \(shown(viewer))")
            // The list reads its folder again, which no longer has it (the windowless harness watches no folder): the
            // edited file stays on screen.
            readAgain(tab.panes[0], in: tab)
            #expect(await waitUntil { tab.panes[0].content.listedEntry(at: real(harness) + "/a.swift") == nil })
            try await Task.sleep(for: .seconds(InfoMetrics.fetchDelay + 0.3))
            #expect(viewer.path == moved && viewer.isDirty)
            #expect(viewer.save())
            #expect(try String(contentsOfFile: moved, encoding: .utf8) == "// top\nlet a = 1\n")
            #expect(!FileManager.default.fileExists(atPath: real(harness) + "/a.swift"))

            tab.panes[0].content.select(paths: [real(harness, "b.json")])
            #expect(await waitUntil { viewer.path == real(harness, "b.json") && viewer.isText })
            viewer.mode = .pinned
            let pinned = real(harness, "Work") + "/b.json"
            try FileManager.default.moveItem(atPath: real(harness, "b.json"), toPath: pinned)
            #expect(await waitUntil { viewer.path == pinned }, "shows \(shown(viewer))")
            #expect(viewer.isText && viewer.textView.string == "{\"b\": 2}\n")
        }

        // A file deleted while shown: without edits the viewer says so, and shows it again once a file is back in
        // its place; with edits they stay, and Save asks first, then puts it back where it was.
        @Test func aFileDeletedWhileShownIsSaidSoAndSavedBackOnlyWhenAsked() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            let b = real(harness, "b.json")
            pane.content.select(paths: [b])
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText })
            try FileManager.default.removeItem(atPath: b)
            #expect(await waitUntil { viewer.gone == .missing })
            #expect(pane.viewer === viewer)
            try "{\"b\": 3}\n".write(toFile: b, atomically: true, encoding: .utf8)
            #expect(await waitUntil { viewer.gone == nil && viewer.textView.string == "{\"b\": 3}\n" })
            #expect(await tab.closeViewer(in: pane))

            let a = real(harness, "a.swift")
            pane.content.select(paths: [a])
            tab.perform(.viewFile)
            let edited = try #require(pane.viewer)
            #expect(await waitUntil { edited.isText })
            edited.setEditing(true)
            edited.textView.insertText("// kept\n", replacementRange: NSRange(location: 0, length: 0))
            try FileManager.default.removeItem(atPath: a)
            #expect(await waitUntil { edited.gone == .missing })
            #expect(edited.isDirty && edited.textView.string == "// kept\nlet a = 1\n")

            #expect(!edited.save())
            let asked = "\u{201C}a.swift\u{201D} is no longer there."
            #expect(await waitUntil { tab.frontAlert?.titleLabel.stringValue == asked })
            #expect(!FileManager.default.fileExists(atPath: a), "nothing is written before the answer")
            let alert = try #require(tab.frontAlert)
            let save = try #require(alert.buttons.first { $0.title == "Save" })
            save.performClick(nil)
            #expect(await waitUntil { !edited.isDirty && edited.gone == nil })
            #expect(try String(contentsOfFile: a, encoding: .utf8) == "// kept\nlet a = 1\n")
        }

        // A pane closed with Two Panes takes nothing a following viewer waits for, and what waits is cleared once
        // the list it was meant for has read its folder, whether that has the file or not.
        @Test func aViewersPendingSelectionGoesOnlyToItsList() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            tab.openSecondPane()
            let closed = try #require(tab.otherPane)
            await settled(closed)
            tab.perform(.toggleTwoPanes)
            #expect(!tab.showsTwoPanes)

            tab.viewerSelectsAfterRead = real(harness, "a.swift")
            tab.paneFinishedFirstRead(closed)
            #expect(tab.viewerSelectsAfterRead == real(harness, "a.swift"), "a closed pane takes nothing")
            #expect(tab.panes[0].content.selection.paths.isEmpty)

            tab.viewerSelectsAfterRead = real(harness, "gone.txt")
            tab.paneFinishedFirstRead(tab.panes[0])
            #expect(tab.viewerSelectsAfterRead == nil, "cleared once its list has read, though it isn't there")
        }
    }
}
