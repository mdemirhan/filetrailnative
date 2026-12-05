// What one tab asks of the file operations, Undo and Redo among them. The review sheet, the progress card and the
// toasts around them are not here.
import AppKit
import FTFileSystem
import FTFoundation
import FTOperations

/// How a copy-like start went.
enum CopyLikeOutcome: Equatable, Sendable {
    /// It runs, as this operation.
    case queued(operationId: String)
    /// The review found clashes: the review sheet decides, then `startCopyPaste`.
    case review(CopyPasteAnalysisReport)
    /// Something stood in the way; nothing was changed.
    case blocked(message: String)
    case error(message: String)
    case cancelled
}

/// One tab's file operations, through its explorer window's side (`ExplorerWriteSession`). One method per action.
@MainActor
final class WindowWriteActions {
    /// Pressing the primary button without changing anything never loses data.
    static let safePolicy = CopyPastePolicy(file: .skip, directory: .skip, mismatch: .skip)

    let session: ExplorerWriteSession
    weak var tab: MainWindowController?
    let dialogs: WriteDialogs
    /// The timers of "Preparing to Paste…".
    var preparingTimers: any TimerScheduling = TaskTimerScheduler()
    /// How long an Undo may be looked at before its card says so.
    var undoLookCardAfter: Duration = .milliseconds(500)
    /// Puts up "Preparing to Paste…".
    var presentPreparing: @MainActor (WriteOperationAction, NSWindow?, @escaping () -> Void) -> (() -> Void)? =
        PreparingSheet.show

    init(session: ExplorerWriteSession, tab: MainWindowController?, dialogs: WriteDialogs = WriteDialogs()) {
        self.session = session
        self.tab = tab
        self.dialogs = dialogs
    }

    private var coordinator: WriteCoordinator { session.coordinator }
    private var window: NSWindow? { tab?.window }

    // MARK: Busy

    /// True (and the busy notice shown) when a write runs here or in another window. When only another window's stands
    /// in the way, the coordinator is asked first: this window may have missed its end, and then lets go of it instead;
    /// nothing is shown, and the next try goes ahead.
    func refuseWhileBusy(_ action: WriteStartAction) -> Bool {
        guard session.isWriteLocked else { return false }
        if session.card == nil, session.releaseEndedForeign() {
            return true
        }
        dialogs.showBusy(action, in: window)
        return true
    }

    // MARK: Copy, Cut and Paste

    /// Copy or Cut: the selected items go on the app's clipboard, replacing what was on it
    /// (each path once, empty ones dropped).
    func putOnClipboard(_ mode: ClipboardMode, paths: [String], entries: [DiskPath: ClipboardSourceEntry] = [:]) {
        guard !paths.isEmpty, let clipboard = session.clipboard else { return }
        // A picture goes on with the sidecars folded into it, so a paste anywhere takes them along; one a picture left
        // where it is shares is copied rather than moved, so each keeps one.
        let pictures = paths
        let paths = paths + (tab?.sidecarsCarried(with: paths, onlyWhenAllGo: false).map(\.path) ?? [])
        let stamp = Self.clipboardStamp()
        var next = ClipboardRules.set(mode, paths, capturedAt: stamp, entries: entries)
        if mode == .cut, let tab { next = tab.settlingSidecarIntents(next, of: pictures, at: stamp) }
        let kept = clipboard.replace(with: next, from: tab?.windowID)
        tab?.clipboardChanged()
        // A clipboard built with Add can be put back.
        if let kept { tab?.clipboardReplaced(keeping: kept) }
    }

    /// When something is put on the clipboard, in the form `capturedAt` and `markedAt` keep.
    static func clipboardStamp() -> String {
        ISO8601DateFormatter.withFractionalSeconds.string(from: Date())
    }

    /// Copy To (a drag that copies).
    @discardableResult
    func copyTo(
        _ sources: [String], destination: String, initiator: CopyLikeInitiator? = nil, carriesSidecars: Bool = true
    ) async
        -> CopyLikeOutcome
    {
        await copyLike(
            mode: .copy, sources: sources, destination: destination, action: .copyTo, initiator: initiator,
            carriesSidecars: carriesSidecars)
    }

    /// Move To (and a drag that moves).
    @discardableResult
    func moveTo(_ sources: [String], destination: String, initiator: CopyLikeInitiator? = .moveDialog) async
        -> CopyLikeOutcome
    {
        await copyLike(mode: .cut, sources: sources, destination: destination, action: .moveTo, initiator: initiator)
    }

    /// Duplicate: a copy of each item in `folder`, the folder on screen.
    @discardableResult
    func duplicate(_ sources: [String], in folder: String) async -> CopyLikeOutcome {
        guard !sources.isEmpty, !folder.isEmpty else { return .cancelled }
        return await copyLike(mode: .copy, sources: sources, destination: folder, action: .duplicate)
    }

