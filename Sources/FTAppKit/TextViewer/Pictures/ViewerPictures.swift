// The viewer's pictures: the one shown, the files ahead, the tools and Compare
import AppKit
import FTFileSystem
import FTFoundation

/// The pictures of a viewer: the one shown, or two side by side in Compare, the files on either side made ahead, the
/// tools and their keys. The viewer's controller hands it the file shown and the files ahead, and asks it what its
/// tools can do now.
@MainActor
final class ViewerPictures {
    let stage = PictureStageView()
    let main: PictureSlot
    /// Compare's picture stepped through, on the right.
    let candidate: PictureSlot
    private let loader: PictureLoader
    /// Compare is on: the picture shown stays on the left as the select, and ← → step the candidate.
    private(set) var isComparing = false
    /// The files made ready ahead.
    private(set) var ahead: [String] = []
    /// A picture's zoom and place moving the other's, so the second move doesn't move the first again.
    private var linking = false
    /// The select's turn, zoom and place as Make Select or Swap found them, for the picture that becomes the select
    /// once it is drawn: the two go on as they were shown.
    private var selectView: SelectView?
    /// How Compare's two pictures move together: the select's place 0, the candidate's 1.
    private(set) var compareLinks = PictureLinks(count: 2)
    /// The rank of the face ⇧Z went to last in the picture shown (and Compare's candidate), nil before it or once the
    /// picture fits again.
    private(set) var faceRank: Int?
    /// ⇧Z looking for faces.
    private var facesWork: Task<Void, Never>?
    /// The names Compare's captions show.
    private var captionNames: (select: String, candidate: String)?

    /// How the select is shown: its turn, how it is sized, and its scale and middle.
    private struct SelectView {
        var rotation: PictureRotation
        var fit: ViewerImageView.Fit
        var place: (scale: CGFloat, middle: CGPoint)
    }

    var settings = TextViewerSettings() {
        didSet {
            main.tools = settings.pictureTools
            candidate.tools = settings.pictureTools
            for slot in surveySlots { slot.tools = surveyTools }
        }
    }
    /// The bar and the menus follow what changed.
    var onChange: () -> Void = {}
    /// Where the pointer is, in the window, for Z's key (`zoomAtPointer`); a test gives its own.
    var pointer: () -> NSPoint? = { nil }
    /// The zoom last chosen in the pane, kept by the pane while the app runs (the owner, 2026-12-04): what Z, a click,
    /// the holds and the faces zoom to. Nil: none chosen yet, 100%.
    var lastZoom: () -> CGFloat? = { nil }
    /// A zoom chosen by hand in any of the pictures, for the pane to keep.
    var onZoomChosen: (CGFloat) -> Void = { _ in }
    /// The place last zoomed to in the pane, kept by the pane while the app runs (the owner, 2026-12-04): where Z
    /// zooms with the pointer off the picture, as a share of it. Nil: none yet, the middle.
    var lastPlace: () -> CGPoint? = { nil }
    /// The select, or Survey's active picture, came to rest zoomed in at this middle, for the pane to keep.
    var onPlaceRested: (CGPoint) -> Void = { _ in }

    /// The picture of `slot` zooms to the pane's last zoom and place, and tells it of a zoom chosen and of where the
    /// picture leading the others rests.
    private func keepsZoom(_ slot: PictureSlot) {
        slot.imageView.lastZoom = { [weak self] in self?.lastZoom() }
        slot.imageView.onZoomChosen = { [weak self] zoom in self?.onZoomChosen(zoom) }
        slot.imageView.lastPlace = { [weak self] in self?.lastPlace() }
        slot.imageView.onPlaceRested = { [weak self, weak slot] middle in
            guard let self, let slot else { return }
            let leads = self.isSurveying ? slot === self.surveyActiveSlot : slot === self.main
            if leads { self.onPlaceRested(middle) }
        }
    }

