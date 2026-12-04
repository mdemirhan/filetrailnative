// A file shown in a pane: in place of its folder (Open in Viewer), or in the other pane, following the list's
// selection (Open in Other Pane on a file)
import AppKit
import FTFileSystem
import FTFoundation

extension MainWindowController {
    /// The pane showing a file beside the other one, following its selection or not.
    var viewerPane: BrowserPane? {
        panes.first { $0.viewer.map { $0.mode != .inPlace } ?? false }
    }

    /// The pane whose selection the viewer beside it follows.
    private var followedPane: BrowserPane? {
        guard let viewerPane else { return nil }
        return panes.first { $0 !== viewerPane }
    }

    /// The item the selection leads with in `pane`.
    private func leadPath(of pane: BrowserPane) -> String? {
        let selection = pane.content.selection
        return selection.leadPath ?? selection.paths.first
    }

    /// The one file selected in the active pane, when it is one a viewer shows.
    var selectedViewableFile: String? {
        let pane = activePane
        guard pane.viewer == nil else { return nil }
        return selectedFile(of: pane)
    }

    // MARK: Open in Viewer

    /// File ▸ Open in Viewer (Space): the selected file in place of the active pane's folder, a step of its own in the
    /// pane's Back and Forward. Back, Esc and ⌘W return to the folder with the file selected.
    /// Several items selected show as a set the viewer steps through (`viewSelection`). False when nothing could be
    /// shown: no file selected, or a viewer there already.
    @discardableResult
    func viewFile() -> Bool {
        let pane = activePane
        if pane.viewer == nil, pane.content.selection.paths.count > 1 { return viewSelection(in: pane, start: nil) }
        guard let path = selectedViewableFile else { return false }
        pane.navigationHistory.record(path, mode: .push)
        openViewer(in: pane, mode: .inPlace, path: path, focus: true)
        paneChanged(.history, in: pane)
        return true
    }

    /// Open in Viewer from a file's right-click menu: that file, selected first.
    func openInViewer(_ path: String) {
        activePane.content.select(paths: [path])
        viewFile()
    }

    /// Next File and Previous File, from the viewer's bar, its menu or its keys: the file in place steps to the
    /// folder's next or previous file as the list shows them, which the list selects under it, so Back lands on it.
    /// A filter, typed or pinned, narrows the files stepped through and stays. At the last file Next stops there, and
    /// at the first Previous does, as the list's arrows stop at its ends (the owner, 2026-11-30): the key beeps.
    /// False when it didn't step; `beeps` false for a step tried quietly, with another to try. `toEnd`: First File
    /// (`step` -1) or Last File (1), the folder's first or last file.
    @discardableResult
    func stepFile(by step: Int, toEnd: Bool = false, beeps: Bool = true) -> Bool {
        guard let pane = panes.first(where: { $0.viewer?.mode == .inPlace && $0.viewer === commandViewer }),
            let viewer = pane.viewer
        else { return false }
        // Survey shows its own pictures: the file under it doesn't step, out of sight.
        guard !viewer.isSurveying else {
            if beeps { NSSound.beep() }
            return false
        }
        // Nowhere to go (an end of the files, the only file, or the file shown is gone from its folder): the key
        // beeps, as a key that can't act does.
        guard let target = stepTarget(by: step, toEnd: toEnd, in: pane) else {
            if beeps { NSSound.beep() }
            return false
        }
        if target.isCandidate {
            showCandidate(target.path, in: viewer, of: pane, forward: step > 0)
        } else {
            showInPlace(target.path, in: viewer, of: pane, forward: step > 0)
        }
        return true
    }

    /// Whether Next File (`step` 1) or Previous File (-1) would step now, as `stepFile` would: for the command palette,
    /// which dims it where it wouldn't.
    func canStepFile(by step: Int, toEnd: Bool = false) -> Bool {
        guard let pane = panes.first(where: { $0.viewer?.mode == .inPlace && $0.viewer === commandViewer }),
            pane.viewer?.isSurveying != true
        else { return false }
        return stepTarget(by: step, toEnd: toEnd, in: pane) != nil
    }

    /// Where a step of `step` goes from the file `pane` shows in place: the folder's next or previous file, or in
    /// Compare the candidate's next or previous picture, past the select, which stays. Nil where there is none.
    /// `toEnd`: the first (`step` -1) or last (1) file instead, or in Compare picture; nil when it is shown already.
    private func stepTarget(by step: Int, toEnd: Bool = false, in pane: BrowserPane) -> (
        path: String, isCandidate: Bool
    )? {
        guard let viewer = pane.viewer, let path = viewer.path else { return nil }
        let folder = folderFiles(of: pane)
        if let candidate = viewer.comparePath {
            let pictures = folder.pictures
            guard let index = folder.place(of: candidate, amongPictures: true) else { return nil }
            var target = toEnd ? (step > 0 ? pictures.count - 1 : 0) : index + step
            // The select stays, so the step goes past it: inward from an end.
            if pictures.indices.contains(target), samePath(pictures[target], path) {
                target += toEnd ? -step.signum() : step.signum()
            }
            guard pictures.indices.contains(target), !samePath(pictures[target], candidate) else { return nil }
            return (pictures[target], true)
        }
        let files = folder.files
        guard let index = folder.place(of: path) else { return nil }
        let target = toEnd ? (step > 0 ? files.count - 1 : 0) : index + step
        guard files.indices.contains(target), target != index else { return nil }
        return (files[target], false)
    }

    /// The file in place shows `next`, of its folder, which the list selects under it so Back lands on it, after
    /// asking about edits: at once without any, so a step begins its picture in the same turn as the key.
    func showInPlace(_ next: String, in viewer: TextViewerController, of pane: BrowserPane, forward: Bool) {
        func step() {
            pane.navigationHistory.record(next, mode: .replace)
            // The file first, whose picture is begun now; then the list under it, the files ahead and the bars.
            viewer.show(next, focus: true)
            // Stepping through a selection of several leaves the list's selection as it is.
            if viewer.selectionSet == nil { pane.content.select(paths: [next]) }
            updatePosition(of: viewer, in: pane, forward: forward)
            paneChanged(.history, in: pane)
        }
        guard viewer.isDirty else { return step() }
        Task {
            guard await viewer.confirmLeave(), pane.viewer === viewer else { return }
            step()
        }
    }

    /// Compare's candidate steps to `next`, which the list selects, so the tag keys act on it; no step of Back.
    private func showCandidate(_ next: String, in viewer: TextViewerController, of pane: BrowserPane, forward: Bool) {
        if viewer.selectionSet == nil { pane.content.select(paths: [next]) }
        viewer.stepCompare(to: next)
        updatePosition(of: viewer, in: pane, forward: forward)
    }

    /// Survey shows `path`, its active picture, alone (Return, one left, C, Esc of a Survey grown in the viewer): the
    /// file shown in place, its place in the folder and the files ahead as a step has them. The list keeps the
    /// pictures chosen for Survey selected, or with `selects` selects `path`, as one file's viewer has it.
    private func surveyShows(_ path: String, selects: Bool, in viewer: TextViewerController, of pane: BrowserPane) {
        pane.navigationHistory.record(path, mode: .replace)
        // A Survey waiting for Return (its active picture shown alone) stays.
        viewer.show(path, focus: true, keepsSurvey: true)
        if selects, viewer.selectionSet == nil, pane.content.position(of: path) != nil {
            pane.content.select(paths: [path])
        }
        updatePosition(of: viewer, in: pane)
        paneChanged(.history, in: pane)
    }

    /// The file under Survey went (Move to Trash, or another app): Survey's active picture is the file shown under it
    /// from now on, as a file going in place gives way to the next, so the viewer has no file gone to tell of over
    /// Survey.
    func showUnderSurvey(in viewer: TextViewerController, of pane: BrowserPane) {
        guard viewer.isSurveying, let next = viewer.surveyActivePath else { return }
        pane.navigationHistory.record(next, mode: .replace)
        viewer.show(next, focus: false, keepsSurvey: true)
        updatePosition(of: viewer, in: pane)
        paneChanged(.history, in: pane)
    }

    func viewableFiles(of pane: BrowserPane) -> [String] {
        folderFiles(of: pane).files
    }

