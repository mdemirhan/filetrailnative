// One picture the viewer shows: which of its versions is drawn, the part made at its own pixels, and what the tools
// read of it
import AppKit
import FTFileSystem
import FTFoundation

/// What the bar's badge says of a RAW shown.
enum PictureBadge: Equatable {
    case embedded
    case raw
    /// A camera macOS can't render: its embedded JPEG shows.
    case unsupported

    var text: String {
        switch self {
        case .embedded: "Embedded JPEG"
        case .raw: "RAW"
        case .unsupported: "Not supported by macOS"
        }
    }
}

/// One picture shown in a panel: the file, which of its versions is drawn (a RAW's embedded JPEG or the RAW rendered,
/// any other decoded), the part made at its own pixels once it is zoomed past the size it was made at, and the
/// histogram and exposure warnings of what is drawn, each made off the main thread for the file shown only.
@MainActor
final class PictureSlot {
    let panel: PicturePanel
    var imageView: ViewerImageView { panel.imageView }
    private let loader: PictureLoader
    private(set) var path: String?
    private(set) var versions = PictureVersions() {
        // The stars come with the header: in Compare's caption and the info over the picture.
        didSet {
            let before = (oldValue.header ?? headerBefore)?.rating
            if versions.headerTried { headerBefore = nil }
            if header?.rating != before { ratingChanged() }
        }
    }

    /// The header of the picture as it was before it was read again (`readAgain`), until its header is read anew: its
    /// shape, stars and facts stay meanwhile, so the places of several shown don't fall back to a square for a moment
    /// and the stars don't blink out.
    private var headerBefore: PictureHeader?

    private func ratingChanged() {
        panel.caption.rating = header?.rating
        showInfo()
    }
    private var token: Int?
    /// Counts the pictures shown: what is heard for one shown before is no longer this slot's.
    private var shows = 0
    /// The file's date as the viewer read it, for a picture begun before the file was read (`confirm`).
    private var readModified: Date?
    /// J: the embedded JPEG rather than the RAW rendered, for this picture.
    private(set) var prefersEmbedded = false
    /// J chose the embedded JPEG of this RAW, one of several shown: a zoom doesn't render the RAW in its place.
    private var embeddedChosen = false
    private var rawFiles = RawFilesShow.embeddedThenRaw
    /// The zoom the picture opens at once its first version comes, and where the middle of what shows is when it opens
    /// zoomed in (a share of the picture's width and height).
    private var opening: (fit: ViewerImageView.Fit, scale: CGFloat, middle: CGPoint?)?
    /// How the picture shown will open, while it isn't drawn yet: what a step made before it is drawn carries on.
    var openingWaited: (fit: ViewerImageView.Fit, scale: CGFloat, middle: CGPoint?)? { opening }
    /// The version drawn now.
    private(set) var drawn: DecodedPicture?
    /// The part at its own pixels, and the histogram and the warnings: one of each made at a time, the latest asked
    /// for waiting (`LatestWork`).
    private let detailWork = LatestWork()
    private let analysisWork = LatestWork()
    /// Focus peaking's marks: one made at a time, the latest asked for; those made of the picture drawn and of the
    /// part shown, by the picture each was made of.
    private let peakingWork = LatestWork()
    private var peaked: (image: ObjectIdentifier, marks: CGImage?)?
    private var detailPeaked: (image: ObjectIdentifier, rect: CGRect, marks: CGImage?)?
    /// The faces found in the picture drawn, in Zoom to Next Face's order: nil until looked for, for this file.
    private var faces: [PictureFace]?
    /// How many parts at their own pixels were begun, for a test.
    var partsBegun: Int { detailWork.startedCount }
    /// The part shown now (`partShown`), whether or not it is on the screen yet: where in the picture, at what share
    /// of its pixels, and its own size, for a test.
    var partDrawn: (rect: CGRect, resolution: CGFloat, size: CGSize)? {
        partShown.map {
            ($0.rect, $0.resolution, CGSize(width: $0.picture.image.width, height: $0.picture.image.height))
        }
    }
    /// The part last asked for at its own pixels, and of which version drawn.
    private var detailAsked: (rect: CGRect, resolution: CGFloat, image: CGImage)?
    /// A part at its own pixels: of which file, where in it, at what share of its pixels, and of which version drawn.
    private struct Part {
        let path: String
        let rect: CGRect
        let resolution: CGFloat
        let picture: DecodedPicture
        let image: CGImage
        /// The picture whole, made by the loader, not the part shown.
        var isWhole = false
    }
    /// The part shown now: an area drawn over the picture once zoomed past it, a whole once the view rests
    /// (`drawPart`, `placeWhole`).
    private var partShown: Part? {
        didSet {
            partsChanged()
            drawPart()
        }
    }
    /// Settings → General ▸ Use more memory, disk and processor for speed: with More, the picture shown is made whole
    /// fitted too, after a rest, and the file just left keeps its part (`keepsPartBehind`).
    var memory = MemoryForSpeed.standard {
        didSet {
            // Standard asks no whole of a fitted picture: a rest waited for with More is let go.
            if memory != .more, oldValue == .more {
                restWork?.cancel()
                restWork = nil
            }
        }
    }
    /// Whether the picture is made whole once zoomed in, as its rules allow (`PictureWholeRules`); several shown's small
    /// pictures have the part shown made.
    var makesWholes = true {
        didSet {
            guard makesWholes != oldValue else { return }
            if let path { loader.takesWholes(takesWholes, path, token: token) }
            if makesWholes {
                // Shown alone again: once the view rests, as after a move, zoomed in it asks for its whole again;
                // another file shown first (several shown left for another picture) asks for none of this one's.
                imageView.settleSoon()
                return
            }
            // Hidden behind several shown: its whole goes, as nothing shows it, and none is kept for it.
            forgetWhole()
            if partShown?.isWhole == true { partShown = nil }
            if partReturning?.isWhole == true { partReturning = nil }
        }
    }
    /// Whether the loader keeps wholes of the file for this slot: it makes them, and its whole wasn't let go.
    private var takesWholes: Bool { makesWholes && !wholeLetGo }
    /// The picture drawn whose whole was asked of the loader; nil when none waits.
    private var wholeAsked: CGImage?
    /// The picture drawn whose whole was refused (it can't be made): it has the part shown made.
    private var wholeDenied: CGImage?
    /// The whole of the file shown was let go when memory was very short: it has the part shown made while the file
    /// shows, whatever version of it is drawn.
    private var wholeLetGo = false
    /// A whole asked for once the picture has rested: after the area of a large RAW, or fitted with More.
    private var restWork: Task<Void, Never>?
    /// The whole shown drawn once the view has rested (`placeWhole`).
    private var placeWork: Task<Void, Never>?
    /// When the zoom or the place last changed: a whole is drawn once they have been still for a moment.
    private var viewChangedAt: ContinuousClock.Instant?
    /// When the picture of the file shown was first drawn: a whole it lands with (the file left's, stepped back to) is
    /// drawn at once, as that frame changes the whole picture anyway and nothing moves.
    private var landedAt: ContinuousClock.Instant?
    /// How many wholes were asked for, for a test.
    private(set) var wholesAsked = 0
    /// The part of the file shown before, kept with More memory for speed so a step back and Z show it at once.
    private var partBehind: Part? {
        didSet { partsChanged() }
    }
    /// The part kept of the file stepped back to, which `partBehind` held until the file left took its place: drawn
    /// as soon as the file is, then let go.
    private var partReturning: Part? {
        didSet { partsChanged() }
    }
    /// More memory for speed: the part of the file stepped away from is kept (`partBehind`).
    var keepsPartBehind = false {
        didSet {
            if !keepsPartBehind {
                partBehind = nil
                partReturning = nil
            }
        }
    }
    /// What the tools read of the version drawn, and which version that was.
    private(set) var analysis: PictureAnalysis?
    private var analysed: (image: ObjectIdentifier, marks: Bool)?
    /// The tools that read the picture: the histogram, the warnings, the info.
    var tools = PictureToolsShown() {
        didSet { if tools != oldValue { toolsChanged() } }
    }
    /// The name and tags the info shows.
    var label: (name: String, tags: [FinderTagColor], tagNames: [String]) = ("", [], []) {
        didSet { if label != oldValue { showInfo() } }
    }
    /// A version came or went, the badge or the zoom changed: the bar and the menus follow.
    var onChange: () -> Void = {}
    /// The first version of a picture is drawn: the place it opens at may be set.
    var onFirstDrawn: () -> Void = {}
    /// The scale or the place shown changed, by anything, after the navigator followed.
    var onViewChange: () -> Void = {}
    /// The person changed the scale or the place shown (`ViewerImageView.onUserMove`): the pictures shown with it
    /// follow, as Sync Pictures says.
    var onUserMove: (_ before: ViewerImageView.View, _ began: ViewerImageView.View, _ invertsSync: Bool) -> Void = {
        _, _, _ in
    }
    /// The screen the picture is made for, in pixels, and whether it shows light above white.
    var room: () -> (size: CGSize, hdr: Bool) = { (CGSize(width: 3840, height: 2160), false) }

