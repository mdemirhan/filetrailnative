import AppKit
import FTFileSystem
import FTFoundation
import FTOperations

extension MainWindowController {
    /// How the items' checks are made for a home folder: on the disk, off the main thread. A test gives its own.
    static var batchRenameInspector: @MainActor (_ homePath: String) -> BatchRenameSheetModel.Inspector = { home in
        let deps = BatchRenameInspectDeps.native(homePath: home)
        return { request in await BatchRenameInspect.inspect(request, deps) }
    }

    /// Starts a rename the sheet settled through the file operations; a test records the request instead.
    static var runBatchRename: @MainActor (WindowWriteActions, BatchRenameRequest) async -> Void = { actions, request in
        _ = await actions.batchRename(request)
    }

    /// Which items of the last rename of several were folders, by explorer window and by the path asked for: the sheet
    /// opens again on the items that weren't renamed, each numbered as it was.
    private static var batchRenameFolders: [Int: [DiskPath: Bool]] = [:]

    /// An explorer window closed: what its last rename of several asked for goes with it.
    static func forgetBatchRenameFolders(windowID: Int) {
        batchRenameFolders[windowID] = nil
    }

    #if DEBUG
        /// The explorer windows the folders of a rename of several are kept for (tests).
        static var batchRenameFolderWindowIDs: Set<Int> { Set(batchRenameFolders.keys) }
    #endif

    /// The Rename sheet for several items, while it is up.
    var batchRenameSheet: BatchRenameSheetView? {
        dialogs.lazy.compactMap { $0.panel as? BatchRenameSheetView }.first
    }

    /// Whether the Rename sheet is up: the panes take no keyboard and the list's shortcuts wait.
    var isBatchRenameOpen: Bool { batchRenameSheet != nil }

    /// Rename, F2 and Return on several items open the sheet.
    func installBatchRename() {
        openBatchRename = { [weak self] entries in self?.openBatchRename(for: entries) }
    }

    private var batchRenameWindowKey: Int { group?.windowID ?? windowID }

    /// The items in the order the list (or the search results) shows them, which numbers them. A
    /// folder, or a link to one, is renamed whole; a package keeps its extension.
    func openBatchRename(for entries: [DirectoryEntry]) {
        openBatchRenameSheet(Self.batchRenameTargets(for: entries, listed: content.entries))
    }

    /// The sheet's items for `entries`: those of `listed` at their paths, in the order the list shows them. An item
    /// beside one of them whose path differs only in how an accent is stored is another item, and stays out.
    static func batchRenameTargets(for entries: [DirectoryEntry], listed: [DirectoryEntry]) -> [BatchRenameTarget] {
        let wanted = Set(entries.map { DiskPath($0.path) })
        return listed.filter { wanted.contains(DiskPath($0.path)) }.map {
            BatchRenameTarget(path: $0.path, name: $0.name, isFolder: $0.isDirectoryLike)
        }
    }

    /// `openBatchRenameSheet`, every way in: the menus close; a write running here or in another window is said
    /// instead; no items, no sheet. The keyboard leaves where it was and the tree's type-ahead is cleared. The last
    /// settings and the presets are read as it opens, and the items are checked.
    func openBatchRenameSheet(_ targets: [BatchRenameTarget]) {
        let targets = withSidecars(targets)
        AppMenuPresenter.shared.close()
        let actions = writeActions
        if let actions, actions.refuseWhileBusy(.operation(.batchRename)) { return }
        guard !targets.isEmpty, let window, batchRenameSheet == nil else { return }
        sidebarController.model.clearTypeahead()
        let home = actions?.session.coordinator.homePath ?? DiskPath.home.string
        let model = BatchRenameSheetModel(
            inspector: Self.batchRenameInspector(home),
            readSaved: { [weak self] in
                let preferences = self?.preferences ?? AppPreferences.defaults()
                return .init(settings: preferences.batchRenameSettings, presets: preferences.batchRenamePresets)
            },
            save: { [weak self] saving in
                self?.updatePreferences {
                    switch saving {
                    case .settings(let settings): $0.batchRenameSettings = settings
                    case .presets(let presets): $0.batchRenamePresets = presets
                    }
                }
            },
            log: { NSLog("filetrail.batchRename: %@", $0) })
        model.open(targets)
        let sheet = BatchRenameSheetView(model: model)
        let scrim = DialogScrim(panel: sheet, placement: .sheet)
        scrim.setAccessibilityIdentifier("batchRename.scrim")
        sheet.onCancel = { [weak model, weak scrim] in
            model?.close()
            scrim?.dismiss()
        }
        sheet.onRename = { [weak self, weak model, weak scrim] request in
            // The sheet closes (its settings kept), then the rename starts.
            model?.close()
            scrim?.dismiss()
            self?.startBatchRename(request)
        }
        scrim.present(in: window)
        sheet.takeKeyboard()
    }