    /// Checks what a copy-like write would do; with nothing to review, starts it with
    /// `defaultPolicy` (the safe policy, or a retry's). Items a cut would leave where they already are (a drag, Move
    /// To or Paste) and, for a paste, clipboard items gone since they were copied are left out and the rest go;
    /// `onSourcesMissing` hears of the gone ones. With `reportsRefusals` off the caller says what went wrong.
    /// `cutSources`: with `mode` `.copy`, the items moved all the same (a paste of a clipboard holding both);
    /// `renamedIfShared`: those pasted under a name of their own when another item has theirs.
    /// `carriesSidecars`: the items are taken from a pane now, so pictures take the sidecars the Previews view folds
    /// into them; off where they were taken already (a paste of the clipboard, which holds them; a retry or a rerun of
    /// a review, which name each item; a drop from another app), so a sidecar left out stays out.
    func copyLike(
        mode: FTOperations.CopyPasteMode, sources: [String], destination: String, action: WriteOperationAction,
        cutSources: [String]? = nil, renamedIfShared: [String]? = nil,
        clearsCutClipboard: String? = nil, initiator: CopyLikeInitiator? = nil,
        onSourcesMissing: (([String]) -> Void)? = nil, reportsRefusals: Bool = true, checksBusy: Bool = true,
        defaultPolicy: CopyPastePolicy = WindowWriteActions.safePolicy, carriesSidecars: Bool = true
    ) async -> CopyLikeOutcome {
        if checksBusy, refuseWhileBusy(.operation(action)) { return .cancelled }
        // Pictures take the sidecars folded into them: those of the pictures moved are moved too, but one a picture
        // that stays shares is copied, so each keeps one.
        var mode = mode
        var sources = sources
        var cutSources = cutSources
        if carriesSidecars, let tab {
            let moving = mode == .cut ? sources : (cutSources ?? [])
            (mode, sources, cutSources) = Self.withCarriedSidecars(
                mode: mode, sources: sources, cutSources: cutSources,
                carried: tab.sidecarsCarried(with: sources, onlyWhenAllGo: false).map(\.path),
                movedWhole: Set(tab.sidecarsCarried(with: moving, onlyWhenAllGo: true).map { DiskPath($0.path) }),
                destination: destination)
        }
        session.applyCard(
            WriteOperationCardState(
                action: action, stage: .analyzing, targetPath: destination, currentSourcePath: sources.first))
        // Cancel in "Preparing to Paste…", and Stop on the card, stop the review itself.
        let signal = StopSignal()
        session.reviewStop = signal
        defer { if session.reviewStop === signal { session.reviewStop = nil } }
        var preparing: PreparingDialog?
        let outcome: Result<CopyPasteAnalysisReport, any Error>
        do {
            outcome = .success(
                try await coordinator.analyze(
                    CopyPasteAnalysisRequest(
                        mode: mode, sourcePaths: sources, destinationDirectoryPath: destination,
                        cutSourcePaths: cutSources, renamedIfSharedSourcePaths: renamedIfShared),
                    window: session, signal: signal
                ) {
                    // "Preparing to Paste…" if this takes a while.
                    preparing = PreparingDialog(
                        timers: preparingTimers,
                        present: { [presentPreparing, weak self] in presentPreparing(action, self?.window, $0) },
                        onCancel: { signal.stop() })
                })
        } catch {
            guard preparing != nil else {
                // Refused before it began.
                session.applyCard(nil)
                return reportsRefusals ? refused(.operation(action), error) : refusal(error)
            }
            outcome = .failure(error)
        }
        // Stopped by Cancel, by the window closing or by quitting: the dialog goes at once, and nothing follows.
        if signal.isStopped {
            preparing?.dismiss()
            session.applyCard(nil)
            return .cancelled
        }
        // The dialog stays up for its shortest time: Cancel there, or Stop on the card meanwhile, still ends the flow.
        if await preparing?.finish() == true || signal.isStopped {
            session.applyCard(nil)
            return .cancelled
        }
        // The review is over, and nothing is left for Stop to stop until the write has begun.
        session.reviewStop = nil
        let report: CopyPasteAnalysisReport
        switch outcome {
        case .success(let reviewed):
            report = reviewed
        case .failure(let error):
            session.applyCard(nil)
            let trimmed = errorMessage(error).trimmingCharacters(in: .whitespacesAndNewlines)
            let message = trimmed.isEmpty ? Self.preparationFailure(action) : trimmed
            if reportsRefusals { dialogs.showRefusal(.operation(action), message: message, in: window) }
            return .error(message: message)
        }
        if !report.issues.isEmpty {
            return await leaveOut(
                report, mode: mode, sources: sources, destination: destination, action: action,
                cutSources: cutSources, renamedIfShared: renamedIfShared, clearsCutClipboard: clearsCutClipboard,
                initiator: initiator, onSourcesMissing: onSourcesMissing,
                reportsRefusals: reportsRefusals, defaultPolicy: defaultPolicy)
        }
        if Self.hasConflicts(report) {
            session.applyCard(nil)
            return .review(report)
        }
        return await startCopyPaste(
            report, policy: defaultPolicy, action: action, clearsCutClipboard: clearsCutClipboard,
            reportsRefusals: reportsRefusals)
    }

    /// Starts a paste from the report of a finished review, with the review's choices.
    func startCopyPaste(
        _ report: CopyPasteAnalysisReport, policy: CopyPastePolicy, action: WriteOperationAction,
        overrides: [CopyPasteNodeOverride] = [], clearsCutClipboard: String? = nil, reportsRefusals: Bool = true
    ) async -> CopyLikeOutcome {
        session.applyCard(
            WriteOperationCardState(
                action: action, stage: .starting, targetPath: report.destinationDirectoryPath,
                totalItemCount: report.summary.totalNodeCount, totalBytes: report.summary.totalBytes,
                currentSourcePath: report.sourcePaths.first))
        // What the paste moves leaves the clipboard it was made from, not one made since (while the review was open).
        let clears = report.mode == .cut || report.isMixed ? clearsCutClipboard : nil
        do {
            let handle = try await session.early.whileStarting {
                try coordinator.startCopyPaste(
                    CopyPasteStart(
                        report: report, action: action, policy: policy,
                        overrides: overrides.isEmpty ? nil : overrides, clearsCutClipboard: clears),
                    window: session)
            }
            if let clears {
                session.clearCutAfterMove(operationId: handle.operationId, capturedAt: clears)
            }
            if TabDragDrop.externalDropAnalyses.remove(report.analysisId) != nil {
                TabDragDrop.externalDropOperations.insert(handle.operationId)
            }
            session.adoptWriteOperation(handle.operationId)
            if session.activeOperationId == handle.operationId, session.card?.stage == .starting {
                session.applyCard(
                    WriteOperationCardState(
                        action: action, stage: .queued, targetPath: report.destinationDirectoryPath,
                        totalItemCount: report.summary.totalNodeCount, totalBytes: report.summary.totalBytes,
                        currentSourcePath: report.sourcePaths.first))
            }
            return .queued(operationId: handle.operationId)
        } catch {
            session.applyCard(nil)
            return reportsRefusals ? refused(.operation(action), error) : refusal(error)
        }
    }

    /// Stop (`cancelWriteOperation`): stops this window's operation, or the review of one that hasn't started yet.
    /// False when there is neither, or it couldn't be stopped.
    @discardableResult
    func cancel() -> Bool {
        guard let operationId = session.activeOperationId else {
            guard let review = session.reviewStop, !review.isStopped else { return false }
            review.stop()
            return true
        }
        return coordinator.cancel(operationId, window: session)
    }

    /// Answers the question this window's operation waits on.
    @discardableResult
    func resolveConflict(_ conflictId: String, resolution: CopyPasteChoice, applyToRemaining: Bool = false) -> Bool {
        guard let operationId = session.activeOperationId else { return false }
        return coordinator.resolveConflict(
            operationId, conflictId: conflictId, resolution: resolution, applyToRemaining: applyToRemaining,
            window: session)
    }

    // MARK: Rename

