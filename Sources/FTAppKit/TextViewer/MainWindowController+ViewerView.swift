// The Viewer view: the pane's selection shown large, one file, Compare's two or several items together, over a
// filmstrip of the folder's items that is the pane's list
import AppKit
import FTFileSystem
import FTFoundation
import UniformTypeIdentifiers

extension MainWindowController {
    /// The viewer of `pane`'s Viewer view, while it shows.
    func viewerOfView(in pane: BrowserPane) -> TextViewerController? {
        guard let viewer = pane.content.viewerPane?.viewer, pane.viewer === viewer else { return nil }
        return viewer
    }

    /// The viewer of the active pane's Viewer view.
    var viewerInView: TextViewerController? { viewerOfView(in: activePane) }

    // MARK: Making it

    /// The Viewer view's pane for `pane`: a viewer wired as every viewer is, whose file is the selection's lead. Made
    /// once for the pane (`buildViewerPane`, at a quiet moment after the pane shows, or now) and kept for its next
    /// Viewer views, put away meanwhile (`viewerPaneGone`): coming up costs no viewer made and laid out anew.
    func makeViewerPane(for pane: BrowserPane) -> ViewerFolderPane {
        let folderPane = keptViewerPane(of: pane) ?? buildViewerPane(for: pane)
        pane.keptViewer?.takenUp = true
        takeUp(folderPane.viewer, in: pane)
        return folderPane
    }

    /// The Viewer view's pane `pane` keeps, made by this window.
    func keptViewerPane(of pane: BrowserPane) -> ViewerFolderPane? {
        guard let kept = pane.keptViewer, kept.owner === self else { return nil }
        return kept.pane
    }

    /// Makes `pane`'s Viewer view's pane and its viewer, wired, and keeps them for the pane's Viewer views; nothing of
    /// them is the pane's until one comes up (`takeUp`).
    @discardableResult
    func buildViewerPane(for pane: BrowserPane) -> ViewerFolderPane {
        let viewer = makeViewer(in: pane)
        let folderPane = ViewerFolderPane(viewer: viewer)
        folderPane.onChange = { [weak self, weak pane] itemsChanged in
            guard let self, let pane else { return }
            // Names File Trail just gave the selected items wait for the folder read again that lists them.
            if pane.viewerWaitsForRead {
                guard itemsChanged else { return }
                pane.viewerWaitsForRead = false
            }
            self.viewerSelectionChanged(in: pane)
        }
        folderPane.onDetailsChange = { [weak self, weak pane] paths in
            guard let self, let pane else { return }
            self.viewerDetailsChanged(in: pane, paths: paths)
        }
        folderPane.dropFolder = { [weak pane, weak viewer] point in
            guard let pane, let viewer else { return nil }
            return Self.viewerDropFolder(at: point, viewer: viewer, content: pane.content)
        }
        folderPane.onFilesChange = { [weak viewer] paths in viewer?.filmstrip.filesChanged(paths) }
        folderPane.onPicturesChange = { [weak viewer] paths in
            viewer?.sidecarsChanged(paths.map(\.string))
        }
        pane.keptViewer = KeptViewer(pane: folderPane, owner: self)
        return folderPane
    }

    /// The folder files dragged over the Viewer view at `point` go into: a folder of the strip under the pointer, or the
    /// folder whose card shows; nil for the folder shown, wherever else they are let go.
    static func viewerDropFolder(
        at point: NSPoint, viewer: TextViewerController, content: ContentPaneController
    ) -> DirectoryEntry? {
        // A folder, or a link to one, as a list takes drops on its rows (an alias of a folder is no folder to drop into).
        func takes(_ entry: DirectoryEntry) -> Bool { entry.kind == .directory || entry.kind == .symlinkDirectory }
        if let index = viewer.filmstrip.index(atWindowPoint: point) {
            guard content.entries.indices.contains(index) else { return nil }
            let entry = content.entries[index]
            return takes(entry) ? entry : nil
        }
        // The card's folder over the card alone: the strip's empty part and the bar are the folder shown's.
        guard viewer.shownCard == .folder, viewer.cardContains(windowPoint: point), let path = viewer.path,
            let entry = content.listedEntry(at: path), takes(entry)
        else { return nil }
        return entry
    }

    /// An item of the strip dragged: the selection, where it was one of it before the press, else the item alone, as
    /// from a list (a picture pressed in Compare, which makes it the candidate beside the select, goes alone).
    func filmstripDragged(_ index: Int, event: NSEvent, wasSelected: Bool, in pane: BrowserPane) -> Bool {
        guard let viewer = viewerOfView(in: pane) else { return false }
        let content = pane.content
        guard content.entries.indices.contains(index) else { return false }
        let entry = content.entries[index]
        let carried =
            wasSelected && content.selection.paths.contains { samePath($0, entry.path) }
            ? content.selectedEntries : [entry]
        return content.dragHooks.beginDrag?(carried, event, viewer.filmstrip) ?? false
    }

    /// The Viewer view's pane went: another view shows the folder, after its edits were asked about.
    func viewerPaneGone(_ folderPane: ViewerFolderPane, of pane: BrowserPane) {
        guard pane.viewer === folderPane.viewer else { return }
        pane.viewer = nil
        // Kept for the pane's next Viewer view, holding nothing of what it showed meanwhile.
        folderPane.viewer.putAway()
        // A file it followed to a new name is the Viewer view's no longer, nor the order of what it showed together.
        pane.viewerFileMovedTo = nil
        pane.viewerWaitsForRead = false
        pane.severalOrder.forget()
        // The status bar says the folder's again, in the theme's look.
        pane.content.contentShell.pathBarRow.fileStatus = nil
        pane.content.viewerChromeIsDark(false)
        viewersChanged()
        commandsChanged()
        notify(.panels)
    }

    // MARK: Going in and out

    /// Space, Open in Viewer, and Return or a double-click set to Show in Viewer: the active pane shows its selection
    /// in the Viewer view, `lead` leading where it is selected; nothing selected, the Viewer view says so (the owner,
    /// 2026-12-05). It comes up once what it shows first is ready, in one go (`openViewerWhenReady`), and `then` runs
    /// once it has. False where it shows already.
    @discardableResult
    func viewFile(leading lead: String? = nil, then: (() -> Void)? = nil) -> Bool {
        let pane = activePane
        guard pane.shownViewMode != .viewer, pane.viewer == nil else { return false }
        let content = pane.content
        // The file asked for leads the selection, which stays as it is.
        if let lead, content.selection.paths.contains(where: { samePath($0, lead) }),
            content.selection.leadPath.map({ !samePath($0, lead) }) ?? true
        {
            content.selectionChanged(Self.leading(content.selection, with: lead))
        } else if lead == nil {
            startAtTheFirstPage(of: pane)
        }
        openViewerWhenReady(pane, then: then) { [weak self, weak pane] in
            guard let self, let pane else { return }
            self.enterViewerPassing(pane)
        }
        return true
    }

    /// Entering the Viewer view with more items selected than it has places: the first page shows, led by the first
    /// item selected in the list's order. ⌘A and a run selected leave the lead at their end, which would open on the
    /// last page.
    private func startAtTheFirstPage(of pane: BrowserPane) {
        let content = pane.content
        guard content.selection.paths.count > SeveralState.places, let state = severalState(of: pane), state.lead != 0
        else { return }
        content.selectionChanged(Self.leading(content.selection, with: state.selected[0]))
    }