    /// The files of the folder `pane` lists that a viewer steps through, and its pictures among them: kept by the
    /// pane's viewer, and worked out again only once the list is another, so a step costs the same in a folder of
    /// thousands as in one of ten.
    func folderFiles(of pane: BrowserPane) -> ViewerFolderFiles {
        let list = pane.content.entries
        let set = pane.viewer?.selectionSet
        if let kept = pane.viewer?.folderFiles, kept.isOf(list), kept.selectionSet === set { return kept }
        let made = ViewerFolderFiles(list, only: set)
        pane.viewer?.folderFiles = made
        return made
    }

    /// The file's place among the folder's files, the files on either side made ahead, and the filmstrip: of
    /// Compare's candidate while it compares, and of Survey's pictures while it shows them. `forward`: the last step
    /// went to the next file, whose next is made first.
    func updatePosition(of viewer: TextViewerController, in pane: BrowserPane, forward: Bool = true) {
        let folder = folderFiles(of: pane)
        let files = folder.files
        let index = (viewer.comparePath ?? viewer.path).flatMap { folder.place(of: $0) }
        viewer.position = index.map { ($0, files.count) }
        viewer.positionIsOfSelection = viewer.selectionSet != nil
        guard viewer.mode == .inPlace else { return }
        // In Survey the strip rings its pictures, the active one in the accent; the files ahead of the one under it
        // aren't shown, so nothing is made for them.
        if viewer.isSurveying, let survey = viewer.pictures.survey {
            let members = IndexSet(survey.paths.compactMap { folder.place(of: $0) })
            viewer.showFilmstrip(folder, current: survey.activePath.flatMap { folder.place(of: $0) }, members: members)
            return
        }
        // Ahead in the direction the last step went, and behind, as far as Settings → General says.
        let memory = preferences.memoryForSpeed
        // Those ahead come first, each place once: as many as there are other files, up to the setting's number.
        viewer.prepareAhead(
            index.map {
                PictureNeighbours.around(
                    $0, count: files.count, forward: forward, ahead: memory.filesAhead, behind: memory.filesBehind)
            }?
            .map { files[$0] } ?? [], aheadCount: min(memory.filesAhead, max(0, files.count - 1)), memory: memory)
        viewer.showFilmstrip(folder, current: index)
        viewer.labelPicture()
    }

    /// A file clicked in the filmstrip: it shows in place, or as Compare's candidate. In Survey a click on one of its
    /// pictures makes it active, and on another file ends Survey and shows that file alone. A click with ⌘ or ⇧ changes
    /// Survey's pictures, as in a list, and begins Survey from the picture shown alone or Compare's two.
    private func filmstripChose(
        _ index: Int, click: FilmstripClick, in viewer: TextViewerController, of pane: BrowserPane
    ) {
        let files = viewableFiles(of: pane)
        guard files.indices.contains(index), let path = viewer.path else { return }
        let chosen = files[index]
        defer { window?.makeFirstResponder(viewer.keyboardView) }
        if click != .plain {
            return changeSurvey(click == .toggle ? .toggle(chosen) : .extendTo(chosen), in: viewer, of: pane)
        }
        if viewer.isSurveying, let survey = viewer.pictures.survey {
            if let place = survey.paths.firstIndex(where: { samePath($0, chosen) }) {
                viewer.activateSurvey(place)
            } else {
                endSurvey(showing: chosen, in: viewer, of: pane)
            }
        } else if viewer.isComparing {
            guard PictureReader.isPicture(path: chosen), !samePath(chosen, path) else { return NSSound.beep() }
            showCandidate(chosen, in: viewer, of: pane, forward: true)
        } else if !samePath(chosen, path) {
            showInPlace(chosen, in: viewer, of: pane, forward: true)
        }
    }

    /// A file right-clicked in the filmstrip: as in the list, a file other than the one shown is chosen first, as a
    /// click chooses it (it shows in place, or as Compare's candidate), and the menu is the list's for it. A file
    /// with edits not saved asks first, and the menu waits for another right-click. In Survey one of its pictures is
    /// made active first; another file has its menu with Survey kept, without Move to Trash, as ⌘⌫ wouldn't take it
    /// (`ContextMenuCoordinator.filmstripMenu`).
    private func filmstripMenu(_ index: Int, in viewer: TextViewerController, of pane: BrowserPane) -> NSMenu? {
        let files = viewableFiles(of: pane)
        guard files.indices.contains(index) else { return nil }
        let chosen = files[index]
        let shown = [viewer.path, viewer.comparePath].compactMap { $0 }
        if viewer.isSurveying, let survey = viewer.pictures.survey {
            if let place = survey.paths.firstIndex(where: { samePath($0, chosen) }), place != survey.active {
                viewer.activateSurvey(place)
            }
        } else if !shown.contains(where: { samePath($0, chosen) }) {
            filmstripChose(index, click: .plain, in: viewer, of: pane)
            guard let now = viewer.targetPath, samePath(now, chosen) else { return nil }
        }
        guard let entry = pane.content.listedEntry(at: chosen) else { return nil }
        return contextMenus.filmstripMenu(for: entry, in: pane)
    }

    /// Reveal in Folder, from the menu of the file a pane shows: the file selected in a list, which has the keyboard.
    /// In place, the viewer closes first, after asking about edits, as Close Viewer does; beside the list, the list
    /// shows it, opening its folder if it shows another.
    func revealFileShown(_ path: String) {
        let pane = activePane
        guard let viewer = pane.viewer else { return revealSearchResult(path) }
        func select(in list: BrowserPane) {
            guard list.content.listedEntry(at: path) != nil else {
                activate(list)
                return revealSearchResult(path)
            }
            list.content.select(paths: [path])
            focusPane(list)
        }
        guard viewer.mode == .inPlace else {
            if let list = panes.first(where: { $0 !== pane }) { select(in: list) }
            return
        }
        Task { [weak self] in
            guard let self, await self.closeViewer(in: pane) else { return }
            select(in: pane)
        }
    }

    /// C: Compare begins with the picture after the one shown as the candidate, or ends, the select selected again.
    /// `chosen`: the candidate, chosen already (C in Survey); else the picture after the select.
    private func compare(
        _ begins: Bool, in viewer: TextViewerController, of pane: BrowserPane, candidate chosen: String? = nil
    ) {
        guard let path = viewer.path else { return }
        guard begins else {
            if viewer.selectionSet == nil, pane.content.listedEntry(at: path) != nil {
                pane.content.select(paths: [path])
            }
            updatePosition(of: viewer, in: pane)
            return
        }
        let candidate: String
        if let chosen {
            candidate = chosen
        } else {
            let folder = folderFiles(of: pane)
            let pictures = folder.pictures
            guard pictures.count > 1 else { return NSSound.beep() }
            // The picture after the select, or before it from the last.
            let index = folder.place(of: path, amongPictures: true) ?? -1
            candidate = pictures[index + 1 < pictures.count ? index + 1 : index - 1]
        }
        viewer.beginCompare(candidate: candidate)
        if viewer.selectionSet == nil { pane.content.select(paths: [candidate]) }
        updatePosition(of: viewer, in: pane)
    }

    /// S and ⇧S: Make Select makes the candidate the select, and the picture after it the candidate (the one before it
    /// from the last), the old select leaving Compare, which ends on the new select where no other picture is left;
    /// Swap changes the two round. The list selects the candidate, as a step does, and Back lands on the new select,
    /// the file shown in place.
    private func moveCompare(_ move: CompareMove, in viewer: TextViewerController, of pane: BrowserPane) {
        guard viewer.isComparing, let select = viewer.path, let candidate = viewer.comparePath,
            let moved = move.apply(
                select: select, candidate: candidate, pictures: folderFiles(of: pane).pictures, same: samePath)
        else { return NSSound.beep() }
        pane.navigationHistory.record(moved.select, mode: .replace)
        if let next = moved.candidate {
            viewer.showComparing(select: moved.select, candidate: next)
            if viewer.selectionSet == nil { pane.content.select(paths: [next]) }
        } else {
            viewer.show(moved.select, focus: true)
            if viewer.selectionSet == nil { pane.content.select(paths: [moved.select]) }
        }
        updatePosition(of: viewer, in: pane)
        paneChanged(.history, in: pane)
    }

