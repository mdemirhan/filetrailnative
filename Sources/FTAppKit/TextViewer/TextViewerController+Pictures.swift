// A picture in the viewer: its tools and their keys, Compare, the filmstrip and the files made ahead
import AppKit
import FTFileSystem
import FTFoundation

extension TextViewerController {
    /// The rating of the picture the bar names, read with its header: the candidate's in Compare, whose captions each
    /// say their own; nil before its header is read, and for a file that isn't a picture.
    var namedRating: XMPRating? {
        if pictures.isSurveying { return pictures.surveyActiveSlot?.header?.rating }
        let slot = comparePath != nil ? pictures.candidate : pictures.main
        guard let named = comparePath ?? path, slot.path.map({ samePath($0, named) }) == true else { return nil }
        return slot.header?.rating
    }

    /// The screen the viewer is on, in pixels, which pictures are made for, and whether it shows light above white.
    var pictureRoom: (size: CGSize, hdr: Bool) {
        guard let screen = view.window?.screen ?? NSScreen.main else {
            return (CGSize(width: 3840, height: 2160), false)
        }
        let scale = screen.backingScaleFactor
        let size = CGSize(width: screen.frame.width * scale, height: screen.frame.height * scale)
        return (size, screen.maximumPotentialExtendedDynamicRangeColorComponentValue > 1)
    }

    /// Whether a picture shows now.
    var showsPicture: Bool { !pictures.stage.isHidden && pictures.showsPicture }

    /// Whether `command`, a picture tool's, can run now. The filmstrip is every file's, in place of a folder.
    func pictureCommandApplies(_ command: ShortcutCommandID) -> Bool {
        if command == .viewerFilmstrip { return filmstripApplies }
        // Survey's own pictures, the picture shown alone or Compare's (`canChangeSurvey`): Survey opened from the list
        // shows before the file under it is read, which the stage waits for.
        if Self.surveyChangeCommands.contains(command) { return mode == .inPlace && canChangeSurvey() }
        // A Survey of two compares them, as C does there.
        if command == .viewerCompare, pictures.isSurveying {
            return mode == .inPlace && pictures.survey?.paths.count == 2
        }
        guard !pictures.stage.isHidden else { return false }
        return pictures.applies(command, canCompare: command == .viewerCompare && mode == .inPlace && canCompare())
    }

    /// Runs a picture tool's command: Z, ⇧Z, J, H, E, ⌃P, I, C, L, R and ⇧R, ⇧→ and ⇧←, the navigator and the
    /// filmstrip. False when it doesn't apply now, for the key to beep.
    @discardableResult
    func runPictureCommand(_ command: ShortcutCommandID) -> Bool {
        guard pictureCommandApplies(command) else { return false }
        switch command {
        case .viewerHistogram, .viewerExposureWarnings, .viewerFocusPeaking, .viewerInfo, .viewerFilmstrip:
            guard let tool = PictureTool.allCases.first(where: { $0.command == command }) else { return false }
            var next = settings
            next.pictureTools[tool].toggle()
            settings = next
            onSettingsChange(next)
        case .viewerNavigator:
            var next = settings
            next.pictureTools.navigator.toggle()
            settings = next
            onSettingsChange(next)
        case .viewerCompare:
            if pictures.isSurveying {
                compareSurveysTwo()
            } else if pictures.isComparing {
                endCompare()
            } else {
                onCompare(true)
            }
        case .viewerMakeSelect:
            onCompareMove(.makeSelect)
        case .viewerSwapCompare:
            onCompareMove(.swap)
        case .viewerExtendSurveyRight, .viewerExtendSurveyLeft:
            onChangeSurvey(.extend(forward: command == .viewerExtendSurveyRight))
        default:
            pictures.run(command)
        }
        refreshChrome()
        return true
    }

    // MARK: Compare

    var isComparing: Bool { pictures.isComparing }

    /// The candidate Compare shows on the right; nil without Compare.
    var comparePath: String? { pictures.isComparing ? pictures.candidate.path : nil }

    /// The file a key that acts on the file shown acts on: Compare's candidate, or the file shown.
    var targetPath: String? { surveyActivePath ?? comparePath ?? path }

    /// Compare begins with `candidate` on the right; the picture shown stays on the left, drawn or begun (from Survey,
    /// whose active picture is begun as the one shown as Compare begins).
    func beginCompare(candidate: String) {
        guard showsPicture || (shownBodyIsPicture && pictures.main.path != nil) else { return }
        pictures.beginCompare(candidate: candidate)
        labelPicture()
        refreshChrome()
    }