    init(panel: PicturePanel, loader: PictureLoader) {
        self.panel = panel
        self.loader = loader
        imageView.onSettled = { [weak self] in
            self?.settled()
            // Focus peaking's marks of the part follow the place where it rests.
            self?.updatePeaking()
        }
        imageView.onViewChange = { [weak self] in
            self?.viewChanged()
            self?.drawPart()
            self?.updateNavigator()
            self?.panel.placeOverlay()
            self?.onViewChange()
        }
        imageView.onUserMove = { [weak self] before, began, inverts in self?.onUserMove(before, began, inverts) }
        imageView.onLayout = { [weak self] in
            self?.updateNavigator()
            self?.panel.placeOverlay()
        }
        panel.navigator.onMove = { [weak self] middle in self?.imageView.move(middle: middle) }
        panel.navigator.onPress = { [weak self] in
            guard let self, let window = self.imageView.window else { return }
            window.makeFirstResponder(self.imageView.keyboardView)
        }
        // The part kept of the file before is given back when macOS is short of memory, as the pictures are, and when
        // the loader wants its room for the pictures of the files wanted.
        loader.pressure.subscribe(self) { [weak self] level in self?.memoryShort(level) }
        loader.onPartBehindWanted(by: ObjectIdentifier(self)) { [weak self] in self?.letGoOfPartsBehind() }
    }

    isolated deinit {
        restWork?.cancel()
        placeWork?.cancel()
        if let path { loader.stopListening(path, token) }
        loader.forgetSlot(ObjectIdentifier(self))
    }

    /// A RAW whose rendering failed and that has no embedded JPEG either: nothing of it can be drawn, and it is Quick
    /// Look's to show.
    var cannotShow: Bool {
        guard let header = versions.header, header.isRaw else { return false }
        return versions.renderTried && versions.rendered == nil && versions.embeddedTried && versions.embedded == nil
    }

    /// Nothing of the file can be drawn: ImageIO and AppKit read no picture in it, or it is a RAW with neither its
    /// rendering nor an embedded JPEG.
    var cannotDraw: Bool { versions.isUnreadable || cannotShow }

    /// The picture's header: as read, or while it is read again, as it was before.
    var header: PictureHeader? { versions.header ?? headerBefore }

    /// The picture shown read again, its zoom kept, and the version it showed (the RAW rendered for a part of
    /// one of several shown at 100%, the embedded JPEG J chose): what its sidecars say changed (its stars, its turn).
    func readAgain() {
        guard let path else { return }
        show(path, modified: nil, rawFiles: rawFiles, fit: imageView.fit, scale: imageView.scale, again: true)
    }

