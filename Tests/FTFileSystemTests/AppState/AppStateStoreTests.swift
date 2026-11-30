import FTFoundation
import Foundation
import Testing

@testable import FTFileSystem

struct AppStateStoreTests {
    typealias Kit = StateTestKit

    /// A store whose timers run when the test says so, counting the writes it makes.
    struct Timed {
        let store: AppStateStore
        let path: String
        let timer = ManualTimer()
        let files = RecordingFileSystem()

        init(_ folder: String, contents: String? = nil) {
            path = Kit.statePath(folder)
            if let contents { try? contents.write(toFile: path, atomically: true, encoding: .utf8) }
            store = Kit.store(path, fileSystem: files, timer: timer)
        }
    }

    @Test func persistsThroughATempFileSoAFailedWriteKeepsThePreviousState() throws {
        try Kit.withFolder { folder in
            let path = Kit.statePath(folder)
            let store = Kit.store(path)
            store.update {
                $0.favoritesExpanded = false
                $0.locationsExpanded = false
            }
            store.flush()
            let persisted = try String(contentsOfFile: path, encoding: .utf8)
            let saved = Kit.json(persisted)["preferences"]
            #expect(saved?["favoritesExpanded"] == .bool(false))
            #expect(saved?["locationsExpanded"] == .bool(false))
            #expect(Kit.store(path).preferences().locationsExpanded == false)
            #expect(!FileManager.default.fileExists(atPath: path + ".tmp"))
            // The file is the state as JSON indented by two spaces, and a newline.
            #expect(persisted.hasPrefix("{\n  \"preferences\": {\n    \"theme\": \"dark\",\n"))
            #expect(persisted.hasSuffix("}\n"))

            let failures = Failures()
            let failing = RecordingFileSystem()
            failing.failWrites = RecordingFileSystem.Failure(message: "disk full")
            let failingStore = Kit.store(path, fileSystem: failing, onPersistError: { failures.add($0) })
            failingStore.update { $0.favoritesExpanded = true }
            failingStore.flush()

            #expect(failures.all as? [RecordingFileSystem.Failure] == [.init(message: "disk full")])
            #expect(failing.renamed == 0)
            #expect(try String(contentsOfFile: path, encoding: .utf8) == persisted)
        }
    }

    // A write that failed (a full disk, say) is tried again by the next one, as at quit: the change isn't dropped.
    @Test func triesAFailedWriteAgainAtTheNextFlush() throws {
        try Kit.withFolder { folder in
            let path = folder + "/app-state.json"
            let files = RecordingFileSystem()
            files.failWrites = RecordingFileSystem.Failure(message: "disk full")
            let store = Kit.store(path, fileSystem: files, onPersistError: { _ in })
            store.update { $0.notificationsEnabled = false }
            store.flush()
            #expect(files.renamed == 0)

            files.failWrites = nil
            store.flush()

            #expect(files.renamed == 1)
            #expect(Kit.readFile(path)["preferences"]?["notificationsEnabled"] == .bool(false))
        }
    }

    @Test func writesADeliberateChangePromptly() throws {
        try Kit.withFolder { folder in
            let t = Timed(folder)
            t.store.update { $0.notificationsEnabled = false }
            t.store.update { $0.markClipboardItems = false }
            // A burst of changes is one write, a moment later; the next waits until 30 s after it.
            #expect(t.timer.pendingDelays == [1000])
            t.timer.run()

            #expect(t.files.written.count == 1)
            #expect(Kit.readFile(t.path)["preferences"]?["notificationsEnabled"] == .bool(false))

            // Forgetting a folder Go To does not list changes nothing.
            t.store.forgetVisitedFolder("/Users/demo/gone")
            #expect(t.timer.pendingDelays == [])
            t.store.recordFolderVisit("/Users/demo/gone", kind: .stay, now: 1_000)
            t.store.forgetVisitedFolder("/Users/demo/gone")
            #expect(t.timer.pendingDelays == [30_000])
        }
    }