    /// A name typed into the rename field. It is trimmed and checked first; one that begins
    /// with a dot asks (the field closes meanwhile); while another write runs the field closes and says so. A refusal
    /// stays in the field.
    func commitRename(path: String, typed: String, hiddenFilesShown: Bool) async
        -> MainWindowController.RenameOutcome
    {
        let currentName = NodePath.basename(path)
        // Spaces around a name are dropped (the coordinator drops them too), before anything is decided from it:
        // " .env" would hide the item as ".env" does.
        let name = InlineRenameRules.trimmedName(typed)
        if name.utf16.elementsEqual(currentName.utf16) { return .unchanged }
        if let error = ItemNames.error(for: name) { return .refused(error) }
        if refuseWhileBusy(.operation(.rename)) { return .unchanged }
        if LocalWriteRules.needsDotNameConfirmation(name, currentName: currentName, hiddenFilesShown: hiddenFilesShown)
        {
            let window = window
            Task { @MainActor in
                guard await dialogs.confirm(LocalWriteRules.dotNameQuestion, window) else { return }
                // A refusal now has no field to go under, so it gets a dialog of its own.
                if case .error(let message) = await rename(path, to: name) {
                    dialogs.showRefusal(.operation(.rename), message: message, in: window)
                }
            }
            return .unchanged
        }
        switch await rename(path, to: name) {
        case .queued: return .started
        case .error(let message): return .refused(message)
        default: return .unchanged
        }
    }

    /// Renames `path` to `name` (checked and asked about already). A refusal is `.error`, for the
    /// caller to show where the name was typed; while another write runs, the busy notice is shown.
    func rename(_ path: String, to name: String) async -> CopyLikeOutcome {
        // A picture's sidecars take its new name with it, in the same step of Undo; one another picture shares stays
        // with it, and the picture renamed takes a copy under its new name.
        let carried = tab?.sidecarsCarried(with: [path], onlyWhenAllGo: false) ?? []
        if !carried.isEmpty {
            let whole = Set((tab?.sidecarsCarried(with: [path], onlyWhenAllGo: true) ?? []).map { DiskPath($0.path) })
            return await rename(
                path, to: name, with: carried.filter { whole.contains(DiskPath($0.path)) },
                copying: carried.filter { !whole.contains(DiskPath($0.path)) })
        }
        return await startLocal(
            .rename,
            card: WriteOperationCardState(
                action: .rename, stage: .starting, targetPath: path, totalItemCount: 1, currentSourcePath: path),
            showsRefusal: false
        ) { [coordinator, session] in
            try await coordinator.rename(sourcePath: path, destinationName: name, window: session)
        }
    }

    /// Rename for an item that has no row to type in (a folder of the tree): the name is asked for in a
    /// prompt, then goes as a typed name does; a refusal stays in the prompt with the reason.
    func renameInDialog(_ path: String, hiddenFilesShown: Bool) async {
        await dialogs.askName(.rename(path), window) { [weak self] typed in
            guard let self else { return .close }
            switch await self.commitRename(path: path, typed: typed, hiddenFilesShown: hiddenFilesShown) {
            case .refused(let message): return .refuse(message)
            case .unchanged, .started: return .close
            }
        }
    }

    // MARK: New Folder

    /// As in Finder, in the folder on screen the folder is made at once with a free name, and
    /// its name is then edited in its row (also while the list is filtered: the filter is cleared to show it).
    /// Elsewhere (a selected folder, the tree) the name is asked for first, since the new folder is not in the list.
    func newFolder(in folder: String, selectInTree: Bool = false) async -> CopyLikeOutcome {
        let onScreen = session.host?.currentPath
        let listedNames = tab?.content.listed.map(\.name) ?? []
        if folder == onScreen, session.host?.isSearching != true, !selectInTree {
            let name = LocalWriteRules.freeNewFolderName(listedNames)
            // A second press while the first folder is being made is refused before anything is noted: the first
            // one's name field still opens in its row.
            if refuseWhileBusy(.operation(.newFolder)) { return .cancelled }
            let pendingPath = Self.childPath(folder, name)
            session.pendingInlineRenamePath = pendingPath
            // The listing may not know of an "untitled folder" made elsewhere meanwhile.
            let outcome = await createFolder(in: folder, named: name, nextFreeName: true, selectInTree: false)
            if case .queued = outcome { return outcome }
            // The folder won't be made, so nothing is waiting to be renamed in its row.
            if session.pendingInlineRenamePath == pendingPath { session.pendingInlineRenamePath = nil }
            if case .error(let message) = outcome {
                dialogs.show("The folder couldn\u{2019}t be made", message, window)
            }
            return outcome
        }
        // The name suggested is free in the folder the new one goes into.
        let initialName =
            folder == onScreen
            ? LocalWriteRules.freeNewFolderName(listedNames) : await freeNewFolderName(in: folder)
        // A bad name, or one the coordinator refused, stays in the prompt with the reason.
        // While another write runs, or before a name with a leading dot is asked about, the prompt closes.
        final class Submitted {
            var outcome = CopyLikeOutcome.cancelled
            var dotName: String?
        }
        let submitted = Submitted()
        await dialogs.askName(.newFolder(in: folder, initialName: initialName), window) { [weak self] typed in
            guard let self else { return .close }
            if let nameError = ItemNames.error(for: typed) { return .refuse(nameError) }
            if self.refuseWhileBusy(.operation(.newFolder)) { return .close }
            let hiddenShown = self.tab?.includeHidden ?? false
            if LocalWriteRules.needsDotNameConfirmation(typed, currentName: nil, hiddenFilesShown: hiddenShown) {
                submitted.dotName = typed
                return .close
            }
            let outcome = await self.createFolder(
                in: folder, named: typed, nextFreeName: false, selectInTree: selectInTree)
            if case .error(let message) = outcome { return .refuse(message) }
            submitted.outcome = outcome
            return .close
        }
        guard let dotName = submitted.dotName else { return submitted.outcome }
        guard await dialogs.confirm(LocalWriteRules.dotNameQuestion, window) else { return .cancelled }
        let outcome = await createFolder(in: folder, named: dotName, nextFreeName: false, selectInTree: selectInTree)
        // A refusal now has no prompt to go under, so it gets a dialog of its own.
        if case .error(let message) = outcome {
            dialogs.showRefusal(.operation(.newFolder), message: message, in: window)
        }
        return outcome
    }

    /// New Folder with Selection: as New Folder in the folder on screen, a folder with a free name, and the selected
    /// items of that folder moved into it; its name is then edited in its row.
    func newFolderWithSelection(_ items: [String], in folder: String) async -> CopyLikeOutcome {
        let listedNames = tab?.content.listedWhole.map(\.name) ?? []
        // A sidecar a picture left outside shares is copied in, so each keeps one, for the pictures of it that go in.
        let (moved, copied) = tab?.sidecarsCarriedByMove(items) ?? ([], [])
        let going = Set(items.map(DiskPath.init))
        let owners = Dictionary(
            (tab?.sidecarsWithPictures(of: items) ?? []).map { (DiskPath($0.sidecar.path), $0.pictures) }
        ) { first, _ in first }
        let copies = copied.map { path in
            NewFolderCopy(path: path, pictures: (owners[DiskPath(path)] ?? []).filter(going.contains).map(\.string))
        }
        let items = items + moved
        let name = LocalWriteRules.freeNewFolderName(listedNames)
        if refuseWhileBusy(.operation(.newFolderWithSelection)) { return .cancelled }
        let pendingPath = Self.childPath(folder, name)
        session.pendingInlineRenamePath = pendingPath
        let outcome = await startLocal(
            .newFolderWithSelection,
            card: WriteOperationCardState(
                action: .newFolderWithSelection, stage: .starting, targetPath: folder,
                totalItemCount: items.count + copied.count),
            showsRefusal: false,
            start: { [coordinator, session] in
                try await coordinator.newFolderWithSelection(
                    parentDirectoryPath: folder, itemPaths: items, copies: copies, folderName: name,
                    window: session)
            })
        if case .queued = outcome { return outcome }
        if session.pendingInlineRenamePath == pendingPath { session.pendingInlineRenamePath = nil }
        if case .error(let message) = outcome {
            dialogs.show("The folder couldn\u{2019}t be made", message, window)
        }
        return outcome
    }