    /// ← and → in Compare: the candidate steps to `path`.
    func stepCompare(to path: String) {
        // A hold lets go on the candidate before, as a step of the file does.
        letGoOfHolds()
        pictures.stepCandidate(to: path)
        labelPicture()
        refreshChrome()
    }

    /// Make Select and Swap: Compare goes on with `path` as the select, at the zoom, place and turn shown, and
    /// `candidate` on the right; the pictures each was made as are taken again, so nothing is read twice.
    func showComparing(select path: String, candidate: String) {
        guard isComparing else { return }
        show(path, focus: true, keepsCompare: true)
        stepCompare(to: candidate)
    }

    /// Esc or C: Compare ends, and the picture shown, the select, is alone again.
    func endCompare() {
        guard pictures.isComparing else { return }
        pictures.endCompare()
        onCompare(false)
        refreshChrome()
    }

    // MARK: What is shown with the picture

    /// The names and tags the info and Compare's captions show, as the folder's listing has them now.
    func labelPicture() {
        guard let path = path else { return }
        let tags = tagsOf(path)
        pictures.main.label = (NodePath.basename(path), tags.colors, tags.names)
        if let candidate = comparePath {
            let candidateTags = tagsOf(candidate)
            pictures.candidate.label = (NodePath.basename(candidate), candidateTags.colors, candidateTags.names)
            pictures.setCaptions(select: NodePath.basename(path), candidate: NodePath.basename(candidate))
        }
    }

    /// Makes the pictures among `paths`, the files on either side of the one shown, ready ahead, with as much memory
    /// as `memory` gives.
    func prepareAhead(_ paths: [String], aheadCount: Int, memory: MemoryForSpeed) {
        pictures.prepareAhead(paths, aheadCount: aheadCount, memory: memory)
    }

    /// The folder's files in the filmstrip, `current` ringed, and Survey's pictures at `members` more lightly; none
    /// beside the list, where the list shows them. A step among the files it shows already moves its ring alone.
    func showFilmstrip(_ folder: ViewerFolderFiles, current: Int?, members: IndexSet = []) {
        if filmstripFiles === folder {
            filmstrip.ring(current, members: members)
        } else {
            filmstripFiles = folder
            filmstrip.show(folder.filmstripItems, current: current, members: members)
        }
        updateFilmstripShown()
    }

    /// The filmstrip shows where it applies and is turned on, Survey too, whose pictures it rings (the owner,
    /// 2026-12-04: one Filmstrip setting for the pane, as for every kind of file), but while the bars are hidden in
    /// full screen; on the background behind pictures while a picture shows.
    func updateFilmstripShown() {
        guard isViewLoaded else { return }
        let hidden = !(filmstripApplies && settings.pictureTools.filmstrip) || barsHidden
        filmstrip.background = shownBodyIsPicture ? pictureBackground.color : nil
        guard filmstrip.isHidden != hidden else { return }
        filmstrip.isHidden = hidden
        view.needsLayout = true
    }

    // MARK: The bar

    /// The tools' symbols in the bar while a picture shows, and the RAW's badge.
    var pictureBar: ViewerHeaderView.PictureBar? {
        // The picture tools are off in Survey.
        guard showsPicture, !pictures.isSurveying else { return nil }
        var on = Set<PictureTool>()
        var enabled = Set<PictureTool>()
        for tool in PictureTool.allCases {
            if pictures.isOn(tool) { on.insert(tool) }
            if pictureCommandApplies(tool.command) { enabled.insert(tool) }
        }
        return ViewerHeaderView.PictureBar(
            on: on, enabled: enabled, badge: pictures.badge?.text, rendering: pictures.isRendering)
    }

    /// Every tool of the Picture menu and ⋯ and the bar, dimmed where it doesn't apply, checked where it is on.
    var pictureMenuTools: [ShortcutCommandID: ViewerHeaderView.Tool] {
        var tools: [ShortcutCommandID: ViewerHeaderView.Tool] = [:]
        for command in ViewerHeaderView.menuTools {
            let tool = PictureTool.allCases.first { $0.command == command }
            let on =
                command == .viewerNavigator
                ? settings.pictureTools.navigator
                : tool.map(pictures.isOn)
                    ?? (command == .viewerRawPreview && pictures.badge == .embedded && showsPicture)
            tools[command] = ViewerHeaderView.Tool(enabled: pictureCommandApplies(command), on: on)
        }
        return tools
    }

    /// The tools' keys, and Zoom to 25%, 50% and 200%'s, as Settings → Shortcuts has them.
    var pictureToolKeys: [ShortcutCommandID: String] {
        let ids = ViewerHeaderView.menuTools + Self.zoomPresets.map(\.command)
        return Dictionary(uniqueKeysWithValues: ids.compactMap { id in keyLabel(id).map { (id, $0) } })
    }
}