    /// The file Move to Trash takes while the active pane shows one in place: Compare's candidate, or the file shown,
    /// while it is among the folder's files; nil beside the list, and for a file that went.
    var fileInPlaceToTrash: String? {
        let pane = activePane
        // A file in the Trash already isn't moved there, as the list's selection in it isn't: ⌘⌫ would step on as
        // if it went.
        guard let viewer = pane.viewer, viewer.mode == .inPlace, viewer.gone == nil, let target = viewer.targetPath,
            pane.content.listedEntry(at: target) != nil, !Paths.isInsideTrash(target, homePath: trashHomePath)
        else { return nil }
        return target
    }

    /// Move to Trash (⌘⌫) on a file shown in place: the viewer goes on to the next file first, Compare's candidate to
    /// the next picture, and the file goes to the Trash, which Undo brings back. The last file goes and the viewer
    /// says so. Edits not saved are asked about first.
    func trashFileInPlace(_ actions: WindowWriteActions) {
        let pane = activePane
        guard let viewer = pane.viewer, let target = fileInPlaceToTrash else { return NSSound.beep() }
        guard !actions.refuseWhileBusy(.operation(.trash)) else { return }
        Task { [weak self] in
            guard await viewer.confirmLeave(), let self, pane.viewer === viewer else { return }
            if viewer.isSurveying {
                // Survey's active picture goes, out of Survey at once; Undo brings it back into Survey when its file
                // is back in the folder (`surveyFilesChanged`).
                viewer.surveyFileGone(target)
                // The file the viewer shows under Survey is the one going (Survey opened on it, or it was shown alone
                // with Return): it shows another of Survey's pictures first, as a file going in place does, so the
                // viewer has no file gone to tell of over Survey.
                if viewer.isSurveying, let path = viewer.path, samePath(path, target) {
                    self.showUnderSurvey(in: viewer, of: pane)
                }
            } else if viewer.isComparing {
                // The candidate goes; the next picture takes its place, or Compare ends with none left to compare.
                // The next picture, or the one before from the last.
                if self.folderFiles(of: pane).pictures.count <= 2
                    || !(self.stepFile(by: 1, beeps: false) || self.stepFile(by: -1, beeps: false))
                {
                    viewer.endCompare()
                }
            } else {
                let folder = self.folderFiles(of: pane)
                let files = folder.files
                // The next file, or the one before from the last.
                if let index = folder.place(of: target), files.count > 1 {
                    let next = files[index + 1 < files.count ? index + 1 : index - 1]
                    if viewer.selectionSet == nil { pane.content.select(paths: [next]) }
                    pane.navigationHistory.record(next, mode: .replace)
                    viewer.show(next, focus: true)
                    self.updatePosition(of: viewer, in: pane)
                    self.paneChanged(.history, in: pane)
                }
            }
            _ = await actions.trash([target])
        }
    }

    /// The tags of the file at `path`, as the list it is in knows them now: the viewer's own pane's, or the list beside
    /// it that a following viewer shows a file of.
    private func tags(of path: String, in pane: BrowserPane) -> (colors: [FinderTagColor], names: [String]) {
        ([pane] + panes.filter { $0 !== pane }).lazy.compactMap { $0.content.tagsNow(at: path) }.first ?? ([], [])
    }

    /// Tags were read again in a pane: every viewer's bar says its file's as they are now.
    func viewersTagsRead() {
        for pane in panes {
            guard let viewer = pane.viewer else { continue }
            viewer.refreshChrome()
            // The tags on the pictures too: Info over the picture, Compare's panels, Survey's active picture's dots.
            viewer.labelPicture()
            viewer.lookSurvey()
        }
    }

    /// Back, Forward or a jump in the history to a file: its folder, then the file in place of it. A file shown in
    /// place already gives way to it, after asking about its edits: one a link in Markdown's Preview led from or to.
    /// False for a folder, which the history opens as it always has.
    func openFileFromHistory(_ target: String, move: HistoryMove) -> Bool {
        guard Self.isFile(target), let parent = ExplorerTabs.parentDirectoryPath(target) else { return false }
        let pane = activePane
        if let viewer = pane.viewer {
            guard viewer.mode == .inPlace else { return true }
            Task { [weak self] in
                guard await viewer.confirmLeave(), let self, pane.viewer === viewer, self.activePane === pane else {
                    return
                }
                if samePath(parent, pane.shownFolderPath) {
                    guard Self.step(move, in: &pane.navigationHistory) else { return }
                    if pane.content.listedEntry(at: target) != nil { pane.content.select(paths: [target]) }
                    viewer.show(target, focus: true)
                    self.updatePosition(of: viewer, in: pane)
                    self.paneChanged(.history, in: pane)
                } else if await self.navigate(to: parent, history: move), self.activePane === pane, pane.viewer == nil {
                    pane.content.select(paths: [target])
                    self.openViewer(in: pane, mode: .inPlace, path: target, focus: true)
                }
            }
            return true
        }
        if samePath(parent, pane.shownFolderPath) {
            guard Self.step(move, in: &pane.navigationHistory) else { return false }
            pane.content.select(paths: [target])
            openViewer(in: pane, mode: .inPlace, path: target, focus: true)
            paneChanged(.history, in: pane)
            return true
        }
        Task { [weak self] in
            guard let self, await self.navigate(to: parent, history: move),
                self.activePane === pane, pane.viewer == nil
            else { return }
            pane.content.select(paths: [target])
            self.openViewer(in: pane, mode: .inPlace, path: target, focus: true)
        }
        return true
    }

    /// Whether something is at `path` that isn't a folder.
    private static func isFile(_ path: String) -> Bool {
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && !isFolder.boolValue
    }

    /// Moves `history` as `move` says, Back, Forward or a jump; false for any other move.
    private static func step(_ move: HistoryMove, in history: inout NavigationHistory) -> Bool {
        switch move {
        case .back: _ = history.goBack()
        case .forward: _ = history.goForward()
        case .jump(let index): _ = history.jump(to: index)
        default: return false
        }
        return true
    }

    /// Back while the active pane shows a file in place and the step before isn't the folder under it: a file there,
    /// one a link in Markdown's Preview led from, shows in its place; another folder opens as Back opens one, after
    /// asking about the file's edits. False otherwise: Back shows the folder under the file (`leaveFileInPlace`).
    func backFromFileInPlace() -> Bool {
        let pane = activePane
        guard let viewer = pane.viewer, viewer.mode == .inPlace, let target = pane.navigationHistory.backTarget,
            !samePath(target, pane.shownFolderPath)
        else { return false }
        if openFileFromHistory(target, move: .back) { return true }
        afterLeavingViewer(of: pane) { $0.go(to: target, history: .back) }
        return true
    }

    // MARK: Links in Markdown's Preview

    /// A link clicked in the Preview of `viewer`, the viewer of `pane`. A web page or an email address opens in the
    /// app the system has for it. A file shows in the same viewer, at the heading the link names: in place of the
    /// folder as a step of Back, its own folder opened first if it is in another; beside the list, the viewer stops
    /// following it. A folder opens in the pane as a step of Back, and a package is selected in its folder, never
    /// opened. One that isn't there says so. A file with edits not saved is asked about first.
    func openLink(_ link: MarkdownLink, from viewer: TextViewerController, in pane: BrowserPane) {
        switch link {
        case .heading:
            return
        case .other(let url):
            openFile(url)
        case .disk(let path, let heading):
            Task { [weak self] in
                let found = await BlockingWork.run { () -> (path: String, isFolder: Bool)? in
                    let named = DiskPath(path).itemAsOnDisk().string
                    var isFolder: ObjCBool = false
                    guard FileManager.default.fileExists(atPath: named, isDirectory: &isFolder) else { return nil }
                    return (named, isFolder.boolValue)
                }
                guard let self, pane.viewer === viewer else { return }
                guard let found else { return self.showLinkMissing(path) }
                guard await viewer.confirmLeave(), pane.viewer === viewer else { return }
                if self.activePane !== pane { self.activate(pane) }
                if found.isFolder && NSWorkspace.shared.isFilePackage(atPath: found.path) {
                    self.revealOriginal(found.path)
                } else if found.isFolder {
                    self.go(to: found.path)
                } else {
                    await self.showLinkedFile(found.path, heading: heading, in: viewer, of: pane)
                }
            }
        }
    }

