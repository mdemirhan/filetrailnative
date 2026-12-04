// The crash journal and its recovery before any window can write, the write service and the coordinator with its
// windows, and the retries of what recovery couldn't reach
import AppKit
import FTFileSystem
import FTFoundation
import FTOperations

/// The app's file operations: one coordinator, the journal recovery runs from, and each explorer window's side.
@MainActor
final class AppWriteOperations {
    /// The app's, once it has started (the windows reach it through here).
    static weak var current: AppWriteOperations?

    let coordinator: WriteCoordinator
    /// What Undo and Redo work from, for as long as the app runs; the Edit menu names what they would do.
    let undoHistory: UndoHistory
    let journal: FileWriteJournal
    private let fileSystem: NativeWriteFileSystem
    private var retry: RecoveryRetry?
    private weak var windows: ExplorerWindows?
    private var sessions: [Int: ExplorerWriteSession] = [:]
    var dialogs = WriteDialogs()
    /// Empties the Trash, for every tab's actions; false with the reason when it couldn't.
    var emptyTrash: @MainActor () async -> (ok: Bool, error: String?)
    /// What recovery at start says the person must know (items left under a hidden name, or waiting for their disk).
    private(set) var startupNotices: [String] = []

    /// Opens the journal in `userData`, finishes or undoes what an earlier run left half done, and makes the
    /// coordinator. Runs before any window can write.
    ///
    /// `trash` and `emptyTrash` have no default, so that no test can reach the user's Trash by leaving them out.
    init(
        userData: URL, directoryService: DirectoryService, windows: ExplorerWindows, trash trashItem: TrashItem,
        emptyTrash: @escaping @MainActor () async -> (ok: Bool, error: String?),
        log: @escaping @MainActor (String) -> Void
    ) {
        self.emptyTrash = emptyTrash
        let homePath = DiskPath.home.string
        let diskHasTrash = makeDiskHasTrash()
        // Items replaced by a paste go to the Trash, so a replace can always be undone.
        let fileSystem = NativeWriteFileSystem(trash: { try trashItem($0) })
        self.fileSystem = fileSystem
        self.windows = windows
        let journal = FileWriteJournal.open(
            userData.appendingPathComponent("replace-journal.json").path, diskId: { NativeFS.diskId(of: $0) })
        self.journal = journal
        let cache = directoryService.cache
        let recoveryCaches = RecoveryCaches(
            clearListings: { cache.clear() },
            forgetSizes: { paths in
                DispatchQueue.main.async { MainActor.assumeIsolated { FolderSizeWrites.forget(changedPaths: paths) } }
            })
        let recoveryLog = RecoveryLogger(
            info: { message, details in
                let said = details.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " ")
                DispatchQueue.main.async { MainActor.assumeIsolated { log("\(message) \(said)") } }
            },
            error: { message, error in
                DispatchQueue.main.async { MainActor.assumeIsolated { log("\(message): \(error)") } }
            })
        // A Replace cut short by a crash is finished or undone before anything else is written.
        let recovery = recoverWrites(
            journal, fileSystem, logger: recoveryLog, caches: recoveryCaches, answerWithinMs: recoveryAnswerWithinMs)
        startupNotices = recovery.notices
        let undoHistory = UndoHistory()
        self.undoHistory = undoHistory
        let service = WriteService(WriteServiceDependencies(fileSystem: fileSystem, writeJournal: journal))
        weak var weakSelf: AppWriteOperations?
        coordinator = WriteCoordinator(
            writeService: service, fileSystem: fileSystem,
            options: WriteCoordinatorOptions(
                homePath: homePath, recordUndo: { [undoHistory] in undoHistory.record($0) },
                diskHasTrash: { diskHasTrash($0) }, undoHistory: undoHistory, writeJournal: journal,
                broadcastProgress: { event, owner in weakSelf?.broadcast(event, owner: owner) },
                successorOf: { window in weakSelf?.successor(of: window) },
                onTrashEmptied: { weakSelf?.trashEmptied(homePath: homePath) },
                caches: WriteCaches(
                    forget: { changed, removed in
                        cache.clear()
                        FolderSizeWrites.forget(changedPaths: changed, removedItems: removed)
                    },
                    writeStarting: { FolderSizeWrites.noteWriteStarting() },
                    writeEnded: {
                        FolderSizeWrites.noteWriteEnded()
                        // A write changes the room on the disks it wrote to.
                        AvailableSpace.shared.readAllAgain()
                    }),
                logError: { message, error in log(error.map { "\(message): \(errorMessage($0))" } ?? message) }))
        weakSelf = self
        // The Edit menu names what Undo and Redo would do (`undoHistory.onChange` → `setUndoHistory`).
        undoHistory.onChange { [weak undoHistory] in
            if let menu = undoHistory?.menu() { UndoHistoryMenu.post(menu) }
        }
        // What couldn't be reached at start (its disk wasn't connected, or didn't answer) is tried again now and then,
        // while nothing else is being written, until it is done.
        let coordinator = coordinator
        let runWriteAlone = coordinator.runWriteAloneForRecovery
        retry = RecoveryRetry.start(
            leftoverIds: Set(journal.entries().map(\.id)), told: recovery.notices,
            recover: { entryIds in
                recoverWrites(
                    journal, fileSystem, logger: recoveryLog, caches: recoveryCaches, entryIds: entryIds,
                    answerWithinMs: recoveryAnswerWithinMs, retry: true, runWriteAlone: runWriteAlone)
            },
            remainingIds: { Set(journal.entries().map(\.id)) }, isBusy: { coordinator.isBusy },
            onReport: { report in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { AppWriteOperations.current?.showRetryReport(report) }
                }
            })
        Self.current = self
        // The Activity list's Stop for a file operation is its window's Stop.
        ActivityCenter.shared.stopOperation = { [coordinator] operationId, owner in
            _ = coordinator.cancel(operationId, window: owner)
        }
    }

    // MARK: Windows

    /// The side of the file operations of the explorer window `group` (made the first time it is asked for).
    func session(for group: ExplorerTabGroup) -> ExplorerWriteSession {
        if let session = sessions[group.windowID] { return session }
        let session = ExplorerWriteSession(coordinator: coordinator, host: group, clipboard: windows?.clipboard)
        session.explorerWindowID = group.windowID
        sessions[group.windowID] = session
        // Its card, toasts and results show in the window's tabs.
        WindowWriteUI.attach(to: session, group: group)
        // An operation handed to it before it listened is asked for.
        session.askForAdoption()
        return session
    }

    /// The actions of tab `tab`.
    func actions(for tab: MainWindowController) -> WindowWriteActions? {
        guard let group = tab.group else { return nil }
        let actions = WindowWriteActions(session: session(for: group), tab: tab, dialogs: dialogs)
        actions.emptyTrashRunner = emptyTrash
        return actions
    }

    /// An explorer window closed: what it ran goes on in the window in front, or stops.
    func explorerWindowClosed(_ group: ExplorerTabGroup) {
        MainWindowController.forgetBatchRenameFolders(windowID: group.windowID)
        guard let session = sessions.removeValue(forKey: group.windowID) else { return }
        coordinator.windowClosed(session)
    }

    /// A tab came to the front: another window's operation whose end its window missed is let go of.
    func tabCameToFront(_ tab: MainWindowController) {
        guard let group = tab.group else { return }
        sessions[group.windowID]?.cameToFront()
    }

    /// The window a running operation goes to when its own closes: the window in front, unless the window closed with
    /// Stop and Close.
    private func successor(of window: any WriteOperationWindow) -> (any WriteOperationWindow)? {
        guard let session = window as? ExplorerWriteSession,
            let tab = windows?.successor(ofExplorerWindow: session.explorerWindowID), let group = tab.group
        else { return nil }
        return self.session(for: group)
    }

    /// Every window but the owner hears how the operation is doing; every window's tabs follow what it moved, and
    /// every window's folder sizes forget what it changed.
    private func broadcast(_ event: WriteOperationEvent, owner: any WriteOperationWindow) {
        ActivityCenter.shared.writeProgress(event, owner: owner)
        guard let windows else { return }
        for group in windows.liveGroups {
            let session = session(for: group)
            if session !== owner {
                session.otherWindowProgress(event)
            }
        }
        windows.writeOperationProgress(
            WriteOperationProgress(
                status: event.status,
                result: event.result.map {
                    WriteOperationOutcome(
                        action: $0.action, mode: $0.mode,
                        items: $0.items.map(\.effect))
                }))
        if event.status.isTerminal {
            // What the operation left under a hidden name (its disk went away part way) is put right once the disk
            // is back, as what a crash left is: no operation runs now, so all that is in the journal was left.
            retry?.watch(Set(journal.entries().map(\.id)))
        }
        if event.status.isTerminal, let result = event.result {
            let intoTrash = event.action == .trash || event.action == .undo || event.action == .redo
            // An Undo or Redo that changed anything in place (tags, permissions): every pane, and the Info panel with
            // it, reads again the tags of what it shows (`readTagsAgain`).
            let changedInPlace =
                (event.action == .undo || event.action == .redo)
                && result.items.contains { item in
                    guard item.status == .completed, let source = item.sourcePath,
                        let destination = item.destinationPath
                    else { return false }
                    return DiskPath(source) == DiskPath(destination)
                }
            for tab in windows.allTabs {
                // Before a size order puts what left at the end: its place is kept for the arrow keys.
                tab.content.keepOrderBeforeRemoval()
                tab.folderSizes.forgetChangedSizes(result.changedPaths, intoTrash: intoTrash)
                if changedInPlace {
                    for pane in tab.panes where pane.loaded { pane.content.readTagsAgain() }
                }
            }
        }
    }

    /// The Trash emptied, from this window or another: in every window its size and what
    /// holds it are asked about again, and what was in it is forgotten.
    private func trashEmptied(homePath: String) {
        let trashPath = NodePath.join(homePath, ".Trash")
        for tab in windows?.allTabs ?? [] {
            tab.folderSizes.forgetChangedSizes([trashPath], intoTrash: true)
        }
    }

    // MARK: Notices

    /// What a later try of the leftover work found: native message boxes, not the window's alert.
    private func showRetryReport(_ report: RecoveryReport) {
        Self.showRetryReport(report, dialogs: .native, window: windows?.front?.window)
    }

    /// What recovery at start says the person must know, once the windows are open.
    func showStartupNotices() {
        let notices = startupNotices
        startupNotices = []
        Self.showStartupNotices(notices, dialogs: .native, window: windows?.front?.window)
    }

    /// What a later try found: what the person must know first, as at start, then the items now in place.
    static func showRetryReport(_ report: RecoveryReport, dialogs: WriteDialogs, window: NSWindow?) {
        showStartupNotices(report.notices, dialogs: dialogs, window: window)
        showRecoveryNotices(report.finished, dialogs: dialogs, window: window)
    }

    /// `showRecoveryNotices`: an information, on the window in front or on its own.
    static func showRecoveryNotices(_ messages: [String], dialogs: WriteDialogs, window: NSWindow?) {
        guard !messages.isEmpty else { return }
        let title =
            messages.count == 1
            ? "An item waiting for its disk is in place now" : "Items waiting for their disk are in place now"
        dialogs.showInfo(title, messages.joined(separator: "\n\n"), window)
    }

    /// A warning on the first window.
    static func showStartupNotices(_ notices: [String], dialogs: WriteDialogs, window: NSWindow?) {
        guard !notices.isEmpty else { return }
        dialogs.show("Work was cut short when File Trail last stopped", notices.joined(separator: "\n\n"), window)
    }

    // MARK: Quitting

    /// The kind of the running operation, as the question before quitting names it.
    var busyKind: BusyOperationKind? {
        coordinator.activeOperation.flatMap { BusyOperationKind(rawValue: $0.kind.rawValue) }
    }

    /// Stops the running operation (not Empty Trash) and waits up to 15 s; the retries and the folder sizes stop.
    func shutDown() async {
        await Self.stopBackgroundWork(coordinator, retry: retry, folderSizes: FolderSizeService.shared.jobs)
    }

    /// What quitting stops, so that nothing keeps the process alive with no window: the recovery retries, the
    /// running operation (waited for up to 15 s), and the folder measurements.
    static func stopBackgroundWork(
        _ coordinator: WriteCoordinator, retry: RecoveryRetry?, folderSizes: FolderSizeJobs
    ) async {
        retry?.stop()
        await coordinator.shutDown()
        folderSizes.stopAll()
    }
}

