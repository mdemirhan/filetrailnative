// A picture in the viewer: its tools and their keys, Compare, the filmstrip and the files made ahead
import AppKit
import FTFileSystem
import FTFoundation

extension TextViewerController {
    /// The rating of the picture the bar names, read with its header: the candidate's in Compare, whose captions each
    /// say their own; nil before its header is read, and for a file that isn't a picture.
    var namedRating: XMPRating? {
        if pictures.showsSeveral { return pictures.leadSlot?.header?.rating }
        let slot = comparePath != nil ? pictures.candidate : pictures.main
        guard let named = comparePath ?? path, slot.path.map({ samePath($0, named) }) == true else { return nil }
        return slot.header?.rating
    }

    /// The screen the viewer is on, in pixels, which pictures are made for, and whether it shows light above white.
    var pictureRoom: (size: CGSize, hdr: Bool) { Self.pictureRoom(on: view.window?.screen) }

    /// The room a picture is made for on `screen` (the main one where it is nil): its pixels, and whether it shows the
    /// light above white.
    static func pictureRoom(on screen: NSScreen?) -> (size: CGSize, hdr: Bool) {
        guard let screen = screen ?? NSScreen.main else {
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
        // The selection, which runs to the next or previous file whatever shows.
        if Self.extendSelectionCommands.contains(command) { return canExtendSelection() }
        // Two pictures selected compare whatever shows, as from a list: the lead the select where it is one, else the
        // first, and the picture after it the candidate.
        if command == .viewerCompare, !pictures.isComparing, selectsTwoPictures() { return true }
        guard !pictures.stage.isHidden else { return false }
        if command == .viewerMakeSelect, pictures.isComparing, !canMakeSelect() { return false }
        return pictures.applies(command, canCompare: command == .viewerCompare && canCompare())
    }

    /// Runs a picture tool's command: Z, ⇧Z, ⇧A, J, H, E, ⌃P, A, Q, I, M, T, C, L, R and ⇧R, ⇧→ and ⇧←, the Zoom
    /// tool, the navigator, the filmstrip, Use Saved Edits and Auto-Adjust. False when it doesn't apply now, for the key
    /// to beep.
    @discardableResult
    func runPictureCommand(_ command: ShortcutCommandID) -> Bool {
        guard pictureCommandApplies(command) else { return false }
        switch command {
        case .viewerHistogram, .viewerExposureWarnings, .viewerFocusPeaking, .viewerFocusPoint, .viewerScores,
            .viewerInfo, .viewerZoomTool, .viewerSelectArea, .viewerLiveText, .viewerFilmstrip, .viewerSyncPictures:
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
        case .viewerUseSavedEdits, .viewerAutoAdjust:
            var next = settings
            if command == .viewerUseSavedEdits {
                next.rawFiles.savedEdits.toggle()
            } else {
                next.rawFiles.autoAdjust.toggle()
            }
            settings = next
            onSettingsChange(next)
        case .viewerCompare:
            if pictures.isComparing {
                endCompare()
            } else {
                onCompare(true)
            }
        case .viewerMakeSelect:
            onCompareMove(.makeSelect)
        case .viewerSwapCompare:
            onCompareMove(.swap)
        case .viewerExtendSelectionRight, .viewerExtendSelectionLeft:
            return onExtendSelection(command == .viewerExtendSelectionRight)
        default:
            pictures.run(command)
        }
        refreshChrome()
        return true
    }

    /// The pane's pointer tool becomes `tool`, as its button, item or key chooses it: kept as the pane's, and the app's.
    func choosePointerTool(_ tool: PointerTool) {
        guard settings.pictureTools.pointer != tool else { return }
        var next = settings
        next.pictureTools.pointer = tool
        settings = next
        onSettingsChange(next)
        refreshChrome()
    }

    // MARK: Compare

    var isComparing: Bool { pictures.isComparing }

    /// The candidate Compare shows on the right; nil without Compare.
    var comparePath: String? { pictures.isComparing ? pictures.candidate.path : nil }

    /// The file the bar names: Compare's candidate, or the file shown, the lead among several shown.
    var targetPath: String? { comparePath ?? path }

    /// Compare begins with `candidate` on the right; the picture shown stays on the left, drawn or begun.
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

    /// Esc or C: Compare ends, and the window shows the selection as it is, the two together.
    func endCompare() {
        guard pictures.isComparing else { return }
        pictures.endCompare()
        onCompare(false)
        refreshChrome()
    }

    /// Compare ends as the selection ended it, the window showing what it says next.
    func endCompareQuietly() {
        compareWhenShown = nil
        guard pictures.isComparing else { return }
        pictures.endCompare()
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

    /// The list's items in the filmstrip, `current`, the lead, ringed in the accent, and the rest of the selection at
    /// `members` more lightly. A step among the items it shows already moves its rings alone.
    func showFilmstrip(_ strip: ViewerStrip, current: Int?, members: IndexSet = [], selectMark: Int? = nil) {
        if filmstripItems === strip {
            filmstrip.ring(current, members: members, selectMark: selectMark)
        } else {
            filmstripItems = strip
            filmstrip.show(strip.filmstripItems, current: current, members: members, selectMark: selectMark)
        }
        updateFilmstripShown()
    }

    /// The filmstrip shows where it applies and is turned on, with several shown too, whose items it rings (the owner,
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

    /// The Picture menu and the tools it holds show in the bar from when a picture is begun, as `pictureBar` does, or
    /// while several shown hold a picture; dimmed until it is drawn.
    var showsPictureMenu: Bool {
        !pictures.stage.isHidden && (pictures.showsSeveral ? pictures.picturesAmongSeveral : true)
    }

    /// The tools' symbols in the bar while a picture shows, and the RAW's badge.
    var pictureBar: ViewerHeaderView.PictureBar? {
        // A picture begun and not drawn yet has the bar it will have, its tools dimmed until it is drawn, so the bar
        // doesn't change as it lands; several shown have it while a picture is among them.
        guard showsPictureMenu else { return nil }
        var on = Set<PictureTool>()
        var enabled = Set<PictureTool>()
        for tool in PictureTool.allCases {
            if pictures.isOn(tool) { on.insert(tool) }
            if pictureCommandApplies(tool.command) { enabled.insert(tool) }
        }
        return ViewerHeaderView.PictureBar(
            on: on, enabled: enabled, badge: pictures.badge?.text, badgeTooltip: pictures.badge?.tooltip,
            rendering: pictures.isRendering,
            several: pictures.showsSeveral, alone: !pictures.showsSeveral && !pictures.isComparing,
            liveText: !pictures.showsSeveral && !pictures.isComparing && PictureTextReader.isSupported)
    }

    /// Every tool of the Picture menu and ⋯ and the bar, dimmed where it doesn't apply, checked where it is on.
    var pictureMenuTools: [ShortcutCommandID: ViewerHeaderView.Tool] {
        var tools: [ShortcutCommandID: ViewerHeaderView.Tool] = [:]
        for command in ViewerHeaderView.menuTools {
            let tool = PictureTool.allCases.first { $0.command == command }
            let on =
                switch command {
                case .viewerNavigator: settings.pictureTools.navigator
                case .viewerUseSavedEdits: settings.rawFiles.savedEdits
                case .viewerAutoAdjust: settings.rawFiles.autoAdjust
                default:
                    tool.map(pictures.isOn) ?? (command == .viewerRawPreview && pictures.showsEmbedded && showsPicture)
                }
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
