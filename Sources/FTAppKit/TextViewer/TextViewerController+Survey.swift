// Survey in the viewer: two to six pictures together, one of them active
import AppKit
import FTFileSystem
import FTFoundation

extension TextViewerController {
    /// Survey shows its pictures together now (not its active picture alone, after Return).
    var isSurveying: Bool { pictures.isSurveying }

    /// Survey's active picture, while Survey shows; the file the tag keys, Move to Trash and the Info panel act on.
    var surveyActivePath: String? { pictures.isSurveying ? pictures.survey?.activePath : nil }

    /// The picture the Info panel describes while Survey is on: its active picture, or the one shown alone after Return,
    /// rather than the pictures selected under it; nil without Survey.
    var surveyedPath: String? {
        guard pictures.survey != nil else { return nil }
        return surveyActivePath ?? (shownBodyIsPicture ? path : nil)
    }

    /// What the bar says in Survey: "Survey · 4 pictures", or "Survey · 6 of 9 pictures" with more chosen.
    var surveyTitle: String? {
        guard pictures.isSurveying, let survey = pictures.survey else { return nil }
        let shown = FormatLocale.count(survey.paths.count)
        // One moved on its own (⌥-drag): Link Pictures Again (L) links them again.
        let unlinked = pictures.isUnlinked ? " \u{00B7} Unlinked" : ""
        guard survey.leftOut > 0 else { return "Survey \u{00B7} \(shown) pictures\(unlinked)" }
        return "Survey \u{00B7} \(shown) of \(FormatLocale.count(survey.chosenCount)) pictures\(unlinked)"
    }

    /// Survey begins with `chosen` (2 or more pictures, the first six shown), the first one active.
    func beginSurvey(_ chosen: [String]) {
        guard chosen.count >= 2 else { return }
        beginSurvey(SurveyState(chosen: chosen))
    }

    /// Survey begins as `state` has it: two or more pictures, or Compare's two grown into Survey.
    private func beginSurvey(_ state: SurveyState) {
        pictures.survey = state
        pictures.surveyGone = []
        showSurvey()
        view.window?.makeFirstResponder(keyboardView)
    }

    /// Survey's pictures changed in the viewer (⇧→ and ⇧←, a click in the filmstrip with ⌘ or ⇧), as the window
    /// worked them out from what Survey was: it goes on with them, the rest sliding to their new places, or shows
    /// them again from its active picture shown alone (Return), or begins with them from the picture shown alone or
    /// Compare's two. Down to one, that one shows alone (`showSurvey()`), and from Compare, Compare ends on it.
    func showSurvey(_ state: SurveyState) {
        if pictures.survey != nil {
            let slides = pictures.isSurveying
            pictures.survey = state
            showSurvey(slides: slides)
        } else if state.paths.count >= 2 {
            beginSurvey(state)
        } else if pictures.isComparing {
            // One of the two went: Compare ends, the select left alone (a ⌘-click on the candidate, ⇧ toward the
            // select), or the candidate shown alone in its place (a ⌘-click on the select).
            endCompare()
            if let left = state.paths.first, let select = path, !samePath(left, select) {
                surveyShowsAlone(left, selects: true)
            }
        }
    }

    /// Survey's pictures together, as its state has them; one left shows alone, none ends it.
    func showSurvey(slides: Bool = false) {
        guard let survey = pictures.survey else { return }
        let hadKeyboard = hasKeyboard
        switch survey.paths.count {
        case 0:
            endSurvey()
        case 1:
            // One left: it shows alone, and Survey is done; the list selects it, after a Survey grown in the viewer,
            // as one file's viewer has it.
            let last = survey.paths[0]
            leaveSurveyPictures(forget: true)
            surveyShowsAlone(last, selects: survey.grewInViewer)
            refreshChrome()
        default:
            // Compare ends first: Survey grown from Compare's two, or shown again over Compare begun on its picture
            // shown alone (Return, then C).
            if pictures.isComparing { pictures.endCompare() }
            pictures.showSurvey(survey.paths, slides: slides)
            lookSurvey()
            updateFilmstripShown()
            refreshChrome()
            if hadKeyboard { keyboardToSurvey() }
        }
    }