    init(loader: PictureLoader = .shared) {
        self.loader = loader
        main = PictureSlot(panel: stage.main, loader: loader)
        candidate = PictureSlot(panel: stage.candidate, loader: loader)
        for slot in [main, candidate] {
            slot.onChange = { [weak self] in self?.onChange() }
        }
        main.onViewChange = { [weak self] in
            guard let self else { return }
            // Fitted again (Z, a click, Zoom to Fit): the walk through the faces starts over, Compare or not.
            if self.main.imageView.fit != .none { self.faceRank = nil }
            self.link(from: self.main, to: self.candidate)
        }
        candidate.onViewChange = { [weak self] in self?.link(from: self?.candidate, to: self?.main) }
        // The candidate opens at the select's zoom, place and turn, which the link gives it all at once: turned on its
        // own first, the candidate's move would be followed by the select, to the place the candidate opened at.
        candidate.onFirstDrawn = { [weak self] in
            guard let self, self.isComparing else { return }
            self.link(from: self.main, to: self.candidate)
            // A step of the candidate keeps the face's rank, while the select is on its face.
            if let rank = self.faceRank, self.main.imageView.fit == .none { self.centerCandidate(onFace: rank) }
        }
        main.onFirstDrawn = { [weak self] in self?.selectDrawn() }
        keepsZoom(main)
        keepsZoom(candidate)
        // A window not on screen (a test's) has no pointer over it.
        pointer = { [weak self] in
            guard let window = self?.stage.window, window.isVisible else { return nil }
            return window.mouseLocationOutsideOfEventStream
        }
    }

    isolated deinit {
        // A viewer gone wants nothing more made.
        loader.keep(only: [], for: ObjectIdentifier(self))
    }

    /// The screen the pictures are made for, given by the viewer.
    var room: () -> (size: CGSize, hdr: Bool) = { (CGSize(width: 3840, height: 2160), false) } {
        didSet {
            main.room = room
            candidate.room = room
            for slot in surveySlots { slot.room = room }
        }
    }

    // MARK: The picture shown

    /// Shows the picture at `path`, opening at `fit` and `scale`, with the middle of what shows at `middle` (a share of
    /// the picture's width and height) when it opens zoomed in; `again`: the same file changed on disk, its zoom kept.
    /// Compare ends with another file.
    /// `keepsCompare`: Compare goes on with `path` as its select, the candidate stepped to after (Make Select, Swap).
    func show(
        _ path: String, modified: Date?, fit: ViewerImageView.Fit, scale: CGFloat, middle: CGPoint? = nil,
        again: Bool = false, keepsCompare: Bool = false
    ) {
        if !again, !keepsCompare, isComparing { endCompare() }
        if !again {
            faceRank = nil
            facesWork?.cancel()
        }
        // Taken before the slot shows the new select, which may come at once from what is kept of it; one not drawn yet
        // (a link's original found as it is read) keeps what was taken as it was begun.
        let taken = selectView
        selectView = nil
        if keepsCompare, isComparing {
            let view = main.imageView
            selectView =
                main.drawn == nil && taken != nil
                ? taken : SelectView(rotation: view.rotation, fit: view.fit, place: view.place)
        }
        main.show(
            path, modified: modified, rawFiles: settings.rawFiles, fit: fit, scale: scale, middle: middle, again: again)
        loader.keep(only: wantedPaths, for: ObjectIdentifier(self))
    }

    /// The picture shown, begun before its file was read, was read with the date `modified`: one made of the file
    /// as it was before is made again.
    func confirm(modified: Date?) {
        main.confirm(modified: modified)
    }

    /// The file shown was moved or renamed from `old` to `new`: its picture follows it.
    func moved(from old: String, to new: String) {
        if let path = main.path, samePath(path, old) { main.moved(to: new) }
        loader.keep(only: wantedPaths, for: ObjectIdentifier(self))
    }

    /// Nothing shown: another kind of file is.
    func clear() {
        if isComparing { endCompare() }
        main.clear()
        candidate.clear()
    }

    /// Makes the pictures among `paths` ready, the files around the one shown, nearest first: the first `aheadCount`
    /// are ahead in the direction the last step went, the rest behind. Each gets its embedded JPEG, or its picture;
    /// the nearest pictures ahead have their RAW rendered too, as many as `memory` says. The work for any other file
    /// not begun is taken back.
    func prepareAhead(_ paths: [String], aheadCount: Int, memory: MemoryForSpeed = .standard) {
        loader.use(memory)
        main.keepsPartBehind = memory.keepsPartBehind
        candidate.keepsPartBehind = memory.keepsPartBehind
        var wanted: [(path: String, wants: PictureWants)] = []
        for (index, path) in paths.enumerated() where PictureReader.isPicture(path: path) {
            var wants = main.wantsAhead(settings.rawFiles)
            // Every file ahead has its RAW rendered (the owner, 2026-11-30); those behind keep their embedded JPEG.
            wants.rendersRaw = index < aheadCount
            wanted.append((path, wants))
        }
        ahead = wanted.map(\.path)
        loader.keep(only: wantedPaths, for: ObjectIdentifier(self))
        for each in wanted { loader.load(each.path, wants: each.wants, ahead: true) }
    }