    /// `pane` shows the Viewer view as a passing look (`BrowserPane.viewerIsPassing`), its view before the one Esc goes
    /// back to; the keyboard in it, as in a view switched to.
    private func enterViewerPassing(_ pane: BrowserPane) {
        pane.viewBeforeViewer = pane.shownViewMode
        pane.showViewerPassing()
        focusViewerView(of: pane)
    }

    /// Open in Viewer from a file's right-click menu: that file, selected first.
    func openInViewer(_ path: String) {
        activePane.content.select(paths: [path])
        viewFile()
    }

    /// `pane` shows the folder in `mode`. Into the Viewer view, the view it leaves is the one Esc and ✕ go back to;
    /// out of it, a file with edits not saved is asked about first, and Cancel keeps it.
    func switchView(of pane: BrowserPane, to mode: ExplorerViewMode) {
        // A view chosen while Space's Viewer view is being made ready wins over it.
        cancelViewerOpening(in: pane)
        // ⌘6 over a passing look makes it the pane's view, saved as any view chosen is; the view under the look, as it
        // is now (a folder's own, met since), is the one it closes to.
        if mode == .viewer, pane.viewerIsPassing {
            if pane.viewUnderLook != .viewer { pane.viewBeforeViewer = pane.viewUnderLook }
            return pane.setMode(.viewer)
        }
        guard mode != pane.shownViewMode else { return }
        if mode == .viewer {
            startAtTheFirstPage(of: pane)
            pane.viewBeforeViewer = pane.shownViewMode
            pane.setMode(mode)
            focusViewerView(of: pane)
            return
        }
        guard let viewer = viewerOfView(in: pane), viewer.isDirty else { return pane.setMode(mode) }
        Task { [weak self, weak pane] in
            guard await viewer.confirmLeave(), let self, let pane, self.viewerOfView(in: pane) === viewer else {
                return
            }
            pane.setMode(mode)
        }
    }

    /// Something other than a view switch is taking `pane`'s Viewer view away (a search starting or ending, a folder's
    /// or a tab's view taking effect): a file shown there with edits not saved is asked about first, the Viewer view
    /// staying meanwhile. True when there is nothing to ask and the caller goes on now; otherwise `leave` runs after
    /// Save or Don't Save, and `stay` after Cancel.
    func viewerViewMayGo(
        in pane: BrowserPane, leave: @escaping () -> Void, stay: @escaping () -> Void
    ) -> Bool {
        guard let viewer = viewerOfView(in: pane), viewer.isDirty else { return true }
        // Asked already: what asks again goes on once the answer is in, from where it is asked from.
        guard !viewerAsking else { return false }
        viewerAsking = true
        Task { [weak self, weak pane] in
            let leaves = await viewer.confirmLeave()
            guard let self else { return }
            self.viewerAsking = false
            guard let pane, self.viewerOfView(in: pane) === viewer else { return }
            if leaves { return leave() }
            stay()
            // The selection may have moved meanwhile (the folder read again): it names the file kept on screen again,
            // so nothing else is acted on.
            // Shown in the strip, not hidden by a filter, which selecting it would take off.
            if let kept = viewer.path, viewer.isDirty, self.viewerLead(of: pane).map({ !samePath($0, kept) }) ?? true,
                pane.content.position(of: kept) != nil
            {
                pane.content.select(paths: [kept])
            }
        }
        return false
    }

    /// The viewer of `pane`'s Viewer view takes the keyboard, in the active pane, as a view switched to does; the folder
    /// tree keeps it, as it keeps it from the other views.
    private func focusViewerView(of pane: BrowserPane) {
        guard pane === activePane, focusedPane != .tree, let viewer = viewerOfView(in: pane) else { return }
        window?.makeFirstResponder(viewer.keyboardView)
    }

    // MARK: What the selection shows

    /// The items of `pane`'s list the Viewer view shows: worked out again only once the list is another, so a step
    /// costs the same in a folder of thousands as in one of ten.
    func viewerStrip(of pane: BrowserPane) -> ViewerStrip {
        let list = pane.content.entries
        if let kept = pane.viewer?.strip, kept.isOf(list) { return kept }
        let content = pane.content
        // The tags as the pane knows them now, read again after a tag key or Tags… changed them.
        let made = ViewerStrip(list) { [weak content] entry in content?.tagColors(for: entry) ?? entry.tagColors ?? [] }
        pane.viewer?.strip = made
        return made
    }

    /// The item the selection leads with, which the viewer shows: its lead, or its first item.
    func viewerLead(of pane: BrowserPane) -> String? {
        let selection = pane.content.selection
        if let lead = selection.leadPath, selection.paths.contains(where: { samePath($0, lead) }) { return lead }
        return selection.paths.first
    }

    /// The selection or the list of `pane` changed, by whatever changed them: the Viewer view shows the selection as
    /// it is now, one item alone, several together (the owner, 2026-12-05), or nothing selected, which it says. Items
    /// that left the list leaving nothing selected (Move to Trash, another app took them) have the file that took their
    /// place selected, as a step would go on. A file with edits not saved is asked about before something else shows,
    /// several items too; Cancel selects it again.
    func viewerSelectionChanged(in pane: BrowserPane) {
        guard let viewer = viewerOfView(in: pane) else { return }
        if selectMovedFile(in: pane) { return }
        // The list as it was before this change, where an item that left stood.
        let before = viewer.strip
        let strip = viewerStrip(of: pane)
        let content = pane.content
        guard let lead = viewerLead(of: pane) else {
            // Selected after the list has settled, not in the middle of the change that left nothing selected. The
            // strip is drawn then, with the file chosen ringed, rather than ringing nothing for that moment.
            if content.selection.gapIndex != nil || !content.droppedByWrite.isEmpty {
                return selectFileSoon(in: pane)
            }
            if !viewer.isDirty {
                // Edits not saved of a file gone from the strip stay on screen, nothing selected (`selectFileSoon`).
                viewer.showNothingSelected(folderHasFiles: strip.hasFiles)
            }
            showStrip(of: viewer, in: pane)
            return
        }
        let several = severalState(of: pane)
        // Another item chosen over a file with edits not saved, or several in its place, listed or gone from the list
        // (another app moved it away, or deleted it, and nothing is selected in its place meanwhile: `selectFileSoon`).
        if viewer.isDirty, several != nil || !Self.isShown(lead, in: viewer) {
            return askBeforeLeaving(viewer, in: pane)
        }
        if viewer.isComparing || viewer.compareWhenShown != nil {
            if candidateLeft(viewer, in: pane, before: before) { return }
            compareSelectionChanged(viewer, in: pane, lead: lead)
        } else if let several {
            showSeveral(several, in: viewer, of: pane)
        } else if viewer.showsSeveral || viewer.showsNothing || !Self.isShown(lead, in: viewer) {
            let readAhead = pane.viewerReadAhead.flatMap { samePath($0.path, lead) ? $0 : nil }
            viewer.show(
                lead, focus: viewer.hasKeyboard || pane === activePane && focusedPane == .content,
                beginsPicture: content.listedEntry(at: lead).map(Self.isPictureFile) == true,
                read: readAhead?.file, reading: readAhead?.reading)
        }
        showStrip(of: viewer, in: pane)
    }