    /// Each picture's caption, stars, tags and, on the active one, its ring; the ✕ takes out the picture it is on.
    func lookSurvey() {
        guard pictures.isSurveying, let survey = pictures.survey else { return }
        let (captions, place) = surveyCaptions()
        let below = SurveyOverlay.captionHeight(captions, place: place)
        pictures.stage.surveyCaptionBelow = below
        for (index, slot) in pictures.surveyShown.enumerated() {
            guard let path = slot.path else { continue }
            let tags = tagsOf(path)
            var look = SurveyOverlay.Look()
            look.captions = captions
            look.captionPlace = place
            look.name = NodePath.basename(path)
            look.details = PreviewCaptionText.details(
                exposure: slot.header?.facts.exposure, sizeBytes: listedSize(path), pages: nil)
            look.rating = slot.header?.rating
            look.tags = tags.colors
            look.isActive = index == survey.active
            look.cannotShow = slot.cannotDraw
            look.lightText = pictureBackground.wantsLightText
            slot.panel.survey.look = look
            slot.panel.survey.onTakeOut = { [weak self] in self?.takeOutOfSurvey(path) }
            slot.panel.placeSurveyPicture()
        }
        onSurveyShown()
    }

    /// Esc: Survey ends. One begun from the list closes the viewer, the list selecting the pictures it still showed;
    /// one grown in the viewer shows its active picture alone, as Esc ends Compare, the list selecting it.
    func endSurvey() {
        let survey = pictures.survey
        let wasSurveying = pictures.isSurveying
        leaveSurveyPictures(forget: true)
        guard let survey, survey.grewInViewer else { return onSurveyEnd(survey?.paths ?? []) }
        // From its active picture shown alone (Return) that picture stays, as it is: Survey is only forgotten.
        if wasSurveying, let active = survey.activePath { surveyShowsAlone(active, selects: true) }
        refreshChrome()
    }

    /// `path` shows alone, as a step through the folder shows a file; with `selects`, the list selects it. A Survey
    /// waiting for Return is kept.
    private func surveyShowsAlone(_ path: String, selects: Bool = false) {
        if let onSurveyShows { onSurveyShows(path, selects) } else { show(path, focus: true, keepsSurvey: true) }
    }

    /// Survey's pictures go and the picture shown alone is back, with the keyboard where the viewer had it: in a
    /// picture of Survey's, hidden now. `forget`: Survey is over, not waiting for Return to come back.
    func leaveSurveyPictures(forget: Bool) {
        let hadKeyboard = hasKeyboard
        pictures.endSurvey()
        if forget {
            pictures.survey = nil
            pictures.surveyGone = []
        }
        updateFilmstripShown()
        if hadKeyboard, let window = view.window { window.makeFirstResponder(keyboardView) }
    }

    /// ⌫, or a picture's ✕: the active picture, or `path`, leaves Survey, nothing done to its file; the rest slide to
    /// their new places, the active one staying active unless it was the one taken out.
    func takeOutOfSurvey(_ path: String? = nil) {
        guard pictures.isSurveying, var survey = pictures.survey else { return NSSound.beep() }
        if let path {
            guard survey.shows(path) else { return NSSound.beep() }
            survey.takeOut(path)
        } else if survey.takeOutActive() == nil {
            return NSSound.beep()
        }
        pictures.survey = survey
        showSurvey(slides: true)
    }

    /// The picture after the active one becomes active, after a tag key that moves on; false at the last.
    func activateNextInSurvey() -> Bool {
        guard pictures.isSurveying, var survey = pictures.survey, survey.active + 1 < survey.paths.count else {
            return false
        }
        survey.step(1)
        pictures.survey = survey
        lookSurvey()
        refreshChrome()
        return true
    }

    /// The picture at `index` becomes active (a click on it).
    func activateSurvey(_ index: Int) {
        guard pictures.isSurveying else { return }
        pictures.survey?.activate(index)
        lookSurvey()
        refreshChrome()
        keyboardToSurvey()
    }

    /// The keyboard goes to the active picture, which Survey's keys reach through; the picture shown alone, hidden
    /// behind Survey, would lose it to the window.
    private func keyboardToSurvey() {
        guard let window = view.window, window.firstResponder !== keyboardView else { return }
        window.makeFirstResponder(keyboardView)
    }