    private var wantedPaths: Set<String> {
        Set([main.path, candidate.path].compactMap { $0 } + ahead + surveySlots.compactMap(\.path))
    }

    /// The slots that show a picture now.
    private var slots: [PictureSlot] { isComparing ? [main, candidate] : [main] }

    // MARK: Compare

    /// Compare begins: the picture shown stays on the left, and `path` shows on the right as the candidate.
    func beginCompare(candidate path: String, modified: Date? = nil) {
        isComparing = true
        compareLinks.relink()
        stage.comparing = true
        stage.layoutSubtreeIfNeeded()
        candidate.show(path, modified: modified, rawFiles: settings.rawFiles, fit: main.imageView.fit, scale: 1)
        // Shown from what is kept of it: checked against the disk, as another app may have saved it since.
        if modified == nil { candidate.confirmWithDisk() }
        main.panel.caption.isHidden = false
        candidate.panel.caption.isHidden = false
        main.panel.needsLayout = true
        candidate.panel.needsLayout = true
        loader.keep(only: wantedPaths, for: ObjectIdentifier(self))
        onChange()
    }

    /// ← and → in Compare: the candidate steps to `path`, at the select's zoom and place.
    func stepCandidate(to path: String) {
        guard isComparing else { return }
        // Another candidate is linked again: the face's rank, kept, places it again once drawn.
        compareLinks.relink()
        updateCaptions()
        candidate.show(path, modified: nil, rawFiles: settings.rawFiles, fit: main.imageView.fit, scale: 1)
        candidate.confirmWithDisk()
        loader.keep(only: wantedPaths, for: ObjectIdentifier(self))
        onChange()
    }

    /// Esc or C: one picture again, the select.
    func endCompare() {
        guard isComparing else { return }
        isComparing = false
        selectView = nil
        compareLinks.relink()
        captionNames = nil
        stage.comparing = false
        candidate.clear()
        main.panel.caption.isHidden = true
        candidate.panel.caption.isHidden = true
        main.panel.needsLayout = true
        candidate.panel.needsLayout = true
        loader.keep(only: wantedPaths, for: ObjectIdentifier(self))
        onChange()
    }

    /// The names over the two pictures.
    func setCaptions(select: String, candidate name: String) {
        captionNames = (select, name)
        updateCaptions()
    }

    /// The captions say "Unlinked" while one picture was moved on its own.
    private func updateCaptions() {
        guard let names = captionNames else { return }
        let unlinked = compareLinks.isUnlinked ? " \u{00B7} Unlinked" : ""
        main.panel.caption.stringValue = "Select: \(names.select)\(unlinked)"
        candidate.panel.caption.stringValue = "Candidate: \(names.candidate)\(unlinked)"
        main.panel.needsLayout = true
        candidate.panel.needsLayout = true
    }

    /// The new select drawn after Make Select or Swap: it takes the turn, zoom and place the select had, in that order
    /// (a turn fits a fitted picture again), and the candidate follows it.
    private func selectDrawn() {
        // Begun with Compare on (from Survey): the candidate drawn first follows it.
        guard let kept = selectView else { return link(from: main, to: candidate) }
        selectView = nil
        guard isComparing else { return }
        if main.imageView.rotation != kept.rotation { main.imageView.rotation = kept.rotation }
        if kept.fit == .none { main.imageView.show(place: kept.place) }
        link(from: main, to: candidate)
    }

    /// The other picture shows the part `from` shows, at its scale and turned as it is, but for how far one was moved
    /// on its own; moved alone itself (⌥-drag), the other stays, and the difference is kept. Fitted, they are linked
    /// again.
    private func link(from: PictureSlot?, to: PictureSlot?) {
        guard isComparing, !linking, let from, let to, from.drawn != nil, to.drawn != nil else { return }
        let index = from === main ? 0 : 1
        if from.imageView.fit != .none, compareLinks.isUnlinked {
            compareLinks.relink()
            faceRank = nil
            updateCaptions()
            onChange()
        }
        if from.imageView.movesAlone, from.imageView.fit == .none {
            compareLinks.movedAlone(
                index, to: from.imageView.place.middle, beside: 1 - index, at: to.imageView.place.middle)
            updateCaptions()
            onChange()
            return
        }
        linking = true
        defer { linking = false }
        if to.imageView.rotation != from.imageView.rotation { to.imageView.rotation = from.imageView.rotation }
        if from.imageView.fit != .none {
            to.imageView.fit(like: from.imageView)
        } else {
            let place = from.imageView.place
            to.imageView.show(
                place: (place.scale, compareLinks.middle(of: 1 - index, whenMoved: index, to: place.middle)))
        }
    }