    /// Shows the picture at `path` (nil: none), at `fit` and `scale` once it comes, or keeping the zoom of the one
    /// shown and the version chosen when `again`, the same file changed on disk. `handed`: the whole of `path` the
    /// other picture showed (Swap), drawn as soon as the picture is, not made again.
    func show(
        _ path: String?, modified: Date?, rawFiles: RawFilesShow, fit: ViewerImageView.Fit, scale: CGFloat,
        middle: CGPoint? = nil, again: Bool = false, handed: HandedWhole? = nil
    ) {
        if let old = self.path { loader.stopListening(old, token) }
        token = nil
        shows += 1
        let number = shows
        largestRoomAsked = 0
        readModified = nil
        detailWork.cancel()
        detailAsked = nil
        forgetWhole()
        // Another file, or the same changed on disk: a whole may be made again.
        wholeLetGo = false
        // The part of the file left, for a step back; another file's part gives way to it. Stepped back to the file
        // whose part was kept, that part comes back with it.
        if !again {
            let returning = partBehind.flatMap { kept in path.map { samePath($0, kept.path) } == true ? kept : nil }
            if let shown = partShown, path.map({ !samePath($0, shown.path) }) ?? true {
                partBehind = keepsPartBehind ? shown : nil
            }
            partReturning = keepsPartBehind && returning?.image !== partBehind?.image ? returning : nil
            if let handed, let path, samePath(handed.path, path) {
                partReturning = Part(
                    path: path, rect: handed.rect, resolution: 1, picture: handed.whole.picture,
                    image: handed.whole.screen, isWhole: true)
            }
        } else {
            // Changed on disk: a whole set aside (J) is of the file as it was.
            partReturning = nil
        }
        partShown = nil
        analysisWork.cancel()
        analysis = nil
        analysed = nil
        peakingWork.cancel()
        peaked = nil
        detailPeaked = nil
        // Another file's faces, or this one's before it changed on disk (cropped, turned), are found again.
        faces = nil
        self.rawFiles = rawFiles
        // The same file read again shows the version it showed; another starts as `rawFiles` says.
        if !again {
            prefersEmbedded = rawFiles == .embeddedOnly
            embeddedChosen = false
        }
        if again, let path { loader.forget(path) }
        self.path = path
        // Read again, the same file keeps its shape and stars until they are read anew; another file has none yet.
        let ratingShown = header?.rating
        headerBefore = again ? header : nil
        versions = PictureVersions()
        if header?.rating != ratingShown { ratingChanged() }
        if again {
            opening = nil
        } else {
            opening = (fit, scale, middle)
            drawn = nil
            imageView.show(nil, pixelSize: .zero, kept: fit, scale: scale)
            panel.hideNavigator()
            // The histogram and the info come back once the picture is drawn (`toolsChanged`), not as empty boxes.
            panel.histogram.isHidden = true
            panel.info.isHidden = true
            if path == nil { label = ("", [], []) }
        }
        // Read again, the histogram of the picture still drawn stays until the new one is drawn and measured.
        if !again { panel.histogram.histogram = nil }
        guard let path else { return }
        // What is kept already is heard of at once, before the loader gives back the token: shown and given up in
        // that moment (a picture ImageIO can't read is Quick Look's), the slot stops listening, and hears no more.
        let token = loader.load(
            path, wants: currentWants, modified: modified, ahead: false, takesWholes: takesWholes
        ) { [weak self] made in
            guard let self, self.shows == number else { return }
            self.arrived(made)
        }
        guard shows == number else { return loader.stopListening(path, token) }
        self.token = token
        onChange()
    }

    /// The file shown was moved or renamed to `new`: the picture follows it, its zoom, place and turn kept, so what
    /// is made of it from now on (a part at its own pixels, the RAW rendered) is read where it is.
    func moved(to new: String) {
        guard let old = path, !samePath(old, new) else { return }
        // Moved before the slot stops listening, so a whole made or on its way for it goes with it.
        loader.move(old, to: new)
        loader.stopListening(old, token)
        token = nil
        shows += 1
        let number = shows
        path = new
        detailWork.cancel()
        detailAsked = nil
        forgetWhole()
        func renamed(_ part: Part?) -> Part? {
            part.map {
                Part(
                    path: new, rect: $0.rect, resolution: $0.resolution, picture: $0.picture, image: $0.image,
                    isWhole: $0.isWhole)
            }
        }
        partShown = renamed(partShown)
        partReturning = renamed(partReturning)
        let token = loader.load(new, wants: currentWants, ahead: false, takesWholes: takesWholes) {
            [weak self] made in
            guard let self, self.shows == number else { return }
            self.arrived(made)
        }
        guard shows == number else { return loader.stopListening(new, token) }
        self.token = token
        settled()
    }

    /// The date the disk gives the file shown, read off the main thread, for a picture shown before its file was
    /// read (Compare's candidate): one made of the file as it was is made again (`confirm`).
    func confirmWithDisk() {
        guard let path else { return }
        let number = shows
        Task { [weak self] in
            let modified = await PictureWork.run {
                (try? DiskPath(path).url(isDirectory: false).resourceValues(forKeys: [.contentModificationDateKey]))?
                    .contentModificationDate
            }
            guard let self, self.shows == number else { return }
            self.confirm(modified: modified)
        }
    }

    /// The whole of the file shown, where the part shown is that, with where it is drawn (the picture's pixels): for
    /// Swap, which hands it to the other picture.
    var wholeShown: HandedWhole? {
        guard let part = partShown, part.isWhole else { return nil }
        return HandedWhole(
            path: part.path, whole: WholePicture(picture: part.picture, screen: part.image), rect: part.rect)
    }

    /// A whole one picture hands another (Swap): of which file, and where it is drawn.
    struct HandedWhole {
        let path: String
        let whole: WholePicture
        let rect: CGRect
    }

    /// What is asked of the loader now: the RAW rendered unless only its embedded JPEG is wanted. With More, a RAW is
    /// rendered whole with its picture at the screen's size where it is rendered anyway, as that costs little more; a
    /// whole asked for is made now.
    private var currentWants: PictureWants {
        let (size, hdr) = room()
        let withPicture = memory == .more && makesWholes && !prefersEmbedded && !wholeLetGo
        return PictureWants(
            embedded: rawFiles.showsEmbedded || prefersEmbedded || isUnsupported, rendered: !prefersEmbedded,
            room: size, hdr: hdr, whole: withPicture || wholeAsked != nil, wholeNow: wholeAsked != nil)
    }

    /// What `rawFiles` asks of the files ahead, the files on either side, for the screen the viewer is on.
    func wantsAhead(_ rawFiles: RawFilesShow) -> PictureWants {
        let (size, hdr) = room()
        return PictureWants(
            embedded: rawFiles.showsEmbedded, rendered: rawFiles.rendersRaw, room: size, hdr: hdr)
    }

    /// Nothing shown. `keepingBehind`: the part of the file shown is kept as the file left's, for a step back to it
    /// (More); a slot put away (Compare's candidate once Compare ends) keeps none.
    func clear(keepingBehind: Bool = true) {
        show(nil, modified: nil, rawFiles: rawFiles, fit: .opening, scale: 1)
        if !keepingBehind { letGoOfPartsBehind() }
    }

    private func arrived(_ made: PictureVersions) {
        // Never less than was had: a file read again from its start, once let go from the budget, keeps what was
        // drawn of it meanwhile. What stood in for the picture until it was made for this room gives way to it whole:
        // a smaller RAW rendering kept would say the RAW is rendered already.
        versions = versions.standsIn ? made : made.adding(versions)
        if madeAgainIfChanged() { return }
        // RAW Only, and the RAW couldn't be rendered: its embedded JPEG, not read until now, shows in its place.
        if isUnsupported, !versions.embeddedTried, let path {
            loader.load(path, wants: currentWants, ahead: false)
        }
        redraw()
        adoptWhole()
        onChange()
    }

