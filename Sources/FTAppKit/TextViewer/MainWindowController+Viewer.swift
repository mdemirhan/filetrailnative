// A pane's Viewer view: the file its selection leads with, or, with Follow, what the other pane selects (Open in Other
// Pane on a file)
import AppKit
import FTFileSystem
import FTFoundation
import UniformTypeIdentifiers

extension MainWindowController {
    /// The item the selection leads with in `pane`.
    private func leadPath(of pane: BrowserPane) -> String? {
        let selection = pane.content.selection
        return selection.leadPath ?? selection.paths.first
    }

    /// The one file selected in the active pane, when it is one a viewer shows: what Open in Other Pane shows there.
    var selectedViewableFile: String? { selectedFile(of: activePane) }

    // MARK: Open in Viewer

    /// Reveal in Folder, from the Viewer view: the pane goes back to the view it was in before, the file selected in
    /// it (after asking about edits), its folder opened first where the pane shows search results.
    func revealFileShown(_ path: String) {
        let pane = activePane
        guard pane.viewer != nil else { return revealSearchResult(path) }
        Task { [weak self] in
            guard let self, await self.closeViewer(in: pane) else { return }
            guard pane.content.listedEntry(at: path) != nil, pane.searchRootPath == nil else {
                activate(pane)
                return revealSearchResult(path)
            }
            pane.content.select(paths: [path])
            focusPane(pane)
        }
    }

    /// The tags of the file at `path`, as the lists know them now: the viewer's own pane's first.
    private func tags(of path: String, in pane: BrowserPane) -> (colors: [FinderTagColor], names: [String]) {
        ([pane] + panes.filter { $0 !== pane }).lazy.compactMap { $0.content.tagsNow(at: path) }.first ?? ([], [])
    }

    /// Tags were read again in a pane: every viewer's bar says its file's as they are now.
    func viewersTagsRead() {
        for pane in panes {
            guard let viewer = pane.viewer else { continue }
            viewer.refreshChrome()
            // The tags on the pictures too: Info over the picture, Compare's panels, the dots of several shown.
            viewer.labelPicture()
            viewer.lookSeveral()
        }
    }

    /// Whether something is at `path` that isn't a folder.
    private static func isFile(_ path: String) -> Bool {
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && !isFolder.boolValue
    }

    // MARK: Links in Markdown's Preview