    /// What `makeFolder(at:)` came to.
    enum MadeFolder: Equatable {
        case made(String)
        case failed(String)
        case cancelled
    }

    /// Makes the folder at `path`, by the name given, and waits until it is made: a folder typed in Move To or Extract
    /// To that doesn't exist yet. It is a New Folder of its own, so Undo takes it away apart from what goes into it.
    func makeFolder(at path: String) async -> MadeFolder {
        final class Ends {
            var seen: [String: WriteOperationEvent] = [:]
            var waiting: (id: String, resume: CheckedContinuation<WriteOperationEvent, Never>)?
        }
        let ends = Ends()
        // Listening before it starts: a folder is made quickly.
        let observation = session.observe { event in
            guard case .ended(let ended, _) = event else { return }
            if let waiting = ends.waiting, waiting.id == ended.operationId {
                ends.waiting = nil
                waiting.resume.resume(returning: ended)
            } else {
                ends.seen[ended.operationId] = ended
            }
        }
        defer { withExtendedLifetime(observation) {} }
        let outcome = await createFolder(
            in: NodePath.dirname(path), named: NodePath.basename(path), nextFreeName: false, selectInTree: false)
        guard case .queued(let operationId) = outcome else {
            switch outcome {
            case .blocked(let message), .error(let message): return .failed(message)
            default: return .cancelled
            }
        }
        let ended = await withCheckedContinuation { resume in
            if let seen = ends.seen[operationId] {
                resume.resume(returning: seen)
            } else {
                ends.waiting = (operationId, resume)
            }
        }
        let item = ended.result?.items.first
        if let made = item?.destinationPath, item?.status == .completed { return .made(made) }
        return .failed(item?.error ?? "The folder couldn\u{2019}t be made.")
    }

    private func createFolder(in folder: String, named name: String, nextFreeName: Bool, selectInTree: Bool) async
        -> CopyLikeOutcome
    {
        await startLocal(
            .newFolder,
            card: WriteOperationCardState(action: .newFolder, stage: .starting, targetPath: folder, totalItemCount: 1),
            showsRefusal: false,
            beforeAdopting: { [weak self] _ in
                self?.session.pendingTreeSelectionPath = selectInTree ? Self.childPath(folder, name) : nil
            },
            start: { [coordinator, session] in
                try await coordinator.createFolder(
                    parentDirectoryPath: folder, folderName: name, nextFreeName: nextFreeName, window: session)
            })
    }

    /// A free name in a folder that is not the one on screen, from the names it has.
    private func freeNewFolderName(in folder: String) async -> String {
        guard let service = tab?.services.directoryService,
            let snapshot = try? await service.snapshot(path: folder, includeHidden: true)
        else {
            // The coordinator still refuses a name that is taken; it can be changed then.
            return LocalWriteRules.freeNewFolderName([])
        }
        return LocalWriteRules.freeNewFolderName(snapshot.entries.map(\.name))
    }

    static func childPath(_ parent: String, _ name: String) -> String {
        parent == "/" ? "/\(name)" : "\(parent)/\(name)"
    }

    /// Whether `name` in `folder` is an item other than the one named `current` there ("" for none): anything at the
    /// name, a link that leads nowhere included (`lstat`), but the item itself, which a name that differs only in case
    /// or accents finds on a disk that ignores them, and only there.
    static func nameIsTaken(_ name: String, in folder: String, byOtherThan current: String) -> Bool {
        var there = stat()
        guard lstat(childPath(folder, name), &there) == 0 else { return false }
        guard !current.isEmpty, NameKeys.namesMatchIgnoringCase(current, name) else { return true }
        var own = stat()
        guard lstat(childPath(folder, current), &own) == 0 else { return true }
        return own.st_dev != there.st_dev || own.st_ino != there.st_ino
    }

    // MARK: Paste as File

    /// File ▸ New File: a file holding `contents` (none for Text File, a template's for a template) in the folder on
    /// screen, under `name` or the next free one ("untitled 2.txt"), and then named in its row.
    func newFile(in folder: String, named name: String, contents: Data) async -> CopyLikeOutcome {
        if refuseWhileBusy(.operation(.newFile)) { return .cancelled }
        let free = PasteAsFile.freeName(name, existingNames: tab?.content.listed.map(\.name) ?? [])
        let pendingPath = Self.childPath(folder, free)
        session.pendingInlineRenamePath = pendingPath
        let outcome = await startLocal(
            .newFile,
            card: WriteOperationCardState(action: .newFile, stage: .starting, targetPath: folder, totalItemCount: 1),
            showsRefusal: false,
            beforeAdopting: { [weak self] _ in self?.session.pendingTreeSelectionPath = nil },
            start: { [coordinator, session] in
                // The listing may not know of an "untitled.txt" made elsewhere meanwhile.
                try await coordinator.createFile(
                    parentDirectoryPath: folder, fileName: free, contents: contents, nextFreeName: true,
                    action: .newFile, window: session)
            })
        if case .queued = outcome { return outcome }
        if session.pendingInlineRenamePath == pendingPath { session.pendingInlineRenamePath = nil }
        if case .error(let message) = outcome {
            dialogs.show("The file couldn\u{2019}t be made", message, window)
        }
        return outcome
    }

