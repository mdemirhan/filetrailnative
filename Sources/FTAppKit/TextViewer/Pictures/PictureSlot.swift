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
        didSet { if versions.header?.rating != oldValue.header?.rating { ratingChanged() } }
    }

    private func ratingChanged() {
        panel.caption.rating = versions.header?.rating
        showInfo()
    }
    private var token: Int?
    /// Counts the pictures shown: what is heard for one shown before is no longer this slot's.
    private var shows = 0
    /// The file's date as the viewer read it, for a picture begun before the file was read (`confirm`).
    private var readModified: Date?
    /// J: the embedded JPEG rather than the RAW rendered, for this picture.
    private(set) var prefersEmbedded = false
    private var rawFiles = RawFilesShow.embeddedThenRaw
    /// The zoom the picture opens at once its first version comes, and where the middle of what shows is when it opens
    /// zoomed in (a share of the picture's width and height).
    private var opening: (fit: ViewerImageView.Fit, scale: CGFloat, middle: CGPoint?)?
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
    /// The part drawn now: where in the picture, at what share of its pixels, and its own size, for a test.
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
    }
    /// The part drawn now.
    private var partShown: Part? {
        didSet { partsChanged() }
    }
    /// The part of the file shown before, kept with More memory for speed so a step back and Z show it at once.
    private var partBehind: Part? {
        didSet { partsChanged() }
    }
    /// More memory for speed: the part of the file stepped away from is kept (`partBehind`).
    var keepsPartBehind = false {
        didSet { if !keepsPartBehind { partBehind = nil } }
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
    /// The scale or the place shown changed, by anything, after the navigator followed: a picture compared beside it
    /// follows too.
    var onViewChange: () -> Void = {}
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
            self?.updateNavigator()
            self?.panel.placeSurveyPicture()
            self?.onViewChange()
        }
        imageView.onLayout = { [weak self] in
            self?.updateNavigator()
            self?.panel.placeSurveyPicture()
        }
        panel.navigator.onMove = { [weak self] middle in self?.imageView.move(middle: middle) }
        panel.navigator.onPress = { [weak self] in
            guard let self, let window = self.imageView.window else { return }
            window.makeFirstResponder(self.imageView.keyboardView)
        }
        // The part kept of the file before is given back when macOS is short of memory, as the pictures are.
        MemoryPressure.shared.subscribe(self) { [weak self] _ in self?.partBehind = nil }
    }

    isolated deinit {
        if let path { loader.stopListening(path, token) }
        loader.holdParts(0, for: ObjectIdentifier(self))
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

    var header: PictureHeader? { versions.header }

    /// The picture shown read again, its zoom kept, and the version it showed (the RAW rendered for a part of
    /// Survey's at 100%, the embedded JPEG J chose): what its sidecars say changed (its stars, its turn).
    func readAgain() {
        guard let path else { return }
        show(path, modified: nil, rawFiles: rawFiles, fit: imageView.fit, scale: imageView.scale, again: true)
    }

    /// Shows the picture at `path` (nil: none), at `fit` and `scale` once it comes, or keeping the zoom of the one
    /// shown and the version chosen when `again`, the same file changed on disk.
    func show(
        _ path: String?, modified: Date?, rawFiles: RawFilesShow, fit: ViewerImageView.Fit, scale: CGFloat,
        middle: CGPoint? = nil, again: Bool = false
    ) {
        if let old = self.path { loader.stopListening(old, token) }
        token = nil
        shows += 1
        let number = shows
        readModified = nil
        detailWork.cancel()
        detailAsked = nil
        // The part of the file left, for a step back; another file's part gives way to it.
        if !again, let shown = partShown, path.map({ !samePath($0, shown.path) }) ?? true {
            partBehind = keepsPartBehind ? shown : nil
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
        if !again { prefersEmbedded = rawFiles == .embeddedOnly }
        if again, let path { loader.forget(path) }
        self.path = path
        versions = PictureVersions()
        if again {
            opening = nil
        } else {
            opening = (fit, scale, middle)
            drawn = nil
            imageView.show(nil, pixelSize: .zero, kept: fit, scale: scale)
            panel.hideNavigator()
        }
        panel.histogram.histogram = nil
        guard let path else { return }
        // What is kept already is heard of at once, before the loader gives back the token: shown and given up in
        // that moment (a picture ImageIO can't read is Quick Look's), the slot stops listening, and hears no more.
        let token = loader.load(path, wants: currentWants, modified: modified, ahead: false) { [weak self] made in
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
        loader.stopListening(old, token)
        loader.move(old, to: new)
        token = nil
        shows += 1
        let number = shows
        path = new
        detailWork.cancel()
        detailAsked = nil
        partShown = partShown.map {
            Part(path: new, rect: $0.rect, resolution: $0.resolution, picture: $0.picture, image: $0.image)
        }
        let token = loader.load(new, wants: currentWants, ahead: false) { [weak self] made in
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

    /// What is asked of the loader now: the RAW rendered unless only its embedded JPEG is wanted.
    private var currentWants: PictureWants {
        let (size, hdr) = room()
        return PictureWants(
            embedded: rawFiles.showsEmbedded || prefersEmbedded || isUnsupported, rendered: !prefersEmbedded,
            room: size, hdr: hdr)
    }

    /// What `rawFiles` asks of the files ahead, the files on either side, for the screen the viewer is on.
    func wantsAhead(_ rawFiles: RawFilesShow) -> PictureWants {
        let (size, hdr) = room()
        return PictureWants(
            embedded: rawFiles.showsEmbedded, rendered: rawFiles.rendersRaw, room: size, hdr: hdr)
    }

    /// Nothing shown.
    func clear() {
        show(nil, modified: nil, rawFiles: rawFiles, fit: .opening, scale: 1)
    }

    private func arrived(_ made: PictureVersions) {
        // Never less than was had: a file read again from its start, once let go from the budget, keeps what was
        // drawn of it meanwhile.
        versions = made.adding(versions)
        if madeAgainIfChanged() { return }
        // RAW Only, and the RAW couldn't be rendered: its embedded JPEG, not read until now, shows in its place.
        if isUnsupported, !versions.embeddedTried, let path {
            loader.load(path, wants: currentWants, ahead: false)
        }
        redraw()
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
        guard let header = versions.header else { return nil }
        guard header.isRaw else { return versions.rendered }
        if prefersEmbedded || isUnsupported { return versions.embedded ?? versions.rendered }
        return versions.rendered ?? (rawFiles == .rawOnly && !versions.renderTried ? nil : versions.embedded)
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
        // The part at its own pixels is the RAW rendered's: one drawn over the embedded JPEG would hide it.
        imageView.setDetail(nil, rect: .zero)
        partShown = nil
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
            panel.placeSurveyPicture()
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
        if let kept = partBehind, let path, samePath(kept.path, path), kept.image === picture.image {
            imageView.setDetail(kept.picture, rect: kept.rect)
            partShown = kept
        }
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

    /// A RAW shown from its embedded JPEG alone (Survey's, before it is zoomed) has the RAW itself rendered, for the
    /// part shown at 100%; any other picture is as it is.
    func rendersRaw() {
        guard prefersEmbedded, let header = versions.header, header.isRaw, header.readsInImageIO, let path else {
            return
        }
        prefersEmbedded = false
        loader.load(path, wants: currentWants, ahead: false)
        redraw()
        onChange()
    }

    /// J: the embedded JPEG, or the RAW rendered, made now if it wasn't.
    func switchRaw() {
        guard switchesRaw, let path else { return }
        prefersEmbedded = badge == .raw
        if !prefersEmbedded {
            loader.load(path, wants: currentWants, ahead: false)
        } else if versions.embedded == nil {
            loader.load(path, wants: currentWants, ahead: false)
        }
        redraw()
        onChange()
    }

    // MARK: Zoomed past the picture made

    /// The most pixels a picture other than a RAW has to be made whole at its own pixels once zoomed past the size
    /// it was made at, which a pan then needs nothing more for; a larger one has the part shown made, as a RAW has.
    /// 50 megapixels, 200 MB, a camera's picture; a panorama of 150 megapixels made whole took 600 MB, and as much
    /// again while it was decoded.
    static let wholePartPixels: CGFloat = 50_000_000

    /// The zoom and the place rested: the part shown is made at its own pixels if the picture drawn has fewer than
    /// the screen shows of it. A RAW's part is rendered from its data; any other picture is decoded whole once, up
    /// to `wholePartPixels`. A RAW's part, and a larger picture's, is the part shown and a quarter more on each side,
    /// made at the share of its pixels the screen shows (`partResolution`), so it takes what the screen does, not
    /// what the picture does.
    private func settled() {
        guard let path, let header = versions.header, let drawn, imageView.window != nil else { return }
        if header.isRaw, drawn.image !== versions.rendered?.image { return }
        // An animation plays in the picture's layer, which a still part drawn over it would stop.
        guard header.frames == 1 else { return }
        let backing = imageView.window?.backingScaleFactor ?? 2
        let needed = imageView.scale * backing * header.pixelSize.width
        guard Self.partAdds(drawnWidth: drawn.image.width, pixelWidth: header.pixelSize.width, needed: needed) else {
            return
        }
        let visible = imageView.visiblePixelRect
        guard !visible.isEmpty else { return }
        let whole = CGRect(origin: .zero, size: header.pixelSize)
        let byPart = header.isRaw || header.pixelSize.width * header.pixelSize.height > Self.wholePartPixels
        let resolution = byPart ? Self.partResolution(shown: imageView.scale * backing) : 1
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
        let wanted =
            byPart ? visible.insetBy(dx: -visible.width / 4, dy: -visible.height / 4).intersection(whole) : whole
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
            self.imageView.setDetail(part, rect: wanted.integral)
            self.partShown = Part(
                path: path, rect: wanted.integral, resolution: resolution, picture: part, image: drawn.image)
            self.updatePeaking()
        }
    }

    /// The share of its pixels a part is made at when the screen shows `shown` of them: all of them from 100% on,
    /// and below, `shown` rounded up to a step of a half of a power of two (1, 0.71, 0.5, 0.35…), so a little more
    /// zoom needs nothing new and a part never has more than twice the pixels the screen shows.
    nonisolated static func partResolution(shown: CGFloat) -> CGFloat {
        guard shown < 1 else { return 1 }
        let halfSteps = (2 * log2(max(shown, 0.001))).rounded(.up)
        return min(1, pow(2, halfSteps / 2))
    }

    /// The parts kept are counted in the pictures' memory, which gives way to them.
    private func partsChanged() {
        var bytes = partShown?.picture.bytes ?? 0
        if let behind = partBehind, behind.picture.image !== partShown?.picture.image { bytes += behind.picture.bytes }
        loader.holdParts(bytes, for: ObjectIdentifier(self))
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

    private func showAnalysis() {
        panel.histogram.histogram = analysis?.histogram
        imageView.marks = tools.exposureWarnings ? analysis?.marks : nil
    }

    private func showInfo() {
        guard tools.info else { return }
        panel.info.show(
            name: label.name, rating: versions.header?.rating, facts: versions.header?.facts ?? PictureFacts(),
            tags: label.tags, tagNames: label.tagNames)
    }
}
