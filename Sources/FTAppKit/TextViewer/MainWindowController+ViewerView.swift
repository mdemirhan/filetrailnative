// The Viewer view: the pane's selection shown large, one file, Compare's two or Survey's pictures, over a filmstrip
// of the folder's items that is the pane's list
import AppKit
import FTFileSystem
import FTFoundation

extension MainWindowController {
    /// The viewer of `pane`'s Viewer view, while it shows.
    func viewerOfView(in pane: BrowserPane) -> TextViewerController? {
        guard let viewer = pane.content.viewerPane?.viewer, pane.viewer === viewer else { return nil }
        return viewer
    }

    /// The viewer of the active pane's Viewer view.
    var viewerInView: TextViewerController? { viewerOfView(in: activePane) }

    // MARK: Making it

    /// The Viewer view's pane for `pane`: a viewer wired as every viewer is, whose file is the selection's lead.
    func makeViewerPane(for pane: BrowserPane) -> ViewerFolderPane {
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
        folderPane.onFilesChange = { [weak viewer] paths in
            guard let viewer else { return }
            viewer.sidecarsChanged(paths.map { $0.map(\.string) } ?? [])
        }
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
        // A file it followed to a new name is the Viewer view's no longer.
        pane.viewerFileMovedTo = nil
        // The status bar says the folder's again, in the theme's look.
        pane.content.contentShell.pathBarRow.fileStatus = nil
        pane.content.viewerChromeIsDark(false)
        viewersChanged()
        commandsChanged()
        notify(.panels)
    }

    // MARK: Going in and out

    /// Space, Open in Viewer, and Return or a double-click set to Show in Viewer: the active pane shows its selection
    /// in the Viewer view, the lead file large. A selection with no file in it (folders alone) has nothing to show,
    /// and nothing changes. False where nothing changed.
    @discardableResult
    func viewFile(leading lead: String? = nil) -> Bool {
        let pane = activePane
        guard pane.shownViewMode != .viewer, pane.viewer == nil else { return false }
        let content = pane.content
        let files = content.selectedEntries.filter(ViewerStrip.isStop)
        let wanted = lead.flatMap { lead in files.first { samePath($0.path, lead) } }
        guard let first = wanted ?? leadFile(among: files, of: content) else { return false }
        // The file shown leads the selection, which stays as it is.
        if content.selection.leadPath.map({ !samePath($0, first.path) }) ?? true {
            var selection = content.selection
            selection.leadPath = first.path
            content.selectionChanged(selection)
        }
        enterViewerPassing(pane)
        return true
    }

    /// `pane` shows the Viewer view as a passing look (`BrowserPane.viewerIsPassing`), its view before the one Esc goes
    /// back to; the keyboard in it, as in a view switched to.
    private func enterViewerPassing(_ pane: BrowserPane) {
        pane.viewBeforeViewer = pane.shownViewMode
        pane.showViewerPassing()
        focusViewerView(of: pane)
    }

    /// The selection's lead among `files`, the selected files, where it is one; else the first of them in the list's
    /// order.
    private func leadFile(among files: [DirectoryEntry], of content: ContentPaneController) -> DirectoryEntry? {
        if let lead = content.selection.leadPath, let file = files.first(where: { samePath($0.path, lead) }) {
            return file
        }
        return files.min { (content.position(of: $0.path) ?? .max) < (content.position(of: $1.path) ?? .max) }
    }

    /// Open in Viewer from a file's right-click menu: that file, selected first.
    func openInViewer(_ path: String) {
        activePane.content.select(paths: [path])
        viewFile()
    }