    private func showLinkedFile(
        _ path: String, heading: String?, in viewer: TextViewerController, of pane: BrowserPane
    ) async {
        guard viewer.mode == .inPlace else {
            viewer.mode = .pinned
            viewer.position = nil
            viewer.show(path, focus: true, heading: heading)
            commandsChanged()
            return
        }
        let parent = DiskPath(path).parent.string
        guard samePath(parent, pane.shownFolderPath) else {
            guard await navigate(to: parent), activePane === pane, pane.viewer == nil else { return }
            pane.content.select(paths: [path])
            pane.navigationHistory.record(path, mode: .push)
            openViewer(in: pane, mode: .inPlace, path: path, focus: true, heading: heading)
            paneChanged(.history, in: pane)
            return
        }
        if pane.content.listedEntry(at: path) != nil { pane.content.select(paths: [path]) }
        pane.navigationHistory.record(path, mode: .push)
        viewer.show(path, focus: true, heading: heading)
        updatePosition(of: viewer, in: pane)
        paneChanged(.history, in: pane)
    }

    private func showLinkMissing(_ path: String) {
        showNotice(
            title: "The Linked Item Can\u{2019}t Be Found",
            message:
                "\u{201C}\(NodePath.basename(path))\u{201D} isn\u{2019}t there. It may have been moved or deleted, or be on a disk or a server that isn\u{2019}t connected."
        )
    }

    /// The sidecars of the pictures at `paths` changed on disk, as a pane's folder read again found: each viewer of
    /// the window that shows one of them, its filmstrip or Survey shows it anew, whichever pane's list told.
    func sidecarsChanged(_ paths: [String]) {
        for pane in panes { pane.viewer?.sidecarsChanged(paths) }
    }

    // MARK: In the other pane

    /// Open in Other Pane on a file: the other pane shows it in the viewer, and follows the list's selection from then
    /// on. With one pane, the second opens first, as it does for a folder. From a file shown in place there is no list
    /// to follow: it stays on that file.
    func openFileInOtherPane(_ path: String) {
        let source = activePane
        let target = otherPane ?? openSecondPane(reopening: false)
        let mode: TextViewerController.Mode =
            source.viewer == nil && target.viewerDefaults.follows ? .following : .pinned
        if let viewer = target.viewer {
            Task { [weak self] in
                if !Self.isShown(path, in: viewer) {
                    guard await viewer.confirmLeave() else { return }
                }
                guard let self else { return }
                viewer.mode = mode
                viewer.position = nil
                if !Self.isShown(path, in: viewer) { viewer.show(path) }
                self.commandsChanged()
            }
            return
        }
        let folder = ExplorerTabs.parentDirectoryPath(path) ?? target.shownFolderPath
        if !samePath(target.shownFolderPath, folder) { target.go(to: folder, cause: .viewersFolder) }
        openViewer(in: target, mode: mode, path: path, focus: false)
        focusPane(source)
        notify(.panels)
    }

    /// A tab view's viewer: `pane` shows the file `list` selects, following its selection or staying on that file,
    /// read or edited. The keyboard stays in the list.
    ///
    /// A viewer there already takes this on. Shown the same file the same way, it keeps it, edits and all: only how
    /// it follows changes. Another file, or the same one read rather than edited, asks about edits not saved first,
    /// and Cancel leaves the viewer as it was. A file shown in place of the pane's folder gives way first, as Back
    /// would.
    func showTabViewViewer(_ setting: PaneViewer, in pane: BrowserPane, beside list: BrowserPane) {
        let mode: TextViewerController.Mode = setting.follows ? .following : .pinned
        guard let viewer = pane.viewer else {
            let viewer = makeViewer(in: pane, mode: mode)
            viewer.show(leadPath(of: list), editing: setting.editing)
            focusPane(list)
            notify(.panels)
            return
        }
        if viewer.mode == .inPlace {
            Task { [weak self] in
                guard let self, await closeViewer(in: pane), pane.viewer == nil else { return }
                showTabViewViewer(setting, in: pane, beside: list)
            }
            return
        }
        if Self.isShown(leadPath(of: list), in: viewer), viewer.isEditing == setting.editing {
            follow(with: viewer, mode: mode, beside: list)
            return
        }
        Task { [weak self] in
            if viewer.isDirty {
                guard await viewer.confirmLeave() else { return }
            }
            // The question may have been open a while: the viewer may be gone, and the list may select another file.
            guard let self, pane.viewer === viewer else { return }
            follow(with: viewer, mode: mode, beside: list)
            viewer.show(leadPath(of: list), editing: setting.editing)
        }
    }

    /// A tab view's viewer over the pane's own list: the file selected there, in place of the folder, as Open in
    /// Viewer shows it (a step of Back and Forward), read or edited as `setting` says; with no file selected, the
    /// viewer opens with nothing in it, and Esc shows the list. A viewer the pane shows already stays, with its file
    /// and its edits. In the active pane the viewer takes the keyboard from the list it covers, as Open in Viewer's
    /// does.
    func showTabViewViewerInPlace(_ setting: PaneViewer, in pane: BrowserPane) {
        guard pane.viewer == nil else { return }
        let path = selectedFile(of: pane)
        if let path { pane.navigationHistory.record(path, mode: .push) }
        let viewer = makeViewer(in: pane, mode: .inPlace)
        let focus = pane === activePane
        if focus { window?.makeFirstResponder(viewer.view) }
        viewer.show(path, focus: focus, editing: setting.editing)
        updatePosition(of: viewer, in: pane)
        if path != nil { paneChanged(.history, in: pane) }
        notify(.panels)
    }

    /// The one file `pane` selects, when it is one a viewer shows.
    private func selectedFile(of pane: BrowserPane) -> String? {
        guard pane.content.selection.paths.count == 1, let path = leadPath(of: pane),
            let entry = pane.content.listedEntry(at: path), AliasOriginals.shared.commandKind(entry).isViewerFile
        else { return nil }
        return path
    }

    /// `viewer` follows `list` as `mode` says, the keyboard in the list.
    private func follow(with viewer: TextViewerController, mode: TextViewerController.Mode, beside list: BrowserPane) {
        viewer.mode = mode
        viewer.position = nil
        focusPane(list)
        commandsChanged()
    }

    /// The selection of `pane` changed: the viewer beside it shows its lead item a moment after the last change, as
    /// the Info panel waits (`InfoMetrics.fetchDelay`), so holding an arrow key reads only where it stops. A file
    /// with unsaved edits is asked about first; Cancel keeps it, and the list's selection goes back to it.
    func followSelection(of pane: BrowserPane) {
        guard let viewerPane, viewerPane !== pane, let viewer = viewerPane.viewer, viewer.mode == .following else {
            return
        }
        let path = leadPath(of: pane)
        guard !Self.isShown(path, in: viewer) else { return }
        viewerFollowNumber += 1
        let number = viewerFollowNumber
        DispatchQueue.main.asyncAfter(deadline: .now() + InfoMetrics.fetchDelay) { [weak self, weak viewer] in
            MainActor.assumeIsolated {
                guard let self, let viewer, number == self.viewerFollowNumber, viewer.mode == .following,
                    !Self.isShown(path, in: viewer)
                else { return }
                self.follow(path, in: viewer, from: pane)
            }
        }
    }

    private func follow(_ path: String?, in viewer: TextViewerController, from pane: BrowserPane) {
        guard viewer.isDirty else {
            viewer.show(path)
            return
        }
        // Nothing selected, or another folder: the edited file stays on screen until something else is chosen.
        guard let path, !viewerAsking else { return }
        viewerAsking = true
        Task { [weak self] in
            let leave = await viewer.confirmLeave()
            guard let self else { return }
            self.viewerAsking = false
            if leave {
                // The selection may have moved on while the question was open.
                viewer.show(self.leadPath(of: pane) ?? path)
            } else if let kept = viewer.path, pane.content.listedEntry(at: kept) != nil {
                pane.content.select(paths: [kept])
            }
        }
    }