    @Test func keepsWhereTheUserIsForTheQuitTimeWrite() throws {
        try Kit.withFolder { folder in
            let t = Timed(folder)
            t.store.update {
                $0.lastVisitedPath = "/Users/demo/work"
                $0.treeRootPath = "/Users/demo"
            }
            t.store.recordFolderVisit("/Users/demo/work", kind: .goTo, now: 1_000)
            t.store.addExplorerWindow(
                id: "window-a", bounds: StoredWindowState(width: 800, height: 500, maximized: false),
                session: t.store.createWindowSession())
            t.store.setExplorerWindowBounds(
                "window-a", StoredWindowState(x: 10, y: 20, width: 900, height: 600, maximized: false))
            t.store.update { $0.lastVisitedPath = "/Users/demo/music" }
            t.store.recordFolderVisit("/Users/demo/music", kind: .stay, now: 2_000)

            // Nothing is written while browsing; one long timer bounds what a crash can lose, and later navigation does
            // not push it back.
            #expect(t.files.written.isEmpty)
            #expect(t.timer.pendingDelays == [5 * 60 * 1000])

            t.store.flush()
            #expect(t.files.written == ["visited-folders.json", "app-state.json"])
            #expect(t.timer.pendingDelays == [])
            let saved = Kit.readFile(t.path)
            #expect(saved["preferences"]?["lastVisitedPath"] == .string("/Users/demo/music"))
            #expect(saved["windows"]?.array?.first?["bounds"]?["x"] == .number(10))
            #expect(saved["windows"]?.array?.first?["bounds"]?["width"] == .number(900))
            #expect(saved["visitedFolders"] == nil)
            let visits = Kit.readFile(folder + "/visited-folders.json")
            #expect(visits["folders"]?.array?.count == 2)

            // Nothing has changed since: quitting again writes nothing.
            t.store.flush()
            #expect(t.files.written.count == 2)
            // Nor does passing through a folder already known.
            t.store.recordFolderVisit("/Users/demo/work", kind: .passThrough, now: 2_500)
            #expect(t.timer.pendingDelays == [])

            // The long timer does write, for a session that stays open, and only what changed.
            t.store.recordFolderVisit("/Users/demo/work", kind: .stay, now: 3_000)
            t.timer.run()
            #expect(Array(t.files.written.dropFirst(2)) == ["visited-folders.json"])
        }
    }

