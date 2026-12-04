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

    /// The one file selected in the active pane, when it is one a viewer shows: what Open in Other Pane shows there.
    /// In Compare and Survey, the picture the commands act on (Compare's candidate, Survey's active picture).
    var selectedViewableFile: String? {
        guard let picture = viewerInView?.layoutPicture else { return selectedFile(of: activePane) }
        guard let entry = activePane.content.listedEntry(at: picture),
            AliasOriginals.shared.commandKind(entry).isViewerFile
        else { return nil }
        return picture
    }

    // MARK: Open in Viewer

    /// Reveal in Folder, from the menu of the file a pane shows: the file selected in a list, which has the keyboard.
    /// In the Viewer view, the pane goes back to the view it was in before, the file selected (after asking about
    /// edits); beside the list, the list shows it, opening its folder if it shows another.
    func revealFileShown(_ path: String) {
        let pane = activePane
        guard let viewer = pane.viewer else { return revealSearchResult(path) }
        func select(in list: BrowserPane) {
            guard list.content.listedEntry(at: path) != nil, list.searchRootPath == nil else {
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

    /// Back, Forward or a jump in the history to a file, a step kept from before Back and Forward went between folders
    /// only: its folder, the file selected there, as the folder a step goes to. A file with edits not saved is asked
    /// about first. False for a folder, which the history opens as it always has.
    func openFileFromHistory(_ target: String, move: HistoryMove) -> Bool {
        guard Self.isFile(target), let parent = ExplorerTabs.parentDirectoryPath(target) else { return false }
        let pane = activePane
        afterLeavingViewer(of: pane) { tab in
            if samePath(parent, pane.shownFolderPath) {
                guard Self.step(move, in: &pane.navigationHistory) else { return }
                if pane.content.listedEntry(at: target) != nil { pane.content.select(paths: [target]) }
                tab.paneChanged(.history, in: pane)
                return
            }
            Task { [weak tab] in
                guard let tab, await tab.navigate(to: parent, history: move), tab.activePane === pane else { return }
                pane.content.select(paths: [target])
            }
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
        // In the Viewer view, the file is selected, in its own folder, a step of Back and Forward, if it is another;
        // shown first, at its heading, so the selection finds it shown.
        let parent = DiskPath(path).parent.string
        if !samePath(parent, pane.shownFolderPath) {
            guard await navigate(to: parent), activePane === pane, viewerOfView(in: pane) === viewer else { return }
        }
        guard pane.content.listedEntry(at: path) != nil else { return }
        viewer.show(path, focus: true, heading: heading)
        pane.content.select(paths: [path])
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
        // The other pane in the Viewer view selects the file, in its own folder, and shows it there.
        if viewerOfView(in: target) != nil {
            return selectInViewerView(path, of: target)
        }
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

    /// `pane`, in the Viewer view, selects the file at `path` alone and shows it: in its folder, gone to first where it
    /// shows another (a step of its Back), after asking about edits not saved; once the folder is read, in a pane
    /// still reading it (a second pane just opened on it).
    private func selectInViewerView(_ path: String, of pane: BrowserPane) {
        let folder = ExplorerTabs.parentDirectoryPath(path) ?? pane.shownFolderPath
        if !samePath(folder, pane.shownFolderPath) { pane.go(to: folder, cause: .command) }
        pane.whenNavigationSettles { [weak pane] in
            guard let pane, pane.content.listedEntry(at: path) != nil else { return }
            pane.content.select(paths: [path])
        }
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

    /// A tab view's viewer over the pane's own list: the pane shows its folder in the Viewer view, read or edited as
    /// `setting` says, the view it was in the one Esc goes back to. A Viewer view the pane shows already stays, with
    /// its file and its edits.
    func showTabViewViewerInPlace(_ setting: PaneViewer, in pane: BrowserPane) {
        guard pane.viewer == nil else { return }
        pane.keepsOwnViewerEditing(setting.editing)
        pane.viewBeforeViewer = pane.shownViewMode
        pane.showViewerPassing()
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
        viewer.mode = .following
        if let source = followedPane, !Self.isShown(leadPath(of: source), in: viewer) {
            follow(leadPath(of: source), in: viewer, from: source)
        }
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
        case .folder:
            // Into it, in the Viewer view still, after asking about edits of another pane's file it isn't.
            go(to: path)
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
        guard let viewer = activePane.viewer, viewer.mode != .inPlace, viewer.gone == nil else { return nil }
        return viewer.targetPath
    }

    // MARK: Making and closing

    /// A viewer of `pane` beside the other pane's list (`mode` following or pinned), showing `path`. The Viewer view's
    /// is made by the view itself (`makeViewerPane`).
    @discardableResult
    func openViewer(
        in pane: BrowserPane, mode: TextViewerController.Mode, path: String?, focus: Bool, heading: String? = nil
    ) -> TextViewerController {
        let viewer = makeViewer(in: pane, mode: mode)
        if focus { window?.makeFirstResponder(viewer.view) }
        viewer.show(path, focus: focus, heading: heading)
        return viewer
    }

    func makeViewer(in pane: BrowserPane, mode: TextViewerController.Mode) -> TextViewerController {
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
        // Beside the list only: the Viewer view shows its own pane's selection.
        viewer.canFollow = { [weak self, weak pane, weak viewer] in
            guard let self, let pane, let viewer, viewer.mode != .inPlace,
                let other = self.panes.first(where: { $0 !== pane })
            else { return false }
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
        viewer.onMoved = { [weak self, weak pane] old, new in
            guard let self, let pane else { return }
            self.viewerFileMoved(in: pane, from: old, to: new)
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
        viewer.onStatusChange = { [weak self, weak pane] _ in
            guard let self, let pane else { return }
            self.showViewerStatus(of: pane)
        }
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
        // The background behind pictures: the Viewer view's own, or beside a list its pane's preview view's (Preview
        // Grid's from the other views), which follows it; and the captions Survey takes from it.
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
            guard let self, let pane, let viewer, self.viewerOfView(in: pane) === viewer else { return }
            self.compare(begins, in: pane)
        }
        viewer.onCompareBegun = { [weak self, weak pane, weak viewer] in
            guard let self, let pane, let viewer, self.viewerOfView(in: pane) === viewer else { return }
            self.showStrip(of: viewer, in: pane)
        }
        viewer.onSurveyActivated = { [weak self, weak pane, weak viewer] in
            guard let self, let pane, let viewer, self.viewerOfView(in: pane) === viewer else { return }
            self.surveyActivated(in: pane)
        }
        viewer.onSurveyTakeOut = { [weak self, weak pane, weak viewer] path in
            guard let self, let pane, let viewer, self.viewerOfView(in: pane) === viewer else { return }
            self.takeOutOfSurvey(path, in: pane)
        }
        viewer.onSurveyCompare = { [weak self, weak pane, weak viewer] in
            guard let self, let pane, let viewer, self.viewerOfView(in: pane) === viewer else { return false }
            return self.compareSurveysTwo(in: pane)
        }
        viewer.onExtendSelection = { [weak self, weak pane, weak viewer] forward in
            guard let self, let pane, let viewer, self.viewerOfView(in: pane) === viewer else { return false }
            return self.extendViewerSelection(forward: forward, in: pane)
        }
        // Over a picture, Compare's or Survey's, and a card (a folder's, an app's): over text or a PDF ⇧→ and ⇧← are
        // theirs, extending a selection of text, and a movie's and a document's are their own.
        viewer.canExtendSelection = { [weak self, weak pane, weak viewer] in
            guard let self, let pane, let viewer, self.viewerOfView(in: pane) === viewer else { return false }
            // A folder's card isn't one of the files: one file is enough to extend to.
            if let card = viewer.shownCard {
                return self.viewerStrip(of: pane).fileCount > (card == .folder ? 0 : 1)
            }
            guard viewer.shownBodyIsPicture || viewer.pictures.survey != nil || viewer.isComparing else { return false }
            return self.viewerStrip(of: pane).pictures.count > 1
        }
        viewer.onCompareMove = { [weak self, weak pane, weak viewer] move in
            guard let self, let pane, let viewer, self.viewerOfView(in: pane) === viewer else { return }
            self.moveCompare(move, in: pane)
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
        viewer.onSurveyEnd = { [weak self, weak pane, weak viewer] in
            guard let self, let pane, let viewer, self.viewerOfView(in: pane) === viewer else { return }
            self.surveyEnded(in: pane)
        }
        // N, in the Viewer view: Survey of the pictures the pane selects.
        viewer.onSurvey = { [weak self, weak pane, weak viewer] in
            guard let self, let pane, let viewer, self.viewerOfView(in: pane) === viewer else { return }
            self.survey(in: pane)
        }
        viewer.canSurvey = { [weak self, weak pane, weak viewer] in
            guard let self, let pane, let viewer, self.viewerOfView(in: pane) === viewer else { return false }
            return self.hasPicturesToSurvey(in: pane)
        }
        viewer.canCompare = { [weak self, weak pane, weak viewer] in
            guard let self, let pane, let viewer, self.viewerOfView(in: pane) === viewer else { return false }
            return self.viewerStrip(of: pane).pictures.count > 1
        }
        viewer.onFilmstripChoice = { [weak self, weak pane] index, click in
            guard let self, let pane else { return }
            self.filmstripChose(index, click: click, in: pane)
        }
        // The tags of the strip's places on screen, read as the lists read theirs (search results come without them).
        viewer.onFilmstripShown = { [weak self, weak pane, weak viewer] range in
            guard let self, let pane, let viewer, self.viewerOfView(in: pane) === viewer else { return }
            let entries = pane.content.entries
            let shown = range.clamped(to: entries.indices)
            pane.content.requestTags(for: entries[shown].map(\.path))
        }
        viewer.onFilmstripDrag = { [weak self, weak pane] index, event, selected in
            guard let self, let pane else { return false }
            return self.filmstripDragged(index, event: event, wasSelected: selected, in: pane)
        }
        viewer.onFilmstripOpen = { [weak self, weak pane] index in
            guard let self, let pane else { return }
            self.filmstripOpened(index, in: pane)
        }
        // The strip's empty part: the list's background menu (New Folder, Paste, View As, Sort By), as the list's own.
        viewer.onFilmstripBackgroundMenu = { [weak self, weak pane, weak viewer] in
            guard let self, let pane, let viewer, self.viewerOfView(in: pane) === viewer else { return nil }
            self.activate(pane)
            return pane.content.contextMenu(for: nil)
        }
        viewer.onFilmstripMenu = { [weak self, weak pane] index in
            guard let self, let pane else { return nil }
            return self.filmstripMenu(index, in: pane)
        }
        viewer.fileMenu = { [weak self, weak pane, weak viewer] path, own in
            guard let self, let pane, let viewer, pane.viewer === viewer else { return own }
            guard self.viewerOfView(in: pane) === viewer else {
                return self.contextMenus.viewerMenu(for: path, adding: own, viewer: viewer, in: pane)
            }
            // The Viewer view: the list's menu, for the selection in the one-file layout, for the picture clicked in
            // Compare and Survey, and for Survey's active picture shown alone after Return, as the keys act on it
            // (the owner, 2026-12-04).
            let content = pane.content
            guard let clicked = content.listedEntry(at: path) else { return own }
            let layout = viewer.layoutPicture != nil
            let selected = content.selection.paths.contains { samePath($0, path) }
            let entries = !layout && selected ? content.selectedEntries : [clicked]
            return self.contextMenus.viewerViewMenu(for: entries, target: path, adding: own, in: pane)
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
        // Beside the list the viewer covers the pane; the Viewer view's is the pane's view (`ViewerFolderPane`).
        if mode != .inPlace { pane.content.showViewer(viewer.view) { [weak viewer] in viewer?.keyboardView } }
        // The bars' look was told before the pane had the viewer: the status bar takes it now.
        pane.content.viewerChromeIsDark(viewer.chromeIsDark)
        commandsChanged()
        return viewer
    }

    /// Closes the viewer of `pane`, after asking about edits: the Viewer view goes back to the view the pane was in
    /// before; beside the list, the pane shows its folder again. False on Cancel.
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
        if viewerOfView(in: pane) === viewer {
            // A passing look gives way to the view the pane carries, nothing written; a Viewer view chosen to the view
            // before it, or with none (a folder that opens in it by its own view) to List.
            if pane.viewerIsPassing, pane.viewUnderLook != .viewer { return pane.leaveViewerPassing() }
            let before = pane.viewBeforeViewer.flatMap { $0 == .viewer ? nil : $0 } ?? .details
            pane.setMode(before)
            return
        }
        let hadKeyboard = viewer.hasKeyboard
        pane.viewer = nil
        pane.content.showViewer(nil)
        viewersChanged()
        if hadKeyboard || pane === activePane { focusPane(pane) }
        commandsChanged()
        notify(.panels)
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

    /// The active pane is a viewer beside the other pane's list.
    var activePaneShowsFile: Bool { besideViewer != nil }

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

    /// ⌘W while the active pane shows a file: the Viewer view gives way to the view before it, and a viewer beside the
    /// list closes, as Close Viewer does. False with none.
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
        // The Viewer view stays, as any view does: it shows the folder gone to.
        guard let viewer = pane.viewer, viewer.mode != .inPlace, !viewer.isDirty else { return }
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
        // Search results aren't brought back: nor is the Viewer view over them, whose file the folder may not list.
        if viewerOfView(in: pane) === viewer, pane.searchStore?.showsResults == true { return nil }
        if viewer.mode != .following && viewer.path == nil { return nil }
        return ViewerPreference(
            mode: viewer.mode, path: viewer.path, preview: viewer.showsPreview, editing: viewer.isEditing,
            before: viewer.mode == .inPlace ? pane.viewBeforeViewer : nil)
    }

    /// A pane comes back with the file it showed, read or edited as it was. A following viewer's file is selected
    /// again in the pane beside it, once that pane has read its folder, so the window opens showing what was being
    /// read. A following viewer's pane opened again beside a list in use (`beside`, Two Panes after it was closed)
    /// follows that list as it is now instead: it shows what the list selects, which keeps its selection.
    func restoreViewer(_ saved: ViewerPreference, in pane: BrowserPane, beside list: BrowserPane? = nil) {
        // A file in place of the folder, as an earlier version kept it: the Viewer view on it, once the folder is
        // read, the view the pane had the one Esc goes back to.
        if saved.mode == .inPlace {
            return restoreViewerView(saved, in: pane)
        }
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

    /// The pane saved in the Viewer view chosen as its view comes back in it; saved over another view (a passing look,
    /// or a file in place as an earlier version kept it) it comes back as a passing look over that view. A selection
    /// carried with the tab is kept, the file leading it.
    private func restoreViewerView(_ saved: ViewerPreference, in pane: BrowserPane) {
        if pane.shownViewMode != .viewer {
            pane.viewBeforeViewer = saved.before ?? pane.shownViewMode
            pane.showViewerPassing()
        } else if let before = saved.before {
            pane.viewBeforeViewer = before
        }
        guard let path = saved.path else { return }
        // The file read or edited as it was; the files after it as the pane's own choice has them, which its saved
        // settings bring back.
        if let viewer = viewerOfView(in: pane) {
            viewer.editingWhenShown = (path, saved.editing)
            viewer.setPreview(saved.preview)
        }
        pane.whenFirstReadFinished { [weak pane] read in
            guard read, let pane, pane.content.listedEntry(at: path) != nil else { return }
            let content = pane.content
            guard content.selection.paths.contains(where: { samePath($0, path) }) else {
                return content.select(paths: [path])
            }
            var selection = content.selection
            selection.leadPath = path
            content.selectionChanged(selection)
        }
    }

    /// File Trail renamed or moved items: each pane's viewer follows its file (`TextViewerController.follow`), and the
    /// Viewer view's selection its items, under their new names at once: Survey and Compare go on with them, rather
    /// than losing them until the folder read again lists them anew.
    /// An item moved out of the folder a Viewer view shows (Move to…, to the other pane) isn't followed there: it
    /// left, as one moved to the Trash leaves, the next file taking its place (`dropFromSelection`, `candidateLeft`).
    func viewersFollow(_ moves: [PathMove]) {
        for pane in panes {
            guard viewerOfView(in: pane) != nil else {
                pane.viewer?.follow(moves)
                continue
            }
            let folder = pane.shownFolderPath
            let moves =
                pane.searchRootPath != nil
                ? moves
                : moves.filter { move in
                    !samePath(NodePath.dirname(move.from), folder) || samePath(NodePath.dirname(move.to), folder)
                }
            guard !moves.isEmpty else { continue }
            pane.viewer?.follow(moves)
            let selection = pane.content.selection
            var next = selection
            next.paths = selection.paths.map { ExplorerTabs.followMovedPath($0, moves) }
            next.anchorPath = selection.anchorPath.map { ExplorerTabs.followMovedPath($0, moves) }
            next.leadPath = selection.leadPath.map { ExplorerTabs.followMovedPath($0, moves) }
            guard next != selection else { continue }
            // The names aren't listed until the folder is read again: the Viewer waits for that read to show them.
            pane.viewerWaitsForRead = true
            pane.content.selectionChanged(next)
        }
    }

    /// A pane finished its first read: the file a following viewer showed is selected again in the list beside it,
    /// if that list has it. Either way nothing waits any more, so no later read selects it.
    func viewerPaneRead(_ pane: BrowserPane) {
        if let path = viewerSelectsAfterRead, pane !== viewerPane {
            viewerSelectsAfterRead = nil
            if pane.content.listedEntry(at: path) != nil { pane.content.select(paths: [path]) }
        }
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

extension FTFileSystem.EntryKind {
    /// A file, an app or another package, or a link to a file: a stop of the viewer's steps, which pass folders over.
    var isViewableFile: Bool { self == .file || self == .symlinkFile || self == .bundle }
}