    /// Follow, in the bar of a viewer beside the list: on shows the list's selection again, after asking about
    /// edits; off keeps the file on screen whatever the list selects.
    private func setFollow(_ on: Bool, viewer: TextViewerController) {
        // The pane's from then on: a viewer opened in it after starts the same way.
        if let pane = panes.first(where: { $0.viewer === viewer }) {
            pane.setViewSize { $0.viewerFollows = on }
            group?.tabChanged(self)
        }
        guard on else {
            viewer.mode = .pinned
            commandsChanged()
            return
        }
        // A file in place becomes one beside the other pane's folder, which it follows from now on: its step in the
        // pane's history goes as closing it would take it.
        let wasInPlace = viewer.mode == .inPlace
        if wasInPlace, let pane = panes.first(where: { $0.viewer === viewer }) {
            leaveHistoryStep(of: viewer, in: pane)
            viewer.position = nil
            viewer.selectionSet = nil
        }
        viewer.mode = .following
        if let source = followedPane, !Self.isShown(leadPath(of: source), in: viewer) {
            follow(leadPath(of: source), in: viewer, from: source)
        }
        // The keyboard goes to the folder it follows, whose arrows now step it.
        if wasInPlace, let source = followedPane { focusPane(source) }
        commandsChanged()
    }

    // MARK: The card

    /// The card's button, on the file it shows: what the command it names does. Extract takes the archive apart
    /// beside it, as File ▸ Extract does; Show Original selects the original in its folder, the viewer in place giving
    /// way to the list first; the rest open the file
    /// as ⌘O does (an app launches, a disk image is mounted, a web link opens in the browser, any other file in its
    /// app).
    func runCardAction(_ card: ViewerCard, on path: String) {
        switch card {
        case .archive:
            guard let actions = writeActions, !actions.refuseWhileBusy(.operation(.extract)) else { return }
            Task { _ = await actions.extract([path]) }
        case .link:
            // The original is selected in a list: in place, the viewer gives way to its own list first, as Reveal in
            // Folder does; beside a list, in that list.
            let pane = activePane
            guard let viewer = pane.viewer else { return showOriginal(of: path) }
            if viewer.mode == .inPlace {
                Task { [weak self] in
                    guard let self, await self.closeViewer(in: pane) else { return }
                    self.showOriginal(of: path)
                }
            } else if let list = panes.first(where: { $0 !== pane }) {
                activate(list)
                showOriginal(of: path)
            }
        case .app, .diskImage, .installer, .webLink, .other:
            openFileShown(path)
        }
    }

    /// Why the card's button can't run now: Extract while another file operation runs, as the menus dim it then.
    func cardActionUnavailable(_ card: ViewerCard) -> String? {
        guard card == .archive, isWriteLocked else { return nil }
        return "Extract waits until the file operation running now ends."
    }

    /// ⌘O, the card's button and the viewer's Open, on the file a pane shows: it opens as the list opens it.
    func openFileShown(_ path: String) {
        let listed = panes.lazy.compactMap { $0.content.listedEntry(at: path) }.first
        let entry =
            listed.map { CommandEntry(path: $0.path, kind: AliasOriginals.shared.commandKind($0)) }
            ?? CommandEntry(path: path, kind: Self.isFile(path) ? .file : .bundle)
        perform(OpenItems.openPlan([entry], limit: preferences.openItemLimit))
    }

    /// The file ⌘O opens while the active pane shows one: the file shown, or Compare's candidate, whatever the list
    /// selects under it (several items, while the viewer steps through them).
    var fileInPlaceToOpen: String? {
        guard let viewer = activePane.viewer, viewer.gone == nil else { return nil }
        return viewer.targetPath
    }

    // MARK: Making and closing

    @discardableResult
    func openViewer(
        in pane: BrowserPane, mode: TextViewerController.Mode, path: String?, focus: Bool, heading: String? = nil,
        selectionSet: ViewerSelectionSet? = nil
    ) -> TextViewerController {
        let viewer = makeViewer(in: pane, mode: mode)
        viewer.selectionSet = selectionSet
        // The list it covers lets go of the keyboard: the viewer has it while the file is read.
        if focus { window?.makeFirstResponder(viewer.view) }
        viewer.show(path, focus: focus, heading: heading)
        if mode == .inPlace { updatePosition(of: viewer, in: pane) }
        return viewer
    }