    /// The file shown was read, with its date: a picture begun before (a step after a picture begins the next at
    /// once, from what is kept of it) that is of the file as it was before is made again, as one changed on disk is.
    func confirm(modified: Date?) {
        readModified = modified
        _ = madeAgainIfChanged()
    }

    /// Whether the picture shown was found to be of the file as it was before its date `confirm` was given, and is
    /// being made again, at its zoom.
    private func madeAgainIfChanged() -> Bool {
        guard let read = readModified, let path, versions.headerTried else { return false }
        readModified = nil
        guard let made = versions.modified, made != read else { return false }
        show(path, modified: read, rawFiles: rawFiles, fit: imageView.fit, scale: imageView.scale, again: true)
        return true
    }

    /// The version to draw: the RAW rendered or its embedded JPEG as J says, the other while it is being made
    /// unless RAW Only is chosen; any other picture decoded.
    private var toDraw: DecodedPicture? {
        Self.toDraw(versions, rawFiles: rawFiles, prefersEmbedded: prefersEmbedded)
    }

    /// The version of `versions` a slot showing `rawFiles` draws, preferring a RAW's embedded JPEG where
    /// `prefersEmbedded` (J chose it, or Embedded JPEG Only).
    private static func toDraw(_ versions: PictureVersions, rawFiles: RawFilesShow, prefersEmbedded: Bool)
        -> DecodedPicture?
    {
        guard let header = versions.header else { return nil }
        guard header.isRaw else { return versions.rendered }
        let isUnsupported = !header.readsInImageIO || (versions.renderTried && versions.rendered == nil)
        if prefersEmbedded || isUnsupported { return versions.embedded ?? versions.rendered }
        return versions.rendered ?? (rawFiles == .rawOnly && !versions.renderTried ? nil : versions.embedded)
    }

    /// Whether a slot newly showing the file `versions` are of, as `rawFiles` says, draws a picture of it at once, or
    /// has nothing more to wait for: a file that can't be read, or whose picture couldn't be made.
    static func canDraw(_ versions: PictureVersions, rawFiles: RawFilesShow) -> Bool {
        if toDraw(versions, rawFiles: rawFiles, prefersEmbedded: rawFiles == .embeddedOnly) != nil { return true }
        guard versions.headerTried else { return false }
        guard let header = versions.header else { return true }
        // A RAW waits for the version `rawFiles` asks for, and no longer once it was tried: its slot then asks for
        // the other itself.
        guard header.isRaw else { return versions.renderTried }
        return rawFiles == .embeddedOnly ? versions.embeddedTried : versions.renderTried
    }

    /// A RAW macOS can't render: its embedded JPEG shows.
    var isUnsupported: Bool {
        guard let header = versions.header, header.isRaw else { return false }
        return !header.readsInImageIO || (versions.renderTried && versions.rendered == nil)
    }

    private func redraw() {
        guard let header = versions.header, let picture = toDraw else { return }
        guard picture.image !== drawn?.image else { return }
        let first = drawn == nil
        if first { landedAt = .now }
        // The part at its own pixels is the RAW rendered's: one drawn over the embedded JPEG would hide it. A whole
        // asked for, refused or waited for was of the picture drawn before.
        partShown = nil
        forgetWhole()
        // Shown anew, it has no other file's focus peaking over it while its own are made (`ViewerImageView.show`).
        if first, let opening {
            // Drawn once shown: the picture shown anew, upright at its opening zoom, isn't one a picture compared
            // beside it follows; `onFirstDrawn` sets where it opens, as the other one shows.
            imageView.show(picture, pixelSize: header.pixelSize, kept: opening.fit, scale: opening.scale)
            // Zoomed in, it opens on the part of the picture the one before showed, to compare the same place.
            if opening.fit == .none, let middle = opening.middle {
                imageView.show(place: (imageView.scale, middle))
            }
            drawn = picture
            if header.frames > 1, let path { imageView.animate(DiskPath(path).url(isDirectory: false)) }
            panel.placeOverlay()
            onFirstDrawn()
        } else {
            drawn = picture
            if header.pixelSize != imageView.pixelSize {
                // Changed on disk to another size: shown anew at the zoom it had.
                imageView.show(picture, pixelSize: header.pixelSize, kept: imageView.fit, scale: imageView.scale)
            } else {
                imageView.replace(picture)
            }
        }
        opening = nil
        // The part kept of this file when it was stepped away from, of the same version: drawn at once.
        if let kept = partReturning ?? partBehind, let path, samePath(kept.path, path), kept.image === picture.image {
            partShown = kept
        }
        partReturning = nil
        toolsChanged()
        settled()
    }

    // MARK: The badge and J

    /// What the bar's badge says: nil for a picture that isn't a RAW.
    var badge: PictureBadge? {
        guard let header = versions.header, header.isRaw else { return nil }
        if isUnsupported { return .unsupported }
        if let drawn, drawn.image === versions.rendered?.image { return .raw }
        return .embedded
    }

    /// The RAW is being rendered, to show in place of its embedded JPEG.
    var isRendering: Bool {
        guard let header = versions.header, header.isRaw, !isUnsupported else { return false }
        return !prefersEmbedded && !versions.renderTried
    }

    /// Whether J does anything: a RAW macOS renders.
    var switchesRaw: Bool { versions.header?.isRaw == true && !isUnsupported }

    /// A RAW shown from its embedded JPEG alone (one of several shown, before it is zoomed) has the RAW itself rendered, for the
    /// part shown at 100%; any other picture is as it is.
    func rendersRaw() {
        guard prefersEmbedded, !embeddedChosen, let header = versions.header, header.isRaw, header.readsInImageIO,
            let path
        else {
            return
        }
        prefersEmbedded = false
        forgetWhole()
        loader.load(path, wants: currentWants, ahead: false)
        redraw()
        onChange()
    }

    /// The room the picture is made for may have grown (a place of several shown made larger, a window made larger):
    /// made again at it where what was made is smaller, as for a larger screen, the picture made before shown meanwhile.
    func roomMayHaveGrown() {
        guard let path, let header = versions.header, versions.longestSide > 0 else { return }
        let wanted = PictureLoader.longestSide(header, room: room().size)
        // Asked once for each larger size: a picture that can't be made larger (a RAW's small embedded JPEG) isn't
        // asked for again at every layout, a window's live resize among them.
        guard wanted > versions.longestSide, wanted > largestRoomAsked else { return }
        largestRoomAsked = wanted
        loader.load(path, wants: currentWants, ahead: false)
    }

