// Survey: two to six pictures selected, shown together in the pane
import AppKit
import FTFileSystem
import FTFoundation

extension MainWindowController {
    /// The pictures selected in the active pane, in the list's order: what Survey shows.
    var surveyPictures: [String] {
        let content = activePane.content
        let selected = Set(content.selection.paths.map(DiskPath.init))
        guard selected.count >= 2 else { return [] }
        return content.entries.lazy.filter {
            !$0.isDirectoryLike && PictureReader.isPicture(extension: $0.fileExtension)
                && selected.contains(DiskPath($0.path))
        }.map(\.path)
    }

    /// Whether two of the pictures `surveyPictures` gives are selected: for the menus, which ask at every change, so
    /// counted from the selection up to two, not from the whole list.
    var hasPicturesToSurvey: Bool {
        let content = activePane.content
        guard content.selection.paths.count >= 2 else { return false }
        var found = 0
        for path in content.selection.paths {
            guard let entry = content.listedEntry(at: path), !entry.isDirectoryLike,
                PictureReader.isPicture(extension: entry.fileExtension)
            else { continue }
            found += 1
            if found == 2 { return true }
        }
        return false
    }

    /// ⇧⌘Y, View ▸ Survey: the pictures selected show together in the pane, the first six, the first of them active.
    func survey() {
        let pane = activePane
        let pictures = surveyPictures
        guard pane.viewer == nil, pictures.count >= 2 else { return NSSound.beep() }
        pane.navigationHistory.record(pictures[0], mode: .push)
        openViewer(in: pane, mode: .inPlace, path: pictures[0], focus: true)
        pane.viewer?.beginSurvey(pictures)
        paneChanged(.history, in: pane)
    }

    /// Esc ended Survey: the viewer closes, and the list selects the pictures it still showed.
    func surveyEnded(_ remaining: [String], in pane: BrowserPane) {
        Task { [weak self] in
            guard let self, await self.closeViewer(in: pane) else { return }
            let listed = remaining.filter { pane.content.listedEntry(at: $0) != nil }
            if !listed.isEmpty { pane.content.select(paths: listed) }
        }
    }
    // MARK: Growing and shrinking in the viewer

    /// Whether Survey's pictures can change in `viewer` now (for the Picture menu, the palette and the keys): in place of
    /// the folder, with a picture shown alone, Compare's two or Survey's pictures, and another picture among those
    /// stepped through to put in. Asked at every change of the menus: the pictures are worked out once for each list.
    func canChangeSurvey(in viewer: TextViewerController, of pane: BrowserPane) -> Bool {
        guard viewer.mode == .inPlace,
            viewer.pictures.survey != nil || viewer.isComparing || viewer.shownBodyIsPicture
        else { return false }
        return folderFiles(of: pane).pictures.count > 1
    }

    /// ⇧→ and ⇧←, or a click with ⌘ or ⇧ in the filmstrip: Survey's pictures change as a list's selection does, among
    /// the pictures the viewer steps through (the folder's after the filter bar, or a selection's), files of other
    /// kinds passed over. Survey begins from the picture shown alone or Compare's two, and goes on from its own,
    /// shown or waiting behind its active picture after Return. What can't change (an end, six already, a file
    /// that isn't a picture, the last picture) beeps, nothing changed.
    func changeSurvey(_ change: SurveyChange, in viewer: TextViewerController, of pane: BrowserPane) {
        guard viewer.mode == .inPlace else { return NSSound.beep() }
        let pictures = folderFiles(of: pane).pictures
        // After Return and a step on to another file, the Survey waiting behind is left: Survey grows anew from the
        // picture on screen, as the keys always grow from the picture shown.
        var left = false
        if let waiting = viewer.pictures.survey, !viewer.isSurveying {
            if let active = waiting.activePath, let shown = viewer.path {
                left = !samePath(active, shown)
            } else {
                left = true
            }
        }
        guard var survey = surveyToChange(in: viewer, keepingWaiting: !left, pictures: pictures),
            survey.apply(change, pictures: pictures)
        else { return NSSound.beep() }
        if left { viewer.leaveSurveyPictures(forget: true) }
        viewer.showSurvey(survey)
    }

    /// The Survey `viewer` changes from: its own (`keepingWaiting`, when it waits behind its active picture after
    /// Return), or one about to grow from Compare's select (the anchor) and candidate (the end that moves), or from the
    /// picture shown alone. Nil with nothing to grow from: a file shown that isn't a picture, or one gone from the
    /// pictures stepped through.
    private func surveyToChange(
        in viewer: TextViewerController, keepingWaiting: Bool, pictures: [String]
    ) -> SurveyState? {
        if let survey = viewer.pictures.survey, keepingWaiting || viewer.isSurveying { return survey }
        guard let path = viewer.path else { return nil }
        if let candidate = viewer.comparePath {
            return SurveyState(growingFrom: [path, candidate], anchor: path, lead: candidate, pictures: pictures)
        }
        guard viewer.shownBodyIsPicture else { return nil }
        return SurveyState(growingFrom: [path], anchor: path, lead: path, pictures: pictures)
    }

    /// What Survey shows changed: the filmstrip rings its pictures, and while a Survey grown in the viewer shows, the
    /// list selects its active picture, as it selects Compare's candidate, so Esc and Back come back to it.
    func surveyShown(in viewer: TextViewerController, of pane: BrowserPane) {
        guard viewer.mode == .inPlace, viewer.isSurveying, let survey = viewer.pictures.survey else { return }
        if survey.grewInViewer, viewer.selectionSet == nil, let active = survey.activePath,
            pane.content.listedEntry(at: active) != nil
        {
            // Selected only when it isn't already: this is asked at each change of Survey's look, a tag's too.
            let selected = pane.content.selection.paths
            if selected.count != 1 || !samePath(selected[0], active) { pane.content.select(paths: [active]) }
        }
        updatePosition(of: viewer, in: pane)
    }

    /// A click in the filmstrip on a file not in Survey: Survey ends and that file shows alone, as a click shows a
    /// file, the list selecting it.
    func endSurvey(showing path: String, in viewer: TextViewerController, of pane: BrowserPane) {
        viewer.leaveSurveyPictures(forget: true)
        guard let under = viewer.path, samePath(under, path) else {
            return showInPlace(path, in: viewer, of: pane, forward: true)
        }
        // The file under Survey, taken out of it: it shows again as it was.
        if viewer.selectionSet == nil, pane.content.listedEntry(at: path) != nil { pane.content.select(paths: [path]) }
        updatePosition(of: viewer, in: pane)
        viewer.refreshChrome()
    }
}