    /// Another app moved or renamed the file the Viewer view shows (`TextViewerController.onMoved`): the selection
    /// follows it where the list shows it, now or once the list is read again.
    func viewerFileMoved(in pane: BrowserPane, from old: String, to new: String) {
        guard viewerOfView(in: pane) != nil else { return }
        pane.viewerFileMovedTo = (old, new)
        _ = selectMovedFile(in: pane)
    }

    /// The file moved, as the list shows it under its new name: selected in place of its old name. True when it was,
    /// which shows it. A list read again without it (moved to another folder) forgets it.
    private func selectMovedFile(in pane: BrowserPane) -> Bool {
        guard let moved = pane.viewerFileMovedTo else { return false }
        let content = pane.content
        // Shown in the strip: a new name the filters hide is no item to select.
        guard content.position(of: moved.to) != nil else {
            // Read again with neither name: gone to another folder, or to a name the list doesn't show (a hidden one).
            if content.listedEntry(at: moved.from) == nil { pane.viewerFileMovedTo = nil }
            return false
        }
        pane.viewerFileMovedTo = nil
        let kept = content.selection.paths.filter { !samePath($0, moved.from) }
        var next = ContentSelection.of(
            ContentSelection.merged(entryPaths: content.entryPaths, current: kept, next: [moved.to]))
        next.leadPath = moved.to
        content.selectionChanged(next)
        return true
    }

    /// The tags or other details of the list's items changed, or a drag of files went over them: the strip, the card
    /// and the bar say them as they are now. Of known items, in the list as it was, the strip's tags change in place,
    /// its previews and its scroll kept, as a list draws its rows again; any item changing makes it again.
    private func viewerDetailsChanged(in pane: BrowserPane, paths: Set<DiskPath>?) {
        guard let viewer = viewerOfView(in: pane) else { return }
        let content = pane.content
        if let paths, let strip = viewer.strip, strip.isOf(content.entries) {
            let places = paths.compactMap { content.position(of: $0.string) }
            viewer.filmstrip.retag(strip.retag(places))
        } else {
            pane.viewer?.strip = nil
            showStrip(of: viewer, in: pane)
        }
        // A drag over a folder of the strip, or over the folder whose card shows: drawn as a list draws its target.
        let drop = content.dropTarget
        viewer.filmstrip.dropMark = drop.flatMap { target in
            content.position(of: target.path).map { ($0, target.state) }
        }
        viewer.showCardDrop(
            drop.flatMap { target in viewer.path.map { samePath($0, target.path) } == true ? target.state : nil })
        viewer.refreshChrome()
        viewer.labelPicture()
        viewer.lookSeveral()
    }

    /// Nothing selected in the Viewer view: once the change that left nothing selected is over, the file that took
    /// the place of those that went is selected, or the one before it from the end, or the list's first file.
    /// Those a write let go of (Move to Trash), still listed until the folder is read again, are passed over.
    private func selectFileSoon(in pane: BrowserPane) {
        let gone = pane.content.droppedByWrite
        guard pane.viewerFileSoonSkips == nil else {
            pane.viewerFileSoonSkips?.formUnion(gone)
            return
        }
        pane.viewerFileSoonSkips = gone
        DispatchQueue.main.async { [weak self, weak pane] in
            MainActor.assumeIsolated {
                guard let self, let pane else { return }
                let gone = pane.viewerFileSoonSkips ?? []
                pane.viewerFileSoonSkips = nil
                guard let viewer = self.viewerOfView(in: pane), pane.content.selection.isEmpty else { return }
                // The file shown, moved or renamed and found again meanwhile, is selected where it is now.
                if self.selectMovedFile(in: pane) { return }
                // Edits not saved of a file gone from the strip stay on screen with nothing selected, so the commands
                // act on no other file meanwhile; choosing one asks about them.
                if viewer.isDirty, let shown = viewer.path,
                    pane.content.position(of: shown) == nil || gone.contains(DiskPath(shown))
                {
                    return self.showStrip(of: viewer, in: pane)
                }
                // Still shown in the strip (not going, nor hidden by the filters, which selecting it would take off).
                if let shown = viewer.path, pane.content.position(of: shown) != nil, !gone.contains(DiskPath(shown)) {
                    return pane.content.select(paths: [shown])
                }
                let strip = self.viewerStrip(of: pane)
                guard let file = strip.file(near: pane.content.selection.gapIndex, skipping: gone) else {
                    // No file left (the last moved to the Trash, or the filters hiding every one, folders left): the
                    // Viewer says nothing is selected, the item gone no longer on screen.
                    viewer.showNothingSelected(folderHasFiles: strip.hasFiles)
                    return self.showStrip(of: viewer, in: pane)
                }
                pane.content.select(paths: [file])
            }
        }
    }

    /// The selection moved off a file whose edits aren't saved: Save, Don't Save or Cancel, once. Cancel selects the
    /// file again; otherwise the selection, as it is by then, shows.
    private func askBeforeLeaving(_ viewer: TextViewerController, in pane: BrowserPane) {
        guard !viewerAsking else { return }
        viewerAsking = true
        Task { [weak self, weak pane] in
            let leave = await viewer.confirmLeave()
            guard let self else { return }
            self.viewerAsking = false
            guard let pane, self.viewerOfView(in: pane) === viewer else { return }
            if leave {
                self.viewerSelectionChanged(in: pane)
            } else if let kept = viewer.path, pane.content.position(of: kept) == nil {
                // Gone from the strip: nothing is selected while its edits stay on screen, so nothing else is acted on.
                pane.content.selectionChanged(.empty)
            } else if let kept = viewer.path {
                pane.content.select(paths: [kept])
            }
        }
    }

    /// The selection as the viewer's own keys and clicks change it: a file with edits not saved is asked about
    /// first, and Cancel leaves the selection as it was.
    func changeViewerSelection(in pane: BrowserPane, to next: ContentSelection) {
        let content = pane.content
        // What is chosen now takes over from a file followed to a new name not listed yet, and from names given by a
        // write that the folder read again would list: what is chosen here is listed already.
        pane.viewerFileMovedTo = nil
        pane.viewerWaitsForRead = false
        // Edits not saved are asked about before another item shows, or several, or nothing.
        let lead = next.leadPath ?? next.paths.first
        guard let viewer = viewerOfView(in: pane), viewer.isDirty,
            next.paths.count > 1 || lead.map({ !Self.isShown($0, in: viewer) }) ?? true
        else { return content.selectionChanged(next) }
        Task { [weak self, weak pane] in
            guard await viewer.confirmLeave(), let self, let pane, self.viewerOfView(in: pane) === viewer else {
                return
            }
            pane.content.selectionChanged(next)
        }
    }