    /// The file at `path` is going (Move to Trash): it leaves Survey now, and comes back if it comes back.
    func surveyFileGone(_ path: String) {
        guard var survey = pictures.survey, survey.shows(path) else { return }
        survey.takeOut(path)
        pictures.surveyGone.append(path)
        surveyFilesTookOut(survey)
    }

    /// The files of the folder now: a picture of Survey whose file went leaves it, and one that went and is back (Undo
    /// of a Move to Trash) comes back to its place.
    func surveyFilesChanged(exists: (String) -> Bool) {
        guard var survey = pictures.survey else { return }
        var changed = false
        for path in survey.paths where !exists(path) {
            survey.takeOut(path)
            pictures.surveyGone.append(path)
            changed = true
        }
        for path in pictures.surveyGone where exists(path) {
            survey.putBack(path)
            changed = true
        }
        pictures.surveyGone.removeAll { exists($0) }
        guard changed else { return }
        surveyFilesTookOut(survey)
    }

    /// Survey's pictures as its files went or came back: shown, it goes on with them; waiting for Return behind its
    /// active picture shown alone, it is forgotten once fewer than two are left, as Return would bring back one
    /// picture, or none, rather than a Survey.
    private func surveyFilesTookOut(_ survey: SurveyState) {
        pictures.survey = survey
        if pictures.isSurveying {
            showSurvey(slides: true)
        } else if survey.paths.count < 2 {
            leaveSurveyPictures(forget: true)
        }
    }

    /// C, or Compare from the menus, in a Survey of two: the active picture alone, compared with the other. False in
    /// any other Survey.
    @discardableResult
    func compareSurveysTwo() -> Bool {
        guard pictures.isSurveying, let survey = pictures.survey, survey.paths.count == 2,
            let active = survey.activePath, let other = survey.paths.first(where: { !samePath($0, active) })
        else { return false }
        leaveSurveyPictures(forget: true)
        surveyShowsAlone(active)
        // Begun at once after a picture; else once the file is read.
        if shownBodyIsPicture { onSurveyCompare(other) } else { compareWhenShown = other }
        return true
    }

    /// Survey's keys, while it shows: the arrows move the active picture, ⌫ takes it out, Return shows it alone and
    /// back, C with two left compares them, Z zooms them all together; false for any other key.
    func surveyKey(_ event: NSEvent) -> Bool {
        // ⇧→ and ⇧← (Extend Survey Right and Left, or the keys Settings gives them) change Survey's pictures, as the
        // picture tools' keys run: not the active picture.
        if let command = commandForKey(event), Self.surveyChangeCommands.contains(command) { return false }
        let flags = event.modifierFlags.intersection([.command, .option, .shift, .control])
        if !pictures.isSurveying {
            // Its active picture alone (Return): Return again shows Survey.
            guard (pictures.survey?.paths.count ?? 0) >= 2, flags.isEmpty, event.keyCode == 36 || event.keyCode == 76
            else {
                return false
            }
            showSurvey()
            return true
        }
        guard var survey = pictures.survey else { return false }
        // Compare's key, as Settings → Shortcuts gives it (C at first, or one with ⌘, ⌥ or ⌃): with two left, Compare
        // begins on the active picture; else it goes on, to beep as a tool that doesn't apply.
        if commandForKey(event) == .viewerCompare { return compareSurveysTwo() }
        // Survey's own keys are plain: ⇧ and another key, ⇧⌫ or ⇧Return, are not theirs.
        guard flags.isEmpty else { return false }
        switch event.keyCode {
        case 123: survey.step(-1)
        case 124: survey.step(1)
        case 125: survey.stepRow(true, rows: pictures.stage.surveyRows)
        case 126: survey.stepRow(false, rows: pictures.stage.surveyRows)
        case 51:
            takeOutOfSurvey()
            return true
        case 36, 76:
            // The active picture alone; Survey waits for Return. The file under Survey gives way to it in one go, so
            // one that can't be drawn isn't shown alone first.
            guard let active = survey.activePath else { return true }
            surveyGivesWay = true
            leaveSurveyPictures(forget: false)
            surveyGivesWay = false
            surveyShowsAlone(active)
            refreshChrome()
            return true
        default:
            return false
        }
        pictures.survey = survey
        lookSurvey()
        refreshChrome()
        keyboardToSurvey()
        return true
    }
}