    private func makeViewer(in pane: BrowserPane, mode: TextViewerController.Mode) -> TextViewerController {
        let viewer = TextViewerController(
            mode: mode, settings: pane.viewerSettings(preferences), opensForEditing: pane.viewerDefaults.editing)
        _ = viewer.view
        viewer.filmstrip.iconStore = services.iconStore
        viewer.onClose = { [weak self, weak pane] in
            guard let self, let pane else { return }
            Task { await self.closeViewer(in: pane) }
        }
        viewer.onChromeLookChange = { [weak pane, weak viewer] dark in
            guard let pane, let viewer, pane.viewer === viewer else { return }
            pane.content.viewerChromeIsDark(dark)
        }
        viewer.onPrevious = { [weak self] in self?.stepFile(by: -1) }
        viewer.onNext = { [weak self] in self?.stepFile(by: 1) }
        viewer.onStepToEnd = { [weak self] last in self?.stepFile(by: last ? 1 : -1, toEnd: true) }
        viewer.onFollowChange = { [weak self, weak viewer] on in
            guard let viewer else { return }
            self?.setFollow(on, viewer: viewer)
        }
        // Follow applies while the other of two panes shows a folder: not with one pane, nor beside another file.
        viewer.canFollow = { [weak self, weak pane] in
            guard let self, let pane, let other = self.panes.first(where: { $0 !== pane }) else { return false }
            return other.viewer == nil
        }
        viewer.onStateChange = { [weak self] in
            self?.commandsChanged()
            self?.viewersChanged()
            self?.infoController?.viewerMayHaveChanged()
        }
        viewer.onSettingsChange = { [weak self, weak pane] settings in
            // The picture tools are the pane's, and the app's as chosen last; Read or Edit is the pane's too
            // (`onEditingChosen`). The viewer's look is the app's.
            guard let self else { return }
            if let pane, settings.pictureTools != pane.viewerSettings(self.preferences).pictureTools {
                pane.changeOwnSettings { $0.pictureTools = settings.pictureTools }
                self.group?.tabChanged(self)
            }
            self.updatePreferences {
                let editing = $0.textViewerSettings.opensForEditing
                let tools = $0.textViewerSettings.pictureTools
                $0.textViewerSettings = settings
                $0.textViewerSettings.opensForEditing = editing
                $0.textViewerSettings.pictureTools = tools
            }
        }
        viewer.onEditingChosen = { [weak self, weak pane] editing in
            guard let pane else { return }
            pane.changeOwnSettings { $0.viewerEditing = editing }
            if let self { self.group?.tabChanged(self) }
        }
        viewer.onOpenInEditor = { [weak self] path in self?.openInTextEditor(path) }
        viewer.onFocusChange = { [weak self] in self?.commandsChanged() }
        viewer.onMoved = { [weak self, weak pane, weak viewer] old, new in
            guard let self, let pane, let viewer, pane.viewer === viewer else { return }
            self.viewerFileMoved(viewer, in: pane, from: old, to: new)
        }
        viewer.onGone = { [weak self, weak pane, weak viewer] in
            guard let self, let pane, let viewer, pane.viewer === viewer else { return }
            if viewer.mode == .inPlace { viewer.position = nil }
            self.commandsChanged()
        }
        viewer.onLink = { [weak self, weak pane, weak viewer] link in
            guard let self, let pane, let viewer else { return }
            self.openLink(link, from: viewer, in: pane)
        }
        viewer.onStatusChange = { [weak pane] status in pane?.content.contentShell.pathBarRow.fileStatus = status }
        viewer.onTab = { [weak self, weak pane] in
            guard let self, let pane else { return }
            self.tabKeyPressed(from: pane)
        }
        viewer.commandForKey = { [weak self] event in
            guard let self, let pressed = Shortcuts.fromKeyboardEvent(ContentKeyboard.shortcutEvent(event)) else {
                return nil
            }
            // The viewer's own letters and arrows too, which are no other command's.
            return self.windowShortcuts.shortcuts.viewerCommand(pressed: pressed)
        }
        // The background of the pane's preview view (Preview Grid's from the other views), which follows it, and the
        // captions Survey takes from it.
        viewer.pictureBackground = pane.content.pictureBackground
        pane.content.onViewerLookChanged = { [weak pane] in
            guard let pane, let viewer = pane.viewer else { return }
            viewer.pictureBackground = pane.content.pictureBackground
            viewer.lookSurvey()
        }
        viewer.showsNextAfterTagKey = preferences.selectNextAfterTagKey
        viewer.onShowsNextAfterTagKeyChange = { [weak self] on in
            self?.updatePreferences { $0.selectNextAfterTagKey = on }
        }
        viewer.onCompare = { [weak self, weak pane, weak viewer] begins in
            guard let self, let pane, let viewer, pane.viewer === viewer else { return }
            self.compare(begins, in: viewer, of: pane)
        }
        viewer.onSurveyShows = { [weak self, weak pane, weak viewer] path, selects in
            guard let self, let pane, let viewer, pane.viewer === viewer else { return }
            self.surveyShows(path, selects: selects, in: viewer, of: pane)
        }
        viewer.onChangeSurvey = { [weak self, weak pane, weak viewer] change in
            guard let self, let pane, let viewer, pane.viewer === viewer else { return }
            self.changeSurvey(change, in: viewer, of: pane)
        }
        viewer.canChangeSurvey = { [weak self, weak pane, weak viewer] in
            guard let self, let pane, let viewer, pane.viewer === viewer else { return false }
            return self.canChangeSurvey(in: viewer, of: pane)
        }
        viewer.onSurveyShown = { [weak self, weak pane, weak viewer] in
            guard let self, let pane, let viewer, pane.viewer === viewer else { return }
            self.surveyShown(in: viewer, of: pane)
        }
        viewer.onSurveyCompare = { [weak self, weak pane, weak viewer] candidate in
            guard let self, let pane, let viewer, pane.viewer === viewer else { return }
            self.compare(true, in: viewer, of: pane, candidate: candidate)
        }
        viewer.onCompareMove = { [weak self, weak pane, weak viewer] move in
            guard let self, let pane, let viewer, pane.viewer === viewer else { return }
            self.moveCompare(move, in: viewer, of: pane)
        }
        // Survey's captions are the pane's preview view's (Preview Grid's from the other views), as its background is.
        viewer.surveyCaptions = { [weak pane] in
            let look = pane?.content.previewLook ?? PreviewLook(caption: .name)
            return (look.caption, look.captionPlace)
        }
        viewer.pictures.memory = preferences.memoryForSpeed
        viewer.pictures.lastZoom = { [weak pane] in pane?.viewerLastZoom }
        viewer.pictures.onZoomChosen = { [weak pane] zoom in pane?.viewerLastZoom = zoom }
        viewer.pictures.lastPlace = { [weak pane] in pane?.viewerLastPlace }
        viewer.pictures.onPlaceRested = { [weak pane] middle in pane?.viewerLastPlace = middle }
        viewer.listedSize = { [weak pane] path in
            guard let content = pane?.content, let entry = content.listedEntry(at: path) else { return nil }
            return content.sizeBytes(of: entry)
        }
        viewer.onSurveyEnd = { [weak self, weak pane, weak viewer] remaining in
            guard let self, let pane, let viewer, pane.viewer === viewer else { return }
            self.surveyEnded(remaining, in: pane)
        }
        viewer.onFileUnderSurveyGone = { [weak self, weak pane, weak viewer] in
            guard let self, let pane, let viewer, pane.viewer === viewer else { return }
            self.showUnderSurvey(in: viewer, of: pane)
        }
        viewer.canCompare = { [weak self, weak pane] in
            guard let self, let pane else { return false }
            return self.folderFiles(of: pane).pictures.count > 1
        }
        viewer.onFilmstripChoice = { [weak self, weak pane, weak viewer] index, click in
            guard let self, let pane, let viewer, pane.viewer === viewer else { return }
            self.filmstripChose(index, click: click, in: viewer, of: pane)
        }
        viewer.onFilmstripMenu = { [weak self, weak pane, weak viewer] index in
            guard let self, let pane, let viewer, pane.viewer === viewer else { return nil }
            return self.filmstripMenu(index, in: viewer, of: pane)
        }
        viewer.fileMenu = { [weak self, weak pane, weak viewer] path, own in
            guard let self, let pane, let viewer, pane.viewer === viewer else { return own }
            return self.contextMenus.viewerMenu(for: path, adding: own, viewer: viewer, in: pane)
        }
        viewer.onCardAction = { [weak self] card, path in self?.runCardAction(card, on: path) }
        viewer.cardUnavailable = { [weak self] card in self?.cardActionUnavailable(card) }
        viewer.tagsOf = { [weak self, weak pane] path in
            guard let self, let pane else { return ([], []) }
            return self.tags(of: path, in: pane)
        }
        viewer.sizeOf = { [weak pane] path in pane?.content.listedEntry(at: path)?.sizeBytes }
        viewer.keyLabel = { [weak self] id in
            guard let self else { return nil }
            return self.windowShortcuts.display.label(id)
        }
        pane.viewer = viewer
        pane.content.showViewer(viewer.view) { [weak viewer] in viewer?.keyboardView }
        // The bars' look was told before the pane had the viewer: the status bar takes it now.
        pane.content.viewerChromeIsDark(viewer.chromeIsDark)
        commandsChanged()
        return viewer
    }

    /// Closes the viewer of `pane`, after asking about edits, and shows the pane's folder. A file in place leaves its
    /// step in the history, with the file selected and the keyboard in the list: Back to the folder, or the folder a
    /// step of its own after a file a link in Markdown's Preview led from, so Back comes back to the file.
    @discardableResult
    func closeViewer(in pane: BrowserPane) async -> Bool {
        guard let viewer = pane.viewer else { return true }
        guard await viewer.confirmLeave() else { return false }
        guard pane.viewer === viewer else { return true }
        closeViewerLeft(viewer, in: pane)
        return true
    }

    /// Closes `viewer`, the viewer of `pane`, whose edits were asked about already (Save or Don't Save), as
    /// `closeViewer` does after asking.
    func closeViewerLeft(_ viewer: TextViewerController, in pane: BrowserPane) {
        guard pane.viewer === viewer else { return }
        let hadKeyboard = viewer.hasKeyboard
        pane.viewer = nil
        pane.content.showViewer(nil)
        viewersChanged()
        if viewer.mode == .inPlace { leaveHistoryStep(of: viewer, in: pane) }
        if hadKeyboard || pane === activePane { focusPane(pane) }
        commandsChanged()
        notify(.panels)
    }

    /// A file in place leaves the pane: its step in the history goes, with the file selected in the list: Back to the
    /// folder, or the folder a step of its own after a file a link in Markdown's Preview led from.
    private func leaveHistoryStep(of viewer: TextViewerController, in pane: BrowserPane) {
        guard let path = viewer.path else { return }
        let history = pane.navigationHistory
        if history.current.map({ samePath($0, path) }) == true, let back = history.backTarget {
            if !samePath(back, pane.shownFolderPath) && Self.isFile(back) {
                pane.navigationHistory.record(pane.shownFolderPath, mode: .push)
            } else {
                _ = pane.navigationHistory.goBack()
            }
            paneChanged(.history, in: pane)
        }
        // Several items stepped through come back selected as they were, the last file shown leading.
        if let set = viewer.selectionSet {
            pane.content.restoreSelection(set.selection, lead: path)
        } else if pane.content.position(of: path) != nil {
            // Only what the list shows: one its filters hide, selected, would take them off.
            pane.content.select(paths: [path])
        }
    }

    /// Whether every pane's file may be left: each with edits asks in turn.
    func confirmLeavingViewers() async -> Bool {
        for pane in panes {
            if let viewer = pane.viewer, viewer.isDirty {
                guard await viewer.confirmLeave() else { return false }
            }
        }
        return true
    }

    var hasUnsavedViewer: Bool { panes.contains { $0.viewer?.isDirty == true } }