    /// The filmstrip shows the list, the lead ringed in the accent and the rest of the selection more lightly; the
    /// bar says where the file shown is among the folder's files, or among the selected ones; the files on either
    /// side of it are made ahead, those the way the last step went first.
    func showStrip(of viewer: TextViewerController, in pane: BrowserPane) {
        let content = pane.content
        let strip = viewerStrip(of: pane)
        // Compare waiting for its select to be read is Compare already: its candidate leads, its select marked.
        let comparing = viewer.isComparing || viewer.compareWhenShown != nil
        let lead = viewer.comparePath ?? viewer.compareWhenShown ?? viewer.path
        let current = lead.flatMap { content.position(of: $0) }
        let selected = content.selection.paths
        var members = IndexSet()
        for path in selected {
            guard let place = content.position(of: path), place != current else { continue }
            members.insert(place)
        }
        // Compare's select, marked as such (the owner, 2026-12-04), and ringed among the selection.
        let selectMark = comparing ? viewer.path.flatMap { content.position(of: $0) } : nil
        if let selectMark, selectMark != current { members.insert(selectMark) }
        viewer.showFilmstrip(strip, current: current, members: members, selectMark: selectMark)
        showViewerStatus(of: pane)
        // "3 of 12", or with several selected "2 of 5 selected": among the files the arrows step through. Compare's
        // candidate stepping through the folder's pictures, its select and it the selection, says its place in the
        // folder.
        let stepsAmongSelection = viewer.isComparing ? compareStepsAmongSelection(in: pane) : selected.count > 1
        // Several shown say their lead's place themselves: the selected files aren't sorted for nothing.
        let selectedFiles =
            stepsAmongSelection && !viewer.showsSeveral ? strip.placedFiles(among: selected, in: content) : nil
        let leadIndex = selectedFiles.flatMap { ViewerStrip.index(ofPlace: current, in: $0) }
        if let several = viewer.several, viewer.showsSeveral {
            // Several shown: the lead's place among every item selected, as ← and → go through them.
            viewer.position = (several.lead, several.selected.count)
            viewer.positionIsOfSelection = true
        } else if lead != nil, let files = selectedFiles {
            viewer.position = leadIndex.map { ($0, files.count) }
            viewer.positionIsOfSelection = true
        } else {
            viewer.position = current.flatMap { strip.fileRank(at: $0) }.map { ($0, strip.fileCount) }
            viewer.positionIsOfSelection = false
        }
        guard !viewer.showsSeveral, let current else {
            viewer.labelPicture()
            return
        }
        // Ahead in the direction the last step went, and behind, as far as Settings → General says.
        let memory = preferences.memoryForSpeed
        let around = selectedFiles?.map(\.path) ?? strip.files
        let index = selectedFiles == nil ? strip.fileRank(at: current) : leadIndex
        viewer.prepareAhead(
            index.map {
                PictureNeighbours.around(
                    $0, count: around.count, forward: viewer.lastStepForward, ahead: memory.filesAhead,
                    behind: memory.filesBehind)
            }?
            .map { around[$0] } ?? [], aheadCount: min(memory.filesAhead, max(0, around.count - 1)), memory: memory)
        viewer.labelPicture()
    }

    /// The status bar under the Viewer view: on its left what it says of the item on screen ("480 × 320 · 100%"), and
    /// on its right the selection's count and size, as every view's (the owner, 2026-12-05).
    func showViewerStatus(of pane: BrowserPane) {
        guard let viewer = pane.viewer else { return }
        let parts = [viewer.lastStatus ?? ""].filter { !$0.isEmpty }
        let content = pane.content
        // With nothing to say of what shows (no file, a folder's card): the folder's own status and path bar, as in
        // any view. Not while a file is read: the bar stays the file's, empty, rather than showing the folder's line
        // for that moment (the owner, 2026-12-05). Nor while several show, whose lead may be a picture, which has its
        // pixels to say, or another item, which has nothing: the bar stays theirs as the lead moves, not the path
        // coming and going at each step.
        guard !parts.isEmpty || viewer.isReadingFile || viewer.showsSeveral else {
            content.contentShell.pathBarRow.fileStatus = nil
            return
        }
        content.contentShell.pathBarRow.fileStatus = parts.joined(separator: " \u{00B7} ")
    }

    // MARK: Stepping

    /// Next File and Previous File (→ and ←, the bar's arrows), First File and Last File: the selection moves to the
    /// next or previous file of the list, folders passed over, the file selected alone; with several selected, the
    /// lead moves among the selected files, the selection kept, or with several shown among every item shown, across
    /// their pages. In Compare the candidate steps, past the select. Nothing selected, → selects the first file and ←
    /// the last. At an end the key beeps, as a list's arrows stop at its ends. False when it didn't step; `beeps` false
    /// for a step tried quietly.
    @discardableResult
    func stepFile(by step: Int, toEnd: Bool = false, beeps: Bool = true) -> Bool {
        guard let pane = panes.first(where: { viewerOfView(in: $0) != nil && $0.viewer === commandViewer }),
            let viewer = viewerOfView(in: pane)
        else { return false }
        guard let next = stepTarget(by: step, toEnd: toEnd, in: pane) else {
            if beeps { NSSound.beep() }
            return false
        }
        viewer.lastStepForward = step > 0
        changeViewerSelection(in: pane, to: next)
        return true
    }

    /// Whether Next File (`step` 1) or Previous File (-1) would step now, as `stepFile` would: for the command palette,
    /// which dims it where it wouldn't.
    func canStepFile(by step: Int, toEnd: Bool = false) -> Bool {
        guard let pane = panes.first(where: { viewerOfView(in: $0) != nil && $0.viewer === commandViewer }) else {
            return false
        }
        return stepTarget(by: step, toEnd: toEnd, in: pane) != nil
    }

    /// The selection a step of `step` makes in `pane`'s Viewer view; nil where it can't step.
    private func stepTarget(by step: Int, toEnd: Bool, in pane: BrowserPane) -> ContentSelection? {
        guard let viewer = viewerOfView(in: pane) else { return nil }
        let content = pane.content
        let strip = viewerStrip(of: pane)
        let selection = content.selection
        if viewer.isComparing, let select = viewer.path, let candidate = viewer.comparePath {
            guard compareStepsAmongSelection(in: pane) else {
                // Among the folder's pictures, from the candidate's place: the selection is the select and the next.
                guard let target = compareStep(by: step, toEnd: toEnd, from: candidate, past: select, in: pane) else {
                    return nil
                }
                return ContentSelection(
                    paths: Self.inListOrder([select, target], in: content), anchorPath: select, leadPath: target)
            }
            let pictures = strip.placedPictures(among: selection.paths, in: content)
            guard let index = ViewerStrip.index(ofPlace: content.position(of: candidate), in: pictures) else {
                return nil
            }
            var target = toEnd ? (step > 0 ? pictures.count - 1 : 0) : index + step
            // The select stays, so the step goes past it: inward from an end.
            if pictures.indices.contains(target), samePath(pictures[target].path, select) {
                target += toEnd ? -step.signum() : step.signum()
            }
            guard pictures.indices.contains(target), target != index else { return nil }
            return Self.leading(selection, with: pictures[target].path)
        }
        // Several shown: the lead among every item selected, across their pages.
        if let several = viewer.several, viewer.showsSeveral {
            let target = toEnd ? (step > 0 ? several.selected.last : several.selected.first) : several.lead(by: step)
            guard let target, !samePath(target, several.leadPath) else { return nil }
            return Self.leading(selection, with: target)
        }
        // Nothing selected: the first file, or the last, as a list's arrows begin.
        guard let lead = viewerLead(of: pane) else {
            return strip.endFile(last: step < 0).map { .single($0) }
        }
        if selection.paths.count > 1 {
            let files = strip.placedFiles(among: selection.paths, in: content)
            // From a lead that isn't a file (a folder selected with them), the first or the last file.
            let index =
                ViewerStrip.index(ofPlace: content.position(of: lead), in: files) ?? (step > 0 ? -1 : files.count)
            let target = toEnd ? (step > 0 ? files.count - 1 : 0) : index + step
            guard files.indices.contains(target), target != index else { return nil }
            return Self.leading(selection, with: files[target].path)
        }
        guard let place = content.position(of: lead),
            let target = toEnd ? strip.endFile(last: step > 0) : strip.file(from: place, by: step),
            !samePath(target, lead)
        else { return nil }
        return .single(target)
    }