    /// The image or text on the system's clipboard becomes a new file in `folder`, the folder on screen or the one a
    /// folder's menu was for, under a free name ("Pasted Image.png"), which is then edited in its row, as New Folder's
    /// is, when the folder is on screen. Files copied in another app,
    /// and a clipboard with nothing to write, are only told of; what a password manager marked as private is asked
    /// about first.
    func pasteAsFile(in folder: String, from clipboard: SystemClipboard) async -> CopyLikeOutcome {
        let contents = await clipboard.read()
        if contents.choice == .files {
            dialogs.toast(PasteAsFile.filesTitle, PasteAsFile.filesMessage, window)
            return .cancelled
        }
        guard let name = PasteAsFile.fileName(contents.choice), var data = contents.data else {
            dialogs.toast(PasteAsFile.nothingTitle, nil, window)
            return .cancelled
        }
        if refuseWhileBusy(.operation(.pasteAsFile)) { return .cancelled }
        if contents.concealed, await !dialogs.confirm(LocalWriteRules.concealedPasteQuestion, window) {
            return .cancelled
        }
        if case .image(let format) = contents.choice, format.isConverted {
            guard let png = await SystemClipboard.png(fromTIFF: data) else {
                dialogs.show(
                    "The image couldn\u{2019}t be saved", "The clipboard\u{2019}s image can\u{2019}t be read.", window)
                return .cancelled
            }
            data = png
        }
        // Asked again: a write may have started while the question was open or the image was converted.
        if refuseWhileBusy(.operation(.pasteAsFile)) { return .cancelled }
        // Named in its row in the folder on screen; one a folder's menu chose elsewhere isn't in the list, and a toast
        // says where it went once it is saved (`MainWindowController.showPastedAsFileElsewhere`).
        let onScreen = folder == session.host?.currentPath && session.host?.isSearching != true
        let free = PasteAsFile.freeName(
            name, existingNames: onScreen ? tab?.content.listed.map(\.name) ?? [] : [])
        let pendingPath = Self.childPath(folder, free)
        if onScreen { session.pendingInlineRenamePath = pendingPath }
        let outcome = await startLocal(
            .pasteAsFile,
            card: WriteOperationCardState(
                action: .pasteAsFile, stage: .starting, targetPath: folder, totalItemCount: 1),
            showsRefusal: false,
            beforeAdopting: { [weak self] _ in self?.session.pendingTreeSelectionPath = nil },
            start: { [coordinator, session, data] in
                // The listing may not know of a "Pasted Image.png" made elsewhere meanwhile.
                try await coordinator.createFile(
                    parentDirectoryPath: folder, fileName: free, contents: data, nextFreeName: true, window: session)
            })
        if case .queued = outcome { return outcome }
        // The file won't be made, so nothing is waiting to be renamed in its row.
        if session.pendingInlineRenamePath == pendingPath { session.pendingInlineRenamePath = nil }
        if case .error(let message) = outcome {
            dialogs.show("The file couldn\u{2019}t be saved", message, window)
        }
        return outcome
    }

    // MARK: Compress and Extract

    /// One zip of `paths`, items of one folder, next to them; it is selected once listed.
    func compress(_ paths: [String]) async -> CopyLikeOutcome {
        guard let first = paths.first else { return .cancelled }
        let paths = withSidecars(paths)
        return await startLocal(
            .compress,
            card: WriteOperationCardState(
                action: .compress, stage: .starting, targetPath: NodePath.dirname(first), totalItemCount: paths.count),
            showsRefusal: true, beforeAdopting: { [weak self] _ in self?.session.pendingTreeSelectionPath = nil },
            start: { [coordinator, session] in try await coordinator.compress(paths, window: session) })
    }

    /// The archives `paths` taken apart, each next to itself, or into `folder` (Extract To); what they gave is
    /// selected once listed.
    func extract(_ paths: [String], into folder: String? = nil, reportsRefusals: Bool = true) async -> CopyLikeOutcome {
        guard let first = paths.first else { return .cancelled }
        return await startLocal(
            .extract,
            card: WriteOperationCardState(
                action: .extract, stage: .starting, targetPath: folder ?? NodePath.dirname(first),
                totalItemCount: paths.count),
            showsRefusal: reportsRefusals,
            beforeAdopting: { [weak self] _ in self?.session.pendingTreeSelectionPath = nil },
            start: { [coordinator, session] in
                try await coordinator.extractArchives(paths, into: folder, window: session)
            })
    }

    // MARK: Trash and Delete Immediately

    /// Moves items to the Trash; a folder of the tree asks first. Their disk having no Trash, the items
    /// that couldn't go are offered for deleting immediately, as Finder does.
    func trash(_ paths: [String], askFirst: Bool = false) async -> CopyLikeOutcome {
        guard !paths.isEmpty else { return .cancelled }
        // A sidecar several pictures share goes only with the last of them.
        let paths = withSidecars(paths, onlyWhenAllGo: true)
        if askFirst, await !dialogs.confirm(LocalWriteRules.trashQuestion(paths), window) {
            return .cancelled
        }
        return await remove(paths, .trash)
    }

    /// Asked about first, Cancel the default: it can't be undone. While another
    /// operation runs it can't start, so it isn't asked about either. `confirmed` runs once it is confirmed.
    func deleteImmediately(_ paths: [String], confirmed: () -> Void = {}) async -> CopyLikeOutcome {
        guard !paths.isEmpty else { return .cancelled }
        if refuseWhileBusy(.operation(.deleteImmediately)) { return .cancelled }
        // Asked about with the sidecars that go too.
        let paths = withSidecars(paths, onlyWhenAllGo: true)
        guard await dialogs.confirm(LocalWriteRules.deleteImmediatelyQuestion(paths), window) else {
            return .cancelled
        }
        confirmed()
        return await remove(paths, .deleteImmediately)
    }

    private func remove(_ paths: [String], _ action: WriteOperationAction) async -> CopyLikeOutcome {
        // What is already in the Trash isn't moved there again: Move to Trash does nothing there, and Delete
        // Immediately is in its menu.
        if action == .trash, paths.contains(where: { Paths.isInsideTrash($0, homePath: coordinator.homePath) }) {
            return .cancelled
        }
        return await startLocal(
            action,
            card: WriteOperationCardState(
                action: action, stage: .starting, totalItemCount: paths.count, currentSourcePath: paths.first),
            showsRefusal: true,
            beforeAdopting: { [weak self] operationId in
                self?.session.pendingTreeSelectionPath = nil
                if action == .trash { self?.offerDeleteWhenNoTrash(operationId) }
            },
            start: { [coordinator, session] in
                action == .trash
                    ? try await coordinator.trash(paths: paths, window: session)
                    : try await coordinator.deleteImmediately(paths: paths, window: session)
            })
    }

    /// Once the Trash ends in the tab it started from: what couldn't go because its disk has no Trash is offered for
    /// deleting immediately, instead of a failure that leaves no way to delete it.
    private func offerDeleteWhenNoTrash(_ operationId: String) {
        final class Once {
            var token: ExplorerWindowObservation?
        }
        let once = Once()
        let session = session
        let dialogs = dialogs
        let tab = tab
        once.token = session.observe { [once] event in
            guard case .ended(let end, let inTabOnScreen) = event, end.operationId == operationId else { return }
            once.token?.invalidate()
            once.token = nil
            let withoutTrash = LocalWriteRules.itemsWithoutTrash(end)
            guard !withoutTrash.isEmpty, inTabOnScreen else { return }
            Task { @MainActor in
                guard await dialogs.confirm(LocalWriteRules.deleteWithoutTrashQuestion(withoutTrash), tab?.window)
                else { return }
                let actions = WindowWriteActions(session: session, tab: tab, dialogs: dialogs)
                _ = await actions.remove(withoutTrash, .deleteImmediately)
            }
        }
    }