    /// A link clicked in the Preview of `viewer`, the viewer of `pane`. A web page or an email address opens in the
    /// app the system has for it. A file is selected and shown at the heading the link names, its own folder opened
    /// first if it is in another, a step of Back; a Viewer view following the other pane stops following it. A folder
    /// opens in the pane as a step of Back, and a package is selected in its folder, never opened. One that isn't there
    /// says so, as does one the folder doesn't show. A file with edits not saved is asked about first.
    func openLink(_ link: MarkdownLink, from viewer: TextViewerController, in pane: BrowserPane) {
        switch link {
        case .heading:
            return
        case .other(let url):
            openFile(url)
        case .disk(let path, let heading):
            // The file the link was clicked in: another one shown meanwhile, or the viewer put away, doesn't follow it.
            let showing = viewer.showingNumber
            Task { [weak self] in
                let found = await BlockingWork.run { () -> (path: String, isFolder: Bool)? in
                    let named = DiskPath(path).itemAsOnDisk().string
                    var isFolder: ObjCBool = false
                    guard FileManager.default.fileExists(atPath: named, isDirectory: &isFolder) else { return nil }
                    return (named, isFolder.boolValue)
                }
                guard let self, pane.viewer === viewer, viewer.showingNumber == showing else { return }
                guard let found else { return self.showLinkMissing(path) }
                // A file in the folder shown that it doesn't list says so before the edits are asked about.
                if !found.isFolder, samePath(DiskPath(found.path).parent.string, pane.shownFolderPath),
                    pane.searchRootPath == nil, pane.content.listedEntry(at: found.path) == nil
                {
                    return self.showLinkNotShown(found.path)
                }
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
        let parent = DiskPath(path).parent.string
        // In its own folder, gone to first where the pane shows another, or search results: a step of Back, the Viewer
        // view staying there over the folder's own view; selected, and shown at its heading. Following the other pane
        // would take it away again.
        guard samePath(parent, pane.shownFolderPath), pane.searchRootPath == nil else {
            viewer.follows = false
            let notShown: () -> Void = { [weak self] in self?.showLinkNotShown(path) }
            let atHeading: () -> Void = { [weak self, weak pane] in
                guard let heading, let self, let pane, let viewer = self.viewerOfView(in: pane) else { return }
                viewer.show(path, focus: true, heading: heading)
            }
            selectInViewerView(path, of: pane, keepsViewer: true, missing: notShown, then: atHeading)
            return
        }
        viewer.follows = false
        guard pane.content.listedEntry(at: path) != nil else { return showLinkNotShown(path) }
        viewer.show(path, focus: true, heading: heading)
        pane.content.select(paths: [path])
    }

    /// The file a link leads to is there, but the folder doesn't list it: hidden, or a sidecar folded into its picture.
    private func showLinkNotShown(_ path: String) {
        showNotice(
            title: "The Linked File Isn\u{2019}t Shown",
            message:
                "\u{201C}\(NodePath.basename(path))\u{201D} is in this folder, but the folder doesn\u{2019}t show it: it is hidden, or a sidecar shown with its picture."
        )
    }

    private func showLinkMissing(_ path: String) {
        showNotice(
            title: "The Linked Item Can\u{2019}t Be Found",
            message:
                "\u{201C}\(NodePath.basename(path))\u{201D} isn\u{2019}t there. It may have been moved or deleted, or be on a disk or a server that isn\u{2019}t connected."
        )
    }

    /// The sidecars of the pictures at `paths` changed on disk, as a pane's folder read again found: each viewer of
    /// the window that shows one of them, its filmstrip or the items it shows together show it anew, whichever pane's list told.
    func sidecarsChanged(_ paths: [String]) {
        for pane in panes { pane.viewer?.sidecarsChanged(paths) }
    }

    // MARK: In the other pane

    /// The pane that shows what `pane` selects: the other of two panes, in the Viewer view with Follow on.
    private func follower(of pane: BrowserPane) -> BrowserPane? {
        guard showsTwoPanes, let other = panes.first(where: { $0 !== pane }),
            viewerOfView(in: other)?.follows == true
        else { return nil }
        return other
    }

    /// Whether `path` leads the selection of `pane`.
    private func leads(_ path: String, in pane: BrowserPane) -> Bool {
        leadPath(of: pane).map { samePath($0, path) } ?? false
    }

    /// Whether `follower` selects what `source` selects already, led by the same item: nothing to follow.
    private func mirrors(_ source: BrowserPane, in follower: BrowserPane) -> Bool {
        let (from, to) = (source.content.selection, follower.content.selection)
        guard from.paths.count == to.paths.count else { return false }
        guard let lead = leadPath(of: source) else { return to.paths.isEmpty }
        return leads(lead, in: follower) && Set(from.paths.map(DiskPath.init)) == Set(to.paths.map(DiskPath.init))
    }

    /// `follower` shows what `source` selects, as the Viewer shows a selection: the same items, led by the same one, in
    /// their folder (gone to first); nothing, saying so, where `source` selects nothing (the owner, 2026-12-05). Edits
    /// not saved there are asked about first, as any change of its selection asks.
    private func showFollowed(_ source: BrowserPane, in follower: BrowserPane) {
        guard !mirrors(source, in: follower) else { return }
        guard let lead = leadPath(of: source) else {
            follower.followedSourceLead = nil
            return changeViewerSelection(in: follower, to: .empty)
        }
        // Another set of more than twelve opens on its first page, as the Viewer view does on entering: ⌘A leaves the
        // lead on the last item. Within the same set, the lead moved is followed to its page; told again unmoved, it
        // moves nothing.
        let paths = source.content.selection.paths
        let sameSet =
            paths.count == follower.content.selection.paths.count
            && Set(paths.map(DiskPath.init)) == Set(follower.content.selection.paths.map(DiskPath.init))
        if sameSet, let followed = follower.followedSourceLead, samePath(followed, lead) { return }
        follower.followedSourceLead = lead
        selectInViewerView(
            lead, of: follower, following: true, along: paths,
            leadsWithFirst: paths.count > SeveralState.places && !sameSet)
    }

    /// `pane` shows the Viewer view: entered as a passing look over the view it shows, where it shows another (a
    /// list Open in Other Pane is sent to, or a folder's own view having won as the pane arrived), the view it shows
    /// the one Esc goes back to.
    private func enterViewerView(_ pane: BrowserPane) {
        guard viewerOfView(in: pane) == nil else { return }
        pane.viewBeforeViewer = pane.shownViewMode
        pane.showViewerPassing()
    }

    /// `pane`'s Viewer view follows the other pane, or not. One pane follows the other at most: turned on in one, it
    /// goes off in the other, so neither sends back what it was sent.
    private func link(_ pane: BrowserPane, follows: Bool) {
        guard let viewer = viewerOfView(in: pane) else { return }
        viewer.follows = follows
        if follows, let other = panes.first(where: { $0 !== pane }) { viewerOfView(in: other)?.follows = false }
    }

    /// Open in Other Pane on a file: the other pane shows it in the Viewer view, selected in its own folder, following
    /// this pane's selection from then on as its Follow says. With one pane, the second opens first, as it does for a
    /// folder. The keyboard stays here. A path through a link is known by the folder the disk has it in, as the
    /// folder's listing names its items. A file there with edits not saved is asked about first, and Cancel leaves
    /// the pane as it was; an item the pane doesn't list (a sidecar its Viewer folds) beeps.
    func openFileInOtherPane(_ path: String) {
        let source = activePane
        let target = otherPane ?? openSecondPane(reopening: false)
        focusPane(source)
        Task { [weak self, weak target, weak source] in
            let item = await BlockingWork.run { DiskPath(path).itemAsOnDisk().string }
            guard let self, let target, self.panes.contains(where: { $0 === target }) else { return }
            if let viewer = self.viewerOfView(in: target), viewer.isDirty, !Self.isShown(item, in: viewer) {
                guard await viewer.confirmLeave(), self.panes.contains(where: { $0 === target }) else { return }
            }
            // A Viewer view there already stays over the folder's own view, as for Follow.
            let keeps = self.viewerOfView(in: target) != nil
            self.selectInViewerView(item, of: target, keepsViewer: keeps, missing: { NSSound.beep() }) {
                [weak self, weak target, weak source] in
                guard let self, let target else { return }
                self.enterViewerView(target)
                self.link(target, follows: target.viewerDefaults.follows)
                if let source, self.panes.contains(where: { $0 === source }) { self.focusPane(source) }
                self.notify(.panels)
            }
        }
    }

    /// `pane` selects the item at `path`, with those of `along` it lists there, `path` leading (the first of them in the
    /// list's order with `leadsWithFirst`): in its folder, gone to
    /// first where it shows another (a step of its Back), after asking about edits not saved; once the folder is read,
    /// in a pane still reading it (a second pane just opened on it). `then` runs once it is selected; `missing` when
    /// the pane, there, doesn't list it. Nothing for a pane that didn't arrive (Cancel to the edits' question, a folder
    /// that couldn't be read). `following`: its Viewer view stays over a folder's own view there
    /// (`BrowserPane.viewerStaysIn`).
    private func selectInViewerView(
        _ path: String, of pane: BrowserPane, following: Bool = false, keepsViewer: Bool = false,
        along: [String] = [], leadsWithFirst: Bool = false, missing: (() -> Void)? = nil, then: (() -> Void)? = nil
    ) {
        let folder = ExplorerTabs.parentDirectoryPath(path) ?? pane.shownFolderPath
        // Results shown in the Viewer view as their own view: it goes on over the folder as a passing look, as leaving
        // results keeps a look, and stops being one where the pane doesn't arrive.
        var madeLook = false
        let viewBefore = pane.viewBeforeViewer
        var followsThere = false
        if !samePath(folder, pane.shownFolderPath) || pane.searchRootPath != nil {
            var history = HistoryMove.push
            if following || keepsViewer, pane.searchStore?.showsResults == true, !pane.viewerIsPassing,
                pane.shownViewMode == .viewer, pane.carriedMode != .viewer
            {
                pane.viewBeforeViewer = pane.carriedMode
                pane.viewerIsPassing = true
                madeLook = true
            }
            if keepsViewer { pane.viewerStaysIn = DiskPath(folder) }
            if following {
                pane.viewerStaysIn = DiskPath(folder)
                if pane.followedTo == DiskPath(pane.folderPath), pane.searchRootPath == nil { history = .replace }
                followsThere = true
            }
            pane.go(to: folder, history: history, cause: .command)
        }
        // Nothing for a pane closed meanwhile (Two Panes), which may still finish its read.
        pane.whenNavigationSettles { [weak self, weak pane] in
            // Arrived or not (Cancel to the edits' question, a folder that couldn't be read): a later navigation there
            // is another's.
            if following || keepsViewer { pane?.viewerStaysIn = nil }
            if madeLook, let pane, pane.searchStore?.showsResults == true {
                pane.viewerIsPassing = false
                pane.viewBeforeViewer = viewBefore
            }
            guard let self, let pane, self.panes.contains(where: { $0 === pane }), pane.searchRootPath == nil,
                samePath(folder, pane.shownFolderPath)
            else { return }
            // Arrived where Follow took it: the next folder it follows to takes this one's place in Back.
            if followsThere { pane.followedTo = DiskPath(folder) }
            guard pane.content.listedEntry(at: path) != nil else {
                missing?()
                return
            }
            // Following, an item the pane's filters hide leaves the pane on its own selection, its filters kept.
            if following, pane.content.position(of: path) == nil { return }
            let content = pane.content
            let others = along.filter { !samePath($0, path) && content.position(of: $0) != nil }
            if others.isEmpty {
                content.select(paths: [path])
            } else {
                let paths = Self.inListOrder(others + [path], in: content)
                content.selectionChanged(
                    ContentSelection(
                        paths: paths, anchorPath: paths.first, leadPath: leadsWithFirst ? paths.first : path))
            }
            then?()
        }
    }

    /// A tab view's viewer that follows: `pane` shows the Viewer view, read or edited as `setting` says, following
    /// what `list` selects, or on its own selection with Follow off. The keyboard stays in the list.
    func showTabViewViewer(_ setting: PaneViewer, in pane: BrowserPane, beside list: BrowserPane) {
        showTabViewViewerInPlace(setting, in: pane)
        guard viewerOfView(in: pane) != nil else { return }
        link(pane, follows: setting.follows)
        if setting.follows { showFollowed(list, in: pane) }
        focusPane(list)
        commandsChanged()
    }

    /// A tab view's viewer over the pane's own list: the pane shows its folder in the Viewer view, read or edited as
    /// `setting` says, the view it was in the one Esc goes back to. A Viewer view the pane shows already stays, with
    /// its file and its edits.
    func showTabViewViewerInPlace(_ setting: PaneViewer, in pane: BrowserPane) {
        guard pane.viewer == nil else {
            // On its own selection now, read or edited as the tab view says (its edits asked about before).
            viewerOfView(in: pane)?.follows = false
            // The folder's view keeping the Viewer's Read or Edit has the last word, as over the pane's own.
            let editing = pane.folderViewer?.editing ?? setting.editing
            if let viewer = viewerOfView(in: pane), viewer.isEditing != editing, !viewer.isDirty {
                viewer.setEditing(editing)
            }
            return
        }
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

    /// The selection of `pane` changed: the other pane, in the Viewer view with Follow on, selects the same items a
    /// moment after the last change, as the Info panel waits (`InfoMetrics.fetchDelay`), so holding an arrow key
    /// reads only where it stops; in its own folder, gone to first (`showFollowed`). A file there with edits not saved
    /// is asked about first, as any change of its selection asks; Cancel keeps it.
    func followSelection(of pane: BrowserPane) {
        guard let follower = follower(of: pane), !mirrors(pane, in: follower) else { return }
        viewerFollowNumber += 1
        follow(pane, number: viewerFollowNumber)
    }

    /// The follow of `pane`'s selection numbered `number`, a moment from now, if no later one came meanwhile. While a
    /// question is open (edits not saved), it waits for the answer, so no second question stacks on the first.
    private func follow(_ pane: BrowserPane, number: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + InfoMetrics.fetchDelay) { [weak self, weak pane] in
            MainActor.assumeIsolated {
                guard let self, let pane, number == self.viewerFollowNumber else { return }
                if self.viewerAsking || self.isDialogOpen { return self.follow(pane, number: number) }
                guard let follower = self.follower(of: pane) else { return }
                self.showFollowed(pane, in: follower)
            }
        }
    }

    /// Follow, in the bar of a Viewer view beside another pane: on shows what the other pane selects, from then on;
    /// off leaves the pane on its own selection. The pane's from then on: Open in Other Pane starts the same way.
    private func setFollow(_ on: Bool, viewer: TextViewerController) {
        guard let pane = panes.first(where: { $0.viewer === viewer }) else { return }
        // Turned on over a file's edits not saved, what the other pane selects taking its place (another file,
        // several, or nothing): asked first, and Cancel leaves Follow off.
        if on, viewer.isDirty, let source = panes.first(where: { $0 !== pane }), !mirrors(source, in: pane),
            source.content.selection.paths.count != 1
                || !(leadPath(of: source).map { Self.isShown($0, in: viewer) } ?? false)
        {
            Task { [weak self, weak viewer] in
                guard let viewer else { return }
                guard await viewer.confirmLeave() else { return }
                self?.setFollow(true, viewer: viewer)
            }
            return
        }
        pane.setViewSize { $0.viewerFollows = on }
        group?.tabChanged(self)
        link(pane, follows: on)
        if on, let source = panes.first(where: { $0 !== pane }) { showFollowed(source, in: pane) }
        commandsChanged()
        viewersChanged()
    }

    // MARK: The card

    /// The card's button, on the file it shows: what the command it names does. Extract takes the archive apart
    /// beside it, as File ▸ Extract does; Show Original selects the original in its folder, the Viewer view giving
    /// way to the view before first; the rest open the file
    /// as ⌘O does (an app launches, a disk image is mounted, a web link opens in the browser, any other file in its
    /// app).
    func runCardAction(_ card: ViewerCard, on path: String) {
        switch card {
        case .archive:
            guard let actions = writeActions, !actions.refuseWhileBusy(.operation(.extract)) else { return }
            Task { _ = await actions.extract([path]) }
        case .link:
            // The original is selected in a list: the Viewer view gives way to the view before first, as Reveal in
            // Folder does.
            let pane = activePane
            guard pane.viewer != nil else { return showOriginal(of: path) }
            Task { [weak self] in
                guard let self, await self.closeViewer(in: pane) else { return }
                self.showOriginal(of: path)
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

    // MARK: Making and closing

    /// The Viewer view's viewer of `pane`, made by the view itself (`makeViewerPane`).
    func makeViewer(in pane: BrowserPane) -> TextViewerController {
        let viewer = TextViewerController(
            settings: pane.viewerSettings(preferences), opensForEditing: pane.viewerDefaults.editing)
        _ = viewer.view
        viewer.filmstrip.iconStore = services.iconStore
        // Copy of Select Area's area says it is under way where it takes a while, then what it took, or that it
        // couldn't; the toast saying it was under way goes as it ends.
        var copyingToast: String?
        viewer.pictures.onAreaCopy = { [weak self] event in
            guard let toasts = self?.notifications?.toasts else { return }
            if event == .slow {
                if let shown = copyingToast { toasts.dismiss(shown) }
                copyingToast = toasts.push(.info, title: CopyContents.copyingTitle, message: nil)
                return
            }
            if let shown = copyingToast { toasts.dismiss(shown) }
            copyingToast = nil
            switch event {
            case .copied(let size):
                _ = toasts.push(
                    .success, title: CopyContents.copiedAreaTitle, message: CopyContents.copiedAreaMessage(size))
            case .failed: _ = toasts.push(.info, title: CopyContents.areaNotCopiedTitle, message: nil)
            case .slow, .dropped: break
            }
        }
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
        // Follow applies with two panes: the Viewer view shows what the other pane selects.
        viewer.canFollow = { [weak self] in self?.showsTwoPanes == true }
        // A picture in full screen has the screen to itself, the window's toolbar hidden, only in a pane alone.
        viewer.hasScreenToItself = { [weak self] in self?.showsTwoPanes == false }
        viewer.onStateChange = { [weak self, weak pane, weak viewer] in
            // A viewer put away, not the pane's now: nothing of the window's follows it (a theme changed meanwhile).
            guard let self, let pane, let viewer, pane.viewer === viewer else { return }
            self.commandsChangedSoon()
            self.viewersChanged()
            self.infoController?.viewerMayHaveChanged()
        }
        viewer.onSettingsChange = { [weak self, weak pane] settings in
            // The picture tools and the RAW options are the pane's, and the app's as chosen last, or the folder's
            // view's where it keeps the Viewer's; Read or Edit the same (`onEditingChosen`). The viewer's look is the
            // app's.
            guard let self else { return }
            // The tools and the pointer tool each go where their own line is kept.
            let shown = pane?.viewerSettings(self.preferences).pictureTools
            if let pane, let shown, settings.pictureTools.with(pointer: shown.pointer) != shown {
                if pane.folderViewKeeps(.pictureTools) {
                    pane.changeShownFolderView { $0.viewer?.pictureTools = settings.pictureTools }
                } else {
                    pane.changeOwnSettings {
                        $0.pictureTools = settings.pictureTools.with(pointer: $0.pictureTools.pointer)
                    }
                }
                self.group?.tabChanged(self)
            }
            if let pane, let shown, settings.pictureTools.pointer != shown.pointer {
                if pane.folderViewKeeps(.pointerTool) {
                    pane.changeShownFolderView { $0.viewer?.pointerTool = settings.pictureTools.pointer }
                } else {
                    pane.changeOwnSettings { $0.pictureTools.pointer = settings.pictureTools.pointer }
                }
                self.group?.tabChanged(self)
            }
            if let pane, settings.rawFiles != pane.viewerSettings(self.preferences).rawFiles {
                if pane.folderViewKeeps(.rawFiles) {
                    pane.changeShownFolderView { $0.viewer?.rawFiles = settings.rawFiles }
                } else {
                    pane.changeOwnSettings { $0.rawFiles = settings.rawFiles }
                }
                self.group?.tabChanged(self)
            }
            self.updatePreferences {
                let editing = $0.textViewerSettings.opensForEditing
                let tools = $0.textViewerSettings.pictureTools
                let raw = $0.textViewerSettings.rawFiles
                $0.textViewerSettings = settings
                $0.textViewerSettings.opensForEditing = editing
                $0.textViewerSettings.pictureTools = tools
                $0.textViewerSettings.rawFiles = raw
            }
        }
        viewer.onEditingChosen = { [weak self, weak pane] editing in
            guard let pane else { return }
            if pane.folderViewKeeps(.viewerEditing) {
                pane.changeShownFolderView { $0.viewer?.editing = editing }
            } else {
                pane.changeOwnSettings { $0.viewerEditing = editing }
            }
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
            viewer.position = nil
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
        // The background behind pictures, the Viewer view's own, which follows it; and the captions several shown take
        // from it.
        pane.content.onViewerLookChanged = { [weak pane] in
            guard let pane, let viewer = pane.viewer else { return }
            viewer.pictureBackground = pane.content.pictureBackground
            viewer.lookSeveral()
        }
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
        viewer.onSeveralLead = { [weak self, weak pane, weak viewer] path in
            guard let self, let pane, let viewer, self.viewerOfView(in: pane) === viewer else { return }
            self.leadSeveral(with: path, in: pane)
        }
        viewer.onSeveralTakeOut = { [weak self, weak pane, weak viewer] path in
            guard let self, let pane, let viewer, self.viewerOfView(in: pane) === viewer else { return }
            self.takeOutOfSelection(path, in: pane)
        }
        // The icon of an item shown with others that isn't a picture, as the lists draw it: from the window's store at
        // once where it is kept, else its kind's while it is read.
        viewer.pictures.iconOf = { [weak self, weak pane] path, ready in
            let fallback = NSWorkspace.shared.icon(
                for: UTType(filenameExtension: String(NodePath.extname(path).dropFirst())) ?? .data)
            guard let self, let store = self.services.iconStore, let entry = pane?.content.listedEntry(at: path) else {
                return fallback
            }
            let request = IconRequest(entry: entry.iconEntry)
            if case .image(let image) = store.lookup(request) { return image }
            store.load(request) { image in if let image { ready(image) } }
            return entry.isDirectoryLike ? NSWorkspace.shared.icon(for: .folder) : fallback
        }
        viewer.onExtendSelection = { [weak self, weak pane, weak viewer] forward in
            guard let self, let pane, let viewer, self.viewerOfView(in: pane) === viewer else { return false }
            return self.extendViewerSelection(forward: forward, in: pane)
        }
        // Over every kind of item, as ← and → step: text being read and a PDF too. Text being edited and the find bar
        // keep the keys, which select in them (`keyStaysWithText`). Nothing selected, one item is enough to begin.
        viewer.canExtendSelection = { [weak self, weak pane, weak viewer] in
            guard let self, let pane, let viewer, self.viewerOfView(in: pane) === viewer else { return false }
            let items = self.viewerStrip(of: pane).count
            return viewer.path == nil && viewer.shownCard != .folder ? items > 0 : items > 1
        }
        viewer.onCompareMove = { [weak self, weak pane, weak viewer] move in
            guard let self, let pane, let viewer, self.viewerOfView(in: pane) === viewer else { return }
            self.moveCompare(move, in: pane)
        }
        // The captions of several shown are Preview Grid's, as the pane keeps them (the results' own over search
        // results).
        viewer.placeCaptions = { [weak pane] in
            let look = pane?.content.previewLook ?? PreviewLook(caption: .name)
            return (look.caption, look.captionPlace)
        }
        viewer.pictures.lastZoom = { [weak pane] in pane?.viewerLastZoom }
        viewer.pictures.onZoomChosen = { [weak pane] zoom in pane?.viewerLastZoom = zoom }
        viewer.pictures.lastPlace = { [weak pane] in pane?.viewerLastPlace }
        viewer.pictures.onPlaceRested = { [weak pane] middle in pane?.viewerLastPlace = middle }
        viewer.listedSize = { [weak pane] path in
            guard let content = pane?.content, let entry = content.listedEntry(at: path) else { return nil }
            return content.sizeBytes(of: entry)
        }
        viewer.selectsTwoPictures = { [weak self, weak pane, weak viewer] in
            guard let self, let pane, let viewer, self.viewerOfView(in: pane) === viewer else { return false }
            return self.selectsTwoPictures(in: pane)
        }
        viewer.canCompare = { [weak self, weak pane, weak viewer] in
            guard let self, let pane, let viewer, self.viewerOfView(in: pane) === viewer else { return false }
            return self.viewerStrip(of: pane).pictures.count > 1
        }
        viewer.canMakeSelect = { [weak self, weak pane, weak viewer] in
            guard let self, let pane, let viewer, self.viewerOfView(in: pane) === viewer else { return false }
            return self.canMakeSelect(in: pane)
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
            guard let self, let pane, let viewer, self.viewerOfView(in: pane) === viewer else { return own }
            // The list's menu: for the selection, as a right-click on a selected item in a list, however many show,
            // Compare too (the owner, 2026-12-05); else for the item clicked.
            let content = pane.content
            guard let clicked = content.listedEntry(at: path) else { return own }
            let selected = content.selection.paths.contains { samePath($0, path) }
            let entries = selected ? content.selectedEntries : [clicked]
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
        takeUp(viewer, in: pane)
        return viewer
    }

    /// `viewer`, made now or kept from the pane's last Viewer view, is `pane`'s viewer, with what the pane and the app
    /// say now: the picture tools, Read or Edit, the background behind pictures, the memory to use, Show Next File After
    /// a Tag Key.
    func takeUp(_ viewer: TextViewerController, in pane: BrowserPane) {
        viewer.settings = pane.viewerSettings(preferences)
        viewer.opensForEditing = pane.viewerDefaults.editing
        viewer.readFile = readViewerFile
        viewer.pictureBackground = pane.content.pictureBackground
        viewer.showsNextAfterTagKey = preferences.selectNextAfterTagKey
        viewer.pictures.memory = preferences.memoryForSpeed
        pane.viewer = viewer
        // The bars' look was told before the pane had the viewer: the status bar takes it now.
        pane.content.viewerChromeIsDark(viewer.chromeIsDark)
        commandsChanged()
    }

    /// Closes the viewer of `pane`, after asking about edits: the Viewer view goes back to the view the pane was in
    /// before. False on Cancel.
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
        guard pane.viewer === viewer, viewerOfView(in: pane) === viewer else { return }
        // A passing look gives way to the view the pane carries, nothing written; the folder's own Viewer to the view
        // it closes to, the folder's view staying the Viewer; a Viewer view chosen to the view before it, else List.
        if pane.viewerIsPassing, pane.viewUnderLook != .viewer { return pane.leaveViewerPassing() }
        if pane.closeFolderViewer() { return }
        pane.setMode(pane.viewAfterViewer)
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
            // A window in the Dock comes out, so its question is seen: the tab group's, whichever of its tabs asks.
            if let group = tab.group, group.isMinimized { group.restore() }
            tab.window?.makeKeyAndOrderFront(nil)
            guard await tab.confirmLeavingViewers() else { return false }
        }
        return true
    }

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

    /// Esc with the keyboard in a viewer: in the find bar over its source the bar closes, and the viewer stays in Edit,
    /// or open in Read; held down, it does no more than its press did (`TextViewerController.escapeKey`).
    func viewerEscape(_ event: NSEvent) -> Bool {
        guard !isDialogOpen else { return false }
        return panes.contains { $0.viewer?.escapeKey(event) == true }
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

    /// ⌘W while the active pane is in the Viewer view: it gives way to the view before it, as Close Viewer does. False
    /// in any other view.
    func leaveViewerView() -> Bool {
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

    /// ⌘W closes the innermost thing first: a file a pane shows, then the pane, then the tab.
    func closePaneLeavingViewer() {
        if leaveViewerView() { return }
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
        // Come back and not read yet (a tab in the background): as it came back. Saying nothing is selected: with no
        // file, so it comes back saying so, following as it did.
        if viewer.path == nil, let back = pane.viewerComingBack { return back }
        guard viewer.path != nil || viewer.showsNothing else { return nil }
        return ViewerPreference(
            follows: viewer.follows, path: viewer.path, preview: viewer.showsPreview,
            editing: viewer.path != nil && viewer.isEditing, before: pane.viewBeforeViewer)
    }

    /// A pane comes back with the file it showed, read or edited as it was (`restoreViewerView`); a Viewer view that
    /// followed the other pane follows it again, showing what it selects now where the pane comes back beside another
    /// in use (`beside`, Two Panes after it was closed).
    func restoreViewer(_ saved: ViewerPreference, in pane: BrowserPane, beside list: BrowserPane? = nil) {
        restoreViewerView(saved, in: pane)
        if saved.follows, viewerOfView(in: pane) != nil {
            link(pane, follows: true)
            if let list, !mirrors(list, in: pane) { return showFollowed(list, in: pane) }
        }
        // A file an earlier version showed beside the other pane, in another folder than the pane's own: the pane goes
        // to it once it has read its own folder, the Viewer view staying over the other folder's own view.
        if let path = saved.path, let folder = ExplorerTabs.parentDirectoryPath(path),
            !samePath(folder, pane.folderPath)
        {
            pane.whenFirstReadFinished { [weak self, weak pane] _ in
                guard let self, let pane, self.panes.contains(where: { $0 === pane }) else { return }
                self.selectInViewerView(path, of: pane, keepsViewer: true)
            }
        }
    }

    /// The pane saved in the Viewer view chosen as its view comes back in it; saved over another view (a passing look)
    /// it comes back as a passing look over that view. A selection
    /// carried with the tab is kept, the file leading it.
    private func restoreViewerView(_ saved: ViewerPreference, in pane: BrowserPane) {
        if pane.shownViewMode != .viewer {
            pane.viewBeforeViewer = saved.before ?? pane.shownViewMode
            pane.showViewerPassing()
        } else if let before = saved.before {
            pane.viewBeforeViewer = before
        }
        // A folder's own view, met as the pane first reads it, leaves the Viewer view as it was saved, chosen or a look.
        if !pane.firstReadFinished {
            let folder = DiskPath(pane.folderPath)
            pane.viewerStaysIn = folder
            pane.viewerComingBack = saved
            pane.whenFirstReadFinished { [weak pane] _ in
                guard let pane else { return }
                if pane.viewerStaysIn == folder { pane.viewerStaysIn = nil }
                pane.viewerComingBack = nil
            }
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
    /// Viewer view's selection its items, under their new names at once: several shown and Compare go on with them, rather
    /// than losing them until the folder read again lists them anew.
    /// An item moved out of the folder a Viewer view shows (Move to…, to the other pane) isn't followed there: it
    /// left, as one moved to the Trash leaves, the next file taking its place (`dropFromSelection`, `candidateLeft`).
    func viewersFollow(_ moves: [PathMove]) {
        for pane in panes {
            guard viewerOfView(in: pane) != nil else { continue }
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