    /// Where Compare's candidate steps among the folder's pictures: the next or previous picture from `candidate`'s
    /// place, or the first or last, past `select`, which stays; nil past an end. It goes from the candidate's place,
    /// so a step costs the same in a folder of thousands.
    private func compareStep(
        by step: Int, toEnd: Bool, from candidate: String, past select: String, in pane: BrowserPane
    ) -> String? {
        let content = pane.content
        let strip = viewerStrip(of: pane)
        let way = step > 0 ? 1 : -1
        var target: String?
        if toEnd {
            target = way > 0 ? strip.pictures.last : strip.pictures.first
            if let end = target, samePath(end, select), let place = content.position(of: end) {
                target = strip.picture(from: place, by: -way)
            }
        } else if let place = content.position(of: candidate) {
            target = strip.picture(from: place, by: way)
            if let next = target, samePath(next, select), let at = content.position(of: next) {
                target = strip.picture(from: at, by: way)
            }
        }
        guard let target, !samePath(target, candidate) else { return nil }
        return target
    }

    /// `selection` with `path`, one of its items, leading.
    static func leading(_ selection: ContentSelection, with path: String) -> ContentSelection {
        var next = selection
        next.leadPath = path
        return next
    }

    /// `paths` in the order the list shows them.
    static func inListOrder(_ paths: [String], in content: ContentPaneController) -> [String] {
        // Each place looked up once, not at every comparison: a selection of thousands is sorted at each follow.
        paths.map { (path: $0, place: content.position(of: $0) ?? .max) }.sorted { $0.place < $1.place }.map(\.path)
    }

    // MARK: The filmstrip

    /// A click in the filmstrip on the item at `index`, as a list takes its clicks (the owner, 2026-12-05): a plain
    /// click selects it alone, selected already or not, and shows it; ⌘ adds it to the selection or takes it out; ⇧
    /// selects the run from the anchor. The strip chooses what is selected; a click on an item's place among several
    /// shown moves the lead.
    func filmstripChose(_ index: Int, click: FilmstripClick, in pane: BrowserPane) {
        guard let viewer = viewerOfView(in: pane) else { return }
        let content = pane.content
        let entries = content.entries
        guard entries.indices.contains(index) else { return }
        let chosen = entries[index].path
        defer { if pane === activePane { window?.makeFirstResponder(viewer.keyboardView) } }
        let paths = content.entryPaths
        let selection = content.selection
        switch click {
        case .toggle: changeViewerSelection(in: pane, to: selection.toggled(entryPaths: paths, path: chosen))
        case .extend: changeViewerSelection(in: pane, to: selection.extended(entryPaths: paths, to: chosen))
        case .plain: changeViewerSelection(in: pane, to: .single(chosen))
        }
    }

    /// A double-click in the filmstrip (`index`, the place of its second click): the item its first click selected, a
    /// folder, opens, the pane staying in the Viewer view; a file is shown already.
    func filmstripOpened(_ index: Int, in pane: BrowserPane) {
        // The item the first click chose, which leads the selection: the strip may have glided under the pointer
        // between the clicks, to bring that item into view.
        guard let lead = viewerLead(of: pane), let entry = pane.content.listedEntry(at: lead), entry.isDirectoryLike
        else { return }
        activate(pane)
        // Going there asks about edits not saved first, as any way to another folder does.
        go(to: entry.path)
    }

    /// A right-click in the filmstrip on the item at `index`: as in a list, an item not selected is selected first,
    /// alone, and the menu is the list's for what is selected.
    func filmstripMenu(_ index: Int, in pane: BrowserPane) -> NSMenu? {
        guard let viewer = viewerOfView(in: pane) else { return nil }
        let content = pane.content
        let entries = content.entries
        guard entries.indices.contains(index) else { return nil }
        let chosen = entries[index]
        if !content.selection.paths.contains(where: { samePath($0, chosen.path) }) {
            // A file with edits not saved is asked about first, and the menu waits for another right-click.
            if viewer.isDirty {
                changeViewerSelection(in: pane, to: .single(chosen.path))
                return nil
            }
            content.selectionChanged(.single(chosen.path))
        }
        return contextMenus.filmstripMenu(for: chosen, in: pane)
    }

    // MARK: Selecting in the Viewer

    /// ⌘A in the Viewer view: every file the strip shows, the file shown leading.
    func selectAllInViewer(of pane: BrowserPane) {
        let content = pane.content
        content.applyPendingFilter()
        let files = viewerStrip(of: pane).files
        guard !files.isEmpty else { return }
        let lead = viewerLead(of: pane).flatMap { lead in files.first { samePath($0, lead) } } ?? files[0]
        changeViewerSelection(in: pane, to: ContentSelection(paths: files, anchorPath: files[0], leadPath: lead))
    }

    /// Deselect All in the Viewer view: nothing selected, as in every view, which the Viewer says (the owner,
    /// 2026-12-05).
    func deselectAllInViewer(of pane: BrowserPane) {
        guard !pane.content.selection.isEmpty else { return }
        changeViewerSelection(in: pane, to: .empty)
    }

    /// Invert Selection in the Viewer view: the items not selected, the first file among them leading; with every
    /// item selected, nothing, as Deselect All leaves it.
    func invertSelectionInViewer(of pane: BrowserPane) {
        let content = pane.content
        content.applyPendingFilter()
        var next = content.selection.inverted(entryPaths: content.entryPaths)
        guard !next.isEmpty else { return deselectAllInViewer(of: pane) }
        if let file = viewerStrip(of: pane).files(among: next.paths, in: content).first { next.leadPath = file }
        changeViewerSelection(in: pane, to: next)
    }

    /// ⇧→ and ⇧←: the selection runs from its anchor to the next or previous file from its lead, as a list's ⇧ and an
    /// arrow do (the owner, 2026-12-05): of any kind, folders passed over as the arrows pass them, and with no count
    /// but the folder's; the Viewer shows what is selected. Nothing selected, the first file or the last. False at an
    /// end.
    @discardableResult
    func extendViewerSelection(forward: Bool, in pane: BrowserPane) -> Bool {
        guard viewerOfView(in: pane) != nil else { return false }
        let content = pane.content
        let strip = viewerStrip(of: pane)
        let selection = content.selection
        guard let lead = viewerLead(of: pane), let place = content.position(of: lead) else {
            guard let first = strip.endFile(last: !forward) else { return false }
            changeViewerSelection(in: pane, to: .single(first))
            return true
        }
        let way = forward ? 1 : -1
        var target = strip.file(from: place, by: way)
        // Back toward the anchor the run ends at it, whatever kind of item it is (a folder ⇧→ began on), not past it.
        if let anchor = selection.anchorPath, let anchorPlace = content.position(of: anchor),
            anchorPlace != place, (anchorPlace - place).signum() == way,
            target.flatMap({ content.position(of: $0) }).map({ ($0 - anchorPlace).signum() == way }) ?? true
        {
            target = anchor
        }
        guard let target else { return false }
        changeViewerSelection(in: pane, to: selection.extended(entryPaths: content.entryPaths, to: target))
        return true
    }