    // MARK: Empty Trash

    /// Finder's question, then Finder empties every Trash. Items on the
    /// clipboard from one are gone, and the clipboard lets go of them (a cut of any is cancelled); a Trash on screen
    /// is read again. A failure is told in a dialog.
    func emptyTrash() async -> CopyLikeOutcome {
        if refuseWhileBusy(.emptyTrash) { return .cancelled }
        guard await dialogs.confirm(LocalWriteRules.emptyTrashQuestion, window) else { return .cancelled }
        if refuseWhileBusy(.emptyTrash) { return .cancelled }
        let empty = emptyTrashRunner
        let outcome = await coordinator.emptyTrash { await empty() }
        guard outcome.ok else {
            let notice = LocalWriteRules.describeEmptyTrashFailure(outcome.error ?? "")
            dialogs.show(notice.title, notice.message, window)
            return .error(message: notice.message)
        }
        dropTrashedFromClipboard()
        if let host = session.host, Paths.isInsideTrash(host.currentPath, homePath: coordinator.homePath) {
            tab?.readAgain()
        }
        return .queued(operationId: "")
    }

    /// What empties the Trash, which `AppWriteOperations` gives. Without it nothing is erased.
    var emptyTrashRunner: @MainActor () async -> (ok: Bool, error: String?) = {
        (false, "Nothing here can empty the Trash.")
    }

    /// The clipboard lets go of items now in a Trash, each on its own, naming the cut ones in a notification.
    private func dropTrashedFromClipboard() {
        guard let clipboard = session.clipboard, let capturedAt = clipboard.contents.capturedAt else { return }
        let homePath = coordinator.homePath
        let before = clipboard.contents
        let trashed = before.sourcePaths.filter { Paths.isInsideTrash($0, homePath: homePath) }
        guard !trashed.isEmpty else { return }
        let rest = ClipboardRules.removeItems(before, trashed)
        clipboard.set(rest, follows: capturedAt, from: tab?.windowID)
        clipboard.followKept { kept in
            ClipboardRules.removeItems(kept, kept.sourcePaths.filter { Paths.isInsideTrash($0, homePath: homePath) })
        }
        tab?.clipboardChanged()
        CutItemsLeftNotice.show(from: before, to: rest, in: tab?.window)
    }

    // MARK: Starting a local operation

    /// Then the start request, then `adoptWriteOperation` and the "queued" card. The lock
    /// is taken before the request is sent, not when the coordinator answers: a second press that comes in between
    /// (a quick double ⌘⌫) then finds it taken. While another write runs, the busy notice is shown.
    private func startLocal(
        _ action: WriteOperationAction, card: WriteOperationCardState, showsRefusal: Bool,
        beforeAdopting: ((String) -> Void)? = nil, start: () async throws -> WriteOperationHandle
    ) async -> CopyLikeOutcome {
        if refuseWhileBusy(.operation(action)) { return .cancelled }
        tab?.onFolderUsed?()
        session.applyCard(card)
        do {
            let handle = try await session.early.whileStarting { try await start() }
            beforeAdopting?(handle.operationId)
            session.adoptWriteOperation(handle.operationId)
            if session.activeOperationId == handle.operationId, session.card?.stage == .starting {
                var queued = card
                queued.stage = .queued
                session.applyCard(queued)
            }
            return .queued(operationId: handle.operationId)
        } catch {
            session.applyCard(nil)
            let message = errorMessage(error)
            if message.contains(WriteServiceMessages.writeOperationBusy) {
                dialogs.showBusy(.operation(action), in: window)
                return .blocked(message: WriteDialogs.busyMessage)
            }
            if showsRefusal {
                dialogs.showRefusal(.operation(action), message: message, in: window)
            }
            return .error(message: message)
        }
    }

    // MARK: Undo and Redo

    /// Undo of the last file operation.
    @discardableResult
    func undo() async -> CopyLikeOutcome {
        await startUndo(.undo)
    }

    /// Redo of the last file operation undone.
    @discardableResult
    func redo() async -> CopyLikeOutcome {
        await startUndo(.redo)
    }

    /// `startUndo`: undoes (or redoes) the last file operation: asks first about what the coordinator found it can't
    /// simply do, then runs all of it as any operation runs, or none of it. Nothing to undo does nothing; an Undo
    /// that meets an operation that can't be undone undoes nothing and says so in a toast.
    func startUndo(_ direction: UndoDirection) async -> CopyLikeOutcome {
        let action: WriteOperationAction = direction == .undo ? .undo : .redo
        if refuseWhileBusy(.operation(action)) { return .cancelled }
        // The look at what it would ask reads the disks, which takes a while on a slow one: once it has, the card
        // says so, and Stop on it ends the look. The card comes down before anything is asked.
        let signal = StopSignal()
        session.reviewStop = signal
        let lookCard = UndoLookCard()
        let showsCard = Task { @MainActor [session, undoLookCardAfter] in
            if undoLookCardAfter > .zero { try? await Task.sleep(for: undoLookCardAfter) }
            guard !Task.isCancelled, session.card == nil else { return }
            lookCard.isUp = true
            session.applyCard(WriteOperationCardState(action: action, stage: .analyzing))
        }
        func lookEnded() {
            showsCard.cancel()
            if session.reviewStop === signal { session.reviewStop = nil }
            if lookCard.isUp { session.applyCard(nil) }
        }
        let prepared: UndoPrepared
        do {
            prepared = try await coordinator.prepareUndo(direction, stop: signal)
            lookEnded()
        } catch {
            lookEnded()
            let message = errorMessage(error)
            dialogs.showRefusal(.operation(action), message: message, in: window)
            return .error(message: message)
        }
        guard let ticket = prepared.ticket else {
            if prepared.refusal == .busy {
                dialogs.showBusy(.operation(action), in: window)
                return .blocked(message: WriteDialogs.busyMessage)
            }
            // Undo met an operation that can't be undone: nothing is undone, and it is said, once. The next Undo
            // goes on to the operation before it.
            if let met = prepared.cantUndo {
                dialogs.toast(UndoHistoryRows.cantUndoTitle(met), UndoHistoryRows.cantUndoReason(met), window)
            }
            return .cancelled
        }
        // Each question is all or nothing: Cancel (or Escape) leaves everything as it is.
        if !prepared.nameTaken.isEmpty,
            await !dialogs.confirm(
                Self.undoQuestion(.nameTaken(names: prepared.nameTaken), direction, prepared.action), window)
        {
            coordinator.forgetUndo(ticket: ticket)
            return .cancelled
        }
        if !prepared.changed.isEmpty,
            await !dialogs.confirm(
                Self.undoQuestion(.changed(items: prepared.changed), direction, prepared.action), window)
        {
            coordinator.forgetUndo(ticket: ticket)
            return .cancelled
        }
        if refuseWhileBusy(.operation(action)) {
            coordinator.forgetUndo(ticket: ticket)
            return .cancelled
        }
        let card = WriteOperationCardState(action: action, stage: .starting)
        session.applyCard(card)
        session.runningUndoLabel = prepared.label
        do {
            let handle = try await session.early.whileStarting {
                try await coordinator.startUndo(ticket: ticket, window: session)
            }
            session.adoptWriteOperation(handle.operationId)
            if session.activeOperationId == handle.operationId, session.card?.stage == .starting {
                var queued = card
                queued.stage = .queued
                session.applyCard(queued)
            }
            return .queued(operationId: handle.operationId)
        } catch {
            session.applyCard(nil)
            session.runningUndoLabel = nil
            return refused(.operation(action), error)
        }
    }