extension ExplorerTabGroup: WriteSessionHost {
    var isClosed: Bool { isDestroyed }
    var activeTabID: Int? { selected?.windowID }
    var currentPath: String { selected?.shownFolderPath ?? "" }
    /// The active pane's selection, whatever its commands act on (a Survey's active picture): a write's end tells by it
    /// whether the person picked something else meanwhile.
    var selectedPaths: [String] { selected?.activePane.content.selection.paths ?? [] }
    var isSearching: Bool { selected?.searchRootPath != nil }
    var activePaneID: Int? { selected?.activePane.watchID }

    var paneSelections: [WritePaneSelection] {
        (selected?.panes ?? []).map {
            WritePaneSelection(paneID: $0.watchID, directoryPath: $0.shownFolderPath, paths: $0.content.selection.paths)
        }
    }

    var selectedTreePath: String? {
        guard let item = selected?.sidebarController.selectedTreeItemID, item.hasPrefix("fs:") else { return nil }
        return String(item.dropFirst(3))
    }

    func applyWriteEnd(_ refresh: WriteEndRefresh) {
        selected?.applyWriteEnd(refresh)
    }

    func followMovesOnScreen(_ moves: [PathMove]) {
        selected?.followOnScreen(moves)
    }

    /// The folder watch is held while a write is locked (`held: … || isWriteOperationLocked`): each tab reads what
    /// waited once it is let go.
    func writeLockChanged() {
        noteWriteLock(tabs.first?.isWriteLocked ?? false)
        for tab in tabs { tab.writeLockChanged() }
    }
}