    // MARK: Compare

    /// Whether Compare's candidate steps among the selected pictures, three or more of them, rather than among the
    /// folder's, the selection following the select and the candidate.
    func compareStepsAmongSelection(in pane: BrowserPane) -> Bool {
        let content = pane.content
        var found = 0
        for path in content.selection.paths where content.listedEntry(at: path).map(Self.isPictureEntry) == true {
            found += 1
            if found == 3 { return true }
        }
        return false
    }

    static func isPictureEntry(_ entry: DirectoryEntry) -> Bool {
        !entry.isDirectoryLike && PictureReader.isPicture(extension: entry.fileExtension)
    }

    /// A picture file itself, not a link or an alias of one, nor a package or a folder named like a picture: its picture
    /// can be begun before the file is read, by the path the list gives it.
    static func isPictureFile(_ entry: DirectoryEntry) -> Bool {
        // A name the viewer reads as text (an SVG) is shown as text, whatever kind macOS gives it.
        entry.kind == .file && PictureReader.isPicture(extension: entry.fileExtension)
            && TextLanguage.detect(fileName: entry.name) == .plainText
    }

    /// Whether `path` is one of the pictures `content` lists: a file with a picture's extension, not a folder named
    /// like one.
    static func isListedPicture(_ path: String, in content: ContentPaneController) -> Bool {
        content.listedEntry(at: path).map(isPictureEntry) == true
    }

    /// C, or View ▸ Compare, in the Viewer view: Compare begins, or ends. With two pictures or more selected, the
    /// picture shown is the select and the selected picture after it the candidate (from the list, the first and the
    /// second); with one, the picture after it in the folder (before it, from the last) is the candidate, and the
    /// selection becomes the two. The candidate leads the selection.
    func compare(_ begins: Bool, in pane: BrowserPane) {
        guard let viewer = viewerOfView(in: pane) else { return }
        let content = pane.content
        guard begins else {
            // The selection shows as it is: the candidate, its lead, alone, or several together.
            viewer.compareWhenShown = nil
            return viewerSelectionChanged(in: pane)
        }
        // Begun over a file with edits not saved (a text leading two pictures selected), they are asked about first.
        if viewer.isDirty {
            Task { [weak self, weak pane] in
                guard await viewer.confirmLeave(), let self, let pane, self.viewerOfView(in: pane) === viewer else {
                    return
                }
                self.compare(true, in: pane)
            }
            return
        }
        let strip = viewerStrip(of: pane)
        let selected = strip.pictures(among: content.selection.paths, in: content)
        let select: String
        let candidate: String
        let next: ContentSelection
        if selected.count >= 2 {
            // The picture shown stays on the left as the select, as C has it, and the selected picture after it is
            // the candidate (the one before it from the last); a lead not among them, the first two. With several
            // shown, the lead is the picture shown.
            if let shown = viewer.path, let index = selected.firstIndex(where: { samePath($0, shown) }) {
                select = shown
                candidate = selected[index + 1 < selected.count ? index + 1 : index - 1]
            } else {
                (select, candidate) = (selected[0], selected[1])
            }
            next = Self.leading(content.selection, with: candidate)
        } else {
            guard let shown = viewer.path, Self.isListedPicture(shown, in: content),
                let place = content.position(of: shown),
                let other = strip.picture(from: place, by: 1) ?? strip.picture(from: place, by: -1)
            else { return NSSound.beep() }
            (select, candidate) = (shown, other)
            next = ContentSelection(
                paths: Self.inListOrder([select, candidate], in: content), anchorPath: select, leadPath: candidate)
        }
        guard beginCompare(select: select, candidate: candidate, in: viewer) else { return NSSound.beep() }
        content.selectionChanged(next)
        showStrip(of: viewer, in: pane)
    }

    /// Compare shows `select` on the left and `candidate` on the right: at once over the select drawn already, or once
    /// its picture is read.
    /// False where the select, read already, can't be drawn (a picture that fails, one Quick Look shows): no Compare.
    private func beginCompare(select: String, candidate: String, in viewer: TextViewerController) -> Bool {
        // Several shown read no file of their own: the select is shown, and Compare begins once it is read.
        if !Self.isShown(select, in: viewer) || viewer.showsSeveral {
            viewer.show(select, focus: viewer.hasKeyboard)
            viewer.compareWhenShown = candidate
        } else if viewer.shownBodyIsPicture, viewer.showsPicture || viewer.pictures.main.path != nil {
            viewer.beginCompare(candidate: candidate)
        } else if viewer.file == nil {
            // Still being read: Compare begins once it is drawn.
            viewer.compareWhenShown = candidate
        } else {
            return false
        }
        return true
    }

    /// The selection changed in Compare: the candidate is the lead, which steps there; a lead that isn't a picture,
    /// the select itself, or a select no longer selected ends Compare, and the Viewer shows the selection as it is
    /// then: the lead alone, or several together.
    private func compareSelectionChanged(_ viewer: TextViewerController, in pane: BrowserPane, lead: String) {
        let content = pane.content
        guard let select = viewer.path, content.selection.paths.contains(where: { samePath($0, select) }),
            !samePath(lead, select), Self.isListedPicture(lead, in: content)
        else {
            viewer.compareWhenShown = nil
            if viewer.isComparing { viewer.endCompareQuietly() }
            if let several = severalState(of: pane) {
                showSeveral(several, in: viewer, of: pane)
            } else if !Self.isShown(lead, in: viewer) {
                viewer.show(lead, focus: viewer.hasKeyboard)
            }
            return
        }
        if !viewer.isComparing {
            // Begun once the select is read: the candidate it begins with is the lead now.
            viewer.compareWhenShown = lead
        } else if let candidate = viewer.comparePath, !samePath(candidate, lead) {
            viewer.stepCompare(to: lead)
        }
    }