    /// `pane` shows the folder in `mode`. Into the Viewer view, the view it leaves is the one Esc and ✕ go back to;
    /// out of it, a file with edits not saved is asked about first, and Cancel keeps it.
    func switchView(of pane: BrowserPane, to mode: ExplorerViewMode) {
        // ⌘6 over a passing look makes it the pane's view, saved as any view chosen is.
        if mode == .viewer, pane.viewerIsPassing { return pane.setMode(.viewer) }
        guard mode != pane.shownViewMode else { return }
        if mode == .viewer {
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
    /// it is now. Nothing selected, a file of the list is selected, the one that took the place of those that went or
    /// the first, as the Viewer shows a file while there is one. A file with edits not saved is asked about before
    /// another shows; Cancel selects it again.
    func viewerSelectionChanged(in pane: BrowserPane) {
        guard let viewer = viewerOfView(in: pane) else { return }
        if selectMovedFile(in: pane) { return }
        // The list as it was before this change, where an item that left stood.
        let before = viewer.strip
        let strip = viewerStrip(of: pane)
        guard let lead = viewerLead(of: pane) else {
            // Selected after the list has settled, not in the middle of the change that left nothing selected.
            if strip.hasFiles {
                selectFileSoon(in: pane)
            } else if viewer.path != nil, !viewer.isDirty {
                viewer.show(nil)
            }
            showStrip(of: viewer, in: pane)
            return
        }
        // Another item chosen over a file with edits not saved, listed or gone from the list (another app moved it
        // away, or deleted it, and nothing is selected in its place meanwhile: `selectFileSoon`).
        if viewer.isDirty, !Self.isShown(lead, in: viewer) { return askBeforeLeaving(viewer, in: pane) }
        // Compare first: begun on Survey's active picture shown alone (Return, then C), a Survey waits behind it.
        if viewer.isComparing || viewer.compareWhenShown != nil {
            if candidateLeft(viewer, in: pane, before: before) { return }
            compareSelectionChanged(viewer, in: pane, lead: lead)
        } else if viewer.pictures.survey != nil {
            surveySelectionChanged(viewer, in: pane, lead: lead)
        } else if !Self.isShown(lead, in: viewer) {
            viewer.show(lead, focus: viewer.hasKeyboard || pane === activePane && focusedPane == .content)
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
        viewer.lookSurvey()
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
                    return
                }
                // Still shown in the strip (not going, nor hidden by the filters, which selecting it would take off).
                if let shown = viewer.path, pane.content.position(of: shown) != nil, !gone.contains(DiskPath(shown)) {
                    return pane.content.select(paths: [shown])
                }
                let strip = self.viewerStrip(of: pane)
                guard let file = strip.file(near: pane.content.selection.gapIndex, skipping: gone) else { return }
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
        // What is chosen now takes over from a file followed to a new name not listed yet.
        pane.viewerFileMovedTo = nil
        guard let viewer = viewerOfView(in: pane), viewer.isDirty,
            let lead = next.leadPath ?? next.paths.first, !Self.isShown(lead, in: viewer)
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
        let lead = viewer.surveyActivePath ?? viewer.comparePath ?? viewer.compareWhenShown ?? viewer.path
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
        let selectedFiles = stepsAmongSelection ? strip.placedFiles(among: selected, in: content) : nil
        let leadIndex = selectedFiles.flatMap { ViewerStrip.index(ofPlace: current, in: $0) }
        if lead != nil, let files = selectedFiles {
            viewer.position = leadIndex.map { ($0, files.count) }
            viewer.positionIsOfSelection = true
        } else {
            viewer.position = current.flatMap { strip.fileRank(at: $0) }.map { ($0, strip.fileCount) }
            viewer.positionIsOfSelection = false
        }
        guard !viewer.isSurveying, let current else {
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

    /// The status bar under the Viewer view: what it says of its file, and with several selected, how many are, as a
    /// list's says ("480 × 320 · 100% · 109 KB · 3 of 12 selected").
    func showViewerStatus(of pane: BrowserPane) {
        guard let viewer = pane.viewer else { return }
        var parts = [viewer.lastStatus ?? ""].filter { !$0.isEmpty }
        let content = pane.content
        if content.selection.paths.count > 1 {
            parts.append(
                StatusSummary.content(itemCount: content.entries.count, selectedCount: content.selection.paths.count))
        }
        // With nothing to say of what shows (no file, a folder's card): the folder's own status and path bar, as in
        // any view. Not while a file is read: the bar stays the file's, empty, rather than showing the folder's line
        // for that moment (the owner, 2026-12-05).
        guard !parts.isEmpty || viewer.isReadingFile else {
            content.contentShell.pathBarRow.fileStatus = nil
            return
        }
        content.contentShell.pathBarRow.fileStatus = parts.joined(separator: " \u{00B7} ")
    }

    // MARK: Stepping

    /// Next File and Previous File (→ and ←, the bar's arrows), First File and Last File: the selection moves to the
    /// next or previous file of the list, folders passed over, the file selected alone; with several selected, the
    /// lead moves among the selected files, the selection kept. In Compare the candidate steps, past the select; in
    /// Survey the arrows are its own. At an end the key beeps, as a list's arrows stop at its ends. False when it
    /// didn't step; `beeps` false for a step tried quietly.
    @discardableResult
    func stepFile(by step: Int, toEnd: Bool = false, beeps: Bool = true) -> Bool {
        guard let pane = panes.first(where: { viewerOfView(in: $0) != nil && $0.viewer === commandViewer }),
            let viewer = viewerOfView(in: pane)
        else { return false }
        guard !viewer.isSurveying, let next = stepTarget(by: step, toEnd: toEnd, in: pane) else {
            if beeps { NSSound.beep() }
            return false
        }
        // A step from Survey's active picture shown alone (Return) forgets the Survey waiting behind it.
        if viewer.pictures.survey != nil { viewer.leaveSurveyPictures(forget: true) }
        viewer.lastStepForward = step > 0
        changeViewerSelection(in: pane, to: next)
        return true
    }

    /// Whether Next File (`step` 1) or Previous File (-1) would step now, as `stepFile` would: for the command palette,
    /// which dims it where it wouldn't.
    func canStepFile(by step: Int, toEnd: Bool = false) -> Bool {
        guard let pane = panes.first(where: { viewerOfView(in: $0) != nil && $0.viewer === commandViewer }),
            viewerOfView(in: pane)?.isSurveying == false
        else { return false }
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
        guard let lead = viewerLead(of: pane) else { return nil }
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
        paths.sorted { (content.position(of: $0) ?? .max) < (content.position(of: $1) ?? .max) }
    }

    // MARK: The filmstrip

    /// A click in the filmstrip on the item at `index`, as a list takes its clicks: a plain click selects it alone
    /// and shows it, ⌘ adds it to the selection or takes it out, ⇧ selects the run from the anchor. In Compare a plain
    /// click on another picture makes it the candidate; in Survey on one of its pictures, the active one.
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
        case .toggle:
            growViewerSelection(in: pane, to: selection.toggled(entryPaths: paths, path: chosen))
            return
        case .extend:
            // Over pictures, to a picture: the pictures of the run, as ⇧→ and ⇧← make it.
            let anchor = selection.anchorPath ?? selection.leadPath ?? chosen
            let overPictures =
                viewer.pictures.survey != nil || viewer.isComparing
                || (viewerLead(of: pane).map { Self.isListedPicture($0, in: content) } == true
                    && Self.isListedPicture(anchor, in: content))
            guard overPictures, Self.isListedPicture(chosen, in: content) else {
                growViewerSelection(in: pane, to: selection.extended(entryPaths: paths, to: chosen))
                return
            }
            let run = Self.pictureRun(
                from: anchor, to: chosen, keeping: Set(selection.paths.lazy.map(DiskPath.init)), in: content)
            growViewerSelection(in: pane, to: ContentSelection(paths: run, anchorPath: anchor, leadPath: chosen))
            return
        case .plain:
            break
        }
        let selected = selection.paths.contains { samePath($0, chosen) }
        if viewer.isSurveying, selected, viewer.pictures.survey?.shows(chosen) == true {
            return changeViewerSelection(in: pane, to: Self.leading(selection, with: chosen))
        }
        if viewer.isComparing, let select = viewer.path {
            // What can't be the candidate (a folder, another kind of file, the select) is selected alone, which ends
            // Compare, as a click does in Survey.
            guard Self.isListedPicture(chosen, in: pane.content), !samePath(chosen, select) else {
                return changeViewerSelection(in: pane, to: .single(chosen))
            }
            if selected, compareStepsAmongSelection(in: pane) {
                return changeViewerSelection(in: pane, to: Self.leading(selection, with: chosen))
            }
            return changeViewerSelection(
                in: pane,
                to: ContentSelection(
                    paths: Self.inListOrder([select, chosen], in: content), anchorPath: select, leadPath: chosen))
        }
        changeViewerSelection(in: pane, to: .single(chosen))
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

    /// Deselect All in the Viewer view: the file shown alone, as the Viewer shows a file while there is one.
    func deselectAllInViewer(of pane: BrowserPane) {
        guard let lead = viewerLead(of: pane) else { return }
        changeViewerSelection(in: pane, to: .single(lead))
    }

    /// Invert Selection in the Viewer view: the items not selected, the first file among them leading; with every
    /// item selected, the file shown stays alone.
    func invertSelectionInViewer(of pane: BrowserPane) {
        let content = pane.content
        content.applyPendingFilter()
        var next = content.selection.inverted(entryPaths: content.entryPaths)
        guard !next.isEmpty else { return deselectAllInViewer(of: pane) }
        if let file = viewerStrip(of: pane).files(among: next.paths, in: content).first { next.leadPath = file }
        changeViewerSelection(in: pane, to: next)
    }

    /// ⇧→ and ⇧←: the selection runs from its anchor to the next or previous file, as a list's ⇧ and an arrow do.
    /// Over a picture, Compare's or Survey's, the run's far end moves by a picture, the other files between passed over
    /// and not put in (`pictureRun`): away from the anchor the next picture comes in, toward it the end's goes, as
    /// Survey grew and shrank before the selection was its; what was selected apart from the run stays. False at an
    /// end, and in Survey at six pictures.
    @discardableResult
    func extendViewerSelection(forward: Bool, in pane: BrowserPane) -> Bool {
        guard let viewer = viewerOfView(in: pane) else { return false }
        let content = pane.content
        let strip = viewerStrip(of: pane)
        let selection = content.selection
        guard let lead = viewerLead(of: pane), let place = content.position(of: lead) else { return false }
        let way = forward ? 1 : -1
        // Pictures' run where it began on a picture (or Compare or Survey shows); else the list's, as from a card.
        let anchorsOnPicture = selection.anchorPath.map { Self.isListedPicture($0, in: content) } ?? true
        guard
            viewer.pictures.survey != nil || viewer.isComparing
                || (Self.isListedPicture(lead, in: content) && anchorsOnPicture)
        else {
            guard let target = strip.file(from: place, by: way) else { return false }
            return growViewerSelection(in: pane, to: selection.extended(entryPaths: content.entryPaths, to: target))
        }
        // The run is the anchor's: the stretch around it whose pictures are all selected, the other files in it passed
        // over whether selected or not, out to its last picture after it, or else before it, from an anchor that isn't
        // a picture too (a folder ⇧→ began on). A picture ⌘-clicked in apart from it isn't of it, and stays as it is.
        let selected = Set(selection.paths.lazy.map(DiskPath.init))
        let anchor = selection.anchorPath.flatMap { selected.contains(DiskPath($0)) ? $0 : nil } ?? lead
        guard let anchorPlace = content.position(of: anchor) else { return false }
        let listed = content.entryPaths
        func runEnd(by step: Int) -> Int? {
            var at = anchorPlace + step
            var end: Int?
            while listed.indices.contains(at) {
                if Self.isPictureEntry(content.entries[at]) {
                    guard selected.contains(DiskPath(listed[at])) else { break }
                    end = at
                }
                at += step
            }
            return end
        }
        let endPlace = runEnd(by: 1) ?? runEnd(by: -1) ?? anchorPlace
        let end = listed[endPlace]
        let target: String?
        if endPlace == anchorPlace || (endPlace > anchorPlace) == forward {
            // Away from the anchor: the next picture comes in, those selected on the way passed over.
            var at = endPlace
            var next: String?
            repeat {
                next = strip.picture(from: at, by: way)
                at = next.flatMap { content.position(of: $0) } ?? at
            } while next.map { selected.contains(DiskPath($0)) } == true
            target = next
        } else {
            // Toward it: the end's picture goes, the end coming to the next picture of the run on the way.
            var at = endPlace
            var next: String?
            repeat {
                next = strip.picture(from: at, by: way)
                at = next.flatMap { content.position(of: $0) } ?? at
            } while next.map { !samePath($0, anchor) && !selected.contains(DiskPath($0)) } == true
            target = next
        }
        guard let target else { return false }
        // Outside the run, what was put in apart from it stays.
        let run = Set(
            ContentSelection.rangePaths(entryPaths: listed, anchor: anchor, target: end).lazy.map(DiskPath.init))
        let apart = selection.paths.filter { !run.contains(DiskPath($0)) }
        let grown = Self.pictureRun(from: anchor, to: target, keeping: selected, in: content)
        return growViewerSelection(
            in: pane,
            to: ContentSelection(
                paths: ContentSelection.merged(entryPaths: listed, current: grown, next: apart), anchorPath: anchor,
                leadPath: target))
    }

    /// The run from `anchor` to `target` as the Viewer's gestures make it over pictures: its pictures, the anchor, and
    /// what of it was selected already. The other files it passes over aren't put in, so the strip rings what Survey
    /// shows (the owner, 2026-12-05: a run over pictures selected the files between, ringed with Survey's pictures).
    static func pictureRun(
        from anchor: String, to target: String, keeping selected: Set<DiskPath>, in content: ContentPaneController
    ) -> [String] {
        ContentSelection.rangePaths(entryPaths: content.entryPaths, anchor: anchor, target: target).filter {
            samePath($0, anchor) || selected.contains(DiskPath($0)) || isListedPicture($0, in: content)
        }
    }

    /// The selection grown or shrunk by the Viewer's own gestures, ⇧→ and ⇧← and a ⌘- or ⇧-click in the strip:
    /// over a picture, Compare's or Survey's, Survey shows the pictures selected once there are two, the lead active,
    /// as it grew from the picture shown before the selection was its (the owner, 2026-12-04: "they grow the
    /// selection, and Survey shows it"); one left shows alone. Survey shows six at most: a seventh is refused, with a
    /// beep, while it shows. False when nothing changed.
    @discardableResult
    func growViewerSelection(in pane: BrowserPane, to next: ContentSelection) -> Bool {
        guard let viewer = viewerOfView(in: pane) else { return false }
        let content = pane.content
        let strip = viewerStrip(of: pane)
        let pictures = strip.pictures(among: next.paths, in: content)
        let surveying = viewer.pictures.survey != nil
        if surveying, pictures.count > SurveyLayout.most,
            pictures.count > strip.pictures(among: content.selection.paths, in: content).count
        {
            NSSound.beep()
            return false
        }
        let overPicture = surveying || viewer.isComparing || viewer.shownBodyIsPicture
        // Survey waiting behind its active picture shown alone (Return) shows again, grown or shrunk.
        if surveying, !viewer.isSurveying { viewer.leaveSurveyPictures(forget: true) }
        guard overPicture, viewer.pictures.survey == nil, pictures.count >= 2, !viewer.isDirty else {
            changeViewerSelection(in: pane, to: next)
            return true
        }
        // Into Survey, shown before the selection changes so the selection finds it showing: Compare's two and the
        // picture shown alone grow into it, the lead active, or the first picture where the lead isn't one.
        if viewer.isComparing { viewer.endCompareQuietly() }
        viewer.compareWhenShown = nil
        var state = SurveyState(chosen: pictures)
        let lead = next.leadPath.flatMap { lead in state.place(of: lead) }
        if let lead { state.activate(lead) }
        viewer.showSurvey(state)
        let active = state.activePath ?? pictures[0]
        content.selectionChanged(lead == nil ? Self.leading(next, with: active) : next)
        showStrip(of: viewer, in: pane)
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
            // The candidate shows alone, the selection kept; over a Survey waiting for Return, its active picture, the
            // select, which Return brings Survey back from.
            viewer.compareWhenShown = nil
            if viewer.pictures.survey != nil, let select = viewer.path,
                content.selection.paths.contains(where: { samePath($0, select) })
            {
                content.selectionChanged(Self.leading(content.selection, with: select))
            }
            return viewerSelectionChanged(in: pane)
        }
        // Begun over a file with edits not saved (a text leading two pictures selected), they are asked about first,
        // as Survey asks.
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
            // the candidate (the one before it from the last); a lead not among them, the first two.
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
        if !Self.isShown(select, in: viewer) {
            if viewer.isSurveying { viewer.leaveSurveyPictures(forget: true) }
            viewer.show(select, focus: viewer.hasKeyboard)
            viewer.compareWhenShown = candidate
        } else if viewer.shownBodyIsPicture, viewer.showsPicture || viewer.pictures.main.path != nil {
            // Survey shown ends; one waiting behind its active picture shown alone (Return) waits behind Compare too.
            if viewer.isSurveying { viewer.leaveSurveyPictures(forget: true) }
            viewer.beginCompare(candidate: candidate)
        } else if viewer.file == nil {
            // Still being read: Compare begins once it is drawn.
            if viewer.isSurveying { viewer.leaveSurveyPictures(forget: true) }
            viewer.compareWhenShown = candidate
        } else {
            return false
        }
        return true
    }

    /// The selection changed in Compare: the candidate is the lead, which steps there; a lead that isn't a picture,
    /// the select itself, or a select no longer selected ends Compare, the lead shown alone.
    private func compareSelectionChanged(_ viewer: TextViewerController, in pane: BrowserPane, lead: String) {
        let content = pane.content
        guard let select = viewer.path, content.selection.paths.contains(where: { samePath($0, select) }),
            !samePath(lead, select), Self.isListedPicture(lead, in: content)
        else {
            viewer.compareWhenShown = nil
            if viewer.isComparing { viewer.endCompareQuietly() }
            if !Self.isShown(lead, in: viewer) { viewer.show(lead, focus: viewer.hasKeyboard) }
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

    /// S and ⇧S: Make Select makes the candidate the select and the picture after it the candidate (the one before it
    /// from the last), the old select leaving Compare, which ends on the new select where no other picture is left;
    /// Swap changes the two round. The candidate leads the selection; stepping among the folder's pictures, the
    /// selection is the two.
    func moveCompare(_ move: CompareMove, in pane: BrowserPane) {
        guard let viewer = viewerOfView(in: pane), viewer.isComparing, let select = viewer.path,
            let candidate = viewer.comparePath
        else { return NSSound.beep() }
        let content = pane.content
        let strip = viewerStrip(of: pane)
        let among = compareStepsAmongSelection(in: pane)
        let pictures = among ? strip.pictures(among: content.selection.paths, in: content) : strip.pictures
        guard let moved = move.apply(select: select, candidate: candidate, pictures: pictures, same: samePath) else {
            return NSSound.beep()
        }
        guard let next = moved.candidate else {
            viewer.endCompareQuietly()
            viewer.show(moved.select, focus: true)
            content.selectionChanged(
                among ? Self.leading(content.selection, with: moved.select) : .single(moved.select))
            return
        }
        viewer.showComparing(select: moved.select, candidate: next)
        content.selectionChanged(
            among
                ? Self.leading(content.selection, with: next)
                : ContentSelection(
                    paths: Self.inListOrder([moved.select, next], in: content), anchorPath: moved.select,
                    leadPath: next))
        showStrip(of: viewer, in: pane)
    }

    // MARK: Survey

    /// ⇧⌘Y, View ▸ Survey: the pictures selected show together in the Viewer view, the first six, the lead active
    /// where it is one of them.
    func survey() { survey(in: activePane) }

    func survey(in pane: BrowserPane) {
        let content = pane.content
        let pictures = surveyPictures(of: pane)
        guard pictures.count >= 2 else { return NSSound.beep() }
        if viewerOfView(in: pane) == nil {
            guard pane.viewer == nil else { return NSSound.beep() }
            if let lead = content.selection.leadPath, !pictures.contains(where: { samePath($0, lead) }) {
                content.selectionChanged(Self.leading(content.selection, with: pictures[0]))
            }
            enterViewerPassing(pane)
        }
        guard let viewer = viewerOfView(in: pane) else { return }
        // Begun over a file with edits not saved (a text leading the selection), they are asked about first.
        if viewer.isDirty {
            Task { [weak self, weak pane] in
                guard await viewer.confirmLeave(), let self, let pane, self.viewerOfView(in: pane) === viewer else {
                    return
                }
                self.survey(in: pane)
            }
            return
        }
        if viewer.isComparing { viewer.endCompareQuietly() }
        viewer.compareWhenShown = nil
        viewer.showSurvey(surveyState(of: pane, lead: viewerLead(of: pane)))
        if let active = viewer.surveyActivePath {
            content.selectionChanged(Self.leading(content.selection, with: active))
        }
        showStrip(of: viewer, in: pane)
    }

    /// Survey of the pictures `pane` selects, the first six, `lead` active where it is one of them.
    private func surveyState(of pane: BrowserPane, lead: String?) -> SurveyState {
        let content = pane.content
        let pictures = viewerStrip(of: pane).pictures(among: content.selection.paths, in: content)
        var state = SurveyState(chosen: pictures)
        if let lead, let place = state.place(of: lead) { state.activate(place) }
        return state
    }

    /// The selection changed in Survey: Survey shows the selected pictures, the lead active. Fewer than two left, the
    /// one shows alone and Survey is over. Waiting behind its active picture shown alone (Return), a lead moved
    /// elsewhere forgets it.
    private func surveySelectionChanged(_ viewer: TextViewerController, in pane: BrowserPane, lead: String) {
        guard let shown = viewer.pictures.survey else { return }
        if !viewer.isSurveying {
            // Its active picture alone: the same picture keeps the Survey waiting for Return, with the selection's
            // pictures as they are now (one taken out or gone meanwhile), which Return shows.
            let waiting = surveyState(of: pane, lead: lead)
            if Self.isShown(lead, in: viewer), waiting.paths.count >= 2 {
                viewer.pictures.survey = waiting
                return
            }
            viewer.leaveSurveyPictures(forget: true)
            if !Self.isShown(lead, in: viewer) { viewer.show(lead, focus: viewer.hasKeyboard) }
            return
        }
        var state = surveyState(of: pane, lead: lead)
        // The active picture left (⌫, its ✕, a ⌘-click, Move to Trash): the one sliding into its place is active, or
        // the one before it at the end, and leads, as Survey took a picture out before the selection was its.
        var leadsNow: String?
        var anchorsNow: String?
        if let active = shown.activePath, state.place(of: active) == nil, !state.paths.isEmpty {
            state.activate(min(shown.active, state.paths.count - 1))
            leadsNow = state.activePath.flatMap { samePath($0, lead) ? nil : $0 }
            // An anchor gone with it (the list then takes the lead for it) gives way to the run's first picture, where
            // ⇧→ and ⇧← go on from.
            let selection = pane.content.selection
            if let anchor = selection.anchorPath,
                !state.shows(anchor) || selection.leadPath.map({ samePath($0, anchor) }) == true
            {
                anchorsNow = state.paths.first
            }
        } else if state.place(of: lead) == nil, let active = shown.activePath, let place = state.place(of: active) {
            // A lead that isn't one of Survey's pictures (a text ⌘-clicked in): the active picture stays, and leads, as
            // Survey's active picture always does.
            state.activate(place)
            leadsNow = active
        }
        defer {
            if leadsNow != nil || anchorsNow != nil, viewer.isSurveying {
                var next = pane.content.selection
                if let leadsNow { next.leadPath = leadsNow }
                if let anchorsNow { next.anchorPath = anchorsNow }
                pane.content.selectionChanged(next)
            }
        }
        guard state.paths.count >= 2 else {
            viewer.leaveSurveyPictures(forget: true)
            let alone = state.paths.first ?? lead
            if !Self.isShown(alone, in: viewer) { viewer.show(alone, focus: viewer.hasKeyboard) }
            if !samePath(alone, lead), pane.content.listedEntry(at: alone) != nil {
                pane.content.selectionChanged(Self.leading(pane.content.selection, with: alone))
            }
            return
        }
        // The file shown under Survey gone from the list, or hidden by its filters (moved to the Trash, another app
        // took it): Survey's active picture is the file under it from then on, so the viewer has no file gone to tell
        // of over Survey, and Esc no hidden file to show.
        if let under = viewer.path, let active = state.activePath, !samePath(under, active),
            pane.content.position(of: under) == nil || pane.content.droppedByWrite.contains(DiskPath(under))
        {
            viewer.show(active, focus: false, keepsSurvey: true)
        }
        guard state != shown else { return }
        viewer.showSurvey(state)
    }

    /// Survey's active picture changed in the viewer (its arrows, a click on a picture): it leads the selection.
    func surveyActivated(in pane: BrowserPane) {
        guard let viewer = viewerOfView(in: pane), let active = viewer.surveyActivePath else { return }
        let content = pane.content
        if let lead = viewerLead(of: pane), samePath(lead, active) { return showStrip(of: viewer, in: pane) }
        content.selectionChanged(Self.leading(content.selection, with: active))
    }

    /// ⌫ or a picture's ✕ in Survey: the picture leaves the selection, and so Survey, nothing done to its file.
    func takeOutOfSurvey(_ path: String, in pane: BrowserPane) {
        let content = pane.content
        guard content.selection.paths.contains(where: { samePath($0, path) }) else { return NSSound.beep() }
        content.selectionChanged(content.selection.toggled(entryPaths: content.entryPaths, path: path))
    }

    /// Esc in Survey, or C in a Survey of two: Survey is over, and the lead shows alone, the selection kept.
    func surveyEnded(in pane: BrowserPane) {
        guard let viewer = viewerOfView(in: pane) else { return }
        viewer.leaveSurveyPictures(forget: true)
        viewerSelectionChanged(in: pane)
    }

    /// C in a Survey of two: Compare of the two, the active picture the select and the other the candidate, which
    /// leads.
    func compareSurveysTwo(in pane: BrowserPane) -> Bool {
        guard let viewer = viewerOfView(in: pane), viewer.isSurveying, let survey = viewer.pictures.survey,
            survey.paths.count == 2, let active = survey.activePath,
            let other = survey.paths.first(where: { !samePath($0, active) })
        else { return false }
        // The active picture, drawn in Survey, is drawn here too: Compare begins, or waits for it to be read.
        guard beginCompare(select: active, candidate: other, in: viewer) else { return false }
        pane.content.selectionChanged(Self.leading(pane.content.selection, with: other))
        showStrip(of: viewer, in: pane)
        return true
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
