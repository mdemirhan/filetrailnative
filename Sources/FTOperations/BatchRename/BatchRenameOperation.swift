import FTFoundation
import Foundation

/// What runs a batch rename on the disk (tests make it fail as nothing else can).
typealias BatchRenameRunner =
    @Sendable (
        _ request: BatchRenameRequest, _ fileSystem: LocalBatchRenameFileSystem, _ signal: StopSignal,
        _ journal: (any WriteJournal)?, _ onItemStart: @escaping @Sendable (String, String, Int) -> Void
    ) throws -> BatchRenameRun

extension WriteCoordinator {
    /// The batch rename, as the coordinator runs it.
    static let runBatchRename: BatchRenameRunner = { request, fileSystem, signal, journal, onItemStart in
        BatchRenameExecution.run(
            request, fileSystem: fileSystem, signal: signal, onItemStart: onItemStart, journal: journal)
    }

    /// Renames several items at once, each in its own folder. What the request asks is checked while the write slot
    /// is held for it, so nothing starts meanwhile; a refusal throws with the sentence to show.
    @discardableResult
    public func batchRename(_ payload: BatchRenameRequest, window: any WriteOperationWindow) async throws
        -> WriteOperationHandle
    {
        return try await prepareWithReservedSlot {
            try await self.prepareBatchRename(payload)
        } then: { request, reservation in
            let fileSystem = LocalBatchRenameFileSystem(self.fileSystem)
            return try queueLocalWriteOperation(action: .batchRename, window: window, reservation: reservation) {
                [weak self] operation in
                await self?.executeBatchRename(request, operation, fileSystem)
            }
        }
    }

    /// What the request asks is checked before the write slot is taken: nothing
    /// protected, no item twice, every item on one disk. An item asked to keep its own name is left out.
    func prepareBatchRename(_ payload: BatchRenameRequest) async throws -> BatchRenameRequest {
        var request = payload
        request.items =
            payload.items
            .map { item in
                var item = item
                item.sourcePath = NodePath.resolve(item.sourcePath)
                return item
            }
            .filter { !sameText(NodePath.basename($0.sourcePath), InlineRenameRules.trimmedName($0.destinationName)) }
        if request.items.isEmpty {
            throw WriteCoordinatorError("Nothing would be renamed.")
        }
        var sources = Set<NameKeys.Exact>()
        for item in request.items where !sources.insert(NameKeys.Exact(item.sourcePath)).inserted {
            throw WriteCoordinatorError("\u{201C}\(NodePath.basename(item.sourcePath))\u{201D} is in the list twice.")
        }
        // A copy is made beside its file: one under the file's own name would be nothing.
        request.copies = try payload.copies.compactMap { copy in
            let source = NodePath.resolve(copy.sourcePath)
            let name = InlineRenameRules.trimmedName(copy.destinationName)
            guard !sameText(NodePath.basename(source), name) else { return nil }
            if let refusal = ItemNames.error(for: name) { throw WriteCoordinatorError(refusal) }
            return BatchRenameRequest.Copy(
                sourcePath: source, destinationName: name, picturePaths: copy.picturePaths.map(NodePath.resolve))
        }
        let sourcePaths = request.items.map(\.sourcePath)
        let copied = request.copies.map(\.sourcePath)
        try WriteGuards.assertNotProtectedPath(sourcePaths + copied, homePath: homePath)
        try await assertNotSystemLocation(sourcePaths, verb: "renamed")
        try await assertOnOneDisk(sourcePaths)
        return request
    }

    /// A rename of several items is of one disk: refused, before anything is moved aside or written down, when the
    /// items are on more than one. The rename's journal entry keeps one disk, and after a crash that is what tells an
    /// item whose disk is away from one that is done with.
    ///
    /// An item's disk is the one its folder is on, a link to the folder followed: that is where its name is, also
    /// for an item that is itself a link or where another disk is mounted. A folder that can't be read says
    /// nothing: its items fail on their own, as in any rename.
    func assertOnOneDisk(_ sourcePaths: [String]) async throws {
        let fileSystem = fileSystem
        try await LocalOperations.onDisk {
            var folders = Set<NameKeys.Exact>()
            var disks = Set<Int64>()
            for path in sourcePaths {
                let folder = NodePath.dirname(path)
                guard folders.insert(NameKeys.Exact(folder)).inserted, let disk = (try? fileSystem.stat(folder))?.dev
                else { continue }
                disks.insert(disk)
                if disks.count > 1 {
                    throw WriteCoordinatorError(BatchRenameExecution.severalDisksRefusal)
                }
            }
        }
    }