    /// Compare's candidate left the list (moved to the Trash, or taken by another app), its select still selected: the
    /// next picture takes its place, or the one before it from the last, among the selected pictures where Compare
    /// steps among them, as a step would go; with none, Compare ends on the select. True when it took this change.
    private func candidateLeft(_ viewer: TextViewerController, in pane: BrowserPane, before: ViewerStrip?) -> Bool {
        let content = pane.content
        // Gone from the list, or being taken away by a write, which lets go of it before the list is read again.
        guard viewer.isComparing, let candidate = viewer.comparePath,
            content.position(of: candidate) == nil || content.droppedByWrite.contains(DiskPath(candidate)),
            let select = viewer.path, content.selection.paths.contains(where: { samePath($0, select) }),
            let place = (before ?? viewerStrip(of: pane)).place(of: candidate)
        else { return false }
        let before = before ?? viewerStrip(of: pane)
        // Compare stepped among the selection while three pictures or more were selected, the candidate one of them,
        // whether or not the change took it out of the selection already.
        let selected = Set(content.selection.paths.map(DiskPath.init))
        let others = content.selection.paths.lazy.filter { path in
            !samePath(path, candidate) && content.listedEntry(at: path).map(Self.isPictureEntry) == true
        }.count
        let among = others + 1 >= 3
        func usable(_ path: String) -> Bool {
            !samePath(path, select) && Self.isListedPicture(path, in: content) && content.position(of: path) != nil
                && !content.droppedByWrite.contains(DiskPath(path))
                && (!among || selected.contains(DiskPath(path)))
        }
        guard let next = before.item(after: place, where: usable) ?? before.item(before: place, where: usable) else {
            viewer.endCompareQuietly()
            content.selectionChanged(.single(select))
            showStrip(of: viewer, in: pane)
            return true
        }
        content.selectionChanged(
            among
                ? Self.leading(content.selection, with: next)
                : ContentSelection(
                    paths: Self.inListOrder([select, next], in: content), anchorPath: select, leadPath: next))
        // Stepped here, not by the change: the candidate, still listed until the folder is read again, finds itself
        // gone again in the change, which makes the same selection and so none.
        if viewer.isComparing, let shown = viewer.comparePath, !samePath(shown, next) { viewer.stepCompare(to: next) }
        showStrip(of: viewer, in: pane)
        return true
    }

    /// S and ⇧S: Make Select makes the candidate the select and the picture after it the candidate, the old select
    /// leaving Compare; with no picture after the candidate it beeps, the two left as they are, as → stops at the
    /// last. Swap changes the two round. The candidate leads the selection; stepping among the folder's pictures, the
    /// selection is the two.
    func moveCompare(_ move: CompareMove, in pane: BrowserPane) {
        guard let viewer = viewerOfView(in: pane), let moved = compareMoved(move, in: pane) else {
            return NSSound.beep()
        }
        let content = pane.content
        viewer.showComparing(select: moved.select, candidate: moved.candidate)
        content.selectionChanged(
            compareStepsAmongSelection(in: pane)
                ? Self.leading(content.selection, with: moved.candidate)
                : ContentSelection(
                    paths: Self.inListOrder([moved.select, moved.candidate], in: content), anchorPath: moved.select,
                    leadPath: moved.candidate))
        showStrip(of: viewer, in: pane)
    }

    /// Whether Make Select would move Compare's two now: where it wouldn't, its button and menu items are dimmed, as
    /// Next File's are at the last file.
    func canMakeSelect(in pane: BrowserPane) -> Bool { compareMoved(.makeSelect, in: pane) != nil }

    /// Compare's select and candidate after `move` in `pane`; nil outside Compare or where the move has nowhere to go.
    private func compareMoved(_ move: CompareMove, in pane: BrowserPane) -> (select: String, candidate: String)? {
        guard let viewer = viewerOfView(in: pane), viewer.isComparing, let select = viewer.path,
            let candidate = viewer.comparePath
        else { return nil }
        let content = pane.content
        let strip = viewerStrip(of: pane)
        let pictures =
            compareStepsAmongSelection(in: pane)
            ? strip.pictures(among: content.selection.paths, in: content) : strip.pictures
        return move.apply(select: select, candidate: candidate, pictures: pictures, same: samePath)
    }

    // MARK: Several shown together

    /// The items `pane` selects shown together, its page and lead, while two or more are selected and listed (the
    /// owner, 2026-12-05): in the list's order, those its filters hide left out. Nil for fewer.
    func severalState(of pane: BrowserPane) -> SeveralState? {
        let content = pane.content
        let selected = content.selection.paths
        guard selected.count >= 2 else { return nil }
        let ordered = pane.severalOrder.ordered(selected, in: content.entryPaths) { content.position(of: $0) }
        return SeveralState(selected: ordered, lead: viewerLead(of: pane))
    }

    /// Shows `state` in `viewer`: each item of its page as a picture, a preview or an icon.
    private func showSeveral(_ state: SeveralState, in viewer: TextViewerController, of pane: BrowserPane) {
        let content = pane.content
        let entries = state.shown.compactMap { path -> ViewerPictures.SeveralEntry? in
            guard let entry = content.listedEntry(at: path) else { return nil }
            let picture = Self.isPictureEntry(entry)
            return ViewerPictures.SeveralEntry(
                path: path, isPicture: picture, kind: entry.iconEntry.kind,
                wantsPreview: !picture && Self.hasPreview(entry))
        }
        // The same page and lead, the same items: only their looks may have changed.
        if viewer.showsSeveral, viewer.several == state,
            viewer.pictures.pathsShown.elementsEqual(entries.map(\.path), by: samePath)
        {
            viewer.lookSeveral()
            return viewer.refreshChrome()
        }
        viewer.showSeveral(state, entries: entries)
    }

    /// Whether a preview may be made of `entry` that is no picture, drawn at its shape among several shown: a PDF, a
    /// document, a presentation, a spreadsheet, text, a movie (the owner, 2026-12-05). A folder, an app, an archive, a
    /// disk image or a file of no kind known shows its icon.
    static func hasPreview(_ entry: DirectoryEntry) -> Bool {
        guard !entry.isDirectoryLike, entry.kind != .alias else { return false }
        guard let type = UTType(filenameExtension: entry.fileExtension) else { return false }
        if type.conforms(to: .archive) || type.conforms(to: .diskImage) || type.conforms(to: .executable)
            || type.conforms(to: .application) || type.conforms(to: .package)
        {
            return false
        }
        return [UTType.pdf, .presentation, .spreadsheet, .text, .rtf, .audiovisualContent, .image, .compositeContent]
            .contains { type.conforms(to: $0) }
    }

    /// The lead among several shown moves to `path` (a click on its place, the arrows, "and N more…"), the selection
    /// kept.
    func leadSeveral(with path: String, in pane: BrowserPane) {
        let content = pane.content
        guard content.selection.paths.contains(where: { samePath($0, path) }) else { return }
        if let lead = viewerLead(of: pane), samePath(lead, path) { return }
        changeViewerSelection(in: pane, to: Self.leading(content.selection, with: path))
    }

    /// ⌫ or a place's ✕ with several shown: the item leaves the selection, nothing done to its file. The lead taken out
    /// leaves its place to the item after it in the list, or before it from the last, as a picture culled gives way to
    /// the next: the page stays, and the next ⌫ takes out the item now where the ring is.
    func takeOutOfSelection(_ path: String, in pane: BrowserPane) {
        let content = pane.content
        guard content.selection.paths.contains(where: { samePath($0, path) }) else { return NSSound.beep() }
        var next = content.selection.toggled(entryPaths: content.entryPaths, path: path)
        if let state = severalState(of: pane), samePath(state.leadPath, path) {
            let place = state.lead
            let after = place + 1 < state.selected.count ? place + 1 : place - 1
            if state.selected.indices.contains(after) { next = Self.leading(next, with: state.selected[after]) }
        }
        changeViewerSelection(in: pane, to: next)
    }

    /// Whether `pane` selects two pictures or more, counted from the selection up to two: what Compare begins with.
    func selectsTwoPictures(in pane: BrowserPane) -> Bool {
        let content = pane.content
        guard content.selection.paths.count >= 2 else { return false }
        var found = 0
        for path in content.selection.paths where content.listedEntry(at: path).map(Self.isPictureEntry) == true {
            found += 1
            if found == 2 { return true }
        }
        return false
    }
}