    /// The sheet's items with the sidecars the Previews view folds into its pictures under them
    /// (`sidecarsWithPictures`), each taking its picture's new name, as the rename will carry them. A sidecar pictures
    /// share is listed under each of them in the sheet, with the others there and those outside it; the sheet shows it
    /// once where they take it along together, and under each where they part on it (`BatchRenameSheetModel`). A
    /// sidecar given as an item of its own (a Try Again of a rename that carried it) is listed under its picture
    /// instead.
    func withSidecars(_ targets: [BatchRenameTarget]) -> [BatchRenameTarget] {
        let pictures = targets.filter { !$0.isFolder }.map(\.path)
        let found = sidecarsWithPictures(of: pictures)
        guard !found.isEmpty else { return targets }
        let inSheet = Set(pictures.map(DiskPath.init))
        var ofPicture: [DiskPath: [BatchRenameTarget.Sidecar]] = [:]
        for (sidecar, owners) in found {
            let here = owners.filter { inSheet.contains($0) }
            let outside = owners.filter { !inSheet.contains($0) }.map(\.string)
            for owner in here {
                ofPicture[owner, default: []].append(
                    BatchRenameTarget.Sidecar(
                        path: sidecar.path, name: sidecar.name,
                        sharedWith: here.filter { $0 != owner }.map(\.string), keptBy: outside))
            }
        }
        let listed = Set(found.map { DiskPath($0.sidecar.path) })
        return targets.compactMap { target in
            guard !listed.contains(DiskPath(target.path)) else { return nil }
            var target = target
            if !target.isFolder { target.sidecars = ofPicture[DiskPath(target.path)] ?? [] }
            return target
        }
    }

    /// `startBatchRename`: renames the items the sheet settled. A write started meanwhile is said, and the sheet stays
    /// closed; a start that fails says why under "Couldn’t Rename". Which items were folders is kept for Try Again.
    func startBatchRename(_ request: BatchRenameRequest) {
        guard let actions = writeActions else { return }
        if actions.refuseWhileBusy(.operation(.batchRename)) { return }
        Self.batchRenameFolders[batchRenameWindowKey] = Dictionary(
            request.items.map { (DiskPath($0.sourcePath), $0.isFolder) }, uniquingKeysWith: { _, last in last })
        let run = Self.runBatchRename
        Task { await run(actions, request) }
    }

    /// Try Again after a rename of several left items not renamed (the result sheet calls it once it is dismissed): the
    /// sheet opens again on those items, where each is now (`destinationPath ?? sourcePath`), taken from the result and
    /// not from the list, as one may be hidden or not listed. Each is a folder as it was when it was asked for.
    func reopenBatchRename(after event: WriteOperationEvent) {
        guard event.action == .batchRename, let result = event.result else { return }
        openBatchRenameSheet(Self.retryTargets(result, folders: Self.batchRenameFolders[batchRenameWindowKey] ?? [:]))
    }

    /// The targets of a Try Again: the items not completed, under their names now, but a copy not made. `folders` says
    /// which were folders, by the paths asked for.
    static func retryTargets(_ result: WriteOperationResult, folders: [DiskPath: Bool]) -> [BatchRenameTarget] {
        result.items.compactMap { item in
            // A copy of a sidecar that wasn't made: its sidecar is where it was, with its pictures.
            guard item.status != .completed, item.mode != .copy, let path = item.destinationPath ?? item.sourcePath,
                !path.isEmpty
            else {
                return nil
            }
            let isFolder = folders[DiskPath(item.sourcePath ?? path)] ?? false
            return BatchRenameTarget(path: path, name: NodePath.basename(path), isFolder: isFolder)
        }
    }
}