    /// The longest side `roomMayHaveGrown` asked for last, for the file shown; 0 for another file.
    private var largestRoomAsked = 0

    /// J: the embedded JPEG, or the RAW rendered, made now if it wasn't.
    func switchRaw() {
        guard switchesRaw else { return }
        show(embedded: badge == .raw)
    }

    /// Whether the RAW is shown from its embedded JPEG, as asked for (the version drawn may not have come yet).
    var showsEmbedded: Bool { switchesRaw && prefersEmbedded }

    /// J over several shown, every RAW to one choice, whatever each draws yet: the embedded JPEG, chosen so that a zoom
    /// doesn't render the RAW in its place, or the RAW rendered; a RAW asked for so already only takes the choice.
    func showRaw(embedded: Bool) {
        guard switchesRaw else { return }
        embeddedChosen = embedded
        if prefersEmbedded != embedded { show(embedded: embedded) }
    }

    private func show(embedded: Bool) {
        guard let path else { return }
        prefersEmbedded = embedded
        embeddedChosen = embedded
        // A whole asked for is of the version drawn until now; the loader is told what is asked now, which no longer
        // includes it, even where nothing is to be made. A whole shown is kept aside, for J back to the RAW.
        forgetWhole()
        let aside = partShown.flatMap { $0.isWhole ? $0 : nil }
        loader.load(path, wants: currentWants, ahead: false)
        redraw()
        if let aside, drawn?.image !== aside.image { partReturning = aside }
        onChange()
    }

    // MARK: Zoomed past the picture made

    /// What is made once zoomed past the picture drawn: the picture whole, at once or after the area shown (a large
    /// RAW zoomed in), or the area shown alone (`PictureWholeRules`).
    private enum WholePlan: Equatable {
        case whole
        case areaFirst
        case areas
    }

    /// The zoom and the place rested: zoomed past the picture drawn, the part shown is made at its own pixels if the
    /// picture drawn has fewer than the screen shows of it. A picture is made whole where its rules allow, at all its
    /// pixels, by the loader, one RAW at a time, outside the budget as everything on screen is; a large RAW has the
    /// area shown made first, and its whole once it is moved or has rested. Any other has the area shown made: the
    /// part shown and a quarter more on each side, made at the share of its pixels the screen shows
    /// (`partResolution`), so it takes what the screen does, not what the picture does. Fitted with More, the whole is
    /// asked for after a rest.
    private func settled() {
        // A picture standing in, made for a smaller room, has nothing asked of it: the one for this room is coming.
        guard !versions.standsIn else { return }
        guard let path, let header = versions.header, let drawn, imageView.window != nil else { return }
        if header.isRaw, drawn.image !== versions.rendered?.image { return }
        // An animation plays in the picture's layer, which a still part drawn over it would stop.
        guard header.frames == 1 else { return }
        adoptWhole()
        placeWhole()
        let backing = imageView.window?.backingScaleFactor ?? 2
        let shownShare = imageView.scale * backing
        guard
            Self.partAdds(
                drawnWidth: drawn.image.width, pixelWidth: header.pixelSize.width,
                needed: shownShare * header.pixelSize.width)
        else {
            if memory == .more { askWholeAfterRest() }
            return
        }
        let visible = imageView.visiblePixelRect
        guard !visible.isEmpty else { return }
        let resolution = Self.partResolution(shown: shownShare)
        let plan = wholePlan(header: header, drawn: drawn, shown: shownShare)
        if let shown = partShown, shown.image === drawn.image, shown.rect.contains(visible),
            shown.resolution >= resolution
        {
            // The area of a large RAW, moved within since it was made: its whole is asked for now.
            if plan == .areaFirst, !shown.isWhole { askWhole() }
            return
        }
        switch plan {
        case .whole:
            if !askWhole() { askArea(path: path, header: header, drawn: drawn, resolution: resolution) }
        case .areaFirst:
            // Moved past the area made, or its whole asked for already (fitted with More): the whole, which shows all an
            // area would (an area asked beside it would wait for the whole's rendering and come after it); the area
            // first otherwise, the whole after a rest.
            if partShown?.image === drawn.image || wholeAsked === drawn.image {
                if !askWhole() { askArea(path: path, header: header, drawn: drawn, resolution: resolution) }
            } else {
                askArea(path: path, header: header, drawn: drawn, resolution: resolution, thenWhole: true)
            }
        case .areas:
            askArea(path: path, header: header, drawn: drawn, resolution: resolution)
        }
    }

    /// Whether the picture drawn may be made whole: by this slot (not one of several shown), its whole neither let go when memory
    /// was very short nor refused, as its rules allow, and adding to the picture drawn.
    private func mayBeWhole(_ header: PictureHeader, _ drawn: DecodedPicture) -> Bool {
        guard makesWholes, !wholeLetGo, wholeDenied !== drawn.image else { return false }
        return loader.wholeRules.allows(header, hdr: header.madeHDR(room().hdr), physicalMemory: loader.physicalMemory)
            && PictureWholeRules.addsToScreen(header, longestSide: max(drawn.image.width, drawn.image.height))
    }

    /// What `settled` makes of the picture drawn, `shown` the share of its pixels the screen shows.
    private func wholePlan(header: PictureHeader, drawn: DecodedPicture, shown: CGFloat) -> WholePlan {
        guard mayBeWhole(header, drawn) else { return .areas }
        let hdr = header.madeHDR(room().hdr)
        return loader.wholeRules.areaFirst(header, hdr: hdr, shown: shown) ? .areaFirst : .whole
    }