    /// The tabs of `window` (nil: of every window) with a file whose edits aren't saved.
    static func tabsWithUnsavedFiles(in window: NSWindow?) -> [MainWindowController] {
        let windows = window.map { $0.tabbedWindows ?? [$0] } ?? NSApp.windows
        return windows.compactMap { ($0 as? ExplorerTabWindow)?.explorerTab }.filter(\.hasUnsavedViewer)
    }

    /// Asks about each file with edits in `window`'s tabs (nil: every window's), its tab brought forward: true once all
    /// are saved or dropped, false on Cancel.
    static func confirmUnsavedFiles(in window: NSWindow?) async -> Bool {
        for tab in tabsWithUnsavedFiles(in: window) {
            tab.window?.makeKeyAndOrderFront(nil)
            guard await tab.confirmLeavingViewers() else { return false }
        }
        return true
    }

    var activePaneShowsFile: Bool { activePane.viewer != nil }

    /// The keys every command has, as Settings → Shortcuts sets them, and as the menus write them: resolved once for
    /// each change of what was set, as every key pressed while a viewer is on screen asks for them, and its bar and
    /// its menu for each of their keys.
    var windowShortcuts: (shortcuts: ResolvedShortcuts, display: ShortcutDisplay) {
        let overrides = preferences.shortcutOverrides
        if let kept = keptShortcuts, kept.overrides == overrides { return (kept.shortcuts, kept.display) }
        let shortcuts = ShortcutCommands.resolve(overrides)
        let display = ShortcutDisplay(shortcuts: shortcuts)
        keptShortcuts = (overrides, shortcuts, display)
        return (shortcuts, display)
    }

    /// A key for a PDF or Quick Look's preview a viewer shows with the keyboard in it, taken before the view with the
    /// keyboard sees it (`TextViewerController.pagesKey`).
    func viewerPagesKey(_ event: NSEvent) -> Bool {
        guard !isDialogOpen else { return false }
        if viewerTagKey(event) { return true }
        return panes.contains { $0.viewer?.pagesKey(event) == true }
    }

    /// A tag key pressed while a viewer has the keyboard, or the viewer's own key of a tag key or of Remove All Tags
    /// (Settings → Shortcuts → Viewer), which may be a letter on its own: the file it shows is tagged (`pressTagKey`),
    /// or has its tags taken off, before the view with the keyboard takes the key. Text being edited keeps ⌥ and a
    /// letter, and a letter on its own, which type a character there; a function key types nothing, and tags.
    private func viewerTagKey(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown, let viewer = panes.first(where: { $0.viewer?.hasKeyboard == true })?.viewer,
            let pressed = Shortcuts.fromKeyboardEvent(ContentKeyboard.shortcutEvent(event)),
            let command = windowShortcuts.shortcuts.viewerCommand(pressed: pressed)
        else { return false }
        let slotCommand = TagKeys.slotCommand(of: command)
        // The window's Remove All Tags (⌥0) as well as the viewer's own row, as the window's tag keys are.
        let removesAll = command == .removeAllTags || command == .viewerRemoveAllTags
        guard slotCommand != nil || removesAll else { return false }
        if let text = viewer.view.window?.firstResponder as? NSTextView, text.isEditable,
            event.modifierFlags.intersection([.command, .control]).isEmpty, !Shortcuts.isFunctionKeyShortcut(pressed)
        {
            return false
        }
        if !event.isARepeat {
            if let slotCommand { pressTagKey(slotCommand) } else { removeAllTagsByKey() }
        }
        return true
    }

    /// A key let go reaches every viewer: one gliding with an arrow held down eases to a stop. It goes on as it would.
    func viewerKeyUp(_ event: NSEvent) {
        for pane in panes { pane.viewer?.arrowKeyUp(event) }
    }

    /// A press in the viewer whose view is `root`: its pane becomes the active one, and the viewer takes the keyboard
    /// unless something in it (its text, its find bar) has it already.
    func viewerPressed(_ root: NSView) {
        guard let pane = panes.first(where: { $0.viewer?.view === root }), let viewer = pane.viewer else { return }
        activate(pane)
        if !viewer.hasKeyboard { window?.makeFirstResponder(viewer.keyboardView) }
    }

    // MARK: Commands

    /// The viewer the window's commands reach: the one with the keyboard, else the active pane's.
    var commandViewer: TextViewerController? {
        if let pane = panes.first(where: { $0.viewer?.hasKeyboard == true }) { return pane.viewer }
        return activePane.viewer
    }

    /// Save File's key (⌘S unless Settings changes it): the file the active pane shows, while it has edits; the viewer
    /// with the keyboard is in that pane. False for any other key, in a pane showing a folder, and with no edits, so
    /// the key goes on as it would.
    func saveViewerKey(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown, !isDialogOpen,
            let pressed = Shortcuts.fromKeyboardEvent(ContentKeyboard.shortcutEvent(event)),
            windowShortcuts.shortcuts.command(pressed: pressed) == .saveViewerFile
        else { return false }
        guard let viewer = activePane.viewer, viewer.isDirty else { return false }
        viewer.save()
        return true
    }

    /// Esc with the keyboard in the find bar over a viewer's source: the bar closes, and the viewer stays in Edit, or
    /// open in Read (`TextViewerController.closeTextFindOnEscape`).
    func viewerFindEscape(_ event: NSEvent) -> Bool {
        guard !isDialogOpen else { return false }
        return panes.contains { $0.viewer?.closeTextFindOnEscape(event) == true }
    }

    /// ⌘F from the menu while the viewer's text has the keyboard: the find bar over the text.
    func findInViewer() -> Bool {
        guard let viewer = commandViewer, viewer.findTakesKeyboard else { return false }
        viewer.showFind()
        return true
    }

    /// Go ▸ Go to Page…: asks for a page of the PDF, or a slide of the presentation, the pane shows, and shows it. A
    /// number it doesn't have is refused under the field.
    func goToPage() {
        guard let viewer = commandViewer, viewer.pageCount > 1, let window else { return }
        let noun = viewer.showsSlides ? "Slide" : "Page"
        let count = viewer.pageCount
        let prompt = NamePrompt(
            title: "Go to \(noun)", message: "\(noun) 1 to \(FormatLocale.count(count))", label: noun,
            submitLabel: "Go", initialName: "\((viewer.pageIndex ?? 0) + 1)", selectsAll: true)
        Task { [weak viewer] in
            await InWindowAlerts.askName(prompt, in: window) { text in
                guard let number = Int(text.trimmingCharacters(in: .whitespaces)), (1...count).contains(number) else {
                    return .refuse("Type a number from 1 to \(FormatLocale.count(count)).")
                }
                viewer?.goToPage(number - 1)
                return .close
            }
            if let viewer { window.makeFirstResponder(viewer.keyboardView) }
        }
    }

    /// Back, Enclosing Folder and ⌘W while the active pane shows a file: its folder again.
    func leaveFileInPlace() -> Bool {
        guard activePane.viewer != nil else { return false }
        let pane = activePane
        Task { await closeViewer(in: pane) }
        return true
    }

    /// Every viewer of the tab takes the viewer's settings and its keys as they now are.
    func viewerSettingsChanged() {
        for pane in panes {
            pane.viewer?.settings = pane.viewerSettings(preferences)
            pane.viewer?.showsNextAfterTagKey = preferences.selectNextAfterTagKey
            // Its ⋯ menu writes the keys Settings → Shortcuts has now.
            pane.viewer?.refreshChrome()
        }
    }

    /// A command sent a pane with a viewer to another folder, and it arrived (the tree, the path bar, Back, a search's
    /// result): the viewer gives way to the folder. Its edits were asked about before the pane moved
    /// (`BrowserPane.attemptNavigation`); any made after that, or a folder reached by another spelling of the path on
    /// screen, stay on screen until they are saved or dropped. Nothing the pane reads on its own closes it
    /// (`NavigationCause`).
    func paneWasSentElsewhere(_ pane: BrowserPane) {
        guard let viewer = pane.viewer, !viewer.isDirty else { return }
        pane.viewer = nil
        pane.content.showViewer(nil)
        viewersChanged()
        commandsChanged()
        notify(.panels)
    }

    /// ⌘W closes the innermost thing first: a file a pane shows, then the pane, then the tab.
    func closePaneLeavingViewer() {
        if leaveFileInPlace() { return }
        closePane()
    }