    @Test func keepsTheOpenTabsForTheQuitTimeWriteButWritesTheSettingAtOnce() throws {
        try Kit.withFolder { folder in
            let t = Timed(folder)
            // Opening, switching and closing tabs is where the user is, not a setting.
            t.store.update {
                $0.openTabs = Kit.openTabs(["/Users/demo/work"])
                $0.activeTabIndex = 0
            }
            t.store.update {
                $0.openTabs = Kit.openTabs(["/Users/demo/work", "/Users/demo/music"])
                $0.activeTabIndex = 1
            }
            #expect(t.files.written.isEmpty)
            #expect(t.timer.pendingDelays == [5 * 60 * 1000])

            // Nor are the view mode and sort order, which are those of the tab on screen.
            t.store.update {
                $0.viewMode = .details
                $0.sortBy = .size
                $0.sortDirection = .desc
            }
            t.store.update {
                $0.searchResultsSortBy = .name
                $0.searchResultsSortDirection = .desc
            }
            #expect(t.files.written.isEmpty)
            #expect(t.timer.pendingDelays == [5 * 60 * 1000])

            // The same tabs again are not a change.
            t.store.update {
                $0.openTabs = Kit.openTabs(["/Users/demo/work", "/Users/demo/music"])
                $0.activeTabIndex = 1
            }
            t.store.flush()
            #expect(t.files.written.count == 1)
            let saved = Kit.readFile(t.path)["preferences"]
            #expect(
                saved?["openTabs"]?.array?.compactMap { $0["path"]?.string } == [
                    "/Users/demo/work", "/Users/demo/music",
                ])
            #expect(saved?["activeTabIndex"] == .number(1))
            #expect(saved?["viewMode"] == .string("details"))
            #expect(saved?["sortBy"] == .string("size"))
            #expect(saved?["sortDirection"] == .string("desc"))
            t.store.flush()
            #expect(t.files.written.count == 1)

            t.store.update { $0.restoreSessionOnStartup = false }
            #expect(t.timer.pendingDelays == [30_000])
            t.timer.run()
            #expect(t.files.written.count == 2)
        }
    }

    @Test func writesNavigationAlongWithTheNextDeliberateChangeAndNothingForNoChange() throws {
        try Kit.withFolder { folder in
            let t = Timed(folder)
            t.store.update { $0.lastVisitedPath = "/Users/demo/work" }
            t.store.addExplorerWindow(id: "window-a", bounds: Kit.bounds, session: t.store.createWindowSession())
            t.store.update { $0.markClipboardItems = false }
            // The prompt write takes the place of the long timer.
            #expect(t.timer.pendingDelays == [1000])
            t.timer.run()

            #expect(t.files.written.count == 1)
            #expect(t.timer.pendingDelays == [])
            #expect(Kit.readFile(t.path)["preferences"]?["lastVisitedPath"] == .string("/Users/demo/work"))

            // The same values again, and the same window, are not changes.
            t.store.update {
                $0.markClipboardItems = false
                $0.lastVisitedPath = "/Users/demo/work"
            }
            t.store.setExplorerWindowBounds("window-a", t.store.explorerWindows()[0].bounds)
            t.timer.run()
            t.store.flush()
            #expect(t.files.written.count == 1)
        }
    }

    // The folders chosen in Move To and Extract To have a file of their own, and forgetting a folder in a box forgets
    // it there too.
    @Test func remembersTheFoldersChosenForItemsAcrossRestarts() throws {
        try Kit.withFolder { folder in
            let path = Kit.statePath(folder)
            let store = Kit.store(path)
            store.recordDestination("/Users/demo/Archive", now: 1_000)
            store.recordDestination("/Users/demo/Archive", now: 2_000)
            store.recordFolderVisit("/Users/demo/Archive", kind: .stay, now: 1_500)
            store.flush()
            #expect(FileManager.default.fileExists(atPath: folder + "/destination-folders.json"))
            let reloaded = Kit.store(path)
            #expect(
                reloaded.destinations() == [
                    VisitedFolder(
                        path: "/Users/demo/Archive",
                        visits: [FolderVisit(at: 2_000, kind: .goTo), FolderVisit(at: 1_000, kind: .goTo)])
                ])
            reloaded.forgetVisitedFolder("/Users/demo/Archive")
            #expect(reloaded.destinations().isEmpty)
            #expect(reloaded.folders().isEmpty)
            reloaded.flush()
            #expect(Kit.store(path).destinations().isEmpty)
        }
    }

    // The commands run from the command palette have a file of their own, the last first, each once.
    @Test func writesAtMostTwiceAMinuteAndNotAFileThatHasntChanged() throws {
        try Kit.withFolder { folder in
            let path = Kit.statePath(folder)
            let timer = ManualTimer()
            let files = RecordingFileSystem()
            let now = LockedValue(0.0)
            let store = Kit.store(path, fileSystem: files, timer: timer, clock: { now.value })
            store.update { $0.notificationsEnabled = false }
            #expect(timer.pendingDelays == [1000])
            now.value = 1000
            timer.run()
            #expect(files.written == ["app-state.json"])
            // 5 s later another change waits until 30 s after that write, and more changes meanwhile don't put it off.
            now.value = 6000
            store.update { $0.markClipboardItems = false }
            now.value = 20_000
            store.update { $0.notificationsEnabled = true }
            #expect(timer.pendingDelays == [25_000])
            now.value = 31_000
            timer.run()
            #expect(files.written == ["app-state.json", "app-state.json"])
            // Long after, a change is written a moment later again.
            now.value = 100_000
            store.update { $0.notificationsEnabled = false }
            #expect(timer.pendingDelays == [1000])
            // Set back before it is written: the file's text is what was written last, and it isn't written again.
            store.update { $0.notificationsEnabled = true }
            timer.run()
            #expect(files.written.count == 2)
        }
    }

    @Test func remembersTheFoldersViewsAcrossRestarts() throws {
        try Kit.withFolder { folder in
            let path = Kit.statePath(folder)
            let timer = ManualTimer()
            let store = Kit.store(path, timer: timer)
            let view = FolderView(
                path: "/Users/demo/Pictures", subfolders: true,
                keeps: FolderViewKeeps(view: .previewGrid, sort: FolderViewSort(by: .modified, direction: .desc)))
            store.updateFolderViews { $0.set(view) }
            // Saved on purpose: written soon.
            #expect(timer.pendingDelays == [1000])
            timer.run()
            #expect(Kit.store(path).folderViews().own("/Users/demo/Pictures") == view)
            // No change writes nothing.
            store.updateFolderViews { $0.set(view) }
            #expect(timer.pendingDelays == [])
            // A file that isn't the app's reads as none, and is reported as the other files are.
            try "[1, 2]".write(toFile: folder + "/folder-views.json", atomically: true, encoding: .utf8)
            let failures = Failures()
            let unread = AppStateStore(
                filePath: path, defaultTheme: .dark, timer: ManualTimer(), onReadError: { failures.add($0) })
            #expect(unread.folderViews().isEmpty)
            #expect(failures.all.count == 1)
        }
    }

    // A file that can't be read gives no views, and the next view saved would be written over it: it is set aside
    // first, as it is, to be mended by hand.
    @Test func aFolderViewsFileThatCantBeReadIsSetAsideBeforeItIsWrittenOver() throws {
        let view = FolderView(path: "/Users/demo/Pictures", keeps: FolderViewKeeps(view: .previewGrid))
        for unreadable in ["{ \"version\": 1, \"views\": [", "{\"views\": []}\n"] {
            try Kit.withFolder { folder in
                let path = Kit.statePath(folder)
                let viewsPath = folder + "/folder-views.json"
                let aside = viewsPath + ".unreadable"
                try unreadable.write(toFile: viewsPath, atomically: true, encoding: .utf8)
                // One set aside before is replaced.
                try "older".write(toFile: aside, atomically: true, encoding: .utf8)
                let timer = ManualTimer()
                let store = Kit.store(path, timer: timer)
                #expect(store.folderViews().isEmpty)
                // Nothing moves until there is something to write.
                #expect(try String(contentsOfFile: aside, encoding: .utf8) == "older")
                store.updateFolderViews { $0.set(view) }
                timer.run()
                #expect(try String(contentsOfFile: aside, encoding: .utf8) == unreadable)
                #expect(Kit.store(path).folderViews().all == [view])
                // Once only: the file written since is the app's own.
                try FileManager.default.removeItem(atPath: aside)
                store.updateFolderViews { $0.remove(view.path) }
                timer.run()
                #expect(!FileManager.default.fileExists(atPath: aside))
            }
        }
    }

    @Test func aFolderViewsFileThatReadOrIsMissingIsNeverSetAside() throws {
        try Kit.withFolder { folder in
            let path = Kit.statePath(folder)
            let aside = folder + "/folder-views.json.unreadable"
            let view = FolderView(path: "/Users/demo/Pictures", keeps: FolderViewKeeps(view: .previewGrid))
            // No file yet.
            let timer = ManualTimer()
            let store = Kit.store(path, timer: timer)
            store.updateFolderViews { $0.set(view) }
            timer.run()
            #expect(!FileManager.default.fileExists(atPath: aside))
            // A file that read.
            let again = ManualTimer()
            let reopened = Kit.store(path, timer: again)
            #expect(reopened.folderViews().all == [view])
            reopened.updateFolderViews { $0.set(FolderView(path: "/Users/demo/Music", subfolders: true)) }
            again.run()
            #expect(!FileManager.default.fileExists(atPath: aside))
            #expect(Kit.store(path).folderViews().all.count == 2)
        }
    }

    // The file can't be set aside (the folder doesn't allow it): the views are written all the same, and it is said.
    @Test func aFolderViewsFileThatCantBeSetAsideIsStillWrittenOver() throws {
        try Kit.withFolder { folder in
            let path = Kit.statePath(folder)
            let viewsPath = folder + "/folder-views.json"
            try "not json".write(toFile: viewsPath, atomically: true, encoding: .utf8)
            let failures = Failures()
            let timer = ManualTimer()
            let store = Kit.store(
                path, fileSystem: RefusingRename(to: viewsPath + ".unreadable"), timer: timer,
                onPersistError: { failures.add($0) })
            let view = FolderView(path: "/Users/demo/Pictures", keeps: FolderViewKeeps(view: .previewGrid))
            store.updateFolderViews { $0.set(view) }
            timer.run()
            #expect(failures.all.count == 1)
            #expect(!FileManager.default.fileExists(atPath: viewsPath + ".unreadable"))
            #expect(Kit.store(path).folderViews().all == [view])
        }
    }

    @Test func remembersTheCommandsRunFromThePaletteAcrossRestarts() throws {
        try Kit.withFolder { folder in
            let path = Kit.statePath(folder)
            let store = Kit.store(path)
            store.recordCommand("toggleHiddenFiles")
            store.recordCommand("workspace:workspace-a/b")
            store.recordCommand("toggleHiddenFiles")
            store.flush()
            let file = folder + "/recent-commands.json"
            #expect(
                try String(contentsOfFile: file, encoding: .utf8)
                    == "{\"commands\":[\n\"toggleHiddenFiles\",\n\"workspace:workspace-a/b\"\n]}\n")
            #expect(Kit.store(path).recentCommands() == ["toggleHiddenFiles", "workspace:workspace-a/b"])
            // A file that isn't the app's reads as none.
            try "[1, 2]".write(toFile: file, atomically: true, encoding: .utf8)
            #expect(Kit.store(path).recentCommands().isEmpty)
        }
    }

    @Test func remembersTheFoldersThatAreOpenedAcrossRestarts() throws {
        try Kit.withFolder { folder in
            let path = Kit.statePath(folder)
            let store = Kit.store(path)
            #expect(store.folders().isEmpty)

            store.recordFolderVisit("/Users/demo/work", kind: .stay, now: 1_000)
            store.recordFolderVisit("/Users/demo/music", kind: .goTo, now: 2_000)
            store.recordFolderVisit("/Users/demo/work", kind: .goTo, now: 3_000)
            store.flush()

            let reloaded = Kit.store(path)
            let music = VisitedFolder(path: "/Users/demo/music", visits: [FolderVisit(at: 2_000, kind: .goTo)])
            #expect(
                reloaded.folders() == [
                    VisitedFolder(
                        path: "/Users/demo/work",
                        visits: [FolderVisit(at: 3_000, kind: .goTo), FolderVisit(at: 1_000, kind: .stay)]),
                    music,
                ])
            // Preferences and visits are saved together without disturbing each other.
            reloaded.update { $0.viewMode = .details }
            #expect(reloaded.forgetVisitedFolder("/Users/demo/work") == [music])
            reloaded.flush()
            let again = Kit.store(path)
            #expect(again.folders().map(\.path) == ["/Users/demo/music"])
            #expect(again.preferences().viewMode == .details)
            // The visited-folders file keeps one folder per line.
            let text = try String(contentsOfFile: folder + "/visited-folders.json", encoding: .utf8)
            #expect(text == "{\"folders\":[\n{\"path\":\"/Users/demo/music\",\"visits\":[[2000,\"goTo\"]]}\n]}\n")
        }
    }

    @Test func keepsEachWindowsTabsAndPanelsToItself() throws {
        try Kit.withFolder { folder in
            let store = Kit.store(Kit.statePath(folder))
            store.addExplorerWindow(id: "window-b", bounds: Kit.bounds, session: store.createWindowSession())
            store.addExplorerWindow(id: "window-a", bounds: Kit.bounds, session: store.createWindowSession())
            let widths = store.preferences().detailColumnWidths

            var widened = widths
            widened.name = 410
            store.updateWindow("window-a") {
                $0.openTabs = Kit.openTabs(["/Users/demo/work"])
                $0.propertiesOpen = true
                // Not a window's own: every window shares them. The List's column widths are each pane's, kept in
                // its tab; the app's are those set last.
                $0.detailColumnWidths = widened
                $0.notificationsEnabled = false
            }

            let a = store.windowPreferences("window-a")
            let b = store.windowPreferences("window-b")
            #expect(a.openTabs.map(\.path) == ["/Users/demo/work"])
            #expect(a.propertiesOpen)
            #expect(a.detailColumnWidths.name == 410)
            #expect(b.openTabs.isEmpty)
            #expect(!b.propertiesOpen)
            #expect(b.detailColumnWidths.name == 410)
            #expect(!b.notificationsEnabled)
            // The app keeps the values set last, for a window that opens without its own.
            #expect(store.preferences().detailColumnWidths.name == 410)
            #expect(store.createWindowSession().propertiesOpen)
        }
    }

    @Test func keepsTheWindowsFrontToBackAcrossARestartWithoutThoseClosed() throws {
        try Kit.withFolder { folder in
            let path = Kit.statePath(folder)
            try #"{"preferences": {}, "windows": []}"#.write(toFile: path, atomically: true, encoding: .utf8)
            let store = Kit.store(path)
            for id in ["window-c", "window-b", "window-a"] {
                store.addExplorerWindow(
                    id: id, bounds: Kit.bounds,
                    session: store.createWindowSession { $0.openTabs = Kit.openTabs(["/Users/demo/\(id)"]) })
            }
            store.setExplorerWindowOrder(["window-c", "window-a"])
            store.removeExplorerWindow("window-b")
            store.flush()

            let reloaded = Kit.store(path)
            #expect(reloaded.explorerWindows().map(\.id) == ["window-c", "window-a"])
            #expect(reloaded.windowPreferences("window-c").openTabs.first?.path == "/Users/demo/window-c")
        }
    }

    @Test func writesAWindowsPanelsAtOnceAndWhereItIsAtQuit() throws {
        try Kit.withFolder { folder in
            let path = Kit.statePath(folder)
            try #"{"preferences": {}, "windows": []}"#.write(toFile: path, atomically: true, encoding: .utf8)
            let timer = RecordingTimer()
            let store = Kit.store(path, timer: timer)
            store.addExplorerWindow(id: "window-a", bounds: Kit.bounds, session: store.createWindowSession())
            store.addExplorerWindow(id: "window-b", bounds: Kit.bounds, session: store.createWindowSession())
            #expect(timer.delays == [5 * 60 * 1000])
            timer.delays.removeAll()
            store.updateWindow("window-a") { $0.treeWidth = 333 }
            #expect(Set(timer.delays) == [1000])
            timer.delays.removeAll()

            // The app already has this width (window A set it); window B's own changes, and goes with the prompt write
            // already waiting, which it doesn't put off.
            store.updateWindow("window-b") { $0.treeWidth = 333 }
            #expect(timer.delays.isEmpty)
            store.flush()
            #expect(
                Kit.readFile(path)["windows"]?.array?.compactMap { $0["session"]?["treeWidth"]?.number } == [333, 333])
        }
    }

    @Test func waitsWhenAnotherTabComesToTheFrontWithItsOwnSettings() throws {
        try Kit.withFolder { folder in
            let t = Timed(folder)
            t.store.addExplorerWindow(id: "window-a", bounds: Kit.bounds, session: t.store.createWindowSession())
            for hidden in [true, false, true] {
                t.store.updateWindow("window-a") {
                    $0.includeHidden = hidden
                    $0.foldersFirst = !hidden
                    $0.favoritesExpanded = !hidden
                    $0.locationsExpanded = !hidden
                }
            }
            #expect(t.files.written.isEmpty)
            #expect(t.timer.pendingDelays == [5 * 60 * 1000])

            t.store.flush()
            let saved = Kit.readFile(t.path)
            #expect(saved["preferences"]?["includeHidden"] == .bool(true))
            #expect(saved["windows"]?.array?.first?["session"]?["includeHidden"] == .bool(true))
        }
    }

    @Test func waitsWhenWindowsWithDifferentPanelsTakeTurnsNavigating() throws {
        try Kit.withFolder { folder in
            let t = Timed(folder)
            t.store.addExplorerWindow(id: "window-a", bounds: Kit.bounds, session: t.store.createWindowSession())
            t.store.addExplorerWindow(id: "window-b", bounds: Kit.bounds, session: t.store.createWindowSession())
            t.store.updateWindow("window-a") { $0.treeWidth = 300 }
            t.store.updateWindow("window-b") { $0.treeWidth = 400 }
            t.timer.run()
            #expect(t.files.written == ["app-state.json"])

            for (window, width, folder) in [
                ("window-a", 300, "/Users/demo/a"), ("window-b", 400, "/Users/demo/b"),
                ("window-a", 300, "/Users/demo/c"),
            ] {
                t.store.updateWindow(window) {
                    $0.treeWidth = width
                    $0.lastVisitedPath = folder
                }
            }
            #expect(t.files.written.count == 1)
            #expect(t.timer.pendingDelays == [5 * 60 * 1000])

            t.store.flush()
            let saved = Kit.readFile(t.path)
            // The app's value is the window's that sent one last; each window keeps its own.
            #expect(saved["preferences"]?["treeWidth"] == .number(300))
            let widths = saved["windows"]?.array?.compactMap { $0["session"]?["treeWidth"]?.number }
            #expect(widths == [400, 300])

            // A change to its panels is still written promptly, and so is a setting sent through a window.
            t.store.updateWindow("window-a") { $0.treeWidth = 310 }
            #expect(t.timer.pendingDelays == [30_000])
            t.timer.run()
            t.store.updateWindow("window-b") { $0.notificationsEnabled = false }
            #expect(t.timer.pendingDelays == [30_000])
        }
    }

    @Test func savesTheAppsCopyOfAPanelWhenOnlyThatChanged() throws {
        try Kit.withFolder { folder in
            let t = Timed(folder)
            t.store.addExplorerWindow(id: "window-a", bounds: Kit.bounds, session: t.store.createWindowSession())
            t.store.addExplorerWindow(id: "window-b", bounds: Kit.bounds, session: t.store.createWindowSession())
            t.store.updateWindow("window-a") { $0.treeWidth = 300 }
            t.store.updateWindow("window-b") { $0.treeWidth = 400 }
            t.timer.run()

            // Window A's own value is unchanged; only the app's copy moves, and it still reaches the file.
            t.store.updateWindow("window-a") { $0.treeWidth = 300 }
            #expect(t.timer.pendingDelays == [5 * 60 * 1000])
            t.store.flush()
            #expect(Kit.readFile(t.path)["preferences"]?["treeWidth"] == .number(300))
        }
    }

    @Test func remembersTheWindowClosedLastWithItsFrontTabAcrossARestart() throws {
        try Kit.withFolder { folder in
            let path = Kit.statePath(folder)
            try #"{"preferences": {}, "windows": []}"#.write(toFile: path, atomically: true, encoding: .utf8)
            let store = Kit.store(path)
            #expect(store.lastClosedWindow() == nil)
            let placed = StoredWindowState(x: 40, y: 60, width: 900, height: 600, maximized: false)
            store.addExplorerWindow(
                id: "window-a", bounds: placed,
                session: store.createWindowSession {
                    $0.openTabs = Kit.openTabs(["/Users/demo/work", "/Users/demo/music"])
                    $0.activeTabIndex = 1
                    $0.propertiesOpen = true
                })

            store.rememberClosedWindow("window-a")
            store.removeExplorerWindow("window-a")
            store.rememberClosedWindow("window-gone")
            store.flush()

            let reloaded = Kit.store(path)
            #expect(reloaded.explorerWindows().isEmpty)
            let lastClosed = reloaded.lastClosedWindow()
            #expect(lastClosed?.bounds == placed)
            #expect(lastClosed?.session.openTabs.map(\.path) == ["/Users/demo/music"])
            #expect(lastClosed?.session.activeTabIndex == 0)
            #expect(lastClosed?.session.propertiesOpen == true)
        }
    }

    @Test func neverForgetsAWindowThatIsOpenHoweverManyAre() throws {
        try Kit.withFolder { folder in
            let path = Kit.statePath(folder)
            try #"{"preferences": {}, "windows": []}"#.write(toFile: path, atomically: true, encoding: .utf8)
            let store = Kit.store(path)
            for index in 0...AppStateReader.windowsLimit {
                store.addExplorerWindow(id: "window-\(index)", bounds: Kit.bounds, session: store.createWindowSession())
            }
            let ids = store.explorerWindows().map(\.id)
            #expect(ids.count == AppStateReader.windowsLimit + 1)
            // The window opened first, behind all the others, is still open.
            #expect(ids.last == "window-0")
        }
    }

    // What a change sets is checked as the file's reader checks it, in the app's preferences and in a window's: a
    // value past a limit is brought into it, one at a limit stays, and one that isn't valid takes its default.
    @Test func checksWhatAChangeSetsAsTheFileIsRead() throws {
        try Kit.withFolder { folder in
            let store = Kit.store(Kit.statePath(folder))
            store.addExplorerWindow(id: "window-a", bounds: Kit.bounds, session: store.createWindowSession())
            let app = store.update {
                $0.treeWidth = 5000
                $0.openItemLimit = 0
                $0.accent = " #ABCDEF "
                $0.lastVisitedPath = ""
            }
            #expect(app.treeWidth == 520)
            #expect(app.openItemLimit == 1)
            #expect(app.accent == "#abcdef")
            #expect(app.lastVisitedPath == nil)
            let window = store.updateWindow("window-a") {
                $0.inspectorWidth = 1
                $0.activeTabIndex = -2
                $0.accent = "red"
            }
            #expect(window.inspectorWidth == 260)
            #expect(store.windowPreferences("window-a").inspectorWidth == 260)
            #expect(window.activeTabIndex == 0)
            #expect(store.preferences().accent == AppPreferences.defaults().accent)
            for (tree, inspector, limit) in [(220, 260, 1), (520, 480, 50)] {
                let kept = store.update {
                    $0.treeWidth = tree
                    $0.inspectorWidth = inspector
                    $0.openItemLimit = limit
                }
                #expect((kept.treeWidth, kept.inspectorWidth, kept.openItemLimit) == (tree, inspector, limit))
            }
        }
    }

    @Test func takesAChangeFromAWindowItDoesntKnowAsTheAppsAlone() throws {
        try Kit.withFolder { folder in
            let path = Kit.statePath(folder)
            try #"{"preferences": {}, "windows": []}"#.write(toFile: path, atomically: true, encoding: .utf8)
            let store = Kit.store(path)
            store.addExplorerWindow(id: "window-a", bounds: Kit.bounds, session: store.createWindowSession())
            let before = store.explorerWindows()

            let preferences = store.updateWindow("window-gone") {
                $0.treeWidth = 333
                $0.openTabs = Kit.openTabs(["/Users/demo/work"])
            }

            #expect(preferences.treeWidth == 333)
            #expect(store.preferences().openTabs.map(\.path) == ["/Users/demo/work"])
            #expect(store.explorerWindows() == before)
            #expect(store.windowPreferences("window-gone").treeWidth == 333)
        }
    }

    @Test func keepsRenameSettingsAndPresetsThatArentTheDefaultsAcrossARestart() throws {
        try Kit.withFolder { folder in
            let path = Kit.statePath(folder)
            let settings = Kit.json(
                """
                {"mode": "format", "find": "IMG_", "replaceWith": "Trip $1", "matchCase": true, "useRegex": true,
                 "addText": " (copy)", "addWhere": "before", "nameFormat": "date", "formatWhere": "before",
                 "customName": "Lisbon", "keepNames": true, "startAt": 0, "step": 10, "digits": "auto",
                 "separator": "", "dateSource": "taken", "dateFormat": "custom", "dateSeparator": ".",
                 "customDatePattern": "[Day] DD.MM.YYYY HH-mm-ss", "caseStyle": "title", "applyTo": "both",
                 "onConflict": "skip"}
                """)
            let presets = JSONNode.array([
                .object(["name": .string("Photos by date"), "settings": settings])
            ])
            let store = Kit.store(path)
            let read = PreferencesSanitizer.sanitize(
                .object(["batchRenameSettings": settings, "batchRenamePresets": presets]), defaults: .defaults())
            let changed = store.update {
                $0.batchRenameSettings = read.batchRenameSettings
                $0.batchRenamePresets = read.batchRenamePresets
            }
            store.flush()

            let reloaded = Kit.store(path).preferences()
            #expect(reloaded.batchRenameSettings == changed.batchRenameSettings)
            #expect(reloaded.batchRenamePresets == changed.batchRenamePresets)
        }
    }

    @Test func renameSettingsTheStoreHoldsAreStableUnderReSanitizing() throws {
        try Kit.withFolder { folder in
            let path = Kit.statePath(folder)
            var generator = SeededGenerator(seed: 1)
            for round in 0..<50 {
                let store = Kit.store(path + "-\(round % 3)")
                let garbage = PreferencesSanitizer.sanitize(
                    .object([
                        "batchRenameSettings": Self.garbageSettings(&generator),
                        "batchRenamePresets": Self.garbagePresets(&generator),
                    ]), defaults: .defaults())
                store.update {
                    $0.take(.batchRenameSettings, from: garbage)
                    $0.take(.batchRenamePresets, from: garbage)
                }
                store.flush()
                let reloaded = Kit.store(path + "-\(round % 3)").preferences()
                #expect(Kit.readAgain(reloaded) == reloaded)
            }
        }
    }

    @Test func renameSettingsOfADamagedFileReadBackAsPreferencesTheWindowAccepts() throws {
        try Kit.withFolder { folder in
            let path = Kit.statePath(folder)
            var generator = SeededGenerator(seed: 2)
            for seed in 1...50 {
                let damaged = JSONNode.object([
                    "preferences": .object([
                        "batchRenameSettings": Self.garbageSettings(&generator),
                        "batchRenamePresets": Self.garbagePresets(&generator),
                    ])
                ])
                try JSONEncoder().encode(damaged).write(to: URL(fileURLWithPath: path))
                let read = Kit.store(path).preferences()
                let again = Kit.readAgain(read)
                #expect(Kit.readAgain(again) == again, "seed \(seed)")
            }
        }
    }

    // MARK: Damaged values for the Rename sheet's settings

    struct SeededGenerator {
        var state: UInt64
        init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 }
        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state >> 11
        }
        mutating func chance(_ probability: Double) -> Bool { Double(next() % 10_000) / 10_000 < probability }
        mutating func pick<T>(_ items: [T]) -> T { items[Int(next() % UInt64(items.count))] }
    }

    static func garbage(_ rng: inout SeededGenerator, depth: Int = 0) -> JSONNode {
        switch rng.next() % 8 {
        case 0: return .null
        case 1: return .bool(rng.chance(0.5))
        case 2: return .number(rng.pick([0, -1, 1, 2, 2.5, 5, 1e12, -1e12]))
        case 3:
            return .string(
                rng.pick(["", " ", "auto", "replace", "format", "date", "-", "_", String(repeating: "x", count: 300)]))
        // 253 letters and an emoji, not 254: cut at 255 units that leaves half a pair, which a Swift String cannot hold.
        case 4: return .string(String(repeating: "a", count: 253) + "\u{1F600}")
        case 5: return depth < 2 ? .array([garbage(&rng, depth: depth + 1)]) : .array([])
        default: return depth < 2 ? .object(["value": garbage(&rng, depth: depth + 1)]) : .object([:])
        }
    }

    static func garbageSettings(_ rng: inout SeededGenerator) -> JSONNode {
        if rng.chance(0.1) { return garbage(&rng) }
        guard let defaults = (try? JSONNode.of(BatchRenameSettings.defaults))?.object else { return .null }
        var record: [String: JSONNode] = [:]
        for (key, value) in defaults where !rng.chance(0.2) {
            record[key] = rng.chance(0.3) ? value : garbage(&rng)
        }
        record["notASetting"] = garbage(&rng)
        return .object(record)
    }

    static func garbagePresets(_ rng: inout SeededGenerator) -> JSONNode {
        if rng.chance(0.1) { return garbage(&rng) }
        let names = ["", "   ", "Photos", "photos", " Photos ", String(repeating: "n", count: 79) + " tail", "x"]
        let count = Int(rng.next() % 60)
        return .array(
            (0..<count).map { index in
                if rng.chance(0.1) { return garbage(&rng) }
                let name =
                    rng.chance(0.8)
                    ? JSONNode.string(rng.pick(names) + (rng.chance(0.5) ? "\(index)" : "")) : garbage(&rng)
                return .object(["name": name, "settings": garbageSettings(&rng)])
            })
    }
}