    /// Asks for the part shown and a quarter more on each side at `resolution` of its pixels, unless one covering what
    /// shows is drawn or on its way; once drawn, the whole is asked for after a rest where `thenWhole`.
    private func askArea(
        path: String, header: PictureHeader, drawn: DecodedPicture, resolution: CGFloat, thenWhole: Bool = false
    ) {
        let visible = imageView.visiblePixelRect
        if let shown = partShown, shown.image === drawn.image, shown.rect.contains(visible),
            shown.resolution >= resolution
        {
            return
        }
        // Asked for already, of the picture drawn: it is on its way.
        if let asked = detailAsked, asked.image === drawn.image, asked.rect.contains(visible),
            asked.resolution >= resolution
        {
            return
        }
        // A quarter of the part shown more on each side, so a small move needs nothing new.
        let whole = CGRect(origin: .zero, size: header.pixelSize)
        let wanted = visible.insetBy(dx: -visible.width / 4, dy: -visible.height / 4).intersection(whole)
        let url = DiskPath(path).url(isDirectory: false)
        let hdr = drawn.isHDR
        detailAsked = (wanted, resolution, drawn.image)
        let loader = loader
        detailWork.run { [weak self] isCurrent in
            // A RAW's part is a rendering of the RAW: one at a time with the RAWs rendered ahead, before them.
            let read = { @Sendable in
                PictureReader.part(url, header: header, rect: wanted, hdr: hdr, resolution: resolution)
            }
            let part = header.isRaw ? await loader.renderingPart(read) : await PictureWork.run(read)
            guard isCurrent(), let self, self.path.map({ samePath($0, path) }) == true,
                self.drawn?.image === drawn.image,
                let part
            else { return }
            // A whole that came meanwhile stays: it shows all the area does.
            if let shown = self.partShown, shown.image === drawn.image, shown.isWhole { return }
            self.partShown = Part(
                path: path, rect: wanted.integral, resolution: resolution, picture: part, image: drawn.image)
            self.updatePeaking()
            if thenWhole { self.askWholeAfterRest() }
        }
    }

    /// Asks the loader for the picture drawn whole: none where it may not be (`mayBeWhole`), or where one is shown or
    /// asked for already. Whether one is shown, on its way, or was asked for: false where the part shown is to be made
    /// instead.
    @discardableResult
    private func askWhole() -> Bool {
        guard let path, let header = versions.header, let drawn, mayBeWhole(header, drawn) else { return false }
        if let shown = partShown, shown.image === drawn.image, shown.isWhole { return true }
        if wholeAsked === drawn.image { return true }
        restWork?.cancel()
        restWork = nil
        wholeAsked = drawn.image
        wholesAsked += 1
        loader.load(path, wants: currentWants, ahead: false)
        // Refused at once, or none on its way and none to take: the part shown is made instead, and this whole isn't
        // asked for again while the picture shows.
        let taken = loader.takeWhole(of: path, screen: drawn.image)
        if loader.wholeRefused(of: path) || (taken == nil && !loader.wholeComing(of: path)) {
            wholeAsked = nil
            wholeDenied = drawn.image
            return false
        }
        if let taken { show(taken, header: header, drawn: drawn) }
        return true
    }

    /// Asks for the whole once the picture drawn has rested, unless it is shown or asked for, or can have none: a step
    /// or another picture before then asks for none.
    private func askWholeAfterRest() {
        guard !versions.standsIn, restWork == nil, wantsWholeAtRest, let path, let header = versions.header, let drawn,
            mayBeWhole(header, drawn)
        else { return }
        if let shown = partShown, shown.image === drawn.image, shown.isWhole { return }
        if wholeAsked === drawn.image { return }
        let image = drawn.image
        let rest = loader.wholeRules.rest
        restWork = Task { [weak self] in
            try? await Task.sleep(for: rest)
            guard !Task.isCancelled, let self, self.path.map({ samePath($0, path) }) == true,
                self.drawn?.image === image
            else { return }
            self.restWork = nil
            if self.wantsWholeAtRest { self.askWhole() }
        }
    }

    /// Whether a whole is asked for at rest: zoomed past the picture drawn, or fitted with More. An area that comes once
    /// the zoom went back out asks for none.
    private var wantsWholeAtRest: Bool { zoomedPast || memory == .more }

    /// Takes the whole the loader made of the picture drawn, or one another slot keeps of it, and shows it in place of
    /// the part shown; or, the whole asked for refused, has the part shown made from now on.
    private func adoptWhole() {
        // The loader keeps none for a slot that takes none (`takesWholes`): another slot showing the file may.
        guard takesWholes, let path, let header = versions.header, let drawn else { return }
        if header.isRaw, drawn.image !== versions.rendered?.image { return }
        let shown = partShown.flatMap { $0.image === drawn.image ? $0 : nil }
        if shown?.isWhole != true, let whole = loader.takeWhole(of: path, screen: drawn.image) {
            show(whole, header: header, drawn: drawn)
            return
        }
        guard wholeAsked === drawn.image else { return }
        if loader.wholeRefused(of: path) {
            // Refused: the part shown is made from now on, and the loader is told the whole is no longer asked for.
            wholeAsked = nil
            wholeDenied = drawn.image
            loader.load(path, wants: currentWants, ahead: false)
            settled()
        } else if !loader.wholeComing(of: path) {
            // Lost on its way (let go when memory was short, or kept by a slot that let go of it since): asked for again
            // (`askWhole` turns to the part shown where no whole will come, so this ends).
            wholeAsked = nil
            settled()
        }
    }

    /// Shows `whole` in place of the part shown, the area on its way no longer wanted.
    private func show(_ whole: WholePicture, header: PictureHeader, drawn: DecodedPicture) {
        guard let path else { return }
        detailWork.cancel()
        detailAsked = nil
        wholeAsked = nil
        restWork?.cancel()
        restWork = nil
        partShown = Part(
            path: path, rect: CGRect(origin: .zero, size: header.pixelSize), resolution: 1, picture: whole.picture,
            image: drawn.image, isWhole: true)
        placeWhole()
    }

    /// Forgets the whole asked for and the rest waited for: another file shows.
    private func forgetWhole() {
        restWork?.cancel()
        restWork = nil
        placeWork?.cancel()
        placeWork = nil
        wholeAsked = nil
        wholeDenied = nil
    }

    /// Draws the part shown over the picture. An area is drawn at once while zoomed past the picture drawn; a whole
    /// only once the view rests (`placeWhole`), as handing 150 to 400 MB to the screen took the frame it was drawn on,
    /// and a zoom or a pan never waits for it. Either stays drawn once drawn, fitted too, so the next zoom in hands
    /// nothing to the screen again.
    private func drawPart() {
        guard let shown = partShown else {
            setDetail(nil)
            return
        }
        if shown.isWhole {
            if isDrawn(shown) { return }
            // Waiting to be drawn: an area of this picture stays, so the whole takes its place in one frame; anything
            // else drawn isn't of this picture any more.
            if imageView.detailRect != nil, detailOf !== shown.image { setDetail(nil) }
            return
        }
        if isDrawn(shown) { return }
        guard zoomedPast else { return }
        setDetail(shown)
    }

    /// The picture drawn whose area or whole is drawn over it now.
    private var detailOf: CGImage?

    /// Draws `part` over the picture, or nothing.
    private func setDetail(_ part: Part?) {
        guard part != nil || imageView.detailRect != nil else { return }
        imageView.setDetail(part?.picture, rect: part?.rect ?? .zero)
        detailOf = part?.image
    }