/// The items of the list the Viewer view shows, in its order: the filmstrip's places, the files among them the arrows
/// step to, and the pictures Compare steps to. Worked out once for each list, so that a step, Compare's step and the
/// bar's state cost the same in a folder of thousands as in one of ten.
@MainActor
final class ViewerStrip {
    /// The list they were worked out from, kept so that a list made anew is told apart from it (`isOf`).
    private let list: [DirectoryEntry]
    /// For each item, its place among the files, or -1 for one the arrows pass over (a folder).
    private let ranks: [Int]
    /// The files' paths, in the list's order.
    let files: [String]
    /// The pictures among the files, in their order.
    private(set) lazy var pictures: [String] = files.filter(PictureReader.isPicture(path:))
    /// What the filmstrip shows of each item.
    private(set) lazy var filmstripItems: [FilmstripItem] = list.map {
        FilmstripItem(path: $0.path, icon: $0.iconEntry, tagColors: tagColors($0))
    }
    /// An item's tag colors, as the strip shows them.
    private let tagColors: (DirectoryEntry) -> [FinderTagColor]

    /// The items at `places` take their tags as they are now: those whose dots change, with them.
    func retag(_ places: [Int]) -> [(index: Int, colors: [FinderTagColor])] {
        var changed: [(index: Int, colors: [FinderTagColor])] = []
        for place in places where list.indices.contains(place) {
            let colors = tagColors(list[place])
            guard filmstripItems[place].tagColors != colors else { continue }
            filmstripItems[place].tagColors = colors
            changed.append((place, colors))
        }
        return changed
    }

    init(_ list: [DirectoryEntry], tagColors: @escaping (DirectoryEntry) -> [FinderTagColor] = { $0.tagColors ?? [] }) {
        self.list = list
        self.tagColors = tagColors
        var ranks: [Int] = []
        ranks.reserveCapacity(list.count)
        var files: [String] = []
        for entry in list {
            if Self.isStop(entry) {
                ranks.append(files.count)
                files.append(entry.path)
            } else {
                ranks.append(-1)
            }
        }
        self.ranks = ranks
        self.files = files
    }

    /// What the arrows stop at: a file, an app or another package, a link to a file, or an alias not known to lead to
    /// a folder. Folders are passed over.
    static func isStop(_ entry: DirectoryEntry) -> Bool { entry.kind.isViewableFile || entry.kind == .alias }

    var hasFiles: Bool { !files.isEmpty }
    var fileCount: Int { files.count }
    var count: Int { list.count }

    /// Whether these were worked out from `other`: the same array, not merely an equal one, which takes no longer to
    /// tell for thousands of items than for one.
    func isOf(_ other: [DirectoryEntry]) -> Bool {
        list.count == other.count
            && list.withUnsafeBufferPointer { kept in
                other.withUnsafeBufferPointer { kept.baseAddress == $0.baseAddress }
            }
    }

    /// The place among the files of the item at `index` of the list; nil for one passed over.
    func fileRank(at index: Int) -> Int? {
        ranks.indices.contains(index) && ranks[index] >= 0 ? ranks[index] : nil
    }

    /// The file `step` files from the item at `index` of the list, folders passed over; nil past an end.
    func file(from index: Int, by step: Int) -> String? {
        guard step != 0 else { return nil }
        var at = index + step.signum()
        var left = abs(step)
        while list.indices.contains(at) {
            if ranks[at] >= 0 {
                left -= 1
                if left == 0 { return list[at].path }
            }
            at += step.signum()
        }
        return nil
    }

    /// The picture after (`step` 1) or before (-1) the item at `index` of the list; nil past an end.
    func picture(from index: Int, by step: Int) -> String? {
        var at = index + step.signum()
        while list.indices.contains(at) {
            if ranks[at] >= 0, PictureReader.isPicture(path: list[at].path) { return list[at].path }
            at += step.signum()
        }
        return nil
    }

    /// The first or last file of the list.
    func endFile(last: Bool) -> String? { last ? files.last : files.first }

    /// The place of `path` in the list, by its bytes; a walk through it, for an item that left the list since.
    func place(of path: String) -> Int? { list.firstIndex { samePath($0.path, path) } }

    /// The first item after the place `index`, or the last before it, that `matches`.
    func item(after index: Int, where matches: (String) -> Bool) -> String? {
        list[min(list.count, index + 1)...].lazy.map(\.path).first(where: matches)
    }

    func item(before index: Int, where matches: (String) -> Bool) -> String? {
        list[..<max(0, min(index, list.count))].lazy.map(\.path).last(where: matches)
    }

    /// The file that took the place of those that left from `gap` (how many items came before them), or the one
    /// before it at the end; the first file with no gap.
    /// `gone`: items going (a write let go of them), still listed until the folder is read again, which `gap` doesn't
    /// count and which are passed over.
    func file(near gap: Int?, skipping gone: Set<DiskPath> = []) -> String? {
        guard gone.isEmpty else {
            var staying = 0
            var last: String?
            for (index, entry) in list.enumerated() where !gone.contains(DiskPath(entry.path)) {
                if ranks[index] >= 0 {
                    if staying >= (gap ?? 0) { return entry.path }
                    last = entry.path
                }
                staying += 1
            }
            return last
        }
        guard let gap, !list.isEmpty else { return files.first }
        let from = min(max(gap, 0), list.count - 1)
        if let at = (from..<list.count).first(where: { ranks[$0] >= 0 }) { return list[at].path }
        if let at = (0..<from).last(where: { ranks[$0] >= 0 }) { return list[at].path }
        return nil
    }

    /// The files among `paths`, in the list's order.
    func files(among paths: [String], in content: ContentPaneController) -> [String] {
        placedFiles(among: paths, in: content).map(\.path)
    }

    /// The files among `paths` with their places in the list, in the list's order: what a step finds its place in by
    /// the place of the file it is on (`index(ofPlace:in:)`), never comparing paths one by one, as a selection may hold
    /// thousands.
    func placedFiles(among paths: [String], in content: ContentPaneController) -> [(path: String, place: Int)] {
        paths.compactMap { path in content.position(of: path).map { (path: path, place: $0) } }
            .filter { fileRank(at: $0.place) != nil }
            .sorted { $0.place < $1.place }
    }

    /// The pictures among `paths`, in the list's order.
    func pictures(among paths: [String], in content: ContentPaneController) -> [String] {
        placedPictures(among: paths, in: content).map(\.path)
    }

    /// The pictures among `paths` with their places, in the list's order.
    func placedPictures(among paths: [String], in content: ContentPaneController) -> [(path: String, place: Int)] {
        placedFiles(among: paths, in: content).filter { PictureReader.isPicture(path: $0.path) }
    }

    /// Where the item at `place` is among `placed`, in the list's order: found by halving, nil for none.
    static func index(ofPlace place: Int?, in placed: [(path: String, place: Int)]) -> Int? {
        guard let place else { return nil }
        var low = 0
        var high = placed.count
        while low < high {
            let middle = (low + high) / 2
            if placed[middle].place < place { low = middle + 1 } else { high = middle }
        }
        return low < placed.count && placed[low].place == place ? low : nil
    }
}