    // MARK: Faces and links

    /// ⇧Z and ⌥⇧Z: the next face of the picture, or the one before, centered on its eyes, round from the last to the
    /// first and back (the owner, 2026-12-04). Zoomed in already, at that zoom; fitted, at the zoom last chosen in the
    /// pane, else 100% (`ViewerImageView.zoomTarget`). In Compare each picture goes to its own face of the
    /// same rank, so a subject that moved lines up, and the two then move together with the difference kept. No face:
    /// a beep.
    func zoomToFace(by step: Int) {
        let shown = slots
        guard shown.allSatisfy({ $0.drawn != nil }) else { return NSSound.beep() }
        // Fitted again since (Z, a click): the walk starts over.
        if main.imageView.fit != .none { faceRank = nil }
        facesWork?.cancel()
        let paths = shown.map(\.path)
        facesWork = Task { [weak self] in
            var found: [[PictureFace]] = []
            for slot in shown { found.append(await slot.findFaces()) }
            guard let self, !Task.isCancelled, shown.elementsEqual(self.slots, by: ===), paths == shown.map(\.path)
            else { return }
            self.goToFace(from: self.faceRank, by: step, found: found)
        }
    }

    /// Goes to the face a step of `step` from `rank` among `found`, each slot's faces in order.
    private func goToFace(from rank: Int?, by step: Int, found: [[PictureFace]]) {
        let shown = slots
        guard let faces = found.first, let next = PictureFaces.step(from: rank, by: step, count: faces.count) else {
            return NSSound.beep()
        }
        faceRank = next
        let view = main.imageView
        // Zoomed in already, at that zoom; fitted, at the zoom last chosen in the pane.
        let scale = view.fit == .none ? view.scale : view.zoomTarget
        linking = true
        var middles: [CGPoint] = []
        for (slot, faces) in zip(shown, found) {
            let imageView = slot.imageView
            if imageView.rotation != view.rotation { imageView.rotation = view.rotation }
            // A candidate with fewer faces follows the select as linked.
            let face = faces.indices.contains(next) ? faces[next] : nil
            let middle = face.map { PictureFaces.middle(of: $0, turned: imageView.rotation) } ?? view.place.middle
            imageView.show(place: (scale, middle))
            middles.append(imageView.place.middle)
        }
        linking = false
        if isComparing { compareLinks.placed(middles) }
        updateCaptions()
        onChange()
    }

    /// The candidate stepped to with a face's rank kept: centered on its own face of that rank, once found.
    private func centerCandidate(onFace rank: Int) {
        let path = candidate.path
        facesWork?.cancel()
        facesWork = Task { [weak self] in
            guard let self else { return }
            let faces = await self.candidate.findFaces()
            guard !Task.isCancelled, self.isComparing, self.candidate.path == path, self.faceRank == rank,
                self.main.imageView.fit == .none, faces.indices.contains(rank)
            else { return }
            let view = self.candidate.imageView
            self.linking = true
            view.show(place: (self.main.imageView.scale, PictureFaces.middle(of: faces[rank], turned: view.rotation)))
            self.linking = false
            self.compareLinks.placed([self.main.imageView.place.middle, view.place.middle])
            self.updateCaptions()
            self.onChange()
        }
    }

    /// Whether one of the pictures shown together was moved on its own: ⌥Z links them again.
    var isUnlinked: Bool { isSurveying ? surveyLinks.isUnlinked : isComparing && compareLinks.isUnlinked }

    /// ⌥Z: the pictures move together again, each showing the part the select (Survey's active picture) shows.
    func linkAgain() {
        if isSurveying {
            surveyLinks.relink()
            linkSurvey(from: surveyActiveSlot ?? surveyShown.first)
        } else if isComparing {
            compareLinks.relink()
            faceRank = nil
            link(from: main, to: candidate)
            updateCaptions()
        }
        onChange()
    }

    // MARK: The tools

    /// Whether a picture is shown, to which the tools apply: in Survey, any of its pictures.
    var showsPicture: Bool { isSurveying ? surveyShown.contains { $0.drawn != nil } : main.drawn != nil }