    /// Whether the card of an Undo still being looked at is up (`startUndo`).
    @MainActor
    private final class UndoLookCard {
        var isUp = false
    }

    /// The undo question in the words of what it undoes, as the alert asks it: going ahead
    /// is the default only when it keeps both names. Up to 5 of the names are listed under it.
    static func undoQuestion(_ question: UndoQuestion, _ direction: UndoDirection, _ action: WriteOperationAction?)
        -> WriteQuestion
    {
        let text = UndoQuestionText.of(question, direction: direction, action: action)
        return WriteQuestion(
            title: text.title, message: text.message, confirmLabel: text.confirmLabel, destructive: false,
            cancelIsDefault: !text.confirmIsDefault, list: question.listedNames)
    }

    /// A picture renamed with the sidecars folded into it, as one rename of several items, so one Undo puts them all
    /// back. Each sidecar takes the picture's new name in its own form (`SidecarNames.renamed`); one another picture
    /// shares (`copying`) stays as it is, and a copy of it takes that name instead, so each keeps one. A name taken by
    /// another item, the picture's or a sidecar's, refuses the whole rename as a rename of one item refuses it, and
    /// nothing is renamed.
    private func rename(
        _ path: String, to name: String, with sidecars: [DirectoryEntry], copying shared: [DirectoryEntry]
    ) async -> CopyLikeOutcome {
        let folder = NodePath.dirname(path)
        let oldName = NodePath.basename(path)
        let caseSensitive = tab?.content.sidecars.caseSensitive ?? false
        func newName(_ sidecar: DirectoryEntry) -> String {
            SidecarNames.renamed(sidecar.name, picture: oldName, to: name, caseSensitive: caseSensitive)
        }
        let items =
            [BatchRenameRequest.Item(sourcePath: path, destinationName: name, isFolder: false)]
            + sidecars.map {
                BatchRenameRequest.Item(sourcePath: $0.path, destinationName: newName($0), isFolder: false)
            }
        // A new name that leaves a shared sidecar its own (only the picture's extension changed, or only its case on a
        // disk that ignores case, where the sidecar still matches the picture) makes no copy.
        let copies = shared.compactMap { sidecar -> BatchRenameRequest.Copy? in
            let copyName = newName(sidecar)
            guard !copyName.utf8.elementsEqual(sidecar.name.utf8),
                caseSensitive || !NameKeys.namesMatchIgnoringCase(copyName, sidecar.name)
            else { return nil }
            return BatchRenameRequest.Copy(sourcePath: sidecar.path, destinationName: copyName, picturePaths: [path])
        }
        // A name taken by another item refuses it before anything is renamed: whatever is there, a link that leads
        // nowhere too, unless it is the item itself under a name that differs only in case or accents, as the disk
        // finds it.
        let wanted =
            items.map { (current: NodePath.basename($0.sourcePath), name: $0.destinationName) }
            + copies.map { (current: "", name: $0.destinationName) }
        for (current, wantedName) in wanted
        where Self.nameIsTaken(wantedName, in: folder, byOtherThan: current) {
            return .error(message: "An item named \u{201C}\(wantedName)\u{201D} already exists.")
        }
        let request = BatchRenameRequest(items: items, onConflict: .block, copies: copies)
        return await startLocal(
            .batchRename,
            card: WriteOperationCardState(
                action: .batchRename, stage: .starting, targetPath: path, totalItemCount: items.count + copies.count,
                currentSourcePath: path),
            showsRefusal: false
        ) { [coordinator, session] in
            try await coordinator.batchRename(request, window: session)
        }
    }

    // MARK: Batch rename

    /// Renames the items the Rename sheet settled. Like every write, it waits for no other: one
    /// that is running is said, and the sheet stays closed. A picture's sidecars folded into it take its new name.
    func batchRename(_ request: BatchRenameRequest) async -> CopyLikeOutcome {
        let request = withSidecars(request)
        let first = request.items.first?.sourcePath
        if refuseWhileBusy(.operation(.batchRename)) { return .cancelled }
        return await startLocal(
            .batchRename,
            card: WriteOperationCardState(
                action: .batchRename, stage: .starting, targetPath: first,
                totalItemCount: request.items.count + request.copies.count, currentSourcePath: first),
            showsRefusal: true
        ) { [coordinator, session] in
            try await coordinator.batchRename(request, window: session)
        }
    }

    // MARK: Convert Images

    /// Converts the pictures the Convert Images sheet was opened for, each beside its original.
    /// `destination`: the folder the new images go into; nil beside their originals.
    func convertImages(_ paths: [String], options: ImageConversionOptions, destination: String? = nil) async
        -> CopyLikeOutcome
    {
        let first = paths.first
        if refuseWhileBusy(.operation(.convertImages)) { return .cancelled }
        let folders = destination.map { Set([$0]) } ?? Set(paths.map(NodePath.dirname))
        return await startLocal(
            .convertImages,
            card: WriteOperationCardState(
                action: .convertImages, stage: .starting, targetPath: folders.count == 1 ? folders.first : nil,
                totalItemCount: paths.count, currentSourcePath: first),
            showsRefusal: true
        ) { [coordinator, session] in
            try await coordinator.convertImages(
                paths: paths, options: options, destination: destination, window: session)
        }
    }

    // MARK: Make Alias

