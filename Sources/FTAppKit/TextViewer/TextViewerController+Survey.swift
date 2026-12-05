// Survey in the viewer: two to six pictures together, one of them active
import AppKit
import FTFileSystem
import FTFoundation

extension TextViewerController {
    /// Survey shows its pictures together now (not its active picture alone, after Return).
    var isSurveying: Bool { pictures.isSurveying }

    /// Survey's active picture, while Survey shows; the file the tag keys, Move to Trash and the Info panel act on.
    var surveyActivePath: String? { pictures.isSurveying ? pictures.survey?.activePath : nil }

    /// What the bar says in Survey: "Survey · 4 pictures", or "Survey · 6 of 9 pictures" with more chosen.
    var surveyTitle: String? {
        guard pictures.isSurveying, let survey = pictures.survey else { return nil }
        let shown = FormatLocale.count(survey.paths.count)
        // One moved on its own (⌥-drag): Link Pictures Again (L) links them again.
        let unlinked = pictures.isUnlinked ? " \u{00B7} Unlinked" : ""
        guard survey.leftOut > 0 else { return "Survey \u{00B7} \(shown) pictures\(unlinked)" }
        return "Survey \u{00B7} \(shown) of \(FormatLocale.count(survey.chosenCount)) pictures\(unlinked)"
    }

    /// Survey shows `state`, the selected pictures with the lead active, as the window works it out from the
    /// selection: it begins, or goes on with them, the rest sliding to their new places.
    func showSurvey(_ state: SurveyState) {
        guard state.paths.count >= 2 else { return }
        // Its pictures are on the picture stage: over another kind of file, its active picture is the file under it.
        if !shownBodyIsPicture, let active = state.activePath { showUnderSurvey(active) }
        let slides = pictures.isSurveying
        let begins = pictures.survey == nil
        pictures.survey = state
        showSurvey(slides: slides)
        if begins { view.window?.makeFirstResponder(keyboardView) }
    }

    /// Survey's pictures together, as its state has them.
    func showSurvey(slides: Bool = false) {
        guard let survey = pictures.survey, survey.paths.count >= 2 else { return }
        let hadKeyboard = hasKeyboard
        // Compare ends first: Survey shown again over Compare begun on its picture shown alone (Return, then C), or
        // waiting for its select to be read.
        if pictures.isComparing { pictures.endCompare() }
        compareWhenShown = nil
        pictures.showSurvey(survey.paths, slides: slides)
        lookSurvey()
        updateFilmstripShown()
        refreshChrome()
        if hadKeyboard { keyboardToSurvey() }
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
    }

    /// Esc: Survey ends, and the window shows the selection's lead, its active picture, alone, the selection kept.
    func endSurvey() {
        leaveSurveyPictures(forget: true)
        onSurveyEnd()
        refreshChrome()
    }

    /// `path`, Survey's active picture, shows alone (Return), the Survey kept waiting for Return to come back.
    private func surveyShowsAlone(_ path: String) {
        show(path, focus: true, keepsSurvey: true)
    }

    /// Survey's pictures go and the picture shown alone is back, with the keyboard where the viewer had it: in a
    /// picture of Survey's, hidden now. `forget`: Survey is over, not waiting for Return to come back.
    func leaveSurveyPictures(forget: Bool) {
        let hadKeyboard = hasKeyboard
        pictures.endSurvey()
        if forget { pictures.survey = nil }
        updateFilmstripShown()
        if hadKeyboard, let window = view.window { window.makeFirstResponder(keyboardView) }
    }

    /// ⌫, or a picture's ✕: the active picture, or `path`, leaves the selection and so Survey, nothing done to its
    /// file.
    func takeOutOfSurvey(_ path: String? = nil) {
        guard pictures.isSurveying, let survey = pictures.survey, let taken = path ?? survey.activePath,
            survey.shows(taken)
        else { return NSSound.beep() }
        onSurveyTakeOut(taken)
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
        onSurveyActivated()
        return true
    }

    /// The picture at `index` becomes active (a click on it).
    func activateSurvey(_ index: Int) {
        guard pictures.isSurveying else { return }
        pictures.survey?.activate(index)
        lookSurvey()
        refreshChrome()
        keyboardToSurvey()
        onSurveyActivated()
    }

    /// The keyboard goes to the active picture, which Survey's keys reach through; the picture shown alone, hidden
    /// behind Survey, would lose it to the window.
    private func keyboardToSurvey() {
        guard let window = view.window, window.firstResponder !== keyboardView else { return }
        window.makeFirstResponder(keyboardView)
    }

    /// Survey's keys, while it shows: the arrows move the active picture, ⌫ takes it out, Return shows it alone and
    /// back, C with two left compares them, Z zooms them all together; false for any other key.
    func surveyKey(_ event: NSEvent) -> Bool {
        // ⇧→ and ⇧← (Extend Selection Right and Left, or the keys Settings gives them) change the selection, and so
        // Survey's pictures, as the picture tools' keys run: not the active picture.
        if let command = commandForKey(event), Self.surveyChangeCommands.contains(command) { return false }
        let flags = event.modifierFlags.intersection([.command, .option, .shift, .control])
        if !pictures.isSurveying {
            // Its active picture alone (Return): Return again shows Survey.
            guard (pictures.survey?.paths.count ?? 0) >= 2, flags.isEmpty, event.keyCode == 36 || event.keyCode == 76
            else {
                return false
            }
            showSurvey()
            // Its active picture leads the selection again, after a Compare begun on it meanwhile.
            onSurveyActivated()
            return true
        }
        guard var survey = pictures.survey else { return false }
        // Compare's key, as Settings → Shortcuts gives it (C at first, or one with ⌘, ⌥ or ⌃): with two left, Compare
        // begins on the active picture; else it goes on, to beep as a tool that doesn't apply.
        if commandForKey(event) == .viewerCompare { return onSurveyCompare() }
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
        onSurveyActivated()
        return true
    }
}
