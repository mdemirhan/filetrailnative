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
    private(set) var isComparing = false {
        didSet { if isComparing != oldValue { updateLiveTextApplies() } }
    }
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
    /// Where ⇧Z's walk through the faces, or ⇧A's through the focus areas, is: nil before it, once the guide fits
    /// again, or once other pictures show.
    private(set) var faceWalk: FaceWalk?
    /// The place among the guide's faces, or its focus areas, of the one it went to last.
    var faceRank: Int? { faceWalk?.rank }
    /// ⇧Z or ⇧A looking for faces or focus areas.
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
            for slot in severalSlots { slot.tools = severalTools }
            if settings.rawFiles != oldValue.rawFiles { rawFilesChanged() }
        }
    }

    /// How the pictures among several shown show a RAW: from its embedded JPEG until zoomed, rendered as the pane's
    /// switches say.
    private var severalRawFiles: RawFilesOptions {
        var options = settings.rawFiles
        options.show = .embeddedOnly
        return options
    }

    /// The pane's RAW options changed: each picture shown takes them, a RAW shown rendered again where the switches
    /// changed (`PictureSlot.rawFilesChanged`), and the files ahead are asked for as they are now, so a step lands on
    /// one rendered so. The file hidden behind several shown takes them as they end (`endSeveral`), never rendered for
    /// no one.
    private func rawFilesChanged() {
        if !showsSeveral { main.rawFilesChanged(settings.rawFiles) }
        candidate.rawFilesChanged(settings.rawFiles)
        for slot in severalPictures { slot.rawFilesChanged(severalRawFiles) }
        if let asked = aheadAsked {
            prepareAhead(asked.paths, aheadCount: asked.count, memory: memory)
        } else {
            keepWanted()
        }
    }
    /// The bar and the menus follow what changed.
    var onChange: () -> Void = {}
    /// Where the pointer is, in the window: the ✕ of an item shown with others shows on the one under it. A test gives its own.
    var pointer: () -> NSPoint? = { nil }
    /// The zoom last chosen in the pane, kept by the pane while the app runs (the owner, 2026-12-04): what Z, a double-click,
    /// the holds and the faces zoom to. Nil: none chosen yet, 100%.
    var lastZoom: () -> CGFloat? = { nil }
    /// A zoom chosen by hand in any of the pictures, for the pane to keep.
    var onZoomChosen: (CGFloat) -> Void = { _ in }
    /// The place last zoomed to in the pane, kept by the pane while the app runs (the owner, 2026-12-04): where Z
    /// zooms with the pointer off the picture, as a share of it. Nil: none yet, the middle.
    var lastPlace: () -> CGPoint? = { nil }
    /// The select, or the picture the zoom acts on among several shown (`zoomTarget`), came to rest zoomed in at this
    /// middle, for the pane to keep.
    var onPlaceRested: (CGPoint) -> Void = { _ in }
    /// The zoom of the picture the bars tell of, other than the select, changed (Compare's candidate, the picture the
    /// zoom acts on among several shown, `zoomTarget`), or it moved: the bars say its zoom.
    var onZoomChange: () -> Void = {}
    /// The beep of ⇧Z finding no face, or ⇧A no focus point, or no picture drawn yet to look in; a test listens for it.
    var faceBeep: () -> Void = { NSSound.beep() }

    /// The picture of `slot` zooms to the pane's last zoom and place, and tells it of a zoom chosen and of where the
    /// picture leading the others rests: not while the mouse is held on any of them, as a hold on another picture
    /// moves the leading one with Sync Pictures on, and a hold chooses no place.
    private func keepsZoom(_ slot: PictureSlot) {
        slot.imageView.lastZoom = { [weak self] in self?.lastZoom() }
        slot.imageView.onZoomChosen = { [weak self] zoom in self?.onZoomChosen(zoom) }
        slot.imageView.lastPlace = { [weak self] in self?.lastPlace() }
        slot.imageView.onPlaceRested = { [weak self, weak slot] middle in
            guard let self, let slot, !self.isHeld else { return }
            let leads = self.showsSeveral ? slot === self.zoomTarget : slot === self.main
            if leads { self.onPlaceRested(middle) }
        }
    }

    /// The zoom of `slot`'s picture changed, or it moved: the bars hear of it for the picture they tell of only
    /// (Compare's candidate, `zoomTarget` among several), not for each of the pictures shown together following it at
    /// every step of a drag.
    private func zoomChanged(of slot: PictureSlot?) {
        guard let slot, showsSeveral ? slot === zoomTarget : isComparing && slot === candidate else { return }
        onZoomChange()
    }

    /// Whether the mouse is held on any picture shown, which shows it zoomed while held.
    var isHeld: Bool { (slots + severalPictures).contains { $0.imageView.isHeld } }

    init(loader: PictureLoader = .shared) {
        self.loader = loader
        main = PictureSlot(panel: stage.main, loader: loader)
        candidate = PictureSlot(panel: stage.candidate, loader: loader)
        for slot in [main, candidate] {
            slot.onChange = { [weak self] in self?.onChange() }
            slot.onScores = { [weak self] in self?.weighSharpness() }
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
            // A step of the candidate goes to its face for the walk's count, while the select is on its face.
            self.centerOnOwnFace(self.candidate)
        }
        main.onFirstDrawn = { [weak self] in self?.selectDrawn() }
        // Live Text: the picture shown alone, its text found tells the bars; a press elsewhere clears a selection of it,
        // and Copy takes the text selected in place of the picture. Nothing in the bars hangs on the selection: Edit ▸
        // Copy asks when its menu opens.
        main.isShownAlone = true
        main.onTextFound = { [weak self] in self?.onChange() }
        main.imageView.onPress = { [weak self] in self?.main.clearTextSelection() }
        // Select Area: Copy takes the area drawn first; an area coming or going tells the bars and the menus.
        main.imageView.copiesArea = { [weak self] in self?.copyArea() ?? false }
        main.panel.area.onPresenceChange = { [weak self] in self?.onChange() }
        main.imageView.selectedText = { [weak self] in
            guard let text = self?.main.panel.text, text.hasSelection else { return nil }
            return text.selectedText
        }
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
            // Make Select and Swap go on with the walk, the new select at its face for the walk's step.
            if !keepsCompare { faceWalk = nil }
            facesWork?.cancel()
            facePresses = 0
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
        // Make Select and Swap move a file from one side to the other: what each side found of its file goes with it.
        let handing = keepsCompare && isComparing && !again
        // Live Text's text isn't handed over: Compare shows none, and its analyses would be held for nothing.
        if handing {
            findingsHanded = [main.found, candidate.found].map {
                var each = $0
                each.text = nil
                return each
            }
        }
        main.show(
            path, modified: modified, rawFiles: settings.rawFiles, fit: fit, scale: scale, middle: middle, again: again)
        if handing { for findings in findingsHanded { main.takeHanded(findings) } }
        weighSharpness()
        keepWanted()
    }

    /// What the select and the candidate had found of their files as Make Select or Swap moved them, for the slot each
    /// file goes to next; let go after the candidate's next step.
    private var findingsHanded: [PictureSlot.Findings] = []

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
    /// pictures shown beside the one shown (those shown together, Compare's candidate) follow
    /// their files, each its zoom, place and turn kept. The picture shown follows its own (`moved`).
    func follow(_ rename: (String) -> String) {
        for slot in severalSlots {
            if let path = slot.path { slot.moved(to: rename(path)) }
        }
        if let lead = leadPath { leadPath = rename(lead) }
        // The tiles of documents and folders follow theirs, their previews kept.
        var followed: [DiskPath: ItemTileView] = [:]
        for tile in tiles.values {
            tile.moved(to: rename(tile.path))
            followed[DiskPath(tile.path)] = tile
        }
        tiles = followed
        if isComparing, let path = candidate.path { candidate.moved(to: rename(path)) }
        keepWanted()
    }

    /// Nothing shown: another kind of file is.
    func clear() {
        wholeHandedOver = nil
        findingsHanded = []
        if isComparing { endCompare() }
        main.clear()
        candidate.clear(keepingBehind: false)
        // The files around stay wanted: another kind of file shown between pictures keeps the read-ahead its step
        // made (`prepareAhead` follows each step and changes it).
        keepWanted()
    }

    /// The viewer is put away for the pane's next Viewer view (`TextViewerController.putAway`): nothing shown, nothing
    /// read ahead, no part kept behind, and the loader asked for nothing for it, as a viewer gone leaves it.
    func putAway() {
        // Compare and several shown were ended by the viewer; the part kept behind goes too.
        if showsSeveral { endSeveral() }
        clear()
        main.clear(keepingBehind: false)
        ahead = []
        aheadAsked = nil
        faceWalk = nil
        facesWork?.cancel()
        facesWork = nil
        facePresses = 0
        facePressesGuide = nil
        // What Make Select or Swap handed over is of the files shown before.
        findingsHanded = []
        keepWanted()
    }

    /// Makes the pictures among `paths` ready, the files around the one shown, nearest first: the first `aheadCount`
    /// are ahead in the direction the last step went, the rest behind. Each gets its embedded JPEG, or its picture;
    /// the nearest pictures ahead have their RAW rendered too, as many as `memory` says. The work for any other file
    /// not begun is taken back.
    func prepareAhead(_ paths: [String], aheadCount: Int, memory: MemoryForSpeed = .standard) {
        self.memory = memory
        aheadAsked = (paths, aheadCount)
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

    /// The files ahead and how many of them have their RAW rendered, as asked last (`prepareAhead`).
    private var aheadAsked: (paths: [String], count: Int)?

    /// The files the pictures shown and those ahead are of: each by its own spelling, which the loader tells apart.
    private var wantedPaths: [String] {
        [main.path, candidate.path].compactMap { $0 } + ahead + severalSlots.compactMap(\.path)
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
        loader.keep(only: wantedPaths, adjustments: settings.rawFiles.adjustments, for: ObjectIdentifier(self))
    }

    /// The slots that show a picture now.
    private var slots: [PictureSlot] { isComparing ? [main, candidate] : [main] }

    // MARK: Compare

    /// Compare begins: the picture shown stays on the left, and `path` shows on the right as the candidate.
    func beginCompare(candidate path: String, modified: Date? = nil) {
        isComparing = true
        stage.comparing = true
        stage.layoutSubtreeIfNeeded()
        // With Sync Pictures off it opens as a file opens alone, fitted, whatever the select's zoom.
        candidate.show(
            path, modified: modified, rawFiles: settings.rawFiles, fit: syncs ? main.imageView.fit : .opening,
            scale: 1)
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
        // With Sync Pictures off the next candidate keeps the zoom and place of the one before, as a step to the next
        // file keeps them alone; on, it opens as the select shows (`openSynced`).
        // One not drawn yet (a step before it was) carries on what it was to open at.
        let own = candidate.imageView
        let kept =
            own.image != nil
            ? (fit: own.fit, scale: own.scale, middle: own.fit == .none ? own.place.middle : nil)
            : candidate.openingWaited ?? (fit: .opening, scale: 1, middle: nil)
        candidate.show(
            path, modified: nil, rawFiles: settings.rawFiles, fit: syncs ? main.imageView.fit : kept.fit,
            scale: syncs ? 1 : kept.scale, middle: syncs ? nil : kept.middle, handed: handed)
        candidate.confirmWithDisk()
        // Swap: the old select, now the candidate, keeps what was found of it.
        for findings in findingsHanded { candidate.takeHanded(findings) }
        findingsHanded = []
        // The candidate stepped to isn't scored yet: neither is the sharper until it is.
        weighSharpness()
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
        // What Make Select or Swap handed over is Compare's alone.
        findingsHanded = []
        // The candidate's pictures, the one kept of the file it showed before too, are let go with it.
        candidate.clear(keepingBehind: false)
        main.panel.caption.isHidden = true
        candidate.panel.caption.isHidden = true
        main.panel.needsLayout = true
        candidate.panel.needsLayout = true
        weighSharpness()
        keepWanted()
        onChange()
    }

    /// Compare's two weighed against each other once both are scored: the sharper by `PictureScores.sharperBy` says
    /// so on its panel; neither without Compare.
    func weighSharpness() {
        guard isComparing, let select = main.scores?.sharpness, let other = candidate.scores?.sharpness else {
            main.isSharper = false
            candidate.isSharper = false
            return
        }
        main.isSharper = select - other >= PictureScores.sharperBy
        candidate.isSharper = other - select >= PictureScores.sharperBy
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
        // Begun with Compare on (from several shown), or after Make Select or Swap: the candidate drawn first follows it.
        guard isComparing, candidate.drawn != nil else { return }
        openSynced(candidate)
    }

    // MARK: Sync Pictures

    /// Whether the pictures shown together move as one (Sync Pictures, kept per pane, on at first).
    var syncs: Bool { settings.pictureTools.sync }

    /// The pictures shown together, which Sync Pictures moves as one: Compare's two, or the pictures among several items shown.
    private var shownTogether: [PictureSlot] {
        if showsSeveral { return severalPictures }
        return isComparing ? [main, candidate] : []
    }

    /// Whether two pictures or more are shown together, for Sync Pictures to apply to.
    var showsTogether: Bool { shownTogether.count >= 2 }

    /// The scale or the place `slot` shows changed: the walk through the faces starts over once the picture it is
    /// guided by fits again (Z, a double-click, Zoom to Fit).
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
        guard !syncing, let slot, slot.drawn != nil else { return }
        let view = slot.imageView
        let now = view.view
        // The pictures shown together open from a RAW's embedded JPEG: zoomed in, each has its RAW rendered, the one
        // zoomed alone too (Sync off, or ⌥).
        if showsSeveral, now.fit == .none, severalSlots.contains(where: { $0 === slot }) { slot.rendersRaw() }
        guard syncs != inverts, shownTogether.contains(where: { $0 === slot }) else { return }
        let others = shownTogether.filter { $0 !== slot && $0.drawn != nil }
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
                if showsSeveral { other.rendersRaw() }
                other.imageView.show(place: (now.scale, view.place.middle))
            } else if other.imageView.fit == .none {
                other.imageView.move(byScreen: moved)
            }
        }
        stage.needsLayout = true
    }

    /// The picture leading those shown together, which a picture drawn after them opens as: the select, the lead
    /// among several shown, else any drawn but `slot`.
    private func syncSource(besides slot: PictureSlot) -> PictureSlot? {
        if let lead = showsSeveral ? leadSlot : main, lead !== slot, lead.drawn != nil { return lead }
        return shownTogether.first { $0 !== slot && $0.drawn != nil }
    }

    /// `slot`'s picture, drawn after the others shown together: with Sync Pictures on it opens turned, zoomed and
    /// placed as the picture leading them shows; off, as a picture opens.
    private func openSynced(_ slot: PictureSlot) {
        // A RAW coming in among several takes J's choice for those shown, once its header says it is one.
        if showsSeveral, let severalEmbedded { slot.showRaw(embedded: severalEmbedded) }
        guard syncs, let from = syncSource(besides: slot) else { return }
        syncing = true
        defer { syncing = false }
        let view = slot.imageView
        if view.rotation != from.imageView.rotation { view.rotation = from.imageView.rotation }
        if from.imageView.fit != .none {
            view.fit(like: from.imageView)
        } else {
            if showsSeveral { slot.rendersRaw() }
            view.show(place: from.imageView.place)
        }
    }

    // MARK: Faces, the focus point and Sync Pictures

    /// What ⇧Z and ⇧A walk through: the faces (Zoom to Next Face, ⌥⇧Z back) or the areas the camera focused on (Zoom
    /// to Focus Point).
    enum SpotKind: Equatable, Sendable {
        case faces
        case focus
    }

    /// A place a walk goes to: where it centers, as a share of the picture upright, and the subject's box where it is
    /// one (⇧Z on a picture with no face).
    struct Spot: Equatable, Sendable {
        var target: CGPoint
        var subject: CGRect?
    }

    /// Where a walk is: what it walks, how many steps it has gone (back below 0), the guide's spot's place among its
    /// spots (none for a guide with none), whether the guide walks its subjects for want of a face (the others then
    /// walk theirs too; with the guide on faces, one with no face stays on the guide's place, as before subjects), and
    /// the pictures it walks, which another set starts over.
    struct FaceWalk: Equatable {
        var kind = SpotKind.faces
        var step: Int
        var rank: Int?
        var walksSubjects = false
        var pictures: Set<DiskPath>
    }

    /// The picture the bars tell of: Compare's candidate, the lead among several, else the picture shown.
    private var namedSlot: PictureSlot? { showsSeveral ? leadSlot : isComparing ? candidate : main }

    /// What the status bar says of the subject ⇧Z zoomed to in the picture the bars tell of: "Subject 1 of 2 · no
    /// faces".
    var walkNote: String? { namedSlot?.subjectNote }

    /// The pictures a walk goes over several shown, another set of which starts the walk over; none alone and in Compare,
    /// where the walk goes on as the candidate steps and through Make Select and Swap, and another file shown starts it
    /// over (`show`).
    private var walkedPictures: Set<DiskPath> {
        showsSeveral ? Set(shownTogether.compactMap(\.path).map(DiskPath.init)) : []
    }

    /// The picture whose spots a walk goes through (the owner, 2026-12-04), the picture Z zooms (`zoomTarget`): the
    /// select, or the lead among several shown (the first drawn where the lead is no picture), the others going to
    /// their own spot for the walk's count; with Sync Pictures off, the one the keys act on alone.
    private var faceGuide: PictureSlot? { syncs ? zoomTarget : keyTarget }

    /// The pictures drawn that follow the guide to their own spots with Sync Pictures on: Compare's candidate, the
    /// other pictures shown together.
    private func faceFollowers(of guide: PictureSlot) -> [PictureSlot] {
        guard syncs else { return [] }
        return shownTogether.filter { $0 !== guide && $0.drawn != nil }
    }

    /// The picture the keys act on alone, with Sync Pictures off: the selection's lead, which is Compare's candidate
    /// and the lead among several shown (none for a lead that isn't a picture); else the picture shown.
    private var keyTarget: PictureSlot? {
        if showsSeveral { return leadSlot }
        return isComparing ? candidate : main
    }

    /// ⇧Z and ⌥⇧Z: a step on through the faces, or back (`zoomToSpot`).
    func zoomToFace(by step: Int) { zoomToSpot(.faces, by: step) }

    /// ⇧Z and ⌥⇧Z, and ⇧A: a step on through the faces, or back, centered on their eyes, or through the areas the
    /// camera focused on, centered on each, round from the last to the first and back (the owner, 2026-12-04). Zoomed
    /// in already, at that zoom; fitted, at the zoom last chosen in the pane, else 100%
    /// (`ViewerImageView.zoomTarget`), as Z zooms. The guide goes to its own spot at the walk's step; in Compare and
    /// with several shown, with Sync Pictures on, each other picture to its own spot at the step, round its own spots,
    /// one with none to the guide's place (`PictureFaces.index(at:count:)`, the owner, 2026-12-05), and they then move
    /// together with the differences kept. A walk of the other kind starts over. None in any picture walked: a beep.
    func zoomToSpot(_ kind: SpotKind, by step: Int) {
        guard let guide = faceGuide, guide.drawn != nil else { return faceBeep() }
        // Fitted again since (Z, a double-click): the walk starts over. One of the other kind goes on until this one finds a
        // spot to go to (`goToSpot`): a ⇧A that finds no focus point leaves a walk through the faces as it was.
        if guide.imageView.fit != .none { faceWalk = nil }
        // Presses made before the spots are found add up: each is a step, however fast they come; those made for
        // another guide (the lead moved meanwhile) or of another kind are let go.
        facesWork?.cancel()
        if facePressesGuide != ObjectIdentifier(guide) || facePressesKind != kind { facePresses = 0 }
        facePressesGuide = ObjectIdentifier(guide)
        facePressesKind = kind
        facePresses += step
        let shown = [guide] + faceFollowers(of: guide)
        let paths = shown.map(\.path)
        let zoomed = guide.imageView.fit == .none
        facesWork = Task { [weak self] in
            let found = await Self.spots(kind, of: shown)
            guard let self, !Task.isCancelled else { return }
            let steps = self.facePresses
            self.facePresses = 0
            // Fitted again (Z, a double-click) while the spots were looked for: the fit stands.
            guard self.faceGuide === guide, paths.elementsEqual(shown.map(\.path), by: Self.same), steps != 0,
                !zoomed || guide.imageView.fit == .none
            else {
                return
            }
            self.goToSpot(kind, by: steps, in: shown, found: found)
        }
    }

    /// The steps of ⇧Z, ⌥⇧Z or ⇧A pressed since the spots were last gone to, and the guide and the kind they were
    /// pressed for.
    private var facePresses = 0
    private var facePressesGuide: ObjectIdentifier?
    private var facePressesKind = SpotKind.faces

    /// The spots of `kind` of each of `slots`, the guide's first: the others' subjects only where the guide walks its
    /// own for want of a face, so a frame in which Vision missed the face stays on the guide's place.
    private static func spots(_ kind: SpotKind, of slots: [PictureSlot]) async -> [[Spot]] {
        guard let guide = slots.first else { return [] }
        let first = await guide.findSpots(kind)
        let subjects = first.first?.subject != nil
        // The others begun together, off the main thread.
        let looking = slots.dropFirst().map { slot in Task { await slot.findSpots(kind, subjects: subjects) } }
        var found = [first]
        for each in looking { found.append(await each.value) }
        return found
    }

    /// Takes the walk a step of `step` on, the guide `shown`'s first, each slot's spots in `found` in order: each to its
    /// own spot at the new step; the guide with none zooms in place, another with none goes to the guide's place.
    private func goToSpot(_ kind: SpotKind, by step: Int, in shown: [PictureSlot], found: [[Spot]]) {
        guard let guide = shown.first, let spots = found.first, found.contains(where: { !$0.isEmpty }) else {
            return faceBeep()
        }
        // A walk of the other kind until now starts over.
        let next = PictureFaces.walk(from: faceWalk?.kind == kind ? faceWalk?.step : nil, by: step)
        let rank = PictureFaces.index(at: next, count: spots.count)
        let spot = rank.map { spots[$0] }
        faceWalk = FaceWalk(
            kind: kind, step: next, rank: rank, walksSubjects: spots.first?.subject != nil, pictures: walkedPictures)
        let view = guide.imageView
        // Zoomed in already, at that zoom; fitted, at the zoom last chosen in the pane.
        let scale = view.fit == .none ? view.scale : view.zoomTarget
        syncing = true
        if showsSeveral { guide.rendersRaw() }
        view.show(place: (scale, spot.map { view.rotation.shown($0.target) } ?? view.place.middle))
        guide.subjectShown = spot?.subject
        for (slot, spots) in zip(shown.dropFirst(), found.dropFirst()) {
            let imageView = slot.imageView
            if imageView.rotation != view.rotation { imageView.rotation = view.rotation }
            // One with none goes to the guide's place.
            let own = PictureFaces.index(at: next, count: spots.count).map { spots[$0] }
            let middle = own.map { imageView.rotation.shown($0.target) } ?? view.place.middle
            if showsSeveral { slot.rendersRaw() }
            imageView.show(place: (scale, middle))
            slot.subjectShown = own?.subject
        }
        syncing = false
        // A picture drawn while the spots were looked for, which opened fitted as the guide was: to its spot too.
        for slot in faceFollowers(of: guide) where !shown.contains(where: { $0 === slot }) {
            openSynced(slot)
            centerOnOwnFace(slot)
        }
        stage.needsLayout = true
        onChange()
    }

    /// `slot`, drawn after a walk went to a spot (Compare's candidate stepped to, a picture coming in among several
    /// shown): centered on its own spot at the walk's step, once found; with none, it stays where Sync Pictures put it.
    private func centerOnOwnFace(_ slot: PictureSlot) {
        guard syncs, let walk = faceWalk, let guide = faceGuide, guide !== slot, guide.imageView.fit == .none else {
            return
        }
        let path = slot.path
        Task { [weak self] in
            let spots = await slot.findSpots(walk.kind, subjects: walk.walksSubjects)
            guard let self, self.syncs, Self.same(slot.path, path), self.faceWalk == walk, let guide = self.faceGuide,
                guide !== slot,
                guide.imageView.fit == .none,
                let own = PictureFaces.index(at: walk.step, count: spots.count).map({ spots[$0] })
            else { return }
            guard self.shownTogether.contains(where: { $0 === slot }) else { return }
            let view = slot.imageView
            self.syncing = true
            if self.showsSeveral { slot.rendersRaw() }
            view.show(place: (guide.imageView.scale, view.rotation.shown(own.target)))
            slot.subjectShown = own.subject
            self.syncing = false
            self.onChange()
        }
    }

    // MARK: The tools

    /// Whether a picture is shown, to which the tools apply: with several shown, any of their pictures.
    var showsPicture: Bool { showsSeveral ? severalPictures.contains { $0.drawn != nil } : main.drawn != nil }

    /// Whether `tool` can be used now; Compare also needs another file to compare with (`canCompare`).
    func applies(_ command: ShortcutCommandID, canCompare: Bool) -> Bool {
        // Several shown: their pictures zoom and turn together, the navigator, the warnings, focus peaking, the focus
        // point and the scores on each, J on every RAW; the histogram and the info are off.
        if command == .viewerSyncPictures { return showsTogether }
        // The Zoom tool over any picture shown; Select Area over the picture shown alone, a still one drawn.
        if command == .viewerZoomTool { return showsPicture }
        if command == .viewerSelectArea {
            return !showsSeveral && !isComparing && main.drawn != nil && !main.isAnimated
        }
        // Live Text is the picture's shown alone: never over several or in Compare, and only once it is drawn.
        if command == .viewerLiveText {
            return !showsSeveral && !isComparing && main.drawn != nil && !main.isAnimated
                && PictureTextReader.isSupported
        }
        // How the pane's RAWs are rendered, while a picture shows: dimmed while it shows their embedded JPEG only,
        // which renders none.
        if command == .viewerUseSavedEdits || command == .viewerAutoAdjust {
            return showsPicture && settings.rawFiles.show != .embeddedOnly
        }
        if showsSeveral {
            if [.viewerNavigator, .viewerExposureWarnings, .viewerFocusPeaking, .viewerFocusPoint, .viewerScores]
                .contains(command)
            {
                return showsPicture
            }
            if command == .viewerRawPreview { return severalPictures.contains { $0.drawn != nil && $0.switchesRaw } }
            // With Sync Pictures off the keys act on the lead alone: on a lead that isn't a picture, none of them.
            return [
                .viewerZoom, .viewerZoomActual, .viewerZoomToFace, .viewerZoomToPreviousFace, .viewerZoomToFocusPoint,
                .viewerRotateRight, .viewerRotateLeft,
            ].contains(command) && (syncs ? showsPicture : leadSlot?.drawn != nil)
        }
        return switch command {
        case .viewerZoom, .viewerZoomActual, .viewerZoomToFace, .viewerZoomToPreviousFace, .viewerZoomToFocusPoint,
            .viewerHistogram, .viewerExposureWarnings, .viewerFocusPeaking, .viewerFocusPoint, .viewerScores,
            .viewerInfo,
            .viewerNavigator, .viewerRotateRight, .viewerRotateLeft:
            showsPicture
        case .viewerRawPreview: showsPicture && slots.contains { $0.switchesRaw }
        case .viewerCompare: isComparing || (showsPicture && canCompare)
        case .viewerMakeSelect, .viewerSwapCompare: isComparing
        default: false
        }
    }

    /// Live Text applies to the picture shown alone only: not over several, nor in Compare.
    private func updateLiveTextApplies() {
        main.isShownAlone = !isComparing && !showsSeveral
    }

    /// The text Live Text found in the picture shown alone, every line; nil while none shows.
    var pictureText: String? { isComparing || showsSeveral ? nil : main.pictureText }

    /// A selection of the text in the picture shown is cleared; true if there was one (Esc's first step).
    func clearTextSelection() -> Bool { main.clearTextSelection() }

    /// Whether text in the picture shown alone is selected: Copy copies it then, not the file.
    var hasTextSelected: Bool { pictureText != nil && main.panel.text.hasSelection }

    // MARK: Select Area

    /// Whether an area is drawn on the picture shown alone: Copy copies it then, not the file.
    var hasAreaSelected: Bool { !isComparing && !showsSeveral && main.showsArea && main.panel.area.area != nil }

    /// The area drawn on the picture shown goes; true if there was one (Esc's first step).
    func clearArea() -> Bool { main.panel.area.clear() }

    /// What Copy of an area tells, for its toasts: that it takes a while (past `areaCopySlowDelay`, as Copy Contents
    /// says of a slow disk), that it is on the clipboard with the size in pixels of what was put there, that it
    /// couldn't be made, or that it was let go, something else having been copied meanwhile.
    enum AreaCopyEvent: Equatable {
        case slow
        case copied(CGSize)
        case failed
        case dropped
    }

    var onAreaCopy: (AreaCopyEvent) -> Void = { _ in }
    /// How long a copy is made before a toast says it is under way.
    var areaCopySlowDelay: Duration = .milliseconds(500)

    /// What a copy is of: asked for again while it is made, it is that copy, not another.
    private struct AreaCopyKey: Equatable {
        let path: String
        let modified: Date?
        let upright: CGRect
        let rotation: PictureRotation
        /// How a RAW is rendered for it.
        let adjustments: RawAdjustments
    }

    /// The copy being made, and how many were asked for: one is made at a time, a later one waiting for the one before
    /// to end (whose work can't be stopped once begun, and whose result is let go), so held-down keys or several
    /// presses never make several pictures of a large file at once.
    private var areaCopying: (key: AreaCopyKey, copiedAt: Int, task: Task<Void, Never>)?
    /// How many copies were asked for, held by each copy's task too, so the latest is known after the viewer is let
    /// go: only it lands.
    private final class AreaCopyCount {
        var asked = 0
    }

    private let areaCopies = AreaCopyCount()
    /// How many copies had their picture made, for a test.
    private(set) var areaCopiesMade = 0

    /// Copy with an area drawn: the part of the file under it at its own pixels, turned as it shows, as a PNG on the
    /// clipboard once made; false with no area. The clipboard is left as it was until then, and isn't written at all
    /// if something else was copied meanwhile. A RAW's part takes its turn with the RAWs the loader renders.
    @discardableResult
    func copyArea() -> Bool {
        guard hasAreaSelected, let rect = main.panel.area.area, let path = main.path, let header = main.header
        else { return false }
        let key = AreaCopyKey(
            path: path, modified: main.versions.modified, upright: main.imageView.uprightPixels(ofShown: rect).integral,
            rotation: main.imageView.rotation, adjustments: main.rawFiles.adjustments)
        // The same area asked again while it is made is that copy, unless something else was copied since, which that
        // copy would then let go: this one is asked anew, after it.
        if let copying = areaCopying, copying.key == key, copying.copiedAt == pasteboard.changeCount { return true }
        let count = areaCopies
        count.asked += 1
        let number = count.asked
        let before = areaCopying?.task
        let url = DiskPath(path).url(isDirectory: false)
        // A RAW's part is rendered as the pane renders it: with what its rendering kept applies, or, with none kept
        // that way yet, what that would apply, worked out as the copy is made.
        let develop = main.developShown
        let adjustments = key.adjustments
        let longestSide = PictureLoader.longestSide(header, room: room().size)
        let pasteboard = self.pasteboard
        let copiedAt = pasteboard.changeCount
        let loader = self.loader
        let tell = onAreaCopy
        let slowDelay = areaCopySlowDelay
        let task = Task { @MainActor [weak self] in
            // The copy before ends first; one asked for after this one meanwhile takes its place. A viewer gone
            // meanwhile asks for no other, so its copy still lands.
            await before?.value
            let current: @MainActor () -> Bool = { count.asked == number }
            guard current() else { return }
            let slow = Task { @MainActor in
                try? await Task.sleep(for: slowDelay)
                if !Task.isCancelled { tell(.slow) }
            }
            defer { slow.cancel() }
            let work: @Sendable () -> (png: Data, size: CGSize)? = {
                guard
                    let image = PictureAreaCopy.image(
                        url, header: header, upright: key.upright, rotation: key.rotation,
                        develop: develop
                            ?? RawDevelop.workedOut(
                                ofPicture: path, header: header, adjustments: adjustments, longestSide: longestSide)),
                    let png = PictureAreaCopy.clipboardPNG(image)
                else { return nil }
                return (png, CGSize(width: image.width, height: image.height))
            }
            self?.areaCopiesMade += 1
            let made = header.isRaw ? await loader.renderingPart(work) : await PictureWork.run(work)
            slow.cancel()
            if current() { self?.areaCopying = nil }
            // A later copy asked for, or something else copied since: this one is let go.
            guard current(), pasteboard.changeCount == copiedAt else { return tell(.dropped) }
            guard let made else { return tell(.failed) }
            pasteboard.clearContents()
            pasteboard.setData(made.png, forType: .png)
            tell(.copied(made.size))
        }
        areaCopying = (key, copiedAt, task)
        return true
    }

    /// Whether an area is being made for the clipboard, for a test.
    var isCopyingArea: Bool { areaCopying != nil }

    /// The menu's own items for a right-click at `point`, in the window: Copy Area and Zoom to Area inside the area
    /// drawn; nil elsewhere.
    func areaMenu(atWindowPoint point: NSPoint) -> NSMenu? {
        let view = main.panel.area
        guard hasAreaSelected, let frame = view.areaFrame, frame.contains(view.convert(point, from: nil)) else {
            return nil
        }
        let menu = NSMenu()
        for (title, action) in [
            ("Copy Area", #selector(AreaMenuTarget.copyArea)), ("Zoom to Area", #selector(AreaMenuTarget.zoomToArea)),
        ] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = areaMenuTarget
            menu.addItem(item)
        }
        return menu
    }

    private lazy var areaMenuTarget = AreaMenuTarget(
        copy: { [weak self] in self?.copyArea() }, zoom: { [weak self] in self?.main.panel.area.zoomToArea() })

    /// Where Copy puts what it copies: the clipboard; a test gives its own.
    var pasteboard = NSPasteboard.general {
        didSet { main.imageView.pasteboard = pasteboard }
    }

    // MARK: Select All

    /// Whether Live Text shows text it found over the picture shown alone.
    var showsPictureText: Bool { !isComparing && !showsSeveral && main.showsText }

    /// What Select All can select in the picture shown alone (`ViewerSelectAll`).
    var selectAllPicture: ViewerSelectAll.Picture {
        ViewerSelectAll.Picture(
            pointer: settings.pictureTools.pointer, readsText: PictureTextReader.isSupported,
            showsText: showsPictureText, takesArea: applies(.viewerSelectArea, canCompare: false))
    }

    /// Select All with Live Text: every line it found in the picture shown alone is selected. False with none shown.
    func selectAllPictureText() -> Bool { showsPictureText && main.panel.text.selectAllText() }

    /// Select All with Select Area: the area is the whole picture shown alone. False where Select Area isn't on for it.
    func selectWholePicture() -> Bool {
        !isComparing && !showsSeveral && main.showsArea && main.panel.area.selectWhole()
    }

    /// What the status bar says of the focus point of the picture the bars tell of (the candidate in Compare, the lead
    /// among several): that its file records none, while Focus Point is on.
    var focusNote: String? { namedSlot?.focusNote }

    /// Whether `tool` is on now, for its checkmark.
    func isOn(_ tool: PictureTool) -> Bool {
        tool == .compare ? isComparing : settings.pictureTools[tool]
    }

    /// Z, Zoom to 100% or to Fit, R and ⇧R act on every picture shown together with Sync Pictures on (the others
    /// following the one zoomed), else on the one the keys act on alone.

    /// Runs a tool's command that `applies`; Compare's and the tools that are kept are the viewer's to run.
    func run(_ command: ShortcutCommandID) {
        switch command {
        // With an area drawn on the picture shown alone, Z zooms to it, as a double-click in it does (the owner,
        // 2026-12-06): Z and a double-click are one.
        case .viewerZoom:
            if hasAreaSelected {
                main.panel.area.zoomToArea()
            } else {
                zoomTarget?.imageView.zoomToggle()
            }
        case .viewerZoomActual: actualSizeAtLastPlace()
        case .viewerZoomToFace: zoomToFace(by: 1)
        case .viewerZoomToPreviousFace: zoomToFace(by: -1)
        case .viewerZoomToFocusPoint: zoomToSpot(.focus, by: 1)
        case .viewerRawPreview: switchRaw()
        case .viewerRotateRight, .viewerRotateLeft: turn(right: command == .viewerRotateRight)
        default: break
        }
        onChange()
    }

    /// J: the RAWs shown between their embedded JPEG and the RAW rendered, the select's and the candidate's each; with
    /// several shown, every RAW among them to the other of what the RAW leading them was asked to show (`rawGuide`),
    /// whatever each draws yet, so they end alike; a RAW coming in among them takes the choice (`severalEmbedded`).
    private func switchRaw() {
        guard showsSeveral else {
            for slot in slots where slot.switchesRaw { slot.switchRaw() }
            return
        }
        guard let guide = rawGuide else { return }
        let embedded = !guide.showsEmbedded
        severalEmbedded = embedded
        for slot in severalPictures where slot.switchesRaw { slot.showRaw(embedded: embedded) }
    }

    /// What J chose for the RAWs among several shown, which one coming in takes; nil before J, each then showing its
    /// embedded JPEG until zoomed.
    private var severalEmbedded: Bool?

    /// The RAW among several shown that J goes by and its check tells of: the lead where it is a RAW, else the first.
    private var rawGuide: PictureSlot? {
        if let lead = leadSlot, lead.drawn != nil, lead.switchesRaw { return lead }
        return severalPictures.first { $0.drawn != nil && $0.switchesRaw }
    }

    /// Whether J's check shows: the RAWs shown from their embedded JPEG, as the select, or the RAW leading several, is.
    var showsEmbedded: Bool {
        if showsSeveral { return rawGuide?.showsEmbedded == true }
        return main.badge == .embedded
    }

    /// The bar's badge: the select's, or the lead's among several shown.
    var badge: PictureBadge? { showsSeveral ? leadSlot?.badge : main.badge }
    /// A RAW is being rendered: the select or the candidate, or any among several shown.
    var isRendering: Bool {
        showsSeveral ? severalPictures.contains { $0.isRendering } : slots.contains { $0.isRendering }
    }

    /// The picture Z and the zoom keys zoom, the others following it with Sync Pictures on: the select, or the lead
    /// among several shown (one drawn while it is read); with Sync Pictures off, the one the keys act on alone.
    var zoomTarget: PictureSlot? {
        guard syncs else { return keyTarget?.drawn != nil ? keyTarget : nil }
        if showsSeveral {
            if let active = leadSlot, active.drawn != nil { return active }
            return severalPictures.first { $0.drawn != nil }
        }
        return main
    }

    /// R and ⇧R: with Sync Pictures on every picture shown turns together, by the turn of the one leading them; off,
    /// the one the keys act on alone.
    private func turn(right: Bool) {
        let turning = syncs && !shownTogether.isEmpty ? shownTogether : keyTarget.map { [$0] } ?? []
        // From the turn of a picture drawn: one still being read shows upright until it is placed as the others.
        guard let from = (syncs ? zoomTarget : keyTarget) ?? turning.first(where: { $0.drawn != nil }) ?? turning.first
        else { return }
        var turned = from.imageView.rotation
        if right { turned.turnRight() } else { turned.turnLeft() }
        for slot in turning { slot.imageView.rotation = turned }
        stage.needsLayout = true
    }

    // MARK: Several items shown together

    /// An item shown with others: a picture, read and drawn here, or another item, drawn as its preview or its icon.
    struct SeveralEntry: Equatable {
        var path: String
        var isPicture: Bool
        /// What kind of item it is, for its icon and its preview.
        var kind: IconEntryKind
        /// Whether a preview may be made of it (a document, a PDF, a movie), rather than its icon alone.
        var wantsPreview: Bool
    }

    /// How many times a page of items was put on screen together, placed and laid out: a move of the lead on the same
    /// page puts none (`leadAmongShown`).
    private(set) var pagesShown = 0
    /// How many places the items shown together take, "and N more…" among them: counted as they begin to show.
    private var placesComing = 0
    /// The pictures' slots for items shown together, each with its own panel, made as more are needed and kept.
    private(set) var severalSlots: [PictureSlot] = []
    /// Several selected items show together in place of the file shown (the owner, 2026-12-05).
    private(set) var showsSeveral = false {
        didSet { if showsSeveral != oldValue { updateLiveTextApplies() } }
    }
    /// The tiles of the items shown that aren't pictures, by their paths.
    private var tiles: [DiskPath: ItemTileView] = [:]
    /// "And N more…", made the first time more are selected than the places hold.
    private var moreTile: MoreTileView?
    /// The lead among the items shown, the selection's: its ring, and where the keys act with Sync Pictures off.
    private(set) var leadPath: String?
    /// The places shown, in their order.
    private(set) var placesShown: [SeveralPlace] = []

    /// The slot of the lead, where the lead is a picture.
    var leadSlot: PictureSlot? {
        guard showsSeveral, let leadPath else { return nil }
        return severalPictures.first { $0.path.map { samePath($0, leadPath) } ?? false }
    }

    /// Whether a picture is among the items shown together, drawn yet or not.
    var picturesAmongSeveral: Bool { placesShown.contains { if case .picture = $0 { true } else { false } } }

    /// The slots that show the pictures among the items shown, in their order.
    var severalPictures: [PictureSlot] {
        placesShown.compactMap { place in
            guard case .picture(let panel) = place else { return nil }
            return severalSlots.first { $0.panel === panel }
        }
    }

    /// The tiles shown, in their order.
    var tilesShown: [ItemTileView] {
        placesShown.compactMap { place in
            guard case .tile(let tile) = place else { return nil }
            return tile
        }
    }

    /// The items' paths as the places show them, "and N more…" left out.
    var pathsShown: [String] {
        placesShown.compactMap { place in
            switch place {
            case .picture(let panel): severalSlots.first { $0.panel === panel }?.path
            case .tile(let tile): tile.path
            case .more: nil
            }
        }
    }

    /// The overlay of the item at `path` among those shown: its caption, ring and ✕.
    func overlay(of path: String) -> PlaceOverlay? {
        for place in placesShown {
            switch place {
            case .picture(let panel):
                if let slot = severalSlots.first(where: { $0.panel === panel }), let shown = slot.path,
                    samePath(shown, path)
                {
                    return panel.overlay
                }
            case .tile(let tile): if samePath(tile.path, path) { return tile.overlay }
            case .more: break
            }
        }
        return nil
    }

    /// The item whose place is under `point`, in the window, among those shown together.
    func path(atWindowPoint point: NSPoint) -> String? {
        for place in placesShown {
            let view = place.view
            guard !view.isHidden, view.bounds.contains(view.convert(point, from: nil)) else { continue }
            switch place {
            case .picture(let panel): return severalSlots.first { $0.panel === panel }?.path
            case .tile(let tile): return tile.path
            case .more: return nil
            }
        }
        return nil
    }

    /// "And N more…" while more are selected than the places hold.
    var moreShown: MoreTileView? {
        placesShown.lazy.compactMap { place -> MoreTileView? in
            guard case .more(let more) = place else { return nil }
            return more
        }.first
    }

    /// Items are being given their places: a picture drawn at once is placed once all have theirs.
    private var placingSeveral = false
    /// The pictures coming into slots that show another, or none, until they are asked for: by their panels.
    private var picturesComing: [ObjectIdentifier: String] = [:]
    /// A click on the place of the item at a path: it becomes the lead.
    var onPlaceClick: (String) -> Void = { _ in }
    /// A click on "and N more…": the next page.
    var onMoreClick: () -> Void = {}
    /// The icon of an item that isn't a picture, as the window's icons are drawn: what its tile shows until its
    /// preview comes, or always.
    var iconOf: (_ path: String, _ ready: @escaping (NSImage) -> Void) -> NSImage = { _, _ in
        NSWorkspace.shared.icon(for: .data)
    }
    private var clickTarget: PlaceClickTarget?

    /// The tools the pictures shown together have: the navigator, the warnings and focus peaking as the pane chose them
    /// (the owner, 2026-12-05: sharpness and clipping are what a burst is checked for side by side); the histogram and
    /// the info off, as they would cover most of a small place.
    private var severalTools: PictureToolsShown {
        var tools = settings.pictureTools
        tools.histogram = false
        tools.info = false
        tools.filmstrip = false
        return tools
    }

    /// The pointer moved over the viewer, or left it: the ✕ shows on the item it is over.
    func pointerMoved() {
        for place in placesShown {
            switch place {
            case .picture(let panel): panel.overlay.pointerMoved()
            case .tile(let tile): tile.overlay.pointerMoved()
            case .more: break
            }
        }
    }

    /// Shows `entries` together, in their order, `lead` among them, and "and `more` more…" after them where more are
    /// selected; `slides`: the items slide to their new places, one having been taken out or put in.
    ///
    /// A picture shown already stays in its own slot and panel, which moves to its new place: what was made of it (the
    /// part at its own pixels, the RAW rendered, its faces) stays, nothing is read again, and the slide starts from
    /// where it was. Only a picture coming in takes a slot of its own, placed at once, each fitted in its place, a RAW
    /// from its embedded JPEG until it is zoomed. A tile shown already is kept as well, with its preview.
    func showSeveral(_ entries: [SeveralEntry], lead: String, more: Int, slides: Bool = false) {
        pagesShown += 1
        // The walk through the faces of the picture shown alone doesn't go on over several.
        if !showsSeveral {
            faceWalk = nil
            severalEmbedded = nil
        }
        showsSeveral = true
        leadPath = lead
        let pictures = entries.filter(\.isPicture).map(\.path)
        // Another set of pictures shown (the selection changed, a page turned, one taken out) starts it over, before
        // any picture coming in goes to its face; the lead moving among the same ones goes on with it.
        if let walk = faceWalk, walk.pictures != Set(pictures.map(DiskPath.init)) {
            faceWalk = nil
            facesWork?.cancel()
            facePresses = 0
        }
        // The file shown alone before, hidden behind them, asks for no whole while they show.
        main.makesWholes = false
        // No file is stepped to from here: those made ready ahead are let go, those not begun never made.
        ahead = []
        aheadAsked = nil
        while severalSlots.count < pictures.count { severalSlots.append(makeSeveralSlot()) }
        // Each picture shown already keeps its slot, matched by its path; the others take the slots left.
        var free = severalSlots[...]
        let own: [PictureSlot?] = pictures.map { path in
            free.firstIndex { $0.path.map { samePath($0, path) } ?? false }.map { free.remove(at: $0) }
        }
        let used = own.map { $0 ?? free.removeFirst() }
        severalSlots = used + free
        // Counted before any is read, so a picture coming in before the stage has a size is made for a place as large
        // as one of those coming, not the stage's.
        placesComing = entries.count + (more > 0 ? 1 : 0)
        // Another picture in a slot is put in its place at once rather than sliding from the last picture's.
        let comingIn = zip(used, pictures).filter { slot, path in slot.path.map { !samePath($0, path) } ?? true }
        for (slot, path) in comingIn {
            slot.panel.frame = .zero
            picturesComing[ObjectIdentifier(slot.panel)] = path
        }
        // The tiles: those shown already kept, with their previews; the others made.
        var nextTiles: [DiskPath: ItemTileView] = [:]
        var places: [SeveralPlace] = []
        var pictureSlots = used.makeIterator()
        for entry in entries {
            if entry.isPicture, let slot = pictureSlots.next() {
                places.append(.picture(slot.panel))
                continue
            }
            let key = DiskPath(entry.path)
            let tile = tiles[key] ?? makeTile(entry)
            nextTiles[key] = tile
            places.append(.tile(tile))
        }
        tiles = nextTiles
        if more > 0 {
            let tile = moreTile ?? makeMoreTile()
            moreTile = tile
            tile.count = more
            places.append(.more(tile))
        }
        placesShown = places
        stage.placeItems = { [weak self] in self?.placeItems() ?? [] }
        stage.onLaidOut = { [weak self] in self?.placesLaidOut() }
        stage.slidesNextLayout = slides
        stage.showSeveral(places)
        // Laid out before the pictures coming in are asked for, each at the shape kept of it where one is (shown
        // before, or made ahead): each is made for its own place rather than a guess at one, which a picture kept
        // already meets at once, and the places don't move as the pictures come.
        placingSeveral = true
        stage.placeNow()
        picturesComing = [:]
        // One of no shape known yet is made for a place as large as one of those coming, as its shape may give it a
        // larger place than the square it was laid out as: placed once its shape is read.
        for (slot, path) in comingIn
        where loader.versions(of: path, adjustments: settings.rawFiles.adjustments)?.header == nil {
            slot.panel.frame = .zero
        }
        for (slot, path) in comingIn {
            slot.show(path, modified: nil, rawFiles: severalRawFiles, fit: .opening, scale: 1)
            slot.confirmWithDisk()
        }
        placingSeveral = false
        for slot in free where slot.path != nil { slot.clear() }
        // Those coming in drawn at once, from memory, open as the others show with Sync Pictures on.
        for (slot, _) in comingIn where slot.drawn != nil { openSynced(slot) }
        stage.needsLayout = true
        keepWanted()
        onChange()
    }

    /// The lead moves to `lead` among the items shown, the same items on the same page: nothing is placed, read or laid
    /// out again; the ring follows (`TextViewerController.lookSeveral`).
    func leadAmongShown(_ lead: String) {
        guard showsSeveral, !samePath(lead, leadPath ?? "") else { return }
        leadPath = lead
        onChange()
    }

    /// What the layout needs of each place shown: a picture's shape as it shows, turned by R or ⇧R (nil while not
    /// read), a tile's, and for "and N more…" the room of its few words, as an icon's: it takes no picture's share.
    private func placeItems() -> [SeveralLayout.Item] {
        var items: [SeveralLayout.Item] = []
        for place in placesShown {
            switch place {
            case .picture(let panel):
                // A picture coming in has the shape kept of it, upright, as it opens; one shown, its own, turned.
                if let coming = picturesComing[ObjectIdentifier(panel)] {
                    let size = loader.versions(of: coming, adjustments: settings.rawFiles.adjustments)?.header?
                        .pixelSize
                    items.append(.picture(aspect: size.map { Double($0.width / max(1, $0.height)) }))
                    continue
                }
                let slot = severalSlots.first { $0.panel === panel }
                let aspect = slot?.header.map { header -> Double in
                    let shown = slot?.imageView.rotation.turned(header.pixelSize) ?? header.pixelSize
                    return Double(shown.width / max(1, shown.height))
                }
                items.append(.picture(aspect: aspect))
            case .tile(let tile):
                items.append(tile.layoutItem)
            case .more:
                items.append(.icon(side: SeveralLayout.moreSide))
            }
        }
        return items
    }

    /// The room a picture shown with others is made for: its place on screen, in pixels, with a quarter more to grow
    /// into, rounded up to 256 so a place a little larger asks for nothing new, and never more than the screen; before
    /// its place is laid out, a share of the stage as large as one of the places shown would have.
    private func placeRoom(of panel: PicturePanel?) -> (size: CGSize, hdr: Bool) {
        placeRoom(points: panel?.bounds.size)
    }

    /// The room for a place `points` on screen, or for one not laid out yet (nil).
    private func placeRoom(points: CGSize?) -> (size: CGSize, hdr: Bool) {
        let screen = room()
        let scale = stage.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        var points = points ?? .zero
        if points.width < 1 || points.height < 1 {
            let count = CGFloat(max(1, placesComing))
            let stageSize = stage.bounds.size.width > 0 ? stage.bounds.size : CGSize(width: 1200, height: 800)
            points = CGSize(width: stageSize.width / count.squareRoot(), height: stageSize.height / count.squareRoot())
        }
        func rounded(_ value: CGFloat) -> CGFloat { (value * scale * 1.25 / 256).rounded(.up) * 256 }
        let size = CGSize(
            width: min(screen.size.width, rounded(points.width)),
            height: min(screen.size.height, rounded(points.height)))
        return (size, screen.hdr)
    }

    /// The places were laid out again: a picture whose place grew past what it was made for is made again larger.
    private func placesLaidOut() {
        // Laid out before the pictures coming in are asked for: those shown are asked for nothing larger yet.
        guard !placingSeveral else { return }
        for slot in severalPictures { slot.roomMayHaveGrown() }
        // One size of navigator for every picture shown, by the smallest place (the owner, 2026-12-05).
        let sides: [CGFloat] = severalPictures.map { slot in
            let panel = slot.panel
            return min(panel.bounds.width, panel.bounds.height - panel.captionBelow)
        }
        let smallest = sides.filter { $0 > 0 }.min()
        let longest: CGFloat = smallest.flatMap { PictureNavigatorGeometry.sharedLongest(smallestSide: $0) } ?? 0
        for slot in severalPictures where slot.panel.navigatorLongest != longest {
            slot.panel.navigatorLongest = longest
            slot.navigatorRoomChanged()
        }
        for tile in tilesShown where tile.pictureRect.width >= 1 {
            tile.roomMayHaveGrown(to: previewPixels(placeRoom(points: tile.pictureRect.size).size))
        }
    }

    /// A slot for a picture shown with others, in a panel of its own.
    private func makeSeveralSlot() -> PictureSlot {
        let panel = PicturePanel()
        panel.overlay.isHidden = false
        let slot = PictureSlot(panel: panel, loader: loader)
        // Shown with others, a picture is small: each has the part shown made, not its whole.
        slot.makesWholes = false
        slot.scoresAsLine = true
        slot.tools = severalTools
        slot.imageView.keepsMiddleWhenResized = true
        slot.imageView.fitMargin = 0
        slot.imageView.onChange = { [weak self, weak slot] in self?.zoomChanged(of: slot) }
        keepsZoom(slot)
        // Made for its place, not the screen (the owner, 2026-12-05): twelve cost about one screen's worth.
        slot.room = { [weak self, weak panel] in
            guard let self else { return (CGSize(width: 3840, height: 2160), false) }
            return self.placeRoom(of: panel)
        }
        slot.onChange = { [weak self] in
            self?.stage.needsLayout = true
            self?.onChange()
        }
        slot.onViewChange = { [weak self, weak slot] in self?.viewChanged(of: slot) }
        slot.onUserMove = { [weak self, weak slot] before, began, inverts in
            self?.userMoved(slot, before: before, began: began, inverts: inverts)
        }
        slot.onFirstDrawn = { [weak self, weak slot] in self?.severalPictureDrawn(slot) }
        // A click makes the picture the lead, and a double-click zooms it too; a drag moves it, zoomed. A click on the ✕ is the ✕'s
        // alone, so taking a picture out never also leads with the one that slides into its place.
        listenForClicks(on: panel)
        panel.overlay.pointer = { [weak self] in self?.pointer() }
        // The picture's open hand leaves out the ✕, whose press takes the picture out: the arrow shows there.
        slot.imageView.pointerHole = { [weak panel] in
            guard let panel, let frame = panel.overlay.takeOutFrame else { return nil }
            return panel.imageView.convert(frame, from: panel.overlay)
        }
        panel.overlay.onTakeOutPlaceChange = { [weak panel] in panel?.imageView.pointerHoleChanged() }
        return slot
    }

    /// The tile of an item that isn't a picture: its icon at once, and its preview asked for where one may be made.
    private func makeTile(_ entry: SeveralEntry) -> ItemTileView {
        let tile = ItemTileView(path: entry.path)
        tile.overlay.pointer = { [weak self] in self?.pointer() }
        tile.onShownChange = { [weak self] in
            guard let self else { return }
            self.stage.slidesNextLayout = true
            self.stage.needsLayout = true
        }
        listenForClicks(on: tile)
        // Asked for at the size of a place before the places are laid out, and again once its place is larger
        // (`placesLaidOut`), as a picture's is.
        let icon = iconOf(entry.path) { [weak tile] image in tile?.showIcon(image) }
        tile.start(
            icon: icon, wantsPreview: entry.wantsPreview, kind: entry.kind, store: PreviewThumbnails.store,
            pixelSize: previewPixels(placeRoom(points: nil).size))
        return tile
    }

    /// The side a preview is made at for a place `room` pixels (`placeRoom`): its longer side.
    private func previewPixels(_ room: CGSize) -> Int { max(256, Int(max(room.width, room.height))) }

    /// "And N more…", which a click turns to the next page.
    private func makeMoreTile() -> MoreTileView {
        let tile = MoreTileView()
        tile.onClick = { [weak self] in self?.onMoreClick() }
        return tile
    }

    /// Clicks on `view`, a picture's panel or a tile, make its item the lead.
    private func listenForClicks(on view: NSView) {
        let target = placeClickTarget
        let click = NSClickGestureRecognizer(target: target, action: #selector(PlaceClickTarget.clicked(_:)))
        click.delaysPrimaryMouseButtonEvents = false
        click.delegate = target
        view.addGestureRecognizer(click)
    }

    /// What hears the clicks on the places.
    private var placeClickTarget: PlaceClickTarget {
        if let made = clickTarget { return made }
        let made = PlaceClickTarget { [weak self] view in
            guard let self, let view else { return }
            if let tile = view as? ItemTileView { return self.onPlaceClick(tile.path) }
            guard let slot = self.severalSlots.first(where: { $0.panel === view }), let path = slot.path else { return }
            self.onPlaceClick(path)
        }
        clickTarget = made
        return made
    }

    /// The items shown together go: the file shown is shown alone again.
    func endSeveral() {
        guard showsSeveral else { return }
        showsSeveral = false
        faceWalk = nil
        severalEmbedded = nil
        leadPath = nil
        placesShown = []
        tiles = [:]
        for slot in severalSlots where slot.path != nil { slot.clear() }
        stage.showSeveral([])
        // Shown alone again: zoomed in, it asks for its whole again; its tools work out what they want of it as its
        // panel shows again (`PicturePanel.onShownAgain`). RAW options changed meanwhile are taken, nothing rendered for
        // them: a file is shown anew next, or the viewer put away (`TextViewerController.leaveSeveral`, `putAway`).
        main.makesWholes = true
        main.takeRawFiles(settings.rawFiles)
        keepWanted()
        onChange()
    }

    /// A picture shown with others came: the layout takes its shape, and it opens zoomed as the others are.
    private func severalPictureDrawn(_ slot: PictureSlot?) {
        stage.needsLayout = true
        guard let slot, !placingSeveral else { return }
        // As the others show, with Sync Pictures on.
        openSynced(slot)
        // Zoomed to a face: on its face for the walk's count.
        centerOnOwnFace(slot)
    }

    /// The sidecars of the pictures `changed` changed on disk: the pictures shown with others among them are read
    /// again, for their stars, keeping their zoom.
    func sidecarsChanged(_ changed: Set<DiskPath>) {
        // What is kept of each was made with what its sidecars said then, those made ready ahead and those viewed
        // before alike: made again once stepped to. The file's own date, which a step checks, didn't change.
        for path in changed { loader.forget(path.string) }
        // Compare's candidate, whose caption has its stars, as the pictures shown together; the select is the file
        // shown.
        if isComparing, let path = candidate.path, changed.contains(DiskPath(path)) { candidate.readAgain() }
        for slot in severalPictures {
            guard let path = slot.path, changed.contains(DiskPath(path)) else { continue }
            slot.readAgain()
        }
        // The previews of the other items shown together (a document, a movie) whose files changed.
        for tile in tilesShown where changed.contains(DiskPath(tile.path)) { tile.fileChanged() }
    }

    /// Whether Zoom to 25%, 50% or 200% would change the picture Z zooms among those shown together.
    func canZoomSeveral(to scale: CGFloat) -> Bool {
        guard showsSeveral, let slot = zoomTarget, slot.drawn != nil else { return false }
        return abs(slot.imageView.scale - scale) > 0.001
    }

    /// Zoom to 25%, 50% or 200% with several shown (the owner, 2026-12-04): the lead at `scale`, from the middle of what
    /// shows, the others following it with Sync Pictures on; a zoom chosen, as in the picture shown alone.
    func zoomSeveral(to scale: CGFloat) {
        guard canZoomSeveral(to: scale), let slot = zoomTarget else { return }
        slot.imageView.zoom(to: scale)
    }

    /// Zoom to 100% or to Fit (⌃Z): the picture Z zooms, at the place last zoomed to in the pane; the others follow it
    /// with Sync Pictures on.
    func actualSizeAtLastPlace() {
        zoomTarget?.imageView.actualSizeToggle()
    }
}

/// The target of the clicks on the places of the items shown together, which tells which was clicked, and refuses a
/// click on a place's ✕, the ✕'s alone, whatever order AppKit gives the two.
@MainActor
final class PlaceClickTarget: NSObject, NSGestureRecognizerDelegate {
    private let action: (NSView?) -> Void

    init(_ action: @escaping (NSView?) -> Void) {
        self.action = action
    }

    @objc func clicked(_ recognizer: NSGestureRecognizer) { action(recognizer.view) }

    func gestureRecognizer(
        _ gestureRecognizer: NSGestureRecognizer, shouldAttemptToRecognizeWith event: NSEvent
    ) -> Bool {
        if let panel = gestureRecognizer.view as? PicturePanel {
            return !panel.overlay.takesClick(at: event.locationInWindow)
        }
        if let tile = gestureRecognizer.view as? ItemTileView {
            return !tile.overlay.takesClick(at: event.locationInWindow)
        }
        return true
    }
}