    /// Make Alias: an alias of each item beside it, selected once made.
    func makeAliases(_ paths: [String]) async -> CopyLikeOutcome {
        guard let first = paths.first else { return .cancelled }
        if refuseWhileBusy(.operation(.makeAlias)) { return .cancelled }
        let folders = Set(paths.map(NodePath.dirname))
        return await startLocal(
            .makeAlias,
            card: WriteOperationCardState(
                action: .makeAlias, stage: .starting, targetPath: folders.count == 1 ? folders.first : nil,
                totalItemCount: paths.count, currentSourcePath: first),
            showsRefusal: true,
            beforeAdopting: { [weak self] _ in self?.session.pendingTreeSelectionPath = nil },
            start: { [coordinator, session] in try await coordinator.makeAliases(paths: paths, window: session) })
    }

    // MARK: Sidecars

    /// A copy or move of `sources` (those of `cutSources` moved, in a copy that moves some) with the sidecars folded
    /// into its pictures (`carried`), of which `movedWhole` go with the pictures moved, every picture of theirs among
    /// them. Every other sidecar is copied: by a copy, and by a move where a picture that stays shares it (a JPEG moved
    /// away from the RAW it shares `IMG_0138.xmp` with), which then copies that sidecar and moves the rest. In a move,
    /// a sidecar copied that way is left out where it is already in `destination`: its picture, there too, isn't
    /// moved.
    static func withCarriedSidecars(
        mode: FTOperations.CopyPasteMode, sources: [String], cutSources: [String]?, carried: [String],
        movedWhole: Set<DiskPath>, destination: String
    ) -> (mode: FTOperations.CopyPasteMode, sources: [String], cutSources: [String]?) {
        guard !carried.isEmpty else { return (mode, sources, cutSources) }
        let moved = carried.filter { movedWhole.contains(DiskPath($0)) }
        let moving = mode == .cut || !(cutSources ?? []).isEmpty
        guard moving else { return (mode, sources + carried, cutSources) }
        let parted = carried.filter { !movedWhole.contains(DiskPath($0)) }
        if mode == .cut && parted.isEmpty { return (mode, sources + carried, cutSources) }
        // In a move, a copy into its own folder would be a second one beside it.
        let here = DiskPath(NodePath.resolve(destination))
        let copied = mode == .cut ? parted.filter { DiskPath(NodePath.dirname($0)) != here } : parted
        let cut = (mode == .cut ? sources : (cutSources ?? [])) + moved
        return (.copy, sources + moved + copied, cut)
    }

    /// `paths` and the sidecars their pictures carry, where the pane that shows them folds sidecars into pictures
    /// (`MainWindowController.sidecarsCarried`), each once, after them. Every write
    /// that moves, copies, renames or removes items takes its paths through here, so none leaves a picture's sidecars
    /// behind; a sidecar given on its own is acted on alone.
    private func withSidecars(_ paths: [String], onlyWhenAllGo: Bool = false) -> [String] {
        let carried = tab?.sidecarsCarried(with: paths, onlyWhenAllGo: onlyWhenAllGo) ?? []
        return paths + carried.map(\.path)
    }

    /// The Rename sheet's items, and after them the sidecars of the pictures among them, each taking its picture's new
    /// name in its own form. A sidecar pictures share goes with them when they all take one name for it; where one of
    /// them keeps its name, or they give it several, each takes one: a copy for each new name, and the sidecar itself
    /// to the last picture's when none keeps it (`SidecarParting`). A sidecar the request names already, renamed or
    /// copied (the sheet's own request lists them), is left as it says.
    private func withSidecars(_ request: BatchRenameRequest) -> BatchRenameRequest {
        guard let tab else { return request }
        let caseSensitive = tab.content.sidecars.caseSensitive
        var next = request
        let handled = Set((request.items.map(\.sourcePath) + request.copies.map(\.sourcePath)).map(DiskPath.init))
        let pictures = request.items.filter { !$0.isFolder }
        var renamedTo: [DiskPath: (place: Int, name: String)] = [:]
        for (place, item) in pictures.enumerated() {
            renamedTo[DiskPath(item.sourcePath)] = (place, item.destinationName)
        }
        for (sidecar, owners) in tab.sidecarsWithPictures(of: pictures.map(\.sourcePath))
        where !handled.contains(DiskPath(sidecar.path)) {
            let renamed = owners.compactMap { owner in renamedTo[owner].map { (owner: owner, $0.place, $0.name) } }
                .sorted { $0.1 < $1.1 }
            let parting = SidecarParting.of(
                current: sidecar.name,
                newNames: renamed.map {
                    SidecarNames.renamed(
                        sidecar.name, picture: NodePath.basename($0.owner.string), to: $0.2,
                        caseSensitive: caseSensitive)
                },
                kept: renamed.count < owners.count, caseSensitive: caseSensitive)
            // Each copy for the pictures whose new name it takes: kept only once one of them is renamed.
            next.copies += parting.copiedTo.map { copyName in
                let pictures = renamed.filter { owner in
                    SidecarNames.renamed(
                        sidecar.name, picture: NodePath.basename(owner.owner.string), to: owner.2,
                        caseSensitive: caseSensitive
                    ).utf8.elementsEqual(copyName.utf8)
                }
                return BatchRenameRequest.Copy(
                    sourcePath: sidecar.path, destinationName: copyName, picturePaths: pictures.map(\.owner.string))
            }
            if let name = parting.renamedTo {
                next.items.append(
                    BatchRenameRequest.Item(sourcePath: sidecar.path, destinationName: name, isFolder: false))
            }
        }
        return next
    }

    // MARK: Helpers

    /// A start the coordinator refused: busy says so as every write does, anything else names its reason.
    private func refused(_ action: WriteStartAction, _ error: any Error) -> CopyLikeOutcome {
        let outcome = refusal(error)
        switch outcome {
        case .blocked: dialogs.showBusy(action, in: window)
        case .error(let message): dialogs.showRefusal(action, message: message, in: window)
        default: break
        }
        return outcome
    }

    /// What a refused start comes to, for a caller that tells of it itself.
    private func refusal(_ error: any Error) -> CopyLikeOutcome {
        let message = errorMessage(error)
        if message.contains(WriteServiceMessages.writeOperationBusy) {
            return .blocked(message: WriteDialogs.busyMessage)
        }
        return .error(message: message)
    }

    static func hasConflicts(_ report: CopyPasteAnalysisReport) -> Bool {
        report.summary.fileConflictCount > 0 || report.summary.directoryConflictCount > 0
            || report.summary.mismatchConflictCount > 0
    }

    static func preparationFailure(_ action: WriteOperationAction) -> String {
        let verb =
            switch action {
            case .moveTo: "move"
            case .duplicate: "duplicate"
            case .copyTo: "copy"
            default: "paste"
            }
        return "File Trail couldn\u{2019}t check the items to \(verb). Nothing was changed."
    }
}

extension ISO8601DateFormatter {
    /// A date as the clipboard records when items were put on it: UTC, with milliseconds ("2026-11-11T14:46:00.000Z").
    fileprivate static var withFractionalSeconds: ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }
}