/// Collects the errors a store reports.
final class Failures: @unchecked Sendable {
    private let lock = NSLock()
    private var errors: [any Error] = []

    func add(_ error: any Error) {
        lock.lock()
        errors.append(error)
        lock.unlock()
    }

    var all: [any Error] {
        lock.lock()
        defer { lock.unlock() }
        return errors
    }
}

/// A timer that only notes the delays asked for.
final class RecordingTimer: StateTimer, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [Int] = []

    var delays: [Int] {
        get {
            lock.lock()
            defer { lock.unlock() }
            return recorded
        }
        set {
            lock.lock()
            recorded = newValue
            lock.unlock()
        }
    }

    func schedule(afterMilliseconds delay: Int, _ action: @escaping @Sendable () -> Void) -> @Sendable () -> Void {
        lock.lock()
        recorded.append(delay)
        lock.unlock()
        return {}
    }
}

/// The disk, with a rename to one path refused.
struct RefusingRename: StateFileSystem {
    private let disk = DiskFileSystem()
    private let refused: String

    init(to refused: String) { self.refused = refused }

    func exists(_ path: String) -> Bool { disk.exists(path) }
    func createDirectory(_ path: String) throws { try disk.createDirectory(path) }
    func read(_ path: String) throws -> Data { try disk.read(path) }
    func write(_ path: String, _ contents: String) throws { try disk.write(path, contents) }

    func rename(_ from: String, _ to: String) throws {
        if to == refused { throw POSIXError(.EACCES) }
        try disk.rename(from, to)
    }
}