    /// The zoom or the place changed: a whole waiting to be drawn, and a whole waited for after a rest, wait for the
    /// view to rest again (`settled` asks and draws them then), so neither hands a picture to the screen nor begins a
    /// rendering while the picture moves or after it was zoomed out.
    private func viewChanged() {
        viewChangedAt = .now
        if let placeWork {
            placeWork.cancel()
            self.placeWork = nil
        }
        if let restWork {
            restWork.cancel()
            self.restWork = nil
        }
    }

    /// Whether `part` is drawn over the picture now.
    private func isDrawn(_ part: Part) -> Bool {
        imageView.detailImage === part.picture.image && imageView.detailRect == part.rect
    }

    /// Draws the whole shown once the view has rested: zoomed in, once the zoom and the place have been still for a
    /// moment (`ViewerImageView.settleDelay`), at once where they have; fitted, after a rest as long as a step's
    /// (`PictureWholeRules.rest`), so it is on the screen before the zoom that needs it, and a step through pictures
    /// hands none to the screen. Landed on zoomed in (a step back to the file left, which kept its whole), it is drawn
    /// at once. A move or a zoom meanwhile puts it off until the view rests again (`viewChanged`, `settled`).
    private func placeWhole() {
        guard let shown = partShown, shown.isWhole, !isDrawn(shown) else { return }
        placeWork?.cancel()
        placeWork = nil
        let now = ContinuousClock.now
        let wait: Duration
        if zoomedPast {
            let still = Duration.seconds(ViewerImageView.settleDelay)
            let landed = landedAt.map { now - $0 < still } ?? false
            let quiet = viewChangedAt.map { now - $0 } ?? still
            wait = landed ? .zero : still - quiet
        } else {
            // Fitted: a rest since the picture landed or last moved.
            let rest = loader.wholeRules.rest
            let since = [landedAt, viewChangedAt].compactMap { $0 }.max().map { now - $0 } ?? rest
            wait = rest - since
        }
        if wait <= .zero {
            setDetail(shown)
            updatePeaking()
            return
        }
        let image = shown.picture.image
        placeWork = Task { [weak self] in
            try? await Task.sleep(for: wait)
            guard !Task.isCancelled, let self, let shown = self.partShown, shown.picture.image === image,
                !self.isDrawn(shown)
            else { return }
            self.placeWork = nil
            self.setDetail(shown)
            self.updatePeaking()
        }
    }

    /// Whether the zoom shows more of the picture's pixels than the picture drawn has.
    private var zoomedPast: Bool {
        guard let header = versions.header, let drawn else { return false }
        let backing = imageView.window?.backingScaleFactor ?? 2
        return Self.partAdds(
            drawnWidth: drawn.image.width, pixelWidth: header.pixelSize.width,
            needed: imageView.scale * backing * header.pixelSize.width)
    }

    /// The share of its pixels a part is made at when the screen shows `shown` of them: all of them from 100% on,
    /// and below, `shown` rounded up to a step of a half of a power of two (1, 0.71, 0.5, 0.35…), so a little more
    /// zoom needs nothing new and a part never has more than twice the pixels the screen shows.
    nonisolated static func partResolution(shown: CGFloat) -> CGFloat {
        guard shown < 1 else { return 1 }
        let halfSteps = (2 * log2(max(shown, 0.001))).rounded(.up)
        return min(1, pow(2, halfSteps / 2))
    }

    /// The parts kept are told to the loader, each picture once whichever slots keep it: those of the file shown are
    /// outside the pictures' memory, those of a file stepped away from counted in it; a whole kept is shared with
    /// another slot showing its file.
    private func partsChanged() {
        func held(_ part: Part?, shown: Bool) -> HeldPart? {
            guard let part else { return nil }
            let whole = part.isWhole ? WholePicture(picture: part.picture, screen: part.image) : nil
            return HeldPart(
                image: part.picture.image, bytes: part.picture.bytes, path: part.path, shown: shown, whole: whole)
        }
        // The part returning is of the file shown, about to be drawn (a step back, J back): on screen.
        let kept = [
            held(partShown, shown: true), held(partBehind, shown: false), held(partReturning, shown: true),
        ]
        loader.holdParts(kept.compactMap { $0 }, for: ObjectIdentifier(self))
    }

    /// macOS is short of memory: the parts kept of the files stepped away from go; very short, the whole of the file
    /// shown goes too, outside the budget as it is, and isn't asked for again while the file shows: zoomed in, the
    /// part shown is made in its place, as before wholes were made.
    private func memoryShort(_ level: MemoryPressureLevel) {
        letGoOfPartsBehind()
        // Very short as a file is opened, before it is drawn, counts for it too.
        guard level == .critical, path != nil else { return }
        // Shown, asked for, waited for or on its way: none from now on while this file shows. The loader takes back
        // the wholes asked of it itself (asking it again here would read the file again, its pictures just let go).
        let hadWhole = partShown?.isWhole == true
        if hadWhole { partShown = nil }
        partReturning = nil
        restWork?.cancel()
        restWork = nil
        placeWork?.cancel()
        placeWork = nil
        let asked = wholeAsked != nil
        wholeAsked = nil
        wholeLetGo = true
        if let path { loader.takesWholes(false, path, token: token) }
        if hadWhole || asked { settled() }
    }

    /// Lets go of the parts kept of the files stepped away from: macOS is short of memory, or the loader wants their
    /// room for the pictures of the files wanted.
    private func letGoOfPartsBehind() {
        partBehind = nil
    }

    /// Whether a part at its own pixels shows more than the picture drawn, `drawnWidth` pixels wide: the screen
    /// shows `needed` of the picture's `pixelWidth`, more than it has, and it was made smaller than its pixels. One
    /// made at its own size already (a small picture, a RAW rendered whole) would be made again for nothing.
    nonisolated static func partAdds(drawnWidth: Int, pixelWidth: CGFloat, needed: CGFloat) -> Bool {
        let drawn = CGFloat(drawnWidth)
        return needed > drawn * 1.05 && drawn < pixelWidth * 0.95
    }

    // MARK: Faces

    /// `found` taken as the faces of the picture drawn, as if Vision had found them: a test seam, for pictures made
    /// without a face.
    func takeFaces(_ found: [PictureFace]) { faces = found }