    func executeBatchRename(
        _ request: BatchRenameRequest, _ operation: LocalWriteOperation, _ fileSystem: LocalBatchRenameFileSystem
    ) async {
        let startedAt = Date()
        let totalItemCount = request.items.count + request.copies.count
        let operationId = operation.operationId
        let action = operation.action
        let signal = operation.signal
        let journal = options.writeJournal
        let runner = batchRenameRunner
        let onItemStart: @Sendable (String, String, Int) -> Void = {
            [weak self] sourcePath, destinationPath, completed in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.emitLocalWriteOperationEvent(
                        WriteOperationEvent(
                            operationId: operationId, action: action, status: .running,
                            completedItemCount: completed, totalItemCount: totalItemCount,
                            currentSourcePath: sourcePath, currentDestinationPath: destinationPath))
                }
            }
        }
        // The copies first, while every file is still under the name they are made from.
        let copies = request.copies.map {
            (source: $0.sourcePath, destination: NodePath.join(NodePath.dirname($0.sourcePath), $0.destinationName))
        }
        let disk = fileSystem.disk
        let copiesMade =
            copies.isEmpty
            ? [] : await LocalOperations.onDisk { LocalOperations.copyFiles(copies, disk, signal: signal) }
        var run: BatchRenameRun
        do {
            run = try await LocalOperations.onDisk {
                try runner(request, fileSystem, signal, journal, onItemStart)
            }
        } catch {
            // Nothing expected gets here: every item's failure is in its result. Should something else go wrong, the
            // window still hears the end, so it isn't left waiting.
            run = BatchRenameRun(
                items: request.items.map {
                    WriteOperationItem(
                        sourcePath: NodePath.resolve($0.sourcePath), destinationPath: nil, status: .failed,
                        error: "The rename stopped unexpectedly: \(errorMessage(error))")
                },
                completedItemCount: 0, cancelled: false)
        }
        // A copy whose pictures were none of them renamed (a rename that failed, the batch stopped) is taken away
        // again: it would be a copy under a name no picture has.
        let renamed = Set(
            run.items.filter { $0.status == .completed }.compactMap { $0.sourcePath.map(NameKeys.Exact.init) })
        let pictures = request.copies.map(\.picturePaths)
        let made = await LocalOperations.onDisk {
            zip(copiesMade, pictures).map { copy, pictures in
                LocalOperations.keptCopy(copy, for: pictures, done: renamed, .rename, disk)
            }
        }
        let copiedCount = made.filter { $0.item.status == .completed }.count
        let allItems = run.items + made.map(\.item)
        let completedItemCount = run.completedItemCount + copiedCount
        let failedItemCount = allItems.filter { $0.status == .failed }.count
        let status = LocalWriteResults.terminalStatus(
            cancelled: run.cancelled, completedItemCount: completedItemCount, failedItemCount: failedItemCount)
        // One folder when all the items are in it, for the window to look at.
        var seen = Set<NameKeys.Exact>()
        let folders = request.items.map { NodePath.dirname(NodePath.resolve($0.sourcePath)) }
            .filter { seen.insert(NameKeys.Exact($0)).inserted }
        let error: String? =
            run.cancelled
            ? LocalWriteResults.stoppedMessage(run.completedItemCount, "renamed")
            : failedItemCount > 0 ? (allItems.first { $0.status == .failed }?.error ?? "Rename failed.") : nil
        let result = LocalWriteResults.result(
            operationId: operationId, action: action, targetPath: folders.count == 1 ? folders[0] : nil,
            startedAt: startedAt, finishedAt: Date(), totalItemCount: totalItemCount,
            completedItemCount: completedItemCount, items: allItems, status: status, error: error)
        let items = run.items
        let renamedItems = await LocalOperations.onDisk { BatchRenameExecution.movedItemsOf(fileSystem, items) }
        // One step of Undo: the copies go to the Trash and the items take their old names back. A copy on a disk
        // without a Trash couldn't be taken back, so then none of it can be undone, as for New Folder.
        let steps = made.compactMap(\.step) + (renamedItems.isEmpty ? [] : [UndoStep.batchRenamed(items: renamedItems)])
        let copiesWithoutTrash = made.contains {
            guard $0.step != nil, let path = $0.item.destinationPath else { return false }
            return !canBeTrashed(in: NodePath.dirname(path))
        }
        let undoLog: UndoLog? =
            steps.isEmpty
            ? nil : copiesWithoutTrash ? .notUndoable(reason: .noTrash) : .undoable(units: [UndoUnit(steps: steps)])
        operation.emit(
            operation.progress(
                status, completedItemCount: completedItemCount, totalItemCount: totalItemCount, result: result),
            undoLog: undoLog)
    }
}
