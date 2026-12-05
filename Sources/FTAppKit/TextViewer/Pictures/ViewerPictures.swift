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
    /// The select's whole as Make Select or Swap took it away, for the candidate stepped to next if that is its file
    /// (Swap): handed over rather than made again.
    private var wholeHandedOver: PictureSlot.HandedWhole?
    /// Settings → General ▸ Use more memory, disk and processor for speed: what the pictures shown make and keep
    /// (`PictureSlot.memory`, `keepsPartBehind`) and the loader's budget. Given as the viewer is made and whenever the
    /// setting changes, so the first picture shown has it too.
    var memory = MemoryForSpeed.standard {
        didSet {
            guard memory != oldValue else { return }
            loader.use(memory)
            for slot in [main, candidate] {
                slot.keepsPartBehind = memory.keepsPartBehind
                slot.memory = memory
            }
        }
    }
    /// The pictures shown together following one the person moved, so their moves aren't followed in turn.
    private var syncing = false
    /// The select's turn, zoom and place as Make Select or Swap found them, for the picture that becomes the select
    /// once it is drawn: the two go on as they were shown.
    private var selectView: SelectView?
    /// The face ⇧Z went to last in the picture guiding the walk, nil before it or once the guide fits again.
    private(set) var faceWalk: FaceWalk?
    /// The place of that face among the guide's faces.
    var faceRank: Int? { faceWalk?.rank }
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
    /// Where the pointer is, in the window: Survey's ✕ shows on the picture under it. A test gives its own.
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
    /// The zoom of the picture the bars tell of, other than the select, changed (Compare's candidate, Survey's active
    /// picture), or it moved: the bars say its zoom.
    var onZoomChange: () -> Void = {}
    /// The beep of ⇧Z finding no face, or no picture drawn yet to look in; a test listens for it.
    var faceBeep: () -> Void = { NSSound.beep() }

    /// The picture of `slot` zooms to the pane's last zoom and place, and tells it of a zoom chosen and of where the
    /// picture leading the others rests: not while the mouse is held on any of them, as a hold on another picture
    /// moves the leading one by the link, and a hold chooses no place.
    private func keepsZoom(_ slot: PictureSlot) {
        slot.imageView.lastZoom = { [weak self] in self?.lastZoom() }
        slot.imageView.onZoomChosen = { [weak self] zoom in self?.onZoomChosen(zoom) }
        slot.imageView.lastPlace = { [weak self] in self?.lastPlace() }
        slot.imageView.onPlaceRested = { [weak self, weak slot] middle in
            guard let self, let slot, !self.isHeld else { return }
            let leads = self.isSurveying ? slot === self.surveyActiveSlot : slot === self.main
            if leads { self.onPlaceRested(middle) }
        }
    }

    /// The zoom of `slot`'s picture changed, or it moved: the bars hear of it for the picture they tell of only, not
    /// for each of Survey's pictures following it at every step of a drag.
    private func zoomChanged(of slot: PictureSlot?) {
        guard let slot, isSurveying ? slot === surveyActiveSlot : isComparing && slot === candidate else { return }
        onZoomChange()
    }

    /// Whether the mouse is held on any picture shown, which shows it zoomed while held.
    var isHeld: Bool { (slots + surveyShown).contains { $0.imageView.isHeld } }

    init(loader: PictureLoader = .shared) {
        self.loader = loader
        main = PictureSlot(panel: stage.main, loader: loader)
        candidate = PictureSlot(panel: stage.candidate, loader: loader)
        for slot in [main, candidate] {
            slot.onChange = { [weak self] in self?.onChange() }
            slot.onViewChange = { [weak self, weak slot] in self?.viewChanged(of: slot) }
            slot.onUserMove = { [weak self, weak slot] before, began, inverts in
                self?.userMoved(slot, before: before, began: began, inverts: inverts)
            }
        }
        candidate.imageView.onChange = { [weak self] in self?.zoomChanged(of: self?.candidate) }
        // The candidate opens at the select's zoom, place and turn, with Sync Pictures on, all at once.
        candidate.onFirstDrawn = { [weak self] in
            guard let self, self.isComparing else { return }
            self.openSynced(self.candidate)
            // A step of the candidate goes to its own face nearest the select's, while the select is on its face.
            self.centerOnOwnFace(self.candidate)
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
    /// `keepsCompare`: Compare goes on with `path` as its select (Make Select, Swap, or a link's original found as it
    /// is read); `handsWholeOver`: the select's whole goes to the candidate stepped to next (Make Select, Swap).
    func show(
        _ path: String, modified: Date?, fit: ViewerImageView.Fit, scale: CGFloat, middle: CGPoint? = nil,
        again: Bool = false, keepsCompare: Bool = false, handsWholeOver: Bool = false
    ) {
        if !again, !keepsCompare, isComparing { endCompare() }
        if !again {
            // Make Select and Swap go on from the new select's face nearest the one the walk was on.
            if !keepsCompare { faceWalk = nil }
            facesWork?.cancel()
        }
        // Taken before the slot shows the new select, which may come at once from what is kept of it; one not drawn yet
        // (a link's original found as it is read) keeps what was taken as it was begun.
        let taken = selectView
        selectView = nil
        wholeHandedOver = handsWholeOver && keepsCompare && isComparing ? main.wholeShown : nil
        if keepsCompare, isComparing {
            let view = main.imageView
            selectView =
                main.drawn == nil && taken != nil
                ? taken : SelectView(rotation: view.rotation, fit: view.fit, place: view.place)
        }
        main.show(
            path, modified: modified, rawFiles: settings.rawFiles, fit: fit, scale: scale, middle: middle, again: again)
        keepWanted()
    }

    /// The picture shown, begun before its file was read, was read with the date `modified`: one made of the file
    /// as it was before is made again.
    func confirm(modified: Date?) {
        main.confirm(modified: modified)
    }

    /// The file shown was moved or renamed from `old` to `new`: its picture follows it.
    func moved(from old: String, to new: String) {
        if let path = main.path, samePath(path, old) { main.moved(to: new) }
        keepWanted()
    }

    /// File Trail renamed or moved files, or folders they are in, and `rename` gives where each path is now: the
    /// pictures shown beside the one shown (Survey's, those waiting to come back to it, Compare's candidate) follow
    /// their files, each its zoom, place and turn kept. The picture shown follows its own (`moved`).
    func follow(_ rename: (String) -> String) {
        survey?.follow(rename)
        for slot in surveySlots {
            if let path = slot.path { slot.moved(to: rename(path)) }
        }
        if isComparing, let path = candidate.path { candidate.moved(to: rename(path)) }
        loader.keep(only: wantedPaths, for: ObjectIdentifier(self))
    }

    /// Nothing shown: another kind of file is.
    func clear() {
        wholeHandedOver = nil
        if isComparing { endCompare() }
        main.clear()
        candidate.clear(keepingBehind: false)
        // The files around stay wanted: another kind of file shown between pictures keeps the read-ahead its step
        // made (`prepareAhead` follows each step and changes it).
        keepWanted()
    }

    /// Makes the pictures among `paths` ready, the files around the one shown, nearest first: the first `aheadCount`
    /// are ahead in the direction the last step went, the rest behind. Each gets its embedded JPEG, or its picture;
    /// the nearest pictures ahead have their RAW rendered too, as many as `memory` says. The work for any other file
    /// not begun is taken back.
    func prepareAhead(_ paths: [String], aheadCount: Int, memory: MemoryForSpeed = .standard) {
        self.memory = memory
        var wanted: [(path: String, wants: PictureWants)] = []
        for (index, path) in paths.enumerated() where PictureReader.isPicture(path: path) {
            var wants = main.wantsAhead(settings.rawFiles)
            // Every file ahead has its RAW rendered (the owner, 2026-11-30); those behind keep their embedded JPEG.
            wants.rendersRaw = index < aheadCount
            wanted.append((path, wants))
        }
        ahead = wanted.map(\.path)
        keepWanted()
        for each in wanted { loader.load(each.path, wants: each.wants, ahead: true) }
    }

    /// The files the pictures shown and those ahead are of: each by its own spelling, which the loader tells apart.
    private var wantedPaths: [String] {
        [main.path, candidate.path].compactMap { $0 } + ahead + surveySlots.compactMap(\.path)
    }

    /// Whether `one` and `other` are the same path, by their bytes, as two names that differ only in how an accent is
    /// stored are two files; two missing ones are the same.
    nonisolated static func same(_ one: String?, _ other: String?) -> Bool {
        switch (one, other) {
        case (nil, nil): true
        case (let one?, let other?): one.utf8.elementsEqual(other.utf8)
        default: false
        }
    }

    /// Takes back the work not begun for the files no longer wanted.
    private func keepWanted() {
        loader.keep(only: wantedPaths, for: ObjectIdentifier(self))
    }

    /// The slots that show a picture now.
    private var slots: [PictureSlot] { isComparing ? [main, candidate] : [main] }

    // MARK: Compare

    /// Compare begins: the picture shown stays on the left, and `path` shows on the right as the candidate.
    func beginCompare(candidate path: String, modified: Date? = nil) {
        isComparing = true
        stage.comparing = true
        stage.layoutSubtreeIfNeeded()
        candidate.show(path, modified: modified, rawFiles: settings.rawFiles, fit: main.imageView.fit, scale: 1)
        // Shown from what is kept of it: checked against the disk, as another app may have saved it since.
        if modified == nil { candidate.confirmWithDisk() }
        main.panel.caption.isHidden = false
        candidate.panel.caption.isHidden = false
        main.panel.needsLayout = true
        candidate.panel.needsLayout = true
        keepWanted()
        onChange()
    }

    /// ← and → in Compare: the candidate steps to `path`, at the select's zoom and place.
    func stepCandidate(to path: String) {
        guard isComparing else { return }
        updateCaptions()
        // Swap: the select's whole goes to the candidate, which shows its file now, drawn as soon as it is.
        let handed = wholeHandedOver
        wholeHandedOver = nil
        candidate.show(
            path, modified: nil, rawFiles: settings.rawFiles, fit: main.imageView.fit, scale: 1, handed: handed)
        candidate.confirmWithDisk()
        keepWanted()
        onChange()
    }

    /// Esc or C: one picture again, the select.
    func endCompare() {
        guard isComparing else { return }
        isComparing = false
        selectView = nil
        captionNames = nil
        stage.comparing = false
        wholeHandedOver = nil
        // The candidate's pictures, the one kept of the file it showed before too, are let go with it.
        candidate.clear(keepingBehind: false)
        main.panel.caption.isHidden = true
        candidate.panel.caption.isHidden = true
        main.panel.needsLayout = true
        candidate.panel.needsLayout = true
        keepWanted()
        onChange()
    }

    /// The names over the two pictures.
    func setCaptions(select: String, candidate name: String) {
        captionNames = (select, name)
        updateCaptions()
    }

    /// The captions over the two pictures.
    private func updateCaptions() {
        guard let names = captionNames else { return }
        main.panel.caption.stringValue = "Select: \(names.select)"
        candidate.panel.caption.stringValue = "Candidate: \(names.candidate)"
        main.panel.needsLayout = true
        candidate.panel.needsLayout = true
    }

    /// The new select drawn after Make Select or Swap: it takes the turn, zoom and place the select had, in that order
    /// (a turn fits a fitted picture again), and the candidate, drawn already, follows it with Sync Pictures on.
    private func selectDrawn() {
        if let kept = selectView {
            selectView = nil
            guard isComparing else { return }
            syncing = true
            if main.imageView.rotation != kept.rotation { main.imageView.rotation = kept.rotation }
            if kept.fit == .none { main.imageView.show(place: kept.place) }
            syncing = false
        }
        // Begun with Compare on (from Survey), or after Make Select or Swap: the candidate drawn first follows it.
        guard isComparing, candidate.drawn != nil else { return }
        openSynced(candidate)
    }

    // MARK: Sync Pictures

    /// Whether the pictures shown together move as one (Sync Pictures, kept per pane, on at first).
    var syncs: Bool { settings.pictureTools.sync }

    /// The pictures shown together, which Sync Pictures moves as one: Compare's two, or Survey's.
    private var shownTogether: [PictureSlot] {
        if isSurveying { return surveyShown }
        return isComparing ? [main, candidate] : []
    }

    /// Whether two pictures or more are shown together, for Sync Pictures to apply to.
    var showsTogether: Bool { shownTogether.count >= 2 }

    /// The scale or the place `slot` shows changed: the walk through the faces starts over once the picture it is
    /// guided by fits again (Z, a click, Zoom to Fit).
    private func viewChanged(of slot: PictureSlot?) {
        guard let slot, slot === faceGuide, slot.imageView.fit != .none else { return }
        faceWalk = nil
    }

    /// The person changed how `slot` shows, from `before`, in a gesture that began at `began`: with Sync Pictures on,
    /// or off with ⌥ held as the gesture began, the other pictures shown together follow (the owner, 2026-12-05). A
    /// zoom or a fit lines them up, each at the zoom `slot` has and at the same place of itself, as a share of its
    /// width and height, at every step of the gesture, so a zoom told in steps (the scale, then the place) ends lined
    /// up; a move takes each the same distance on screen from where it is, so each keeps its own place against the
    /// others, and one fitted stays fitted. Each keeps its zoom and place the rest of the time: turning Sync Pictures
    /// on moves nothing.
    private func userMoved(
        _ slot: PictureSlot?, before: ViewerImageView.View, began: ViewerImageView.View, inverts: Bool
    ) {
        guard !syncing, let slot, slot.drawn != nil, syncs != inverts,
            shownTogether.contains(where: { $0 === slot })
        else { return }
        let others = shownTogether.filter { $0 !== slot && $0.drawn != nil }
        let view = slot.imageView
        let now = view.view
        // Survey's pictures open from a RAW's embedded JPEG: zoomed in, each has its RAW rendered.
        if isSurveying, now.fit == .none { slot.rendersRaw() }
        guard !others.isEmpty else { return }
        syncing = true
        defer { syncing = false }
        let zoomed = began.fit != .none || abs(began.scale - now.scale) > 0.0001
        let moved = CGPoint(
            x: (now.origin.x - before.origin.x) * now.scale, y: (now.origin.y - before.origin.y) * now.scale)
        for other in others {
            if now.fit != .none {
                other.imageView.fit(like: view)
            } else if zoomed {
                if isSurveying { other.rendersRaw() }
                other.imageView.show(place: (now.scale, view.place.middle))
            } else if other.imageView.fit == .none {
                other.imageView.move(byScreen: moved)
            }
        }
        stage.needsLayout = true
    }

    /// The picture leading those shown together, which a picture drawn after them opens as: the select, Survey's
    /// active picture, else any drawn but `slot`.
    private func syncSource(besides slot: PictureSlot) -> PictureSlot? {
        if let lead = isSurveying ? surveyActiveSlot : main, lead !== slot, lead.drawn != nil { return lead }
        return shownTogether.first { $0 !== slot && $0.drawn != nil }
    }

    /// `slot`'s picture, drawn after the others shown together: with Sync Pictures on it opens turned, zoomed and
    /// placed as the picture leading them shows; off, as a picture opens.
    private func openSynced(_ slot: PictureSlot) {
        guard syncs, let from = syncSource(besides: slot) else { return }
        syncing = true
        defer { syncing = false }
        let view = slot.imageView
        if view.rotation != from.imageView.rotation { view.rotation = from.imageView.rotation }
        if from.imageView.fit != .none {
            view.fit(like: from.imageView)
        } else {
            if isSurveying { slot.rendersRaw() }
            view.show(place: from.imageView.place)
        }
    }

    // MARK: Faces and links

    /// The face ⇧Z went to last in the picture guiding the walk, and its place among that picture's faces.
    struct FaceWalk: Equatable {
        var face: PictureFace
        var rank: Int
    }

    /// The picture whose faces ⇧Z walks through (the owner, 2026-12-04): the select, or Survey's active picture,
    /// the others going to their own face nearest its face; with Sync Pictures off, the one the keys act on alone.
    private var faceGuide: PictureSlot? { syncs ? (isSurveying ? surveyActiveSlot : main) : keyTarget }

    /// The pictures drawn that follow the guide to their own faces with Sync Pictures on: Compare's candidate,
    /// Survey's other pictures.
    private func faceFollowers(of guide: PictureSlot) -> [PictureSlot] {
        guard syncs else { return [] }
        return shownTogether.filter { $0 !== guide && $0.drawn != nil }
    }

    /// The picture the keys act on alone, with Sync Pictures off: the selection's lead, which is Compare's candidate
    /// and Survey's active picture; else the picture shown.
    private var keyTarget: PictureSlot {
        if isSurveying, let active = surveyActiveSlot { return active }
        return isComparing ? candidate : main
    }

    /// ⇧Z and ⌥⇧Z: the guide's next face, or the one before, centered on its eyes, round from the last to the first
    /// and back (the owner, 2026-12-04). Zoomed in already, at that zoom; fitted, at the zoom last chosen in the pane,
    /// else 100% (`ViewerImageView.zoomTarget`). In Compare and Survey with Sync Pictures on, each other picture goes
    /// to its own face nearest the guide's, so a subject that moved lines up, and they then move together with the
    /// differences kept; one with no face near goes to the guide's place. The guide with no face: a beep.
    func zoomToFace(by step: Int) {
        guard let guide = faceGuide, guide.drawn != nil else { return faceBeep() }
        // Fitted again since (Z, a click): the walk starts over.
        if guide.imageView.fit != .none { faceWalk = nil }
        facesWork?.cancel()
        let shown = [guide] + faceFollowers(of: guide)
        let paths = shown.map(\.path)
        facesWork = Task { [weak self] in
            let found = await Self.faces(of: shown)
            guard let self, !Task.isCancelled, self.faceGuide === guide,
                paths.elementsEqual(shown.map(\.path), by: Self.same)
            else { return }
            self.goToFace(by: step, in: shown, found: found)
        }
    }

    /// The faces of each of `slots`, looked for side by side.
    private static func faces(of slots: [PictureSlot]) async -> [[PictureFace]] {
        // Each begun before any is waited for: Vision works on them together, off the main thread.
        let looking = slots.map { slot in Task { await slot.findFaces() } }
        var found: [[PictureFace]] = []
        for each in looking { found.append(await each.value) }
        return found
    }

    /// Goes to the face a step of `step` from the one the walk is on, among the faces of the guide, `shown`'s first;
    /// each other of `shown` to its own face nearest it, by `found`, each slot's faces in order.
    private func goToFace(by step: Int, in shown: [PictureSlot], found: [[PictureFace]]) {
        guard let guide = shown.first, let faces = found.first else { return }
        // Another guide since (Make Select, another picture of Survey made active): on from its face nearest.
        let from = faceWalk.flatMap { PictureFaces.nearest(to: $0.face.target, among: faces) }
        guard let next = PictureFaces.step(from: from, by: step, count: faces.count) else { return faceBeep() }
        let face = faces[next]
        faceWalk = FaceWalk(face: face, rank: next)
        let view = guide.imageView
        // Zoomed in already, at that zoom; fitted, at the zoom last chosen in the pane.
        let scale = view.fit == .none ? view.scale : view.zoomTarget
        syncing = true
        if isSurveying { guide.rendersRaw() }
        view.show(place: (scale, PictureFaces.middle(of: face, turned: view.rotation)))
        for (slot, faces) in zip(shown.dropFirst(), found.dropFirst()) {
            let imageView = slot.imageView
            if imageView.rotation != view.rotation { imageView.rotation = view.rotation }
            // One with no face near goes to the guide's place.
            let own = PictureFaces.match(face, among: faces)
            let middle = own.map { PictureFaces.middle(of: $0, turned: imageView.rotation) } ?? view.place.middle
            if isSurveying { slot.rendersRaw() }
            imageView.show(place: (scale, middle))
        }
        syncing = false
        stage.needsLayout = true
        onChange()
    }

    /// `slot`, drawn after the walk went to a face (Compare's candidate stepped to, a picture coming into Survey):
    /// centered on its own face nearest the guide's, once found; none near, it stays linked.
    private func centerOnOwnFace(_ slot: PictureSlot) {
        guard syncs, let walk = faceWalk, let guide = faceGuide, guide !== slot, guide.imageView.fit == .none else {
            return
        }
        let path = slot.path
        Task { [weak self] in
            let faces = await slot.findFaces()
            guard let self, Self.same(slot.path, path), self.faceWalk == walk, let guide = self.faceGuide,
                guide !== slot,
                guide.imageView.fit == .none, let own = PictureFaces.match(walk.face, among: faces)
            else { return }
            guard self.shownTogether.contains(where: { $0 === slot }) else { return }
            let view = slot.imageView
            self.syncing = true
            if self.isSurveying { slot.rendersRaw() }
            view.show(place: (guide.imageView.scale, PictureFaces.middle(of: own, turned: view.rotation)))
            self.syncing = false
            self.onChange()
        }
    }

    // MARK: The tools

    /// Whether a picture is shown, to which the tools apply: in Survey, any of its pictures.
    var showsPicture: Bool { isSurveying ? surveyShown.contains { $0.drawn != nil } : main.drawn != nil }

    /// Whether `tool` can be used now; Compare also needs another file to compare with (`canCompare`).
    func applies(_ command: ShortcutCommandID, canCompare: Bool) -> Bool {
        // Survey: its pictures zoom and turn together, the navigator on each; the other tools are off.
        if command == .viewerSyncPictures { return showsTogether }
        if isSurveying {
            return [
                .viewerZoom, .viewerZoomActual, .viewerZoomToFace, .viewerZoomToPreviousFace, .viewerRotateRight,
                .viewerRotateLeft, .viewerNavigator,
            ].contains(command) && showsPicture
        }
        return switch command {
        case .viewerZoom, .viewerZoomActual, .viewerZoomToFace, .viewerZoomToPreviousFace, .viewerHistogram,
            .viewerExposureWarnings,
            .viewerFocusPeaking,
            .viewerInfo,
            .viewerNavigator, .viewerRotateRight, .viewerRotateLeft:
            showsPicture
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

    /// Z, Zoom to 100% or to Fit, R and ⇧R act on every picture shown together with Sync Pictures on (the others
    /// following the one zoomed), else on the one the keys act on alone.

    /// Runs a tool's command that `applies`; Compare's and the tools that are kept are the viewer's to run.
    func run(_ command: ShortcutCommandID) {
        switch command {
        case .viewerZoom: zoomTarget?.imageView.zoomToggle()
        case .viewerZoomActual: actualSizeAtLastPlace()
        case .viewerZoomToFace: zoomToFace(by: 1)
        case .viewerZoomToPreviousFace: zoomToFace(by: -1)
        case .viewerRawPreview where !isSurveying: for slot in slots where slot.switchesRaw { slot.switchRaw() }
        case .viewerRotateRight, .viewerRotateLeft: turn(right: command == .viewerRotateRight)
        default: break
        }
        onChange()
    }

    /// The bar's badge, for the picture on the left.
    var badge: PictureBadge? { main.badge }
    var isRendering: Bool { slots.contains { $0.isRendering } }

    /// The picture Z and the zoom keys zoom, the others following it with Sync Pictures on: the select, or Survey's
    /// active picture (one drawn while it is read); with Sync Pictures off, the one the keys act on alone.
    var zoomTarget: PictureSlot? {
        guard syncs else { return keyTarget.drawn != nil ? keyTarget : nil }
        if isSurveying {
            if let active = surveyActiveSlot, active.drawn != nil { return active }
            return surveyShown.first { $0.drawn != nil }
        }
        return main
    }

    /// R and ⇧R: with Sync Pictures on every picture shown turns together, by the turn of the one leading them; off,
    /// the one the keys act on alone.
    private func turn(right: Bool) {
        let turning = syncs && !shownTogether.isEmpty ? shownTogether : [keyTarget]
        // From the turn of a picture drawn: one still being read shows upright until it is placed as the others.
        guard let from = (syncs ? zoomTarget : keyTarget) ?? turning.first(where: { $0.drawn != nil }) ?? turning.first
        else { return }
        var turned = from.imageView.rotation
        if right { turned.turnRight() } else { turned.turnLeft() }
        for slot in turning { slot.imageView.rotation = turned }
        stage.needsLayout = true
    }

    // MARK: Survey

    /// Survey's pictures, one for each of the stage's Survey panels, made the first time it begins.
    private(set) var surveySlots: [PictureSlot] = []
    /// Survey is on: two to six pictures together in place of the one shown.
    private(set) var isSurveying = false
    /// What Survey shows and which picture is active, while it is on or its active picture shows alone (Return).
    var survey: SurveyState?

    /// The slot of Survey's active picture.
    var surveyActiveSlot: PictureSlot? {
        guard isSurveying, let survey, surveyShown.indices.contains(survey.active) else { return nil }
        return surveyShown[survey.active]
    }

    /// The slot of Survey's picture `view` is in, and its place.
    func surveySlot(containing view: NSView) -> Int? {
        surveyShown.firstIndex { view === $0.panel || view.isDescendant(of: $0.panel) }
    }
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
    /// `slides`: the pictures slide to their new places, one having been taken out or put in.
    ///
    /// A picture shown already stays in its own slot and panel, which moves to its new place: what was made of it (the
    /// part at its own pixels, the RAW rendered, its faces) stays, nothing is read again, and the slide starts from
    /// where it was. Only a picture coming in takes a slot of its own, placed at once.
    func showSurvey(_ paths: [String], slides: Bool = false) {
        // The walk through the faces of the picture shown alone doesn't go on in Survey.
        if !isSurveying { faceWalk = nil }
        isSurveying = true
        // The picture shown alone, hidden behind Survey's pictures, asks for no whole while they show.
        main.makesWholes = false
        // The files on either side of the one under Survey aren't stepped to: those made ready ahead as the viewer
        // opened on it are let go, those not begun never made.
        ahead = []
        let panels = stage.surveyPanels(paths.count)
        while surveySlots.count < panels.count { surveySlots.append(makeSurveySlot(panels[surveySlots.count])) }
        // Each picture shown already keeps its slot, matched by its path; the others take the slots left.
        var free = surveySlots[...]
        let own: [PictureSlot?] = paths.map { path in
            free.firstIndex { $0.path.map { samePath($0, path) } ?? false }.map { free.remove(at: $0) }
        }
        surveySlots = own.map { $0 ?? free.removeFirst() } + free
        stage.orderSurveyPanels(surveySlots.map(\.panel))
        var comingIn: [PictureSlot] = []
        placingSurvey = true
        for (slot, path) in zip(surveySlots, paths) where slot.path.map({ !samePath($0, path) }) ?? true {
            // Placed at once where it goes, not slid from another picture's place.
            slot.panel.frame = .zero
            slot.show(path, modified: nil, rawFiles: .embeddedOnly, fit: .opening, scale: 1)
            slot.confirmWithDisk()
            comingIn.append(slot)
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
        // Those coming in drawn at once, from memory, open as the others show with Sync Pictures on.
        for slot in comingIn where slot.drawn != nil { openSynced(slot) }
        stage.needsLayout = true
        keepWanted()
        onChange()
    }

    /// A slot for Survey's pictures, shown in `panel`.
    private func makeSurveySlot(_ panel: PicturePanel) -> PictureSlot {
        let slot = PictureSlot(panel: panel, loader: loader)
        // Survey's pictures are small: each has the part shown made, not its whole.
        slot.makesWholes = false
        slot.tools = surveyTools
        slot.imageView.clickZooms = false
        slot.imageView.keepsMiddleWhenResized = true
        slot.imageView.onChange = { [weak self, weak slot] in self?.zoomChanged(of: slot) }
        keepsZoom(slot)
        slot.room = room
        slot.onChange = { [weak self] in
            self?.stage.needsLayout = true
            self?.onChange()
        }
        slot.onViewChange = { [weak self, weak slot] in self?.viewChanged(of: slot) }
        slot.onUserMove = { [weak self, weak slot] before, began, inverts in
            self?.userMoved(slot, before: before, began: began, inverts: inverts)
        }
        slot.onFirstDrawn = { [weak self, weak slot] in self?.surveyPictureDrawn(slot) }
        // A click chooses the picture; a drag still moves the pictures, zoomed. A click on the ✕ is the ✕'s alone, so
        // taking a picture out never also chooses the one that slides into its place.
        let click = NSClickGestureRecognizer(
            target: surveyClickTarget, action: #selector(SurveyClickTarget.clicked(_:)))
        click.delaysPrimaryMouseButtonEvents = false
        click.delegate = surveyClickTarget
        panel.addGestureRecognizer(click)
        panel.survey.pointer = { [weak self] in self?.pointer() }
        return slot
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
        faceWalk = nil
        for slot in surveySlots where slot.path != nil { slot.clear() }
        stage.surveyCount = 0
        // Shown alone again: zoomed in, it asks for its whole again.
        main.makesWholes = true
        keepWanted()
        onChange()
    }

    /// A picture of Survey came: the layout takes its shape, and it opens zoomed as the others are.
    private func surveyPictureDrawn(_ slot: PictureSlot?) {
        stage.needsLayout = true
        guard let slot, !placingSurvey else { return }
        // As the others show, with Sync Pictures on.
        openSynced(slot)
        // Zoomed to a face: on its own face nearest the active picture's.
        centerOnOwnFace(slot)
    }

    /// The sidecars of the pictures `changed` changed on disk: Survey's pictures among them are read again, for their
    /// stars, keeping their zoom.
    func sidecarsChanged(_ changed: Set<DiskPath>) {
        // What is kept of each was made with what its sidecars said then, those made ready ahead and those viewed
        // before alike: made again once stepped to. The file's own date, which a step checks, didn't change.
        for path in changed { loader.forget(path.string) }
        // Compare's candidate, whose caption has its stars, as Survey's pictures; the select is the file shown.
        if isComparing, let path = candidate.path, changed.contains(DiskPath(path)) { candidate.readAgain() }
        for slot in surveyShown {
            guard let path = slot.path, changed.contains(DiskPath(path)) else { continue }
            slot.readAgain()
        }
    }

    /// Whether Zoom to 25%, 50% or 200% would change Survey's active picture.
    func canZoomSurvey(to scale: CGFloat) -> Bool {
        guard isSurveying, let slot = zoomTarget, slot.drawn != nil else { return false }
        return abs(slot.imageView.scale - scale) > 0.001
    }

    /// Zoom to 25%, 50% or 200% in Survey (the owner, 2026-12-04): the active picture at `scale`, from the middle of
    /// what shows, the others following it with Sync Pictures on; a zoom chosen, as in the picture shown alone.
    func zoomSurvey(to scale: CGFloat) {
        guard canZoomSurvey(to: scale), let slot = zoomTarget else { return }
        slot.imageView.zoom(to: scale)
    }

    /// Zoom to 100% or to Fit (⌃Z): the picture Z zooms, at the place last zoomed to in the pane; the others follow it
    /// with Sync Pictures on.
    func actualSizeAtLastPlace() {
        zoomTarget?.imageView.actualSizeToggle()
    }
}

/// The target of the clicks on Survey's pictures, which tells which picture was clicked, and refuses a click on a
/// picture's ✕, the ✕'s alone, whatever order AppKit gives the two.
@MainActor
final class SurveyClickTarget: NSObject, NSGestureRecognizerDelegate {
    private let action: (NSView?) -> Void

    init(_ action: @escaping (NSView?) -> Void) {
        self.action = action
    }

    @objc func clicked(_ recognizer: NSGestureRecognizer) { action(recognizer.view) }

    func gestureRecognizer(
        _ gestureRecognizer: NSGestureRecognizer, shouldAttemptToRecognizeWith event: NSEvent
    ) -> Bool {
        guard let panel = gestureRecognizer.view as? PicturePanel else { return true }
        return !panel.survey.takesClick(at: event.locationInWindow)
    }
}