    /// How faces are found in a picture drawn: by Vision, off the main thread; a test gives its own.
    var faceFinder: @Sendable (CGImage) async -> [PictureFace] = { image in
        await PictureWork.run { FaceFinder.faces(in: image) }
    }
    /// The faces being looked for in the picture shown (`shows`): a ⇧Z pressed again meanwhile waits for them rather
    /// than looking again.
    private var facesLooking: (shows: Int, task: Task<[PictureFace], Never>)?

    /// The faces in the picture drawn, in Zoom to Next Face's order, found off the main thread the first time they are
    /// asked for and kept with the file: none before a picture is drawn, or where Vision finds none. A picture drawn
    /// again larger (the RAW rendered after its embedded JPEG) keeps the faces of the first, the same scene.
    func findFaces() async -> [PictureFace] {
        if let faces { return faces }
        guard let drawn, path != nil else { return [] }
        let number = shows
        let looking: Task<[PictureFace], Never>
        if let running = facesLooking, running.shows == number {
            looking = running.task
        } else {
            let image = drawn.image
            let finder = faceFinder
            looking = Task { await finder(image) }
            facesLooking = (number, looking)
        }
        let found = await looking.value
        // Another picture shown meanwhile, or this one read again as it changed on disk: what was found is of a
        // picture no longer shown.
        guard shows == number else { return [] }
        if facesLooking?.shows == number { facesLooking = nil }
        if faces == nil { faces = found }
        return faces ?? found
    }

    // MARK: The tools

    private func toolsChanged() {
        panel.histogram.isHidden = !tools.histogram || drawn == nil
        panel.info.isHidden = !tools.info || drawn == nil
        updateNavigator()
        showInfo()
        updatePeaking()
        guard tools.histogram || tools.exposureWarnings, let drawn else {
            imageView.marks = nil
            return
        }
        let id = ObjectIdentifier(drawn.image)
        if let analysed, analysed.image == id, analysed.marks || !tools.exposureWarnings {
            showAnalysis()
            return
        }
        let withMarks = tools.exposureWarnings
        let image = drawn.image
        let picture = drawn
        analysisWork.run { [weak self] isCurrent in
            let made = await PictureWork.run { PictureAnalysis.of(picture.image, withMarks: withMarks) }
            guard isCurrent(), let self, self.drawn?.image === image else { return }
            self.analysis = made
            self.analysed = (id, withMarks)
            self.showAnalysis()
        }
    }

    /// Focus peaking's marks over the picture drawn, and over the part at its own pixels while one shows: of the part
    /// shown and a quarter more on each side, as a RAW's part is made, so a picture made whole at its own pixels
    /// isn't marked whole; made again once the place rests outside them. Each is made off the main thread once for
    /// what it marks; none with the tool off.
    private func updatePeaking() {
        guard tools.focusPeaking, let drawn else {
            peakingWork.cancel()
            imageView.peaking = nil
            imageView.setDetailPeaking(nil, rect: nil)
            return
        }
        let whole = drawn.image
        let wholeID = ObjectIdentifier(whole)
        if let peaked, peaked.image == wholeID { imageView.peaking = peaked.marks }
        let wantsWhole = peaked?.image != wholeID
        // The part shown, and the share of it to mark: what shows of it and a quarter more on each side; only while the
        // zoom shows more than the picture drawn has, else the picture drawn's marks show whole.
        var part: (image: CGImage, crop: CGRect, rect: CGRect)?
        let backing = imageView.window?.backingScaleFactor ?? 2
        let zoomedPast =
            versions.header.map { header in
                Self.partAdds(
                    drawnWidth: whole.width, pixelWidth: header.pixelSize.width,
                    needed: imageView.scale * backing * header.pixelSize.width)
            } ?? false
        if !zoomedPast { imageView.setDetailPeaking(nil, rect: nil) }
        if zoomedPast, let shown = partShown, shown.image === whole {
            let visible = imageView.visiblePixelRect.intersection(shown.rect)
            if !visible.isEmpty {
                if let detailPeaked, detailPeaked.image == ObjectIdentifier(shown.picture.image),
                    detailPeaked.rect.contains(visible)
                {
                    imageView.setDetailPeaking(detailPeaked.marks, rect: detailPeaked.rect)
                } else {
                    let rect = visible.insetBy(dx: -visible.width / 4, dy: -visible.height / 4)
                        .intersection(shown.rect).integral
                    let image = shown.picture.image
                    let scale = CGFloat(image.width) / max(1, shown.rect.width)
                    let crop = CGRect(
                        x: (rect.minX - shown.rect.minX) * scale, y: (rect.minY - shown.rect.minY) * scale,
                        width: rect.width * scale, height: rect.height * scale
                    ).integral
                    part = (image, crop, rect)
                }
            }
        }
        guard wantsWhole || part != nil else { return }
        let path = self.path
        let marking = part
        peakingWork.run { [weak self] isCurrent in
            let made = await PictureWork.run {
                (
                    wantsWhole ? PictureAnalysis.focusMarks(of: whole) : nil,
                    marking.flatMap { $0.image.cropping(to: $0.crop) }.flatMap(PictureAnalysis.focusMarks)
                )
            }
            guard isCurrent(), let self, ViewerPictures.same(self.path, path), self.drawn?.image === whole,
                self.tools.focusPeaking
            else {
                return
            }
            if wantsWhole {
                self.peaked = (wholeID, made.0)
                self.imageView.peaking = made.0
            }
            if let part = marking, let shown = self.partShown, shown.picture.image === part.image {
                self.detailPeaked = (ObjectIdentifier(part.image), part.rect, made.1)
                self.imageView.setDetailPeaking(made.1, rect: part.rect)
            }
        }
    }

    /// The navigator shows while the picture is zoomed past the pane, its mark where the pane shows: the picture
    /// drawn already, the screen's size one, never one made for it, so a step or a pan costs no decoding; while
    /// it is hidden it holds no picture.
    private func updateNavigator() {
        guard tools.navigator, let drawn, imageView.isLargerThanPane else { return panel.hideNavigator() }
        panel.showNavigator(
            drawn.image, shown: imageView.shownSize, rotation: imageView.rotation, share: imageView.visibleShare)
    }

    /// The room the navigator is sized by changed (the places of several shown laid out again): shown again by it.
    func navigatorRoomChanged() { updateNavigator() }

    private func showAnalysis() {
        panel.histogram.histogram = analysis?.histogram
        imageView.marks = tools.exposureWarnings ? analysis?.marks : nil
    }

    private func showInfo() {
        guard tools.info else { return }
        panel.info.show(
            name: label.name, rating: header?.rating, facts: header?.facts ?? PictureFacts(),
            tags: label.tags, tagNames: label.tagNames)
    }
}