    /// Whether `tool` can be used now; Compare also needs another file to compare with (`canCompare`).
    func applies(_ command: ShortcutCommandID, canCompare: Bool) -> Bool {
        // Survey: its pictures zoom and turn together, the navigator on each; the other tools are off.
        if isSurveying {
            if command == .viewerLinkAgain { return surveyLinks.isUnlinked }
            return [.viewerZoom, .viewerZoomActual, .viewerRotateRight, .viewerRotateLeft, .viewerNavigator].contains(
                command)
                && showsPicture
        }
        return switch command {
        case .viewerZoom, .viewerZoomActual, .viewerZoomToFace, .viewerZoomToPreviousFace, .viewerHistogram,
            .viewerExposureWarnings,
            .viewerFocusPeaking,
            .viewerInfo,
            .viewerNavigator, .viewerRotateRight, .viewerRotateLeft:
            showsPicture
        case .viewerLinkAgain: isComparing && compareLinks.isUnlinked
        case .viewerRawPreview: showsPicture && slots.contains { $0.switchesRaw }
        case .viewerCompare: isComparing || (showsPicture && canCompare)
        case .viewerMakeSelect, .viewerSwapCompare: isComparing
        default: false
        }
    }

    /// Whether `tool` is on now, for its checkmark.
    func isOn(_ tool: PictureTool) -> Bool {
        tool == .compare ? isComparing : settings.pictureTools[tool]
    }

    /// Runs a tool's command that `applies`; Compare's and the tools that are kept are the viewer's to run.
    func run(_ command: ShortcutCommandID) {
        if isSurveying {
            switch command {
            // From the menu or the palette: the active picture, at the place last zoomed to; Z's key zooms at the
            // pointer (`zoomAtPointer`).
            case .viewerZoom: zoomSurvey(at: surveyActiveSlot, window: nil, byKey: false)
            case .viewerZoomActual: actualSizeAtPointer()
            case .viewerRotateRight, .viewerRotateLeft: turnSurvey(right: command == .viewerRotateRight)
            case .viewerLinkAgain: linkAgain()
            default: break
            }
            onChange()
            return
        }
        switch command {
        case .viewerZoom: main.imageView.zoomToggle()
        case .viewerZoomActual: actualSizeAtPointer()
        case .viewerZoomToFace: zoomToFace(by: 1)
        case .viewerZoomToPreviousFace: zoomToFace(by: -1)
        case .viewerLinkAgain: linkAgain()
        case .viewerRawPreview: for slot in slots where slot.switchesRaw { slot.switchRaw() }
        case .viewerRotateRight, .viewerRotateLeft:
            // Both turn together, by the select's turn.
            var turned = main.imageView.rotation
            if command == .viewerRotateRight { turned.turnRight() } else { turned.turnLeft() }
            for slot in slots { slot.imageView.rotation = turned }
        default: break
        }
        onChange()
    }

    /// The bar's badge, for the picture on the left.
    var badge: PictureBadge? { main.badge }
    var isRendering: Bool { slots.contains { $0.isRendering } }

    // MARK: Survey

    /// Survey's pictures, one for each of the stage's Survey panels, made the first time it begins.
    private(set) var surveySlots: [PictureSlot] = []
    /// Survey is on: two to six pictures together in place of the one shown.
    private(set) var isSurveying = false
    /// What Survey shows and which picture is active, while it is on or its active picture shows alone (Return).
    var survey: SurveyState?
    /// The pictures taken out of Survey because their files went (Move to Trash), which come back if they do (Undo).
    var surveyGone: [String] = []

    /// The slot of Survey's active picture.
    var surveyActiveSlot: PictureSlot? {
        guard isSurveying, let survey, surveyShown.indices.contains(survey.active) else { return nil }
        return surveyShown[survey.active]
    }

    /// The slot of Survey's picture `view` is in, and its place.
    func surveySlot(containing view: NSView) -> Int? {
        surveyShown.firstIndex { view === $0.panel || view.isDescendant(of: $0.panel) }
    }
    /// One of Survey's pictures moving the others, so their moves don't move it again.
    private var linkingSurvey = false
    /// How Survey's pictures move together, in the order shown.
    private(set) var surveyLinks = PictureLinks(count: 0)
    /// The pictures `surveyLinks` is of, in its order.
    private var surveyLinked: [String] = []
    /// The zoom, place and turn Survey's pictures shared as they were last laid out again (one taken out, or put back):
    /// what a picture drawn after opens at while none of the others is drawn yet, all moved to new places.
    private var surveyView: SurveyView?
    /// Survey's pictures are being given their new places: one drawn at once is placed once all have theirs.
    private var placingSurvey = false
    /// A click on Survey's picture at a place: it becomes active.
    var onSurveyClick: (Int) -> Void = { _ in }
    private var clickTarget: SurveyClickTarget?