    /// Runs `action` once the viewer of `pane`, if it has edits, may be left.
    func afterLeavingViewer(of pane: BrowserPane?, _ action: @escaping (MainWindowController) -> Void) {
        guard let viewer = pane?.viewer, viewer.isDirty else {
            action(self)
            return
        }
        Task { [weak self] in
            guard await viewer.confirmLeave(), let self else { return }
            action(self)
        }
    }

    /// Opens `path` in the text editor chosen in Settings.
    func openInTextEditor(_ path: String) {
        perform(OpenItems.editPlan([path], limit: preferences.openItemLimit))
    }

    // MARK: Saved with the tab

    /// What the pane keeps of its viewer in a saved tab, a workspace, Reopen Closed Tab and a pane closed with ⌘\.
    /// A viewer opened, closed, or shows another file or shows it another way: the window's session is saved once what
    /// it keeps of its viewers differs, so the next launch brings back the viewers as they are, and none that was
    /// closed. Quitting doesn't save the windows again.
    func viewersChanged() {
        let now = panes.map { savedViewer(of: $0) }
        guard now != keptViewers else { return }
        keptViewers = now
        group?.saveSession()
    }

    func savedViewer(of pane: BrowserPane) -> ViewerPreference? {
        guard let viewer = pane.viewer else { return nil }
        if viewer.mode != .following && viewer.path == nil { return nil }
        return ViewerPreference(
            mode: viewer.mode, path: viewer.path, preview: viewer.showsPreview, editing: viewer.isEditing)
    }

    /// A pane comes back with the file it showed, read or edited as it was. A following viewer's file is selected
    /// again in the pane beside it, once that pane has read its folder, so the window opens showing what was being
    /// read. A following viewer's pane opened again beside a list in use (`beside`, Two Panes after it was closed)
    /// follows that list as it is now instead: it shows what the list selects, which keeps its selection.
    func restoreViewer(_ saved: ViewerPreference, in pane: BrowserPane, beside list: BrowserPane? = nil) {
        let viewer = makeViewer(in: pane, mode: saved.mode)
        viewer.setPreview(saved.preview)
        if saved.mode == .following, let list {
            viewer.show(leadPath(of: list), editing: saved.editing)
            return
        }
        viewer.show(saved.path, editing: saved.editing)
        if saved.mode == .following, let path = saved.path {
            viewerSelectsAfterRead = path
        }
    }

    /// The file a viewer shows was moved or renamed. In place, its step of the history goes with it, so Back and
    /// Forward find it, and it is placed among its folder's files again: none, once it has left the folder. Beside the
    /// list, nothing more: what follows the list shows what the list selects, and a viewer that doesn't stays on it.
    private func viewerFileMoved(
        _ viewer: TextViewerController, in pane: BrowserPane, from old: String, to new: String
    ) {
        guard viewer.mode == .inPlace else { return }
        if pane.navigationHistory.current.map({ samePath($0, old) }) == true {
            pane.navigationHistory.record(new, mode: .replace)
            paneChanged(.history, in: pane)
        }
        updatePosition(of: viewer, in: pane)
    }

    /// File Trail renamed or moved items: each pane's viewer follows its file (`TextViewerController.follow`).
    func viewersFollow(_ moves: [PathMove]) {
        for pane in panes { pane.viewer?.follow(moves) }
    }

    /// The list under a file in place was read, or its filters changed: the file's place among the folder's files
    /// follows.
    func inPlaceViewerListChanged(in pane: BrowserPane) {
        guard let viewer = pane.viewer, viewer.mode == .inPlace else { return }
        updatePosition(of: viewer, in: pane)
        // Survey shows what the list shows: a picture whose file went, or that the filters came to hide, leaves it,
        // and one back, or shown again, comes back (Undo of a Move to Trash, a filter taken off).
        viewer.surveyFilesChanged { [weak pane] path in pane?.content.position(of: path) != nil }
        // The file under Survey hidden by the filters gives way to Survey's active picture, as one gone does: Esc
        // would select it, which takes the filters off.
        if viewer.isSurveying, pane.content.position(of: viewer.path) == nil { showUnderSurvey(in: viewer, of: pane) }
    }

    /// A pane finished its first read: the file a following viewer showed is selected again in the list beside it,
    /// if that list has it. Either way nothing waits any more, so no later read selects it.
    func viewerPaneRead(_ pane: BrowserPane) {
        if let path = viewerSelectsAfterRead, pane !== viewerPane {
            viewerSelectsAfterRead = nil
            if pane.content.listedEntry(at: path) != nil { pane.content.select(paths: [path]) }
        }
        if let viewer = pane.viewer, viewer.mode == .inPlace { updatePosition(of: viewer, in: pane) }
    }
}

extension MainWindowController {
    /// Whether `viewer` shows the file at `path`, or shows nothing for nil: paths are told apart by their bytes, as
    /// two names that differ only in how an accent is spelled are two files.
    static func isShown(_ path: String?, in viewer: TextViewerController) -> Bool {
        switch (path, viewer.path) {
        case (nil, nil): true
        case (let path?, let shown?): samePath(path, shown)
        default: false
        }
    }
}

/// The files of a folder a viewer in place steps through, as its list shows them, and the pictures among them, which
/// Compare steps through: worked out once for each list, so that a step, Compare's step and the bar's state cost the
/// same in a folder of thousands as in one of ten.
@MainActor
final class ViewerFolderFiles {
    /// The list they were worked out from, kept so that a list made anew is told apart from it (`isOf`).
    private let list: [DirectoryEntry]
    /// What the list shows, in its order, but folders: a file the filter hides would be selected, and selecting it
    /// takes the filter away. An alias not looked up yet is stepped to as well: the viewer says so if it leads to a
    /// folder.
    let entries: [DirectoryEntry]
    let files: [String]
    /// The pictures among `files`, in their order.
    private(set) lazy var pictures: [String] = files.filter(PictureReader.isPicture(path:))
    /// What the filmstrip shows of each file.
    private(set) lazy var filmstripItems: [FilmstripItem] = entries.map {
        FilmstripItem(path: $0.path, icon: $0.iconEntry, tagColors: $0.tagColors ?? [])
    }
    /// Where the last file and the last picture looked for were: a step finds the next one beside it.
    private var lastFile: Int?
    private var lastPicture: Int?

    /// The selection of several items they were worked out for, whose files alone are stepped through; nil for the
    /// folder's.
    let selectionSet: ViewerSelectionSet?

    init(_ list: [DirectoryEntry], only set: ViewerSelectionSet? = nil) {
        self.list = list
        selectionSet = set
        entries = list.filter { ($0.kind.isViewableFile || $0.kind == .alias) && set?.contains($0.path) != false }
        files = entries.map(\.path)
    }

    /// Whether these were worked out from `other`: the same array, not merely an equal one, which takes no longer to
    /// tell for thousands of files than for one. A list changed in any way is another array, since this one holds on
    /// to the one it was made from, and an array shared can't be changed in place.
    func isOf(_ other: [DirectoryEntry]) -> Bool {
        list.count == other.count
            && list.withUnsafeBufferPointer { kept in
                other.withUnsafeBufferPointer { kept.baseAddress == $0.baseAddress }
            }
    }

    /// The place of `path` among the files, or among the pictures: looked for first where the last one found was and
    /// two places either side of it, where a step goes, then through them all.
    func place(of path: String, amongPictures: Bool = false) -> Int? {
        let found = Self.place(
            of: path, in: amongPictures ? pictures : files, near: amongPictures ? lastPicture : lastFile)
        if amongPictures { lastPicture = found } else { lastFile = found }
        return found
    }

    private static func place(of path: String, in paths: [String], near: Int?) -> Int? {
        if let near, !paths.isEmpty {
            for offset in [0, 1, -1, 2, -2] {
                let index = ((near + offset) % paths.count + paths.count) % paths.count
                if samePath(paths[index], path) { return index }
            }
        }
        return paths.firstIndex { samePath($0, path) }
    }
}

extension FTFileSystem.EntryKind {
    /// A file, an app or another package, or a link to a file: a stop of the viewer's steps, which pass folders over.
    var isViewableFile: Bool { self == .file || self == .symlinkFile || self == .bundle }
}