    /// The tools Survey's pictures have: the navigator as the pane chose it, the histogram, the warnings, focus peaking
    /// and the info off.
    private var surveyTools: PictureToolsShown {
        var tools = settings.pictureTools
        tools.histogram = false
        tools.exposureWarnings = false
        tools.focusPeaking = false
        tools.info = false
        tools.filmstrip = false
        return tools
    }

    /// The slots that show Survey's pictures now, in its order.
    var surveyShown: [PictureSlot] { Array(surveySlots.prefix(stage.surveyCount)) }

    /// The pointer moved over the viewer, or left it: the ✕ shows on the picture it is over.
    func surveyPointerMoved() {
        for slot in surveyShown { slot.panel.survey.pointerMoved() }
    }

    /// Survey shows `paths` (two to six), each fitted in its place, a RAW from its embedded JPEG until it is zoomed;
    /// `slides`: the pictures slide to their new places, one having been taken out.
    func showSurvey(_ paths: [String], slides: Bool = false) {
        isSurveying = true
        // The files on either side of the one under Survey aren't stepped to: those made ready ahead as the viewer
        // opened on it are let go, those not begun never made.
        ahead = []
        let panels = stage.surveyPanels(paths.count)
        while surveySlots.count < panels.count {
            let slot = PictureSlot(panel: panels[surveySlots.count], loader: loader)
            slot.tools = surveyTools
            slot.imageView.clickZooms = false
            slot.imageView.keepsMiddleWhenResized = true
            keepsZoom(slot)
            slot.room = room
            slot.onChange = { [weak self] in
                self?.stage.needsLayout = true
                self?.onChange()
            }
            slot.onViewChange = { [weak self, weak slot] in self?.linkSurvey(from: slot) }
            slot.onFirstDrawn = { [weak self, weak slot] in self?.surveyPictureDrawn(slot) }
            // A click chooses the picture; a drag still moves the pictures, zoomed.
            let click = NSClickGestureRecognizer(
                target: surveyClickTarget, action: #selector(SurveyClickTarget.clicked(_:)))
            click.delaysPrimaryMouseButtonEvents = false
            panels[surveySlots.count].addGestureRecognizer(click)
            panels[surveySlots.count].survey.pointer = { [weak self] in self?.pointer() }
            surveySlots.append(slot)
        }
        // The view the pictures share, taken before any is shown in another place, and the links in the new order,
        // each picture still shown keeping how far it was moved on its own: a picture kept in memory is drawn at once,
        // and placed by them.
        surveyView =
            surveyShown.lazy.compactMap { slot in
                self.surveyIndex(of: slot).flatMap {
                    slot.drawn == nil ? nil : SurveyView(slot.imageView, links: self.surveyLinks, index: $0)
                }
            }.first
        let kept = surveyLinked
        let keptLinks = surveyLinks
        surveyLinks = PictureLinks(
            offsets: paths.map { path in
                kept.firstIndex(of: path).map { keptLinks.offsets[$0] } ?? .zero
            })
        surveyLinked = paths
        let fit = surveyView?.fit ?? surveyShown.first?.imageView.fit ?? .opening
        var moved: [PictureSlot] = []
        placingSurvey = true
        for (slot, path) in zip(surveySlots, paths) where slot.path.map({ !samePath($0, path) }) ?? true {
            slot.show(path, modified: nil, rawFiles: .embeddedOnly, fit: fit == .none ? .opening : fit, scale: 1)
            slot.confirmWithDisk()
            moved.append(slot)
        }
        placingSurvey = false
        for slot in surveySlots.dropFirst(paths.count) where slot.path != nil { slot.clear() }
        // Each picture's shape as it shows, turned by R or ⇧R.
        stage.surveyAspects = { [weak self] in
            self?.surveyShown.map { slot in
                slot.header.map { header in
                    let shown = slot.imageView.rotation.turned(header.pixelSize)
                    return Double(shown.width / max(1, shown.height))
                }
            } ?? []
        }
        stage.slidesNextLayout = slides
        stage.surveyCount = paths.count
        // Those drawn at once, from memory, take the view they share now.
        for slot in moved where slot.drawn != nil { placeSurveyPicture(slot, from: surveyView) }
        stage.needsLayout = true
        loader.keep(only: wantedPaths, for: ObjectIdentifier(self))
        onChange()
    }

    /// What hears the clicks on Survey's pictures.
    private var surveyClickTarget: SurveyClickTarget {
        if let made = clickTarget { return made }
        let made = SurveyClickTarget { [weak self] view in
            guard let self, let view, let index = self.surveySlot(containing: view) else { return }
            self.onSurveyClick(index)
        }
        clickTarget = made
        return made
    }

    /// Survey ends: its pictures go, and the one shown is shown again.
    func endSurvey() {
        guard isSurveying else { return }
        isSurveying = false
        surveyView = nil
        surveyLinks = PictureLinks(count: 0)
        surveyLinked = []
        for slot in surveySlots where slot.path != nil { slot.clear() }
        stage.surveyCount = 0
        loader.keep(only: wantedPaths, for: ObjectIdentifier(self))
        onChange()
    }

    /// A picture of Survey came: the layout takes its shape, and it opens zoomed as the others are.
    private func surveyPictureDrawn(_ slot: PictureSlot?) {
        stage.needsLayout = true
        guard let slot, !placingSurvey else { return }
        // As another drawn shows, else as they all showed before they moved to new places.
        let shown = surveyShown.lazy.compactMap { other -> SurveyView? in
            guard other !== slot, other.drawn != nil, let index = self.surveyIndex(of: other) else { return nil }
            return SurveyView(other.imageView, links: self.surveyLinks, index: index)
        }.first
        placeSurveyPicture(slot, from: shown ?? surveyView)
    }

    /// `slot`'s picture, drawn, turned and zoomed as `view` says, at its place by the links.
    private func placeSurveyPicture(_ slot: PictureSlot, from view: SurveyView?) {
        guard let view, let index = surveyIndex(of: slot) else { return }
        linkingSurvey = true
        defer { linkingSurvey = false }
        if slot.imageView.rotation != view.rotation { slot.imageView.rotation = view.rotation }
        guard view.fit == .none else { return }
        slot.rendersRaw()
        let offset = surveyLinks.offsets.indices.contains(index) ? surveyLinks.offsets[index] : .zero
        slot.imageView.show(place: (view.scale, CGPoint(x: view.base.x + offset.x, y: view.base.y + offset.y)))
    }

    /// Every picture of Survey shows the part `from` shows, by the share of its width and height, at its scale and
    /// turned as it is: one zoom, one place, one turn, as Compare's two.
    private func linkSurvey(from: PictureSlot?) {
        guard isSurveying, !linkingSurvey, let from, from.drawn != nil, let index = surveyIndex(of: from) else {
            return
        }
        // Fitted, they are linked again.
        if from.imageView.fit != .none, surveyLinks.isUnlinked {
            surveyLinks.relink()
            onChange()
        }
        // Moved alone (⌥-drag): the others stay, and the difference is kept.
        if from.imageView.movesAlone, from.imageView.fit == .none,
            let other = surveyShown.firstIndex(where: { $0 !== from && $0.drawn != nil })
        {
            let wasUnlinked = surveyLinks.isUnlinked
            surveyLinks.movedAlone(
                index, to: from.imageView.place.middle, beside: other,
                at: surveyShown[other].imageView.place.middle)
            from.rendersRaw()
            if surveyLinks.isUnlinked != wasUnlinked { onChange() }
            return
        }
        linkingSurvey = true
        defer { linkingSurvey = false }
        let place = from.imageView.place
        for (each, slot) in surveyShown.enumerated() where slot !== from && slot.drawn != nil {
            if slot.imageView.rotation != from.imageView.rotation { slot.imageView.rotation = from.imageView.rotation }
            if from.imageView.fit != .none {
                slot.imageView.fit(like: from.imageView)
            } else {
                slot.rendersRaw()
                slot.imageView.show(
                    place: (place.scale, surveyLinks.middle(of: each, whenMoved: index, to: place.middle)))
            }
        }
        if from.imageView.fit == .none { from.rendersRaw() }
        stage.needsLayout = true
    }

    /// The sidecars of the pictures `changed` changed on disk: Survey's pictures among them are read again, for their
    /// stars, keeping their zoom.
    func sidecarsChanged(_ changed: Set<DiskPath>) {
        // Compare's candidate, whose caption has its stars, as Survey's pictures; the select is the file shown.
        if isComparing, let path = candidate.path, changed.contains(DiskPath(path)) { candidate.readAgain() }
        for slot in surveyShown {
            guard let path = slot.path, changed.contains(DiskPath(path)) else { continue }
            slot.readAgain()
        }
    }

    /// The place of `slot` among the pictures Survey shows.
    private func surveyIndex(of slot: PictureSlot) -> Int? {
        surveyShown.firstIndex { $0 === slot }
    }

    /// Z in Survey: every picture between fit and the zoom last chosen together, at the point under the pointer
    /// (`window`, in the window) of the picture `at`, or with none at the place last zoomed to in the pane. `byKey`: Z's
    /// key, whose zoom from fitted follows the pointer while Z is down (`ViewerImageView.keyZoomBegan`). The picture
    /// zoomed.
    @discardableResult
    func zoomSurvey(at slot: PictureSlot?, window: NSPoint?, byKey: Bool) -> ViewerImageView? {
        guard isSurveying, let slot = slot ?? surveyShown.first(where: { $0.drawn != nil }) else { return nil }
        let view = slot.imageView
        if byKey {
            view.keyZoomBegan(at: window)
        } else {
            view.zoomToggle(at: window.map { view.keyboardView.convert($0, from: nil) })
        }
        linkSurvey(from: slot)
        return view
    }

    /// The picture under the pointer, and the pointer in the window over it; with the pointer over no picture, the
    /// select, or Survey's active picture, and no point.
    private func pointed() -> (slot: PictureSlot, window: NSPoint?)? {
        let pointer = pointer()
        // Over the picture itself, not the room around it.
        let under = pointer.flatMap { pointer in
            (isSurveying ? surveyShown : slots).first { slot in
                slot.drawn != nil && slot.imageView.pictureFrame.contains(slot.imageView.convert(pointer, from: nil))
            }
        }
        if let under { return (under, pointer) }
        let leading = isSurveying ? surveyActiveSlot ?? surveyShown.first { $0.drawn != nil } : main
        return leading.map { ($0, nil) }
    }

    /// Zoom to 100% or to Fit (⌃Z): the picture under the pointer at the point under it, or with the pointer over none
    /// the select (Survey's active picture) at the place last zoomed to; the others follow, linked.
    func actualSizeAtPointer() {
        guard let (slot, window) = pointed() else { return }
        let view = slot.imageView
        view.actualSizeToggle(at: window.map { view.keyboardView.convert($0, from: nil) })
        if isSurveying { linkSurvey(from: slot) }
    }

    /// Z's key (the owner, 2026-12-04): the picture under the pointer zooms at the point under it, as a click does:
    /// from fitted to the zoom last chosen, the part shown following the pointer while Z is down; zoomed, back to fit.
    /// With the pointer over no picture, the select, or Survey's active picture, at the place last zoomed to in the
    /// pane. The picture that took the key, and how it was sized before, for the key's release.
    func zoomAtPointer() -> (view: ViewerImageView, fit: ViewerImageView.Fit, place: (scale: CGFloat, middle: CGPoint))?
    {
        guard let (target, window) = pointed() else { return nil }
        let before = (view: target.imageView, fit: target.imageView.fit, place: target.imageView.place)
        if isSurveying {
            zoomSurvey(at: target, window: window, byKey: true)
        } else {
            target.imageView.keyZoomBegan(at: window)
        }
        onChange()
        return before
    }

    /// R and ⇧R in Survey: every picture turns together.
    func turnSurvey(right: Bool) {
        guard let first = surveyShown.first else { return }
        var turned = first.imageView.rotation
        if right { turned.turnRight() } else { turned.turnLeft() }
        for slot in surveyShown { slot.imageView.rotation = turned }
        stage.needsLayout = true
    }
}

/// The target of the clicks on Survey's pictures, which tells which picture was clicked.
@MainActor
final class SurveyClickTarget: NSObject {
    private let action: (NSView?) -> Void

    init(_ action: @escaping (NSView?) -> Void) {
        self.action = action
    }

    @objc func clicked(_ recognizer: NSGestureRecognizer) { action(recognizer.view) }
}

/// The zoom, place and turn Survey's pictures share: where the link alone puts each picture's middle, `base`, as a
/// share of its width and height, before how far it was moved on its own.
private struct SurveyView {
    var rotation: PictureRotation
    var fit: ViewerImageView.Fit
    var scale: CGFloat
    var base: CGPoint

    /// As `view` shows, picture `index` of `links`.
    @MainActor init(_ view: ViewerImageView, links: PictureLinks, index: Int) {
        rotation = view.rotation
        fit = view.fit
        let place = view.place
        scale = place.scale
        let offset = links.offsets.indices.contains(index) ? links.offsets[index] : .zero
        base = CGPoint(x: place.middle.x - offset.x, y: place.middle.y - offset.y)
    }
}
