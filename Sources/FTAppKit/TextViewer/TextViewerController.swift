import AppKit
import FTFileSystem
import FTFoundation
import UniformTypeIdentifiers

/// A file shown in a pane: its text with colors, read or edited, a picture, a PDF, a movie or a sound, or Quick Look's
/// preview of a file that is none of these. It is the large area of the pane's Viewer view (`ViewerFolderPane`).
@MainActor
final class TextViewerController: NSViewController, NSTextViewDelegate {
    /// The Viewer view shows what the other pane's list selects (Follow), as the pane's setting says; the window
    /// sets it.
    var follows = false {
        didSet {
            guard follows != oldValue else { return }
            refreshChrome()
            // Kept with the tab, as the rest of what the viewer shows.
            onStateChange()
        }
    }
    private(set) var path: String?
    private(set) var file: ViewerFile?
    /// How the file shown went while it was shown: moved to the Trash, or nowhere it can be found. Nil while it is
    /// there.
    private(set) var gone: GoneFile?

    enum GoneFile: Equatable, Sendable {
        /// Found in the Trash.
        case trashed
        /// Not found: deleted, moved to another disk, or renamed or moved by another app on a disk that can't tell
        /// where a file went (exFAT, FAT32). Which of these isn't known, and the viewer doesn't say.
        case missing
    }
    private(set) var isEditing = false
    /// Text that may be edited: not one in the Trash, whose items are only put back or deleted.
    var canEdit: Bool {
        guard isText, let path else { return false }
        return !Paths.isInsideTrash(path, homePath: DiskPath.home.string)
    }
    private(set) var isDirty = false
    /// The beep of Save File's key in Read with nothing to save; a test listens for it.
    var saveKeyBeep: () -> Void = { NSSound.beep() }
    /// The text as the file has it: Undo back to it leaves nothing to save.
    private var savedText: NSString = ""
    /// Markdown shows its preview while reading.
    private(set) var showsPreview = true
    /// The file's place among the folder's files: "3 of 12".
    var position: (index: Int, count: Int)? {
        didSet { refreshChrome() }
    }
    /// The Viewer view's items, kept for the list they were worked out from (`ViewerStrip`).
    var strip: ViewerStrip?
    /// The last step went to the next file, not the previous: the files ahead that way are made first.
    var lastStepForward = true
    /// `position` is the file's place among the selected files: "3 of 12 selected".
    var positionIsOfSelection = false {
        didSet { if positionIsOfSelection != oldValue { refreshChrome() } }
    }
    /// The items the filmstrip shows: a step among the same items moves its rings only.
    weak var filmstripItems: ViewerStrip?
    /// The folder's items under whatever file shows: shown or hidden for every kind of file
    /// alike, as the viewer's settings keep it.
    let filmstrip = FilmstripView()
    /// The filmstrip has items to show: the folder has some.
    var filmstripApplies: Bool { (filmstripItems?.count ?? 0) > 0 }
    var settings: TextViewerSettings {
        didSet {
            guard settings != oldValue else { return }
            pictures.settings = settings
            updateFilmstripShown()
            applyLook()
        }
    }
    /// After a tag key, the next file shows (Settings keeps it; the ⋯ menu sets it).
    var showsNextAfterTagKey = false {
        didSet { if showsNextAfterTagKey != oldValue { refreshChrome() } }
    }
    var onShowsNextAfterTagKeyChange: (Bool) -> Void = { _ in }
    /// What is drawn behind pictures: the Viewer view's own.
    var pictureBackground = PictureBackground.window {
        didSet { if pictureBackground != oldValue { applyLook() } }
    }
    /// The bars took the dark look, or the theme's again: the pane's status bar under them follows.
    var onChromeLookChange: (Bool) -> Void = { _ in }
    /// The look the bars were last given: dark, the theme's, or none yet.
    private var chromeDark: Bool?
    /// In full screen, the bar and the filmstrip hidden until the pointer nears them (`updateFullScreenBars`).
    private(set) var barsHidden = false
    /// Whether a window is in full screen; a test says so of a window it never shows.
    var isInFullScreen: (NSWindow) -> Bool = { $0.styleMask.contains(.fullScreen) }

    /// Esc in Read, Close Viewer: the pane shows its folder again.
    var onClose: () -> Void = {}
    var onPrevious: () -> Void = {}
    var onNext: () -> Void = {}
    /// First Item (false) or Last Item (true).
    var onStepToEnd: (_ last: Bool) -> Void = { _ in }
    /// Follow turned on or off, with two panes.
    var onFollowChange: (Bool) -> Void = { _ in }
    /// Whether Follow applies now: two panes.
    var canFollow: () -> Bool = { false }
    /// Whether the viewer's pane is alone in the window, where a picture in full screen has the screen to itself.
    var hasScreenToItself: () -> Bool = { true }
    /// What the bar was last told of it.
    private var shownCanFollow = false

    /// The panes changed (one or two): the bar shows Follow or not, and a picture in full screen has the screen to
    /// itself or not.
    func refreshFollow() {
        guard isViewLoaded else { return }
        updateFullScreenBars()
        guard canFollow() != shownCanFollow else { return }
        refreshChrome()
    }
    /// What the menus show changed: the file, Read or Edit, unsaved edits, the mode.
    var onStateChange: () -> Void = {}
    var onSettingsChange: (TextViewerSettings) -> Void = { _ in }
    /// Read or Edit chosen by hand: the pane's from then on.
    var onEditingChosen: (Bool) -> Void = { _ in }
    /// What a file opens to, Edit or Read, where nothing else says: its pane's.
    var opensForEditing: Bool
    /// Read or Edit for one file the next time it shows, as a saved tab had it (a pane brought back in the Viewer
    /// view), apart from `opensForEditing`, the pane's own, for the files after it.
    var editingWhenShown: (path: String, editing: Bool)?
    var onOpenInEditor: (String) -> Void = { _ in }
    var onFocusChange: () -> Void = {}
    /// The line, column, language and format, for the pane's bottom bar.
    var onStatusChange: (String) -> Void = { _ in }
    /// Tab in Read: on to the next pane, as Tab in a list.
    var onTab: () -> Void = {}
    /// The file shown was moved or renamed, by this app or another: the path it was shown by, and the one it has now.
    var onMoved: (_ from: String, _ to: String) -> Void = { _, _ in }
    /// The file shown went: to the Trash, deleted, or moved to another disk.
    var onGone: () -> Void = {}
    /// A link clicked in Markdown's Preview to a file or a folder, a web page or an email address: the window's to
    /// open. One to a heading of the file shown is the viewer's own.
    var onLink: (MarkdownLink) -> Void = { _ in }
    /// The command of the app's own keys a key press is, if any: the page keys move the text; Save, Next Item and
    /// Previous Item are the viewer's.
    var commandForKey: (NSEvent) -> ShortcutCommandID? = { _ in nil }
    /// A command's key as Settings → Shortcuts has it, written as the menus write it ("⌘S"), for the ⋯ menu.
    var keyLabel: (ShortcutCommandID) -> String? = { ShortcutDisplay.defaults.label($0) }
    /// Compare asked for (C): the window finds the select and the candidate among the selection, and begins it
    /// (`beginCompare`). Compare ended (C, Esc): the window shows the selection's lead, the candidate, alone.
    var onCompare: (_ begins: Bool) -> Void = { _ in }
    /// Several items shown together, its page and lead, while they show (`showSeveral`).
    var several: SeveralState?
    /// Nothing selected shows, or a folder with no file (`showNothingSelected`), and which of the two.
    var showsNothing = false
    var nothingSaysNoSelection = false
    /// The lead among several shown moved to this item (the arrows, a click on its place, "and N more…"): the window
    /// has it lead the selection.
    var onSeveralLead: (String) -> Void = { _ in }
    /// ⌫ or a place's ✕ with several shown: the window takes the item out of the selection.
    var onSeveralTakeOut: (String) -> Void = { _ in }
    /// ⇧→ (`forward`) and ⇧←: the window's selection runs to the next or previous file; false at an end.
    var onExtendSelection: (_ forward: Bool) -> Bool = { _ in false }
    /// Whether the selection can run to another file (⇧→ and ⇧←): the Viewer view shows a file with another beside it.
    var canExtendSelection: () -> Bool = { false }
    /// The filmstrip's empty part right-clicked: the window's menu for the folder shown.
    var onFilmstripBackgroundMenu: () -> NSMenu? = { nil }
    /// The filmstrip's places on screen, as they come into view: the window asks for their tags.
    var onFilmstripShown: (Range<Int>) -> Void = { _ in }
    /// An item of the filmstrip dragged, by its place, from the event: the window drags it, or the selection it was in
    /// before the press.
    var onFilmstripDrag: (Int, NSEvent, Bool) -> Bool = { _, _, _ in false }
    /// The candidate Compare begins with once the select, the file shown, is read as a picture: Compare may begin
    /// before the file it opened on was read.
    var compareWhenShown: String?
    /// Compare began on `compareWhenShown` once the select was read: the window shows the strip as it now is.
    var onCompareBegun: () -> Void = {}
    /// Whether there is another picture to compare the one shown with.
    var canCompare: () -> Bool = { false }
    /// Whether Make Select has a picture after the candidate to step to; S beeps and its items are dimmed where not.
    var canMakeSelect: () -> Bool = { true }
    /// Whether two pictures or more are selected, which Compare begins with from whatever shows.
    var selectsTwoPictures: () -> Bool = { false }
    /// Make Select or Swap asked for in Compare: the window finds the pictures, and shows them
    /// (`showComparing(select:candidate:)`).
    var onCompareMove: (CompareMove) -> Void = { _ in }
    /// The captions of several items shown together: those of the pane's Previews view.
    var placeCaptions: () -> (captions: PreviewCaption, place: PreviewCaptionPlace) = { (.name, .under) }
    /// A file's size as the pane's list has it, for the Details captions of several shown where an item has no
    /// exposure.
    var listedSize: (String) -> Int64? = { _ in nil }
    /// A file clicked in the filmstrip, by its place in it, and how.
    var onFilmstripChoice: (Int, FilmstripClick) -> Void = { _, _ in }
    /// A file right-clicked in the filmstrip, by its place in it: the window's menu for it.
    var onFilmstripMenu: (Int) -> NSMenu? = { _ in nil }
    /// An item double-clicked in the filmstrip, by its place in it.
    var onFilmstripOpen: (Int) -> Void = { _ in }
    /// The menu of a right-click on the file shown, for `path` (the select or Compare's candidate): the window's items
    /// for the file after `own`, the items of the view clicked (the text's, a PDF's).
    var fileMenu: (_ path: String, _ own: NSMenu?) -> NSMenu? = { $1 }
    /// The colors and the names of a file's tags, as its folder's listing has them.
    var tagsOf: (String) -> (colors: [FinderTagColor], names: [String]) = { _ in ([], []) }
    /// A file's size, as its folder's listing has it: Compare's candidate's, for the bottom bar.
    var sizeOf: (String) -> Int64? = { _ in nil }
    /// Nil until the first is told: even an empty one hides the folder's path.
    /// What the pane's status bar says of the file shown, as told last.
    private(set) var lastStatus: String?

    private var language = TextLanguage.plainText
    private var format = TextFormat()
    private var indentation: Indentation?
    private var knownModified: Date?
    private var loadNumber = 0
    /// How the file is read: `ViewerFile.read`, or a test's, which changes the disk around a read.
    var readFile: @Sendable (String) async -> ViewerFile = { await ViewerFile.read($0) }
    /// Counts what `changedOnDisk` asked of the disk: only the last answer is taken.
    private var diskChecks = 0
    private var stopWatching: (@Sendable () -> Void)?
    private var themeObservation: AppearanceModel.Observation?

    private let header = ViewerHeaderView()
    /// The tags the bar shows after the file's name, as they read.
    var tagsShown: String { header.tagsShown }
    private let body = ViewerBodyView()
    /// The bar that says the file changed on disk or went while edited, made the first time it is needed.
    private var conflictBarIfMade: ViewerConflictBar?
    let scrollView = NSScrollView()
    let textView: ViewerTextView
    private var ruler: LineNumberRuler!
    private var coloring: SyntaxColoring!
    private let previewScroll = NSScrollView()
    /// TextKit 1, as a Markdown table is drawn with `NSTextTable`, which TextKit 2 doesn't lay out. It takes the keys
    /// of the text in Read: Return is Edit, and the page keys move it.
    let previewView = ViewerTextView(usingTextLayoutManager: false)
    /// Finds in Markdown's Preview, which the system's find bar would leave for the source.
    private(set) lazy var previewFind = TextViewFind { [weak self] in self?.previewView }
    /// The pictures the Markdown names, read from the disk as the Preview finds them: the text shows first, and the
    /// Preview is drawn again with them.
    private var previewImages = MarkdownImages()
    /// The file was read again after it changed on disk: its pictures are read again too, and the ones read before
    /// stay in the Preview until then, so it keeps its place.
    private var previewImagesAreStale = false
    /// Where the source and the Preview were after the last switch between them, and the text's changes then: one
    /// switched back to, with nothing scrolled or changed since, is where it was.
    private var switchPlace: (source: CGFloat, preview: CGFloat, changes: Int)?
    /// The text's changes, typed or read again.
    private var changes = 0
    /// The file whose pictures are being read (its `loadNumber`), so one read goes at a time.
    private var readingImagesFor: Int?
    /// The heading a link went to, and where the Preview was once there: pictures read after it move it down, and it
    /// is gone to again while nothing has scrolled since.
    private var headingShown: (name: String?, place: CGFloat)?
    /// The heading to show once the file being read shows its Preview: a link to another file named one.
    private var pendingHeading: String?
    /// What the Markdown Preview shows.
    var previewText: NSAttributedString { previewView.attributedString() }
    let quickLook = QuickLookHost()
    private let message = ViewerMessageView()
    /// A file whose content the viewer doesn't show: its card (`ViewerContent`), made the first time one shows.
    private(set) var cardIfMade: ViewerCardView?
    /// The card's button: what it names is run on the file, by the window (`MainWindowController.runCardAction`).
    var onCardAction: (ViewerCard, String) -> Void = { _, _ in }
    /// Why the card's button can't run now (an operation running for Extract); nil when it can.
    var cardUnavailable: (ViewerCard) -> String? = { _ in nil }
    /// A picture, a PDF, a movie and a sound are shown by the viewer itself; other files that aren't text by Quick
    /// Look's view. A picture with its tools, its filmstrip and Compare.
    let pictures = ViewerPictures()
    /// The picture shown, the select in Compare.
    var imageView: ViewerImageView { pictures.main.imageView }
    /// A PDF's view and a movie's or a sound's, made the first time one shows: most files never need them.
    private(set) var pdfViewIfMade: ViewerPDFView?
    private(set) var mediaViewIfMade: ViewerMediaView?
    /// The find bar over a PDF, a document or the Preview, made the first time it opens; the text's own find bar finds
    /// in the text.
    private(set) var findBarIfMade: ViewerFindBar?
    /// What the body shows now.
    private var shownBody = Body.message
    /// The zoom chosen last for each kind of file, which the next one of the kind opens at: a step through a folder of
    /// PDFs or photos keeps it. A viewer opened anew starts without.
    private var keptZoom: [ZoomKind: KeptZoom] = [:]
    private enum ZoomKind { case pdf, picture, document }
    /// Where the middle of what showed was in the last picture left zoomed in, a share of its width and height upright:
    /// the next picture opened at its zoom opens on the same part, to compare two shots of one scene.
    private var keptMiddle: CGPoint?
    /// Quick Look's document is at its page's width, as it opens, and stays so as the pane is resized.
    private var documentFitsWidth = true
    /// The keyboard was given to Quick Look's preview of a file it hasn't loaded yet. Quick Look then takes away the
    /// view that had it, the last file's, and the window is left with the keyboard: it goes on into the preview once
    /// it has loaded, unless something else took it meanwhile.
    private var keyboardAwaitsQuickLook = false

    /// `opensForEditing`: its pane's Read or Edit.
    init(settings: TextViewerSettings, opensForEditing: Bool) {
        self.settings = settings
        self.opensForEditing = opensForEditing
        let storage = NSTextStorage()
        let manager = NSLayoutManager()
        manager.allowsNonContiguousLayout = true
        storage.addLayoutManager(manager)
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        manager.addTextContainer(container)
        textView = ViewerTextView(frame: .zero, textContainer: container)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    isolated deinit {
        stopWatching?()
    }

    // MARK: Parts made when first needed

    /// The parts few files need are made the first time one does, hidden, wired and in their place, as if made with
    /// the viewer: a viewer made for pictures holds no PDF view, movie player, card, find bar or conflict bar.
    /// Whatever only looks at them or hides them goes through their `…IfMade`, so as not to make them.
    var pdfView: ViewerPDFView {
        if let made = pdfViewIfMade { return made }
        let made = ViewerPDFView()
        made.setAccessibilityIdentifier("textViewer.pdf")
        made.onChange = { [weak self] in self?.zoomChanged() }
        made.onFindChange = { [weak self] in self?.findChanged() }
        made.onMenu = { [weak self] own in self?.fileContextMenu(adding: own) ?? own }
        pdfViewIfMade = made
        placeInBody(made)
        return made
    }

    var mediaView: ViewerMediaView {
        if let made = mediaViewIfMade { return made }
        let made = ViewerMediaView()
        mediaViewIfMade = made
        placeInBody(made)
        return made
    }

    var card: ViewerCardView {
        if let made = cardIfMade { return made }
        let made = ViewerCardView()
        made.onAction = { [weak self] in self?.pressedCardButton() }
        made.background = pictureBackground
        cardIfMade = made
        placeInBody(made)
        return made
    }

    var findBar: ViewerFindBar {
        if let made = findBarIfMade { return made }
        let made = ViewerFindBar()
        made.isHidden = true
        made.onChange = { [weak self] text in self?.finder?.find(text) }
        made.onStep = { [weak self] forward in self?.finder?.stepMatch(forward: forward) }
        made.onClose = { [weak self] in self?.closeFind() }
        // The bars' look, dark over a dark background behind pictures.
        made.appearance = chromeDark == true ? NSAppearance(named: .darkAqua) : nil
        findBarIfMade = made
        view.addSubview(made, positioned: .below, relativeTo: body)
        view.needsLayout = true
        return made
    }

    private var conflictBar: ViewerConflictBar {
        if let made = conflictBarIfMade { return made }
        let made = ViewerConflictBar()
        made.isHidden = true
        made.onKeepMine = { [weak self] in self?.keepMine() }
        made.onUseDisk = { [weak self] in self?.useFileOnDisk() }
        conflictBarIfMade = made
        view.addSubview(made, positioned: .below, relativeTo: body)
        view.needsLayout = true
        return made
    }

    /// `part`, made now, in the body with the others, hidden until `showBody` shows it.
    private func placeInBody(_ part: NSView) {
        part.isHidden = true
        part.frame = body.bounds
        body.addSubview(part)
    }

    /// Whether the find bar shows: none made is none shown.
    private var findBarShows: Bool { findBarIfMade?.isHidden == false }

    override func loadView() {
        let root = ViewerRootView()
        root.setAccessibilityIdentifier("textViewer")
        root.onLayout = { [weak self] in self?.layoutViews() }
        view = root

        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.smartInsertDeleteEnabled = false
        textView.textContainerInset = NSSize(width: 6, height: 8)
        textView.isVerticallyResizable = true
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.autoresizingMask = [.width]
        textView.delegate = self
        textView.setAccessibilityIdentifier("textViewer.text")
        textView.onCancel = { [weak self] in self?.cancel() ?? false }
        textView.onTab = { [weak self] in self?.onTab() }
        // Return and Esc switch for this file only; the Read and Edit switch is what a next file opens in.
        textView.onEdit = { [weak self] in self?.setEditing(true) }
        textView.commandForKey = { [weak self] event in self?.commandForKey(event) }
        textView.onFocusChange = { [weak self] in self?.onFocusChange() }
        textView.onMenu = { [weak self] own in self?.fileContextMenu(adding: own) ?? own }

        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.borderType = .noBorder
        // The pane's own room: no inset for a title bar the viewer isn't under.
        scrollView.automaticallyAdjustsContentInsets = false
        previewScroll.automaticallyAdjustsContentInsets = false
        ruler = LineNumberRuler(textView: textView)
        scrollView.verticalRulerView = ruler
        scrollView.hasVerticalRuler = true
        coloring = SyntaxColoring(textView: textView, language: .plainText, theme: currentTheme)
        coloring.onLinesChanged = { [weak self] in
            self?.ruler.linesChanged()
            self?.refreshFooter()
        }
        ruler.coloring = coloring

        previewView.isEditable = false
        previewView.isSelectable = true
        previewView.setAccessibilityIdentifier("textViewer.previewText")
        previewView.onCancel = { [weak self] in self?.cancel() ?? false }
        previewView.onTab = { [weak self] in self?.onTab() }
        previewView.onEdit = { [weak self] in self?.setEditing(true) }
        previewView.commandForKey = { [weak self] event in self?.commandForKey(event) }
        previewView.onFocusChange = { [weak self] in self?.onFocusChange() }
        previewView.onLink = { [weak self] link in self?.follow(link: link) }
        previewView.onMenu = { [weak self] own in self?.fileContextMenu(adding: own) ?? own }
        previewView.textContainerInset = NSSize(width: 24, height: 18)
        previewView.isVerticallyResizable = true
        previewView.minSize = .zero
        previewView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        previewView.autoresizingMask = [.width]
        previewView.textContainer?.widthTracksTextView = true
        previewScroll.documentView = previewView
        previewScroll.hasVerticalScroller = true
        previewScroll.autohidesScrollers = true

        body.wantsLayer = true
        // The line numbers draw past the text's last line otherwise, over the pane's bottom bar.
        body.clipsToBounds = true
        body.addSubview(scrollView)
        body.addSubview(previewScroll)
        body.addSubview(message)
        body.addSubview(pictures.stage)
        body.addSubview(quickLook)
        quickLook.isHidden = true
        // Inside Select Area's area, Copy Area leads the menu, as the text's items lead it over text.
        body.onMenu = { [weak self] event in
            self?.fileContextMenu(
                adding: self?.pictures.areaMenu(atWindowPoint: event.locationInWindow), at: event.locationInWindow)
        }
        quickLook.pageFind.onFindChange = { [weak self] in self?.findChanged() }
        quickLook.textFind.onFindChange = { [weak self] in self?.findChanged() }
        previewFind.onFindChange = { [weak self] in self?.findChanged() }
        quickLook.onLoad = { [weak self] in self?.quickLookLoaded() }
        quickLook.onPageChange = { [weak self] in self?.refreshFooter() }
        pictures.stage.isHidden = true
        imageView.onChange = { [weak self] in self?.zoomChanged() }
        // Compare's candidate and the picture the zoom acts on among several shown, whose zoom the bars say then.
        pictures.onZoomChange = { [weak self] in self?.toldPictureZoomed() }
        pictures.onChange = { [weak self] in self?.picturesChanged() }
        pictures.onPlaceClick = { [weak self] path in self?.onSeveralLead(path) }
        pictures.onMoreClick = { [weak self] in
            guard let self, let several = self.several else { return }
            self.onSeveralLead(several.nextPage)
        }
        pictures.room = { [weak self] in self?.pictureRoom ?? (CGSize(width: 3840, height: 2160), false) }
        filmstrip.onChoose = { [weak self] index, click in self?.onFilmstripChoice(index, click) }
        filmstrip.onMenu = { [weak self] index in self?.onFilmstripMenu(index) }
        filmstrip.onBackgroundMenu = { [weak self] in self?.onFilmstripBackgroundMenu() }
        filmstrip.onOpen = { [weak self] index in self?.onFilmstripOpen(index) }
        filmstrip.onBeginDrag = { [weak self] index, event, selected in
            self?.onFilmstripDrag(index, event, selected) ?? false
        }
        filmstrip.onShown = { [weak self] range in self?.onFilmstripShown(range) }
        filmstrip.isHidden = true
        pictures.settings = settings
        root.addSubview(header)
        root.addSubview(body)
        root.addSubview(filmstrip)

        header.onAction = { [weak self] action in self?.perform(action) }
        root.onKey = { [weak self] event in self?.handleKey(event) ?? false }
        root.onCancel = { [weak self] in self?.cancel() ?? false }
        root.onTab = { [weak self] in self?.onTab() }
        root.onFocusChange = { [weak self] in self?.onFocusChange() }
        message.onOpenInEditor = { [weak self] in
            if let path = self?.path { self?.onOpenInEditor(path) }
        }
        root.onMouseMoved = { [weak self] point in
            guard let self else { return }
            self.updateFullScreenBars(pointer: point)
            self.pictures.pointerMoved()
        }
        root.onMouseExited = { [weak self] in self?.pictures.pointerMoved() }
        for name in [NSWindow.didEnterFullScreenNotification, NSWindow.didExitFullScreenNotification] {
            NotificationCenter.default.addObserver(
                self, selector: #selector(fullScreenChanged(_:)), name: name, object: nil)
        }
        themeObservation = AppearanceModel.shared.observe { [weak self] _ in self?.applyLook() }
        applyLook()
        showMessage(.noFiles)
    }

    /// Whether `point`, in the window's coordinates, is over the card shown (not the bar or the strip).
    func cardContains(windowPoint point: NSPoint) -> Bool {
        cardIfMade.map { !$0.isHidden && $0.bounds.contains($0.convert(point, from: nil)) } ?? false
    }

    /// A drag of files over the folder whose card shows, and what a drop would do: the card marks it; nil for none.
    func showCardDrop(_ state: DropTargetState?) { cardIfMade?.dropState = shownCard == .folder ? state : nil }

    /// The title of the message shown in place of a file ("No Files Here"); nil while a file shows, or while the
    /// message gives way to the pane's.
    var messageTitle: String? {
        shownBody == .message && !messageGivenWay && !awaitsRead ? message.shownTitle : nil
    }

    /// The pane says something in place of the items (a filter nothing matches, an empty folder): the viewer's
    /// message gives way to it, rather than being drawn under it.
    var messageGivenWay = false {
        didSet {
            guard messageGivenWay != oldValue else { return }
            message.isHidden = shownBody != .message || messageGivenWay || awaitsRead
        }
    }

    // MARK: Showing a file

    var fileName: String? { path.map(NodePath.basename) }

    /// What is read, saved and watched: the file shown, or the original of a symbolic link or an alias shown.
    private var filePath: String? { file?.path ?? path }
    var isText: Bool {
        if case .text = file?.content { return true }
        return false
    }
    /// Whether the file's text has the keyboard, as its source or as Markdown's Preview.
    var textHasKeyboard: Bool {
        guard let responder = view.window?.firstResponder else { return false }
        return responder === textView || responder === previewView
    }
    /// Whether the keyboard is anywhere in the viewer: its text, its preview, its find bar, or the viewer itself.
    var hasKeyboard: Bool {
        guard let responder = view.window?.firstResponder as? NSView else { return false }
        return responder.isDescendant(of: view)
    }
    /// Whether the keyboard is in the viewer but not in its text, its preview or its find bar.
    private var keyboardOutsideText: Bool {
        guard let responder = view.window?.firstResponder as? NSView else { return false }
        return responder === view || keyboardInPages || responder.isDescendant(of: pictures.stage)
            || responder.isDescendant(of: message)
    }

    /// Whether the keyboard is in a PDF, a picture, a movie or Quick Look's preview, which take the page keys, ← and →
    /// from the viewer.
    var keyboardInPages: Bool {
        guard let responder = view.window?.firstResponder as? NSView else { return false }
        let parts: [NSView?] = [pdfViewIfMade, quickLook, pictures.stage, mediaViewIfMade]
        return parts.contains { $0.map(responder.isDescendant(of:)) == true }
    }

    /// Whether Copy copies what is selected in the file shown rather than the file: the keyboard in text being read or
    /// a PDF with some of it selected, in a picture with an area drawn on it (Select Area) or some of its text
    /// selected (Live Text), or in Quick Look's
    /// preview, which copies what its document has selected. Over a picture with none of its text selected, a movie or
    /// a sound, and text or a PDF with nothing selected, Copy copies the file, as Cut does; Copy Image copies a
    /// picture's pixels.
    var copiesWhatIsSelected: Bool {
        guard let responder = view.window?.firstResponder as? NSView else { return false }
        if keyboardInReadText, let text = responder as? NSTextView { return text.selectedRange().length > 0 }
        if responder.isDescendant(of: pictures.stage), pictures.hasAreaSelected || pictures.hasTextSelected {
            return true
        }
        if let pdfView = pdfViewIfMade, responder.isDescendant(of: pdfView) {
            return pdfView.currentSelection?.string?.isEmpty == false
        }
        return responder.isDescendant(of: quickLook)
    }

    /// What the large area shows, for Select All (`ViewerSelectAll`), `selected` items being selected: one alone, what
    /// it is; two or more together, Compare's two among them; or none.
    func selectAllShown(selected: Int) -> ViewerSelectAll.Shown {
        guard selected > 0 else { return .none }
        if selected > 1 || pictures.showsSeveral || pictures.isComparing { return .several }
        switch shownBody {
        case .text: return .one(Self.hasText(textView) ? .text : .other)
        case .preview: return .one(Self.hasText(previewView) ? .text : .other)
        case .pdf: return .one(pdfViewIfMade?.document != nil ? .text : .other)
        case .quickLook: return .one(quickLookHasText ? .text : .other)
        case .image: return .one(.picture(pictures.selectAllPicture))
        case .media, .message, .card: return .one(.other)
        }
    }

    /// Whether `text` has any: an empty file has nothing to select.
    private static func hasText(_ text: NSTextView) -> Bool { (text.textStorage?.length ?? 0) > 0 }

    /// Whether Quick Look shows the file as a document whose text can be selected, which Select All reaches: a page (a
    /// Word document, a spreadsheet, HTML), loaded; not pictures (Keynote, Pages and Numbers documents, slides), a font,
    /// nor RTF and OpenDocument text, which it shows as text that can't be selected (Find finds in it all the same).
    private var quickLookHasText: Bool {
        guard !showsPictures else { return false }
        if quickLook.webView != nil { return true }
        return quickLook.textView.map { $0.isSelectable && Self.hasText($0) } ?? false
    }

    /// Select All inside the file shown, as `target` says; `.items` is the window's to select. The keyboard goes to
    /// what shows first, where it isn't there already, so Copy then copies what was selected. False where nothing was
    /// selected, for the key to beep.
    func selectAllInShown(_ target: ViewerSelectAll) -> Bool {
        switch target {
        case .items, .nothing:
            return false
        case .text:
            giveKeyboardToShown()
            return performEdit(.editSelectAll) && selectsSomeText
        case .pictureText:
            giveKeyboardToShown()
            return pictures.selectAllPictureText()
        case .pictureArea(let choosesTool):
            if choosesTool { choosePointerTool(.selectArea) }
            giveKeyboardToShown()
            return pictures.selectWholePicture()
        }
    }

    /// Whether Select All of the file's own selected some of it: a PDF with no text in it (a scan) selects none, as
    /// text with none does. Quick Look's text is asked as the viewer's is; its page selects in a process of its own,
    /// which can't be asked at once, and has text (`quickLookHasText`).
    private var selectsSomeText: Bool {
        switch shownBody {
        case .text: textView.selectedRange().length > 0
        case .preview: previewView.selectedRange().length > 0
        case .pdf: pdfViewIfMade?.currentSelection?.string?.isEmpty == false
        case .quickLook: quickLook.webView != nil || (quickLook.textView?.selectedRange().length ?? 0) > 0
        case .image, .media, .message, .card: false
        }
    }

    /// The view the file shown is in: its text, its Preview, the PDF, the view of Quick Look's document that takes the
    /// keyboard (inside its preview, where the keyboard on the preview itself would reach no text), or the pictures;
    /// nil for anything else.
    private var shownBodyView: NSView? {
        switch shownBody {
        case .text: textView
        case .preview: previewView
        case .pdf: pdfViewIfMade
        case .quickLook: quickLook.keyboardView
        case .image: pictures.stage
        case .media, .message, .card: nil
        }
    }

    /// The keyboard to the file shown, where it isn't in it already: in Live Text's selection, Quick Look's document or
    /// the PDF it stays where it is.
    private func giveKeyboardToShown() {
        guard let window = view.window else { return }
        if let body = shownBodyView, let responder = window.firstResponder as? NSView,
            responder === body || responder.isDescendant(of: body)
        {
            return
        }
        window.makeFirstResponder(keyboardView)
    }

    /// Whether the keyboard is in the text a press selected in the picture (Live Text).
    var keyboardInPictureText: Bool {
        (view.window?.firstResponder as? NSView)?.isDescendant(of: pictures.main.panel.text) == true
    }

    /// Whether the keyboard is in the text, or Markdown's Preview, being read, not edited: its own Select All and Copy
    /// act there, and the window's keys as over any view.
    var keyboardInReadText: Bool {
        guard let text = view.window?.firstResponder as? ViewerTextView, !text.isEditable else { return false }
        return text === textView || text === previewView
    }

    /// What takes the keyboard when the pane is focused: the text or its Preview while it shows, a PDF, Quick Look's
    /// preview, else the viewer itself, so Esc and Tab still reach it over a picture or a message.
    var keyboardView: NSView {
        if !scrollView.isHidden { return textView }
        if !previewScroll.isHidden { return previewView }
        if let pdfView = pdfViewIfMade, !pdfView.isHidden { return pdfView }
        if !pictures.stage.isHidden {
            // With several shown, the lead's where it is a picture, else the viewer's own: the picture shown alone
            // before is hidden behind them.
            if pictures.showsSeveral { return pictures.leadSlot?.imageView.keyboardView ?? view }
            return imageView.keyboardView
        }
        if let mediaView = mediaViewIfMade, !mediaView.isHidden { return mediaView }
        if !quickLook.isHidden, let preview = quickLook.keyboardView { return preview }
        return view
    }

    /// Quick Look shows what it made of the file: the keyboard goes on into it if the viewer had it, and the zoom
    /// commands say whether it zooms.
    ///
    /// Quick Look may say the file before has loaded after the next was asked for, on a busy Mac: the keyboard is in
    /// its view then, which the next file's load takes away. So the keyboard waits for Quick Look until it is moved
    /// into its view, or is somewhere else, not at the first load said.
    private func quickLookLoaded() {
        if !quickLook.isHidden, let window = view.window {
            let responder = window.firstResponder
            let lost = responder === window || (responder as? NSView)?.window == nil
            if responder === view || responder === quickLook.preview || (keyboardAwaitsQuickLook && lost) {
                window.makeFirstResponder(keyboardView)
                keyboardAwaitsQuickLook = false
            } else if (responder as? NSView)?.isDescendant(of: quickLook) != true {
                keyboardAwaitsQuickLook = false
            }
        } else {
            keyboardAwaitsQuickLook = false
        }
        // A document opens at its page's width, as a PDF does, or at the zoom the one before it was given.
        switch keptZoom[.document] {
        case nil, .fit:
            documentFitsWidth = true
            if let fit = quickLook.fitZoom { _ = quickLook.setZoom(fit) }
        case .scale(let scale):
            documentFitsWidth = false
            _ = quickLook.setZoom(scale)
        }
        // The find bar stays open from one document to the next, and looks again; a file it can't look in closes it.
        if findBarShows {
            if let finder {
                prepareFindBar()
                finder.find(findBar.field.stringValue)
            } else {
                closeFind()
            }
        }
        refreshChrome()
    }

    /// A page or part of one in what is shown: the source or the Preview, where in Edit the caret moves with it, a PDF,
    /// or Quick Look's preview, where a presentation steps a slide. False when nothing shown scrolls.
    @discardableResult
    func page(_ pages: CGFloat) -> Bool {
        if !scrollView.isHidden {
            textView.page(pages)
        } else if !previewScroll.isHidden {
            previewView.page(pages)
        } else if let pdfView = pdfViewIfMade, !pdfView.isHidden {
            pdfView.scroll(pages: pages)
        } else if !pictures.stage.isHidden {
            // Pictures shown together move by a drag only.
            return !pictures.showsSeveral && zoomedPicture.scroll(pages: pages)
        } else if !quickLook.isHidden {
            return quickLook.scroll(pages: pages)
        } else {
            return false
        }
        return true
    }

    // MARK: Zoom

    /// The picture the zoom commands, the bar's zoom and the arrows' glide act on, as Z does
    /// (`ViewerPictures.zoomTarget`): the select, Compare's candidate following with Sync Pictures on, or the lead
    /// among several shown, the others following; with it off, the lead, which is Compare's candidate.
    private var zoomedPicture: ViewerImageView { pictures.zoomTarget?.imageView ?? imageView }

    /// Which zoom commands would change what shows: a PDF's, a picture's, the text's size, or Quick Look's preview of a
    /// document it draws as a web page or as text; with several shown, the lead's, the others following it with Sync
    /// Pictures on (the owner, 2026-12-05). Nil for anything else, for which they are dimmed.
    var zoomSteps: Set<ViewerZoom>? {
        if pictures.showsSeveral, pictures.zoomTarget == nil { return nil }
        var steps = Set<ViewerZoom>()
        func add(_ zoom: ViewerZoom, _ allowed: Bool) { if allowed { steps.insert(zoom) } }
        switch shownBody {
        case .pdf where pdfView.document != nil:
            add(.zoomIn, pdfView.canZoomInNow)
            add(.zoomOut, pdfView.canZoomOutNow)
            add(.actualSize, !pdfView.isActualSize)
            add(.fit, !pdfView.fitsWidth)
        case .image where zoomedPicture.image != nil:
            let picture = zoomedPicture
            add(.zoomIn, picture.canZoomIn)
            add(.zoomOut, picture.canZoomOut)
            add(.actualSize, !picture.isActualSize)
            add(.fit, !picture.fits)
        case .text, .preview:
            // The text's size, the viewer's for every file, which Settings keeps.
            add(.zoomIn, settings.fontSize < TextViewerSettings.fontSizes.upperBound)
            add(.zoomOut, settings.fontSize > TextViewerSettings.fontSizes.lowerBound)
            add(.actualSize, settings.fontSize != TextViewerSettings().fontSize)
        case .quickLook:
            guard let zoom = quickLook.zoom, let fit = quickLook.fitZoom else { return nil }
            let range = QuickLookHost.zooms
            add(.zoomIn, zoom < range.upperBound - 0.001)
            add(.zoomOut, zoom > range.lowerBound + 0.001)
            add(.actualSize, abs(zoom - 1) > 0.001)
            add(.fit, abs(zoom - fit) > 0.001)
        default:
            return nil
        }
        return steps
    }

    /// Zoom In, Zoom Out, Actual Size or Zoom to Fit on what shows; false when it doesn't zoom or is there already.
    @discardableResult
    func zoom(_ zoom: ViewerZoom) -> Bool {
        guard zoomSteps?.contains(zoom) == true else { return false }
        switch shownBody {
        case .pdf:
            switch zoom {
            case .zoomIn: pdfView.zoomInStep()
            case .zoomOut: pdfView.zoomOutStep()
            case .actualSize: pdfView.actualSize()
            case .fit: pdfView.fitWidth()
            }
        case .image:
            let picture = zoomedPicture
            switch zoom {
            case .zoomIn: picture.zoomInStep()
            case .zoomOut: picture.zoomOutStep()
            case .actualSize: picture.actualSize()
            case .fit: picture.fitToPane()
            }
        case .text, .preview:
            let size = settings.fontSize
            let next: Double =
                switch zoom {
                case .zoomIn: size + 1
                case .zoomOut: size - 1
                case .actualSize, .fit: TextViewerSettings().fontSize
                }
            perform(.settings { $0.fontSize = next })
        default:
            guard let current = quickLook.zoom, let fit = quickLook.fitZoom else { return false }
            let step = QuickLookHost.zoomStep
            let wanted: CGFloat =
                switch zoom {
                case .zoomIn: current * step
                case .zoomOut: current / step
                case .actualSize: 1
                case .fit: fit
                }
            documentFitsWidth = zoom == .fit
            _ = quickLook.setZoom(wanted)
        }
        zoomChanged()
        return true
    }

    /// Zoom to 25%, 50% and 200%, with the scale each shows.
    static let zoomPresets: [(command: ShortcutCommandID, scale: CGFloat)] = [
        (.viewerZoom25, 0.25), (.viewerZoom50, 0.5), (.viewerZoom200, 2),
    ]

    /// Zoom to 25%, 50% and 200% for the ⋯ menu, each dimmed where it wouldn't change what shows; nil for a file that
    /// doesn't zoom so (text, a movie).
    var zoomPresetsShown: [ShortcutCommandID: Bool]? {
        // Several shown with no picture among them zoom nothing.
        if pictures.showsSeveral, !pictures.picturesAmongSeveral { return nil }
        return switch shownBody {
        case .pdf, .image, .quickLook:
            Dictionary(uniqueKeysWithValues: Self.zoomPresets.map { ($0.command, canZoom(to: $0.scale)) })
        default: nil
        }
    }

    /// Whether Zoom to 25%, 50% or 200% would change what shows: a picture, a PDF or Quick Look's document not at
    /// `scale`; with several shown, the picture Z zooms. Quick Look's document zooms from 50%.
    func canZoom(to scale: CGFloat) -> Bool {
        if pictures.showsSeveral { return pictures.canZoomSeveral(to: scale) }
        return switch shownBody {
        case .pdf where pdfView.document != nil: abs(pdfView.scaleFactor - scale) > 0.005
        case .image where zoomedPicture.image != nil: abs(zoomedPicture.scale - scale) > 0.001
        case .quickLook:
            QuickLookHost.zooms.contains(scale) && (quickLook.zoom.map { abs($0 - scale) > 0.001 } ?? false)
        default: false
        }
    }

    /// Zoom to 25%, 50% or 200%: what shows at `scale` of 100%; false where it doesn't zoom so, or is at it already.
    /// With several shown, the picture Z zooms, the others following it with Sync Pictures on.
    @discardableResult
    func zoom(to scale: CGFloat) -> Bool {
        guard canZoom(to: scale) else { return false }
        if pictures.showsSeveral {
            pictures.zoomSeveral(to: scale)
            refreshChrome()
            return true
        }
        switch shownBody {
        case .pdf: pdfView.zoom(to: scale)
        case .image: zoomedPicture.zoom(to: scale)
        default:
            documentFitsWidth = false
            _ = quickLook.setZoom(scale)
        }
        zoomChanged()
        return true
    }

    /// The zoom or the page changed: it is kept for the next file of the kind, and the bar and the menus say so. A zoom
    /// of several shown is theirs, not kept for the next picture shown alone.
    private func zoomChanged() {
        if pictures.showsSeveral { return refreshChrome() }
        switch shownBody {
        case .pdf where pdfView.document != nil:
            keptZoom[.pdf] = pdfView.keptZoom
        case .image where imageView.image != nil:
            switch imageView.fit {
            case .opening: keptZoom[.picture] = nil
            case .fit: keptZoom[.picture] = .fit
            case .none: keptZoom[.picture] = .scale(imageView.scale)
            }
        case .quickLook:
            guard let zoom = quickLook.zoom, let fit = quickLook.fitZoom else { break }
            keptZoom[.document] = documentFitsWidth || abs(zoom - fit) < 0.001 ? nil : .scale(zoom)
        default:
            break
        }
        refreshChrome()
    }

    // MARK: Pages

    /// The pages of a PDF, or the slides or pages Quick Look shows one after another; 0 for anything else.
    var pageCount: Int {
        switch shownBody {
        case .pdf: pdfView.document?.pageCount ?? 0
        case .quickLook: quickLook.pageCount
        default: 0
        }
    }

    /// The page shown, from 0.
    var pageIndex: Int? {
        switch shownBody {
        case .pdf: pdfView.currentPage.flatMap { pdfView.document?.index(for: $0) }
        case .quickLook: quickLook.currentPage
        default: nil
        }
    }

    /// Whether the pages are a presentation's slides.
    var showsSlides: Bool { shownBody == .quickLook && file?.isPresentation == true }

    /// Shows page `index`, from 0; false when there is no such page.
    @discardableResult
    func goToPage(_ index: Int) -> Bool {
        guard (0..<pageCount).contains(index) else { return false }
        switch shownBody {
        case .pdf:
            guard let page = pdfView.document?.page(at: index) else { return false }
            pdfView.go(to: page)
            return true
        case .quickLook:
            return quickLook.go(toPage: index)
        default:
            return false
        }
    }

    // MARK: Copy and Select All

    /// Edit ▸ Copy and Select All while the keyboard is in text being read, a PDF, a picture or Quick Look's preview:
    /// the text or the picture selected there, never the file, which isn't what is in front. Up the responders as far
    /// as the viewer, not to the window, whose Copy copies files. False when nothing there does it.
    func performEdit(_ command: AppCommand) -> Bool {
        let selector: Selector
        switch command {
        case .editCopy: selector = #selector(NSText.copy(_:))
        case .editSelectAll: selector = #selector(NSResponder.selectAll(_:))
        default: return false
        }
        var responder = view.window?.firstResponder
        while let each = responder, each !== view.nextResponder {
            if each.responds(to: selector) { return NSApp.sendAction(selector, to: each, from: nil) }
            responder = each.nextResponder
        }
        return false
    }

    /// Esc, which the window takes as it arrives, before the bar, the text or the viewer can make more of it
    /// (`ExplorerTabWindow.sendEvent`): a plain Esc is never offered as a key equivalent. With the keyboard in the find
    /// bar over the source, in Read or Edit, the bar closes and the keyboard goes back to the text, and that is all; the
    /// next Esc is the viewer's. Held down with the keyboard anywhere in the viewer, it does what its press did and no
    /// more: each repeat would step back again, to Read, then out of the viewer, asking about the edits. False for any
    /// other key, and with the keyboard elsewhere.
    func escapeKey(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .option, .shift, .control])
        guard event.type == .keyDown, flags.isEmpty, event.charactersIgnoringModifiers == "\u{1B}" else {
            return false
        }
        if event.isARepeat { return hasKeyboard }
        return closeTextFind()
    }

    /// The find bar over the source closed, if the keyboard is in it, and the keyboard back in the text. The match found
    /// stays selected, so typing replaces it, drawn in the theme's color of a match until the selection moves; in Edit
    /// its line is marked as the caret's would be, so where the text was left shows.
    private func closeTextFind() -> Bool {
        guard scrollView.isFindBarVisible, let bar = scrollView.findBarView,
            let responder = view.window?.firstResponder as? NSView, responder.isDescendant(of: bar)
        else { return false }
        let item = NSMenuItem()
        item.tag = Int(NSTextFinder.Action.hideFindInterface.rawValue)
        textView.performTextFinderAction(item)
        view.window?.makeFirstResponder(textView)
        textView.scrollRangeToVisible(textView.selectedRange())
        textView.showFoundMatch()
        return true
    }

    /// Esc. With the keyboard in the source's find bar it closes the bar only; with text selected in the picture (Live
    /// Text) or an area drawn on it (Select Area) it clears the selection or the area only. In Edit it goes to Read, keeping the keyboard; in Compare it ends Compare.
    /// Otherwise, one item shown or several, it leaves the Viewer view for the view before it, the selection kept:
    /// several shown are no level of their own (the owner, 2026-12-05).
    private func cancel() -> Bool {
        if closeTextFind() { return true }
        // Text selected in the picture (Live Text), or an area drawn on it (Select Area): cleared first, and that is
        // all.
        if shownBody == .image, pictures.clearTextSelection() || pictures.clearArea() { return true }
        if pictures.isComparing {
            endCompare()
        } else if isEditing {
            setEditing(false)
        } else {
            onClose()
        }
        return true
    }

    /// Shows `path`, read off the main actor; nil shows nothing. A file already shown with edits is the caller's to ask
    /// about first (`confirmLeave`).
    /// `editing`: Read or Edit; nil for the pane's. `heading`: the heading of a Markdown file its Preview opens at, by
    /// its name (`MarkdownLink.headingLine`).
    /// `keepsCompare`: Compare goes on with `path` as its select (Make Select, Swap), the candidate given after.
    /// `beginsPicture`: the list says `path` is a picture file (not a link, an alias or a folder named like one), so its
    /// picture is begun at once whatever showed before, as a picture after a picture is. `read`: the file read
    /// already, as the Viewer view coming up reads it first (`MainWindowController.openViewerWhenReady`), shown now,
    /// in the same pass, rather than once it is read again; `reading`: that read, still under way, waited for rather
    /// than reading the file again.
    /// Several items shown together go first.
    func show(
        _ path: String?, focus: Bool = false, editing: Bool? = nil, heading: String? = nil, keepsCompare: Bool = false,
        beginsPicture: Bool = false, read: ViewerFile? = nil, reading: Task<ViewerFile, Never>? = nil
    ) {
        // A saved file's own Read or Edit, once, where this is that file.
        let once = editingWhenShown
        editingWhenShown = nil
        let savedEditing = once.flatMap { saved in path.flatMap { samePath($0, saved.path) ? saved.editing : nil } }
        // Otherwise the pane's Read or Edit as it is once the file is read: a folder's view arriving meanwhile has its say.
        let chosen = editing ?? savedEditing
        leaveSeveral()
        forgetFileShown()
        pendingHeading = heading
        headingShown = nil
        let number = loadNumber
        self.path = path
        guard let path else {
            showMessage(.noFiles)
            refreshChrome()
            return
        }
        // A picture after a picture is begun at once, before the file is read: stepping through a folder of pictures
        // waits for the picture only. The read then finds it begun (a link's original is shown once it is found).
        // So is a picture file the list names, after anything else or in a viewer just made: what is kept of it is
        // drawn in the pass that shows the viewer, with the picture's background and bar, not after the read.
        // A file read already is shown as what it was read as: one that isn't a picture after all isn't begun as one.
        if shownBody == .image || (beginsPicture && (read.map(\.isPicture) ?? true)),
            PictureReader.isPicture(path: path)
        {
            if shownBody != .image {
                showBody(.image)
                layoutViews()
                // Fitted to the room it has, not to none: a picture fitted at no size opens at 100%, then fits.
                pictures.stage.layoutSubtreeIfNeeded()
            }
            let (fit, scale) = pictureZoom
            pictures.show(
                path, modified: nil, fit: fit, scale: scale, middle: keptMiddle, keepsCompare: keepsCompare,
                handsWholeOver: keepsCompare)
            labelPicture()
        } else if shownBody == .message, read == nil {
            // A message said before ("No Files Here", as a viewer just made says) isn't left on screen while the
            // file is read: the body stays empty until it is.
            awaitsRead = true
        }
        refreshChrome()
        if let read {
            received(read, focus: focus, editing: chosen)
            return
        }
        let readFile = readFile
        Task { [weak self] in
            let file: ViewerFile
            if let reading { file = await reading.value } else { file = await readFile(path) }
            guard let self, number == self.loadNumber else { return }
            self.received(file, focus: focus, editing: chosen)
        }
    }

    /// The file `show` asked for, read: shown, watched, at its heading, with the keyboard where `focus` asks, in Read
    /// or Edit as `editing` says (nil for the pane's).
    private func received(_ file: ViewerFile, focus: Bool, editing chosen: Bool?) {
        apply(file, keepingPlace: false)
        watch(file.path)
        if let heading = pendingHeading {
            pendingHeading = nil
            showHeading(heading)
        }
        // The text, or the viewer itself for a file that isn't text, so Esc and Tab reach it.
        if focus {
            view.window?.makeFirstResponder(keyboardView)
            if shownBody == .quickLook { keyboardAwaitsQuickLook = true }
        }
        guard case .text = file.content else { return }
        // Read or Edit, as chosen last.
        if chosen ?? opensForEditing { setEditing(true, focus: focus) }
    }

    /// A file is being read in place of a message: the message is hidden meanwhile (`show`).
    private var awaitsRead = false {
        didSet {
            guard awaitsRead != oldValue else { return }
            message.isHidden = shownBody != .message || messageGivenWay || awaitsRead
        }
    }

    /// The Viewer view went: its viewer is kept for the pane's next one (`MainWindowController.makeViewerPane`), put
    /// back as it was made. It lets go of what it showed (its file and its watch, its picture, its text, its document,
    /// a movie, Quick Look's preview), of Compare, several shown, the find bar, the zoom kept and the strip, so it holds
    /// nothing but its views meanwhile, and the next file opens as in a viewer just made. Edits not saved were asked
    /// about before it went.
    func putAway() {
        timesPutAway += 1
        endCompareQuietly()
        leaveSeveral()
        // Both find bars closed and empty: the viewer's own (a PDF, a document, the Preview) and the system's over text.
        if findBarShows { closeFind() }
        findBarIfMade?.field.stringValue = ""
        findBarIfMade?.show(match: nil, of: 0, searching: false)
        if scrollView.isFindBarVisible {
            let item = NSMenuItem()
            item.tag = Int(NSTextFinder.Action.hideFindInterface.rawValue)
            textView.performTextFinderAction(item)
            scrollView.isFindBarVisible = false
        }
        forgetFileShown()
        path = nil
        pictures.putAway()
        several = nil
        strip = nil
        filmstripItems = nil
        filmstrip.show([], current: nil)
        // The text's own settings first, so the empty text takes them.
        language = .plainText
        format = TextFormat()
        indentation = nil
        setText("")
        savedText = ""
        previewView.textStorage?.setAttributedString(NSAttributedString())
        keptZoom = [:]
        keptMiddle = nil
        documentFitsWidth = true
        editingWhenShown = nil
        compareWhenShown = nil
        showsNothing = false
        nothingSaysNoSelection = false
        statusHold = nil
        zoomPercentShown = nil
        knownModified = nil
        headingShown = nil
        pendingHeading = nil
        showsPreview = true
        messageGivenWay = false
        keyboardAwaitsQuickLook = false
        cardIfMade?.dropState = nil
        lastStepForward = true
        positionIsOfSelection = false
        position = nil
        follows = false
        // The bars back, as full screen hid them over a picture: the next file says again whether they hide.
        barsHidden = false
        header.isHidden = false
        showMessage(.noFiles)
        refreshChrome()
        lastStatus = nil
    }

    /// How many times the viewer was put away: a call begun in one Viewer view (a tag key's step) checks it hasn't been,
    /// as the viewer is the pane's next one too.
    private(set) var timesPutAway = 0

    /// Which file shown this is: it changes with each file shown, and as the viewer is put away. A call begun for the
    /// file shown (a link followed once the disk says where it goes) checks it is still the one.
    var showingNumber: Int { loadNumber }

    /// Nothing is selected in the Viewer view: it says so, or that the folder has nothing in it where it has nothing
    /// (the owner, 2026-12-05). Said once, not again at each change while nothing is selected. Edits not saved are the
    /// caller's to ask about first.
    func showNothingSelected(folderHasItems: Bool) {
        guard !showsNothing || nothingSaysNoSelection != folderHasItems || path != nil else { return }
        // Compare has nothing left to compare: it ends, not left on behind the message.
        if isComparing { endCompareQuietly() }
        leaveSeveral()
        forgetFileShown()
        path = nil
        showMessage(folderHasItems ? .noSelection : .noFiles)
        showsNothing = true
        nothingSaysNoSelection = folderHasItems
        refreshChrome()
    }

    /// What was known of the file shown is let go, before another is read, or several items show in its place: its
    /// read and its watch, its edits (asked about before), Compare waiting for it, a hold on its picture.
    func forgetFileShown() {
        showsNothing = false
        // A look at the disk begun for the file before isn't this one's, even where it is the same file again.
        diskChecks += 1
        textView.stopGliding()
        previewView.stopGliding()
        loadNumber += 1
        stopWatching?()
        stopWatching = nil
        conflictBarIfMade?.isHidden = true
        gone = nil
        // The mouse held on the picture before lets go first, so the zoom kept for this file is the one from
        // before the hold, not its 100%.
        letGoOfHolds()
        keepMiddleOfPicture()
        compareWhenShown = nil
        // Nothing is known of the new file until it is read: the old one's kind isn't kept meanwhile.
        file = nil
        previewImages = MarkdownImages()
        previewImagesAreStale = false
        switchPlace = nil
        isDirty = false
        isEditing = false
        textView.isEditable = false
    }

    /// Several items take the place of the file shown: the file is let go, unread from now on, the picture stage shows,
    /// and `lead` is what the bar names.
    func beginSeveral(lead: String) {
        forgetFileShown()
        pictures.clear()
        showBody(.image)
        layoutViews()
        path = lead
    }

    /// The lead among several shown is `lead` now: what the bar names, and the window's commands act from.
    func leadSeveral(_ lead: String) {
        path = lead
    }

    /// The sidecars of the pictures at `paths` changed on disk: the picture shown among them is read again, its
    /// stars and its turn with it, keeping its place; so is each of several shown, and Compare's candidate.
    func sidecarsChanged(_ paths: [String]) {
        let changed = Set(paths.map(DiskPath.init))
        // Several shown read their pictures again themselves; the file behind them isn't read alone.
        if let path, changed.contains(DiskPath(path)), shownBody == .image, !pictures.showsSeveral { reload() }
        pictures.sidecarsChanged(changed)
        filmstrip.picturesChanged(changed)
    }

    /// The file read again after another app changed it, keeping the place in it.
    private func reload() {
        guard let path = filePath else { return }
        let number = loadNumber
        let readFile = readFile
        Task { [weak self] in
            let file = await readFile(path)
            guard let self, number == self.loadNumber else { return }
            // Moved, renamed or deleted between the look that asked for this read and the read: the file shown stays,
            // with what it is known by, and the disk is asked where it is now.
            guard file.wasThere else { return self.changedOnDisk() }
            // Edited while it was read: the edits stay, and the change on disk is told of over them, as one found
            // while editing is.
            guard !self.isDirty else {
                self.knownModified = file.modified
                self.conflictBar.show(.changed)
                self.view.needsLayout = true
                return
            }
            self.apply(file, keepingPlace: true)
            // Read without its identity: it takes one at a look now, as a file shown does once its watch starts.
            if file.identity == nil { self.changedOnDisk() }
        }
    }

    private func apply(_ file: ViewerFile, keepingPlace: Bool) {
        self.file = file
        knownModified = file.modified
        let compareWith = compareWhenShown
        compareWhenShown = nil
        switch file.content {
        case .text(let text, let format, let language, let indentation):
            self.format = format
            self.indentation = indentation
            self.language = language
            // Read again after the file: a picture changed on disk shows as it is now.
            if keepingPlace { previewImagesAreStale = true }
            let place = keepingPlace ? (textView.selectedRange(), scrollView.contentView.bounds.origin) : nil
            setText(text)
            savedText = text as NSString
            if let place {
                textView.setSelectedRange(NSRange(location: min(place.0.location, text.utf16.count), length: 0))
                scrollView.contentView.scroll(to: place.1)
                scrollView.reflectScrolledClipView(scrollView.contentView)
            } else {
                textView.setSelectedRange(NSRange(location: 0, length: 0))
                // The top, by its first character: the clip view's own origin is offset beside the line numbers.
                textView.scrollRangeToVisible(NSRange(location: 0, length: 0))
            }
            showBody(language.hasPreview && showsPreview && !isEditing ? .preview : .text)
            if place == nil {
                // Its Preview starts at its top too: drawn anew, it would stay where the last file's was scrolled to.
                previewView.setSelectedRange(NSRange(location: 0, length: 0))
                previewView.scrollLineToTop(0)
            }
        case .other:
            if file.isPicture {
                // Read again after it changed on disk, it keeps its zoom; another opens at the one kept. The picture
                // itself is made off the main thread (`ViewerPictures`), a RAW's embedded JPEG first.
                let again = keepingPlace && shownBody == .image
                // Begun already, as a picture after a picture is (`show`): it goes on.
                let begun =
                    !keepingPlace && shownBody == .image
                    && pictures.main.path.map { samePath($0, file.path) } == true
                showBody(.image)
                layoutViews()
                if !begun {
                    // Fitted to the room it has, not to none (a link's original, read before it was begun).
                    pictures.stage.layoutSubtreeIfNeeded()
                    let (fit, scale) = pictureZoom
                    // Compare still on was kept by Make Select or Swap (`show` ends it otherwise): a link's original,
                    // found now in place of the link begun, goes on as the select.
                    pictures.show(
                        file.path, modified: file.modified, fit: fit, scale: scale, middle: keptMiddle, again: again,
                        keepsCompare: isComparing)
                } else {
                    // Begun from what was kept of it, which may be of the file before another app saved it.
                    pictures.confirm(modified: file.modified)
                }
                labelPicture()
                if let compareWith {
                    beginCompare(candidate: compareWith)
                    onCompareBegun()
                }
            } else if let pdf = file.pdf {
                // Shown before its pages are set, so it has the pane's width to fit them to.
                let again = keepingPlace && shownBody == .pdf
                let kept = keptZoom[.pdf]
                showBody(.pdf)
                layoutViews()
                pdfView.show(pdf, keepingPlace: again)
                if !again { pdfView.apply(kept) }
                // The find bar stays open from one PDF to the next, and looks again.
                if let findBar = findBarIfMade, !findBar.isHidden { pdfView.find(findBar.field.stringValue) }
            } else if file.plays {
                showBody(.media)
                mediaView.show(DiskPath(file.path).url(isDirectory: false))
            } else {
                showBody(.quickLook)
            }
        case .card:
            showCard()
        case .folder:
            // A folder selected is a card that opens it.
            showCard()
        case .tooLarge(let size):
            showMessage(.tooLarge(fileName ?? "", size))
        case .unreadable(let text):
            showMessage(.unreadable(text))
        }
        refreshChrome()
    }

    private func setText(_ text: String) {
        changes += 1
        coloring.ignoresEdits = true
        textView.string = text
        coloring.ignoresEdits = false
        textView.undoManager?.removeAllActions(withTarget: textView.textStorage as Any)
        textView.undoManager?.removeAllActions()
        coloring.colorLimit = 10 * 1024 * 1024
        coloring.setLanguage(language)
        textView.typingAttributes = typingAttributes
        textView.textStorage?.setAttributes(
            typingAttributes, range: NSRange(location: 0, length: textView.string.utf16.count))
        coloring.recolorAll()
    }

    private enum Body { case text, preview, quickLook, image, pdf, media, message, card }

    /// The file shown is a picture, a PDF or another file that isn't text: by what it was read as, or, before it is
    /// read, by a picture begun from the list (`show`), whose size and zoom the bar says from the first frame.
    private var isOtherContent: Bool {
        guard let file else { return shownBody == .image && !pictures.showsSeveral }
        if case .other = file.content { return true }
        return false
    }

    /// A picture zoomed in is being left: where the middle of what shows is, on the picture upright, is kept for the
    /// next one (a picture fitted or as it opened keeps nothing, and the next opens at its middle).
    private func keepMiddleOfPicture() {
        guard shownBody == .image, imageView.image != nil else { return }
        keptMiddle = imageView.fit == .none ? imageView.rotation.upright(imageView.place.middle) : nil
    }

    /// The zoom the next picture opens at: the one the picture before was given, or as a picture opens.
    private var pictureZoom: (ViewerImageView.Fit, CGFloat) {
        switch keptZoom[.picture] {
        case nil: (.opening, 1)
        case .fit: (.fit, 1)
        case .scale(let scale): (.none, scale)
        }
    }

    /// A picture shows, the viewer's own: what is around it takes the background behind pictures.
    var shownBodyIsPicture: Bool { shownBody == .image }

    /// What shows, for which buttons the bar can show: text as its source or its Preview, a picture (several shown too), a
    /// PDF, a movie or a sound, and the rest (Quick Look's documents, a card, a message in place of a file).
    var shownKind: ViewerFileKind {
        // Several shown are pictures' where a picture is among them, drawn yet or not; otherwise of no kind of their own.
        if pictures.showsSeveral, !pictures.picturesAmongSeveral { return .other }
        return switch shownBody {
        case .text, .preview: .text
        case .image: .picture
        case .pdf: .pdf
        case .media: .media
        case .quickLook, .message, .card: .other
        }
    }

    private func showBody(_ shown: Body) {
        let before = shownBody
        awaitsRead = false
        // Hiding the text, the Preview, a PDF or Quick Look's preview takes the keyboard from it: the viewer keeps it.
        let keyboard =
            view.window.map {
                $0.firstResponder === textView || $0.firstResponder === previewView || $0.firstResponder === view
            } ?? false || keyboardInPages
        scrollView.isHidden = shown != .text
        previewScroll.isHidden = shown != .preview
        message.isHidden = shown != .message || messageGivenWay
        // The body shown is made if it wasn't (the first PDF, movie or card); the others, made or not, are hidden.
        if shown == .card { card.isHidden = false } else { cardIfMade?.isHidden = true }
        shownBody = shown
        updateFilmstripShown()
        pictures.stage.isHidden = shown != .image
        if shown != .image, pictures.main.path != nil { pictures.clear() }
        if shown == .pdf { pdfView.isHidden = false } else { pdfViewIfMade?.isHidden = true }
        if shown != before { stopFinding(in: before) }
        if shown != .pdf { pdfViewIfMade?.document = nil }
        if shown == .media {
            mediaView.isHidden = false
        } else {
            mediaViewIfMade?.isHidden = true
            mediaViewIfMade?.show(nil)
        }
        if shown == .preview { renderPreview() }
        // The find bar goes on into a PDF, a document or the Preview, each looking again once it shows (a PDF and a
        // document as they load); text has the system's own, and the rest have nothing to find.
        if findBarShows {
            switch shown {
            case .pdf, .quickLook:
                break
            case .preview:
                prepareFindBar()
                previewFind.find(findBar.field.stringValue)
            default:
                closeFind()
            }
        }
        let quickLookItem = shown == .quickLook ? filePath.map { DiskPath($0).url(isDirectory: false) } : nil
        quickLook.item = quickLookItem
        quickLook.isHidden = quickLookItem == nil
        // The keyboard follows what is shown, between the text and the viewer itself.
        if keyboard, let window = view.window, window.firstResponder !== keyboardView {
            window.makeFirstResponder(keyboardView)
        }
        keyboardAwaitsQuickLook = keyboard && quickLookItem != nil
        view.needsLayout = true
        // In full screen the bars hide over a picture only: another file shown has them back.
        updateFullScreenBars()
        updateChromeLook()
    }

    /// A picture's version came, or its tools changed: a picture neither ImageIO nor AppKit reads is Quick Look's to
    /// show, and the bar follows. With several shown, a picture's place says it can't be shown instead.
    private func picturesChanged() {
        if shownBody == .image, !pictures.showsSeveral, pictures.main.cannotDraw {
            showBody(.quickLook)
        }
        updateFullScreenBars()
        // The captions and stars of several shown come with each picture's header.
        if pictures.showsSeveral { lookSeveral() }
        refreshChrome()
    }

    // MARK: The card

    /// The file shown is a card's: its kind, or nil for any other file.
    var shownCard: ViewerCard? {
        guard shownBody == .card, let file else { return nil }
        switch file.content {
        case .card(let kind): return kind
        case .folder: return .folder
        default: return nil
        }
    }

    private func showCard() {
        guard let file else { return }
        let kind: ViewerCard
        switch file.content {
        case .card(let card): kind = card
        case .folder: kind = .folder
        default: return
        }
        card.show(name: fileName ?? "", facts: file.cardFacts, unavailable: cardUnavailable(kind))
        showBody(.card)
    }

    /// Whether the card's button can run, as the window's state changed (an operation began or ended).
    func refreshCardAvailability() {
        guard let kind = shownCard else { return }
        card.setAvailability(cardUnavailable(kind))
    }

    private func pressedCardButton() {
        guard let kind = shownCard, let path else { return }
        guard cardUnavailable(kind) == nil else { return NSSound.beep() }
        onCardAction(kind, path)
    }

    private func showMessage(_ kind: ViewerMessageView.Kind) {
        message.show(kind)
        showBody(.message)
    }

    private func renderPreview() {
        let fileURL = filePath.map { DiskPath($0).url(isDirectory: false) }
        let rendered = MarkdownRendering.render(
            textView.string, theme: currentTheme, fontSize: settings.fontSize, file: fileURL, images: previewImages)
        previewView.textStorage?.setAttributedString(rendered.text)
        previewView.backgroundColor = NSColor(currentTheme.background)
        if previewImagesAreStale, let fileURL {
            readImages(MarkdownImages.named(in: textView.string, file: fileURL), again: true)
        } else {
            readImages(rendered.untried, again: false)
        }
    }

    /// The pictures the Preview names and hasn't read, read off the main actor, one read at a time; the Preview is
    /// drawn again with them, where it was. `again`: every picture the file names, read in place of those read
    /// before.
    private func readImages(_ urls: [URL], again: Bool) {
        guard readingImagesFor != loadNumber else { return }
        if again { previewImagesAreStale = false }
        guard !urls.isEmpty else {
            if again { previewImages = MarkdownImages() }
            return
        }
        let number = loadNumber
        let spent = again ? 0 : previewImages.bytes
        readingImagesFor = number
        Task { [weak self] in
            let read = await Task.detached(priority: .userInitiated) { MarkdownImages.read(urls, spent: spent) }
                .value
            guard let self else { return }
            if self.readingImagesFor == number { self.readingImagesFor = nil }
            guard number == self.loadNumber else { return }
            if again { self.previewImages = read } else { self.previewImages.add(read) }
            guard !self.previewScroll.isHidden else { return }
            let place = self.previewScroll.contentView.bounds.origin
            self.renderPreview()
            if let shown = self.headingShown, shown.place == place.y {
                self.showHeading(shown.name)
                return
            }
            self.previewScroll.contentView.scroll(to: place)
            self.previewScroll.reflectScrolledClipView(self.previewScroll.contentView)
        }
    }

    // MARK: Links

    /// A link clicked in the Preview: one to a heading of this file goes there, any other is the window's to open. One
    /// that leads nowhere, or to a heading the file doesn't have, beeps.
    private func follow(link: Any) {
        guard let target = MarkdownLink.target(of: link, shown: filePath) else { return NSSound.beep() }
        guard case .heading(let name) = target else { return onLink(target) }
        if !showHeading(name) { NSSound.beep() }
    }

    /// The heading named `name` at the top of the Preview, or its top for nil. False when the Preview isn't shown or
    /// has no such heading.
    @discardableResult
    func showHeading(_ name: String?) -> Bool {
        guard !previewScroll.isHidden else { return false }
        var location = 0
        if let name {
            guard let line = MarkdownLink.headingLine(name, in: textView.string) else { return false }
            location = MarkdownRendering.location(ofSourceLine: line, in: previewView.attributedString())
        }
        // Laid out whole, as it is drawn, so it is as tall as the way to the heading.
        if let manager = previewView.layoutManager, let container = previewView.textContainer {
            manager.ensureLayout(for: container)
            previewView.sizeToFit()
        }
        previewView.scrollLineToTop(location)
        headingShown = (name, previewScroll.contentView.bounds.origin.y)
        return true
    }

    // MARK: Read and Edit

    /// Read or Edit. `chosen`: by the person, so the next file the pane opens opens the same way.
    func setEditing(_ editing: Bool, focus: Bool = true, chosen: Bool = false) {
        if chosen {
            opensForEditing = editing
            onEditingChosen(editing)
        }
        guard isText, editing != isEditing, !editing || canEdit else { return }
        textView.stopGliding()
        previewView.stopGliding()
        isEditing = editing
        textView.isEditable = editing
        if language.hasPreview {
            let fromPreview = !previewScroll.isHidden
            showKeepingPlace(editing || !showsPreview ? .text : .preview)
            // Edit begins on what was being read.
            if editing && fromPreview { textView.caretOnScreen() }
        }
        if editing && focus { view.window?.makeFirstResponder(textView) }
        textView.needsDisplay = true
        refreshChrome()
    }

    func setPreview(_ preview: Bool) {
        showsPreview = preview
        if language.hasPreview && !isEditing { showKeepingPlace(preview ? .preview : .text) }
        refreshChrome()
    }

    /// The source or the Preview, the other one's place kept: the line at the top of the one shown is at the top of
    /// the other, by the lines of the Markdown each piece of the Preview comes from.
    private func showKeepingPlace(_ shown: Body) {
        let fromSource = !scrollView.isHidden
        let fromPreview = !previewScroll.isHidden
        guard shown == .text && fromPreview || shown == .preview && fromSource else {
            showBody(shown)
            return
        }
        let sourceClip = scrollView.contentView
        let previewClip = previewScroll.contentView
        let before = (fromSource ? sourceClip : previewClip).bounds.origin.y
        let line =
            fromSource
            ? coloring.line(at: textView.firstCharacterShown) + 1
            : MarkdownRendering.sourceLine(at: previewView.firstCharacterShown, in: previewView.attributedString())
        showBody(shown)
        view.layoutSubtreeIfNeeded()
        if let place = switchPlace, place.changes == changes, before == (fromSource ? place.source : place.preview) {
            let (scroll, clip) = fromSource ? (previewScroll, previewClip) : (scrollView, sourceClip)
            clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: fromSource ? place.preview : place.source))
            scroll.reflectScrolledClipView(clip)
        } else if let line, fromSource {
            // Its text is new: laid out whole, as it is drawn, so it is as tall as the way to the line.
            if let manager = previewView.layoutManager, let container = previewView.textContainer {
                manager.ensureLayout(for: container)
                previewView.sizeToFit()
            }
            let shown = previewView.attributedString()
            previewView.scrollLineToTop(MarkdownRendering.location(ofSourceLine: line, in: shown))
        } else if let line {
            // The source, hidden behind the Preview, is laid out as far as it was ever shown: laid out in parts, it
            // places a line it hasn't reached by a guess, which the page keys and the scrolling then correct by jumps.
            // A Markdown file is laid out whole, as its Preview is.
            if let manager = textView.layoutManager, let container = textView.textContainer {
                manager.ensureLayout(for: container)
                textView.sizeToFit()
            }
            let starts = coloring.lineStarts
            textView.scrollLineToTop(starts[max(0, min(line - 1, starts.count - 1))])
        }
        switchPlace = (sourceClip.bounds.origin.y, previewClip.bounds.origin.y, changes)
    }

    func setLanguage(_ id: String) {
        guard let chosen = TextLanguage.with(id: id) else { return }
        language = chosen
        coloring.setLanguage(chosen)
        if isText && !isEditing { showBody(chosen.hasPreview && showsPreview ? .preview : .text) }
        refreshChrome()
    }

    func textDidChange(_ notification: Notification) {
        changes += 1
        let text = (textView.textStorage?.string ?? "") as NSString
        let dirty = text.length != savedText.length || !text.isEqual(to: savedText as String)
        if dirty != isDirty {
            isDirty = dirty
            refreshChrome()
        }
        refreshFooter()
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        refreshFooter()
    }

    /// Save, from the bar, its menu or the key: writes the text over the file. A file that went while shown is never
    /// written back unasked: the question says so, and Save there puts it back where it was. False when it is asked.
    @discardableResult
    func save() -> Bool {
        guard let gone else { return write() }
        guard isText, let window = view.window else { return false }
        let title = Self.goneTitle(gone, fileName ?? "")
        Task { [weak self] in
            let answer = await InWindowAlerts.ask(
                title: title, message: "Save puts it back where it was, with your changes.",
                buttons: [
                    AlertButtonSpec("Cancel", .plain, answer: false),
                    AlertButtonSpec("Save", .default, answer: true),
                ], escape: false, in: window)
            guard answer, let self, self.gone != nil else { return }
            self.write()
        }
        return false
    }

    /// "“Notes.txt” was moved to the Trash." or "“Notes.txt” is no longer there."
    static func goneTitle(_ gone: GoneFile, _ name: String) -> String {
        switch gone {
        case .trashed: "\u{201C}\(name)\u{201D} was moved to the Trash."
        case .missing: "\u{201C}\(name)\u{201D} is no longer there."
        }
    }

    /// Writes the text over the file, or where the file was if it went. A failure says why and keeps the edits.
    @discardableResult
    private func write() -> Bool {
        guard let path = filePath, isText else { return false }
        do {
            knownModified = try ViewerFile.write(textView.string, as: format, to: path)
            savedText = NSString(string: textView.string)
            isDirty = false
            conflictBarIfMade?.isHidden = true
            // What is written is the file from now on: put in place of the one there, or back where one was.
            file?.identity = ViewerFileIdentity(path: path)
            gone = nil
            refreshChrome()
            return true
        } catch {
            if let window = view.window {
                InWindowAlerts.notice(
                    title: "“\(fileName ?? "")” couldn’t be saved.", message: error.localizedDescription, in: window)
            }
            return false
        }
    }

    private enum LeaveAnswer: Equatable, Sendable { case save, discard, cancel }

    /// The question about the edits asked last, while it is open: what it asked counts until it is answered.
    private var leaveQuestion: (number: Int, open: Bool) = (0, false)

    /// Whether the file may be left: true at once without edits; with edits, after Save or Don't Save. Asked once at a
    /// time: what asks while the question is on screen (a second click, a key held) is answered as Cancel, the first
    /// question's answer standing for what it was asked for. Once it is gone from the screen another may be asked,
    /// though the first's answer hasn't reached its asker yet.
    func confirmLeave() async -> Bool {
        guard isDirty, let window = view.window else { return true }
        if leaveQuestion.open, DialogScrim.front(in: window) != nil { return false }
        let number = leaveQuestion.number + 1
        leaveQuestion = (number, true)
        defer { if leaveQuestion.number == number { leaveQuestion.open = false } }
        // A file that went says so: Save puts it back where it was.
        let title = gone.map { Self.goneTitle($0, fileName ?? "") + " Save your changes where it was?" }
        let answer = await InWindowAlerts.ask(
            title: title ?? "Save changes to “\(fileName ?? "")”?",
            message: "Your changes are lost if you don’t save them.",
            buttons: [
                AlertButtonSpec("Don’t Save", .plain, answer: LeaveAnswer.discard),
                AlertButtonSpec("Cancel", .plain, answer: LeaveAnswer.cancel),
                AlertButtonSpec("Save", .default, answer: LeaveAnswer.save),
            ], escape: .cancel, in: window)
        switch answer {
        case .save: return write()
        case .discard:
            // The edits go, the text back as the file has it, its place kept: a viewer that stays on screen after
            // all (a folder that couldn't be opened) never shows edits let go as if they were saved.
            let place = (textView.selectedRange(), scrollView.contentView.bounds.origin)
            setText(savedText as String)
            textView.setSelectedRange(NSRange(location: min(place.0.location, savedText.length), length: 0))
            scrollView.contentView.scroll(to: place.1)
            scrollView.reflectScrolledClipView(scrollView.contentView)
            if !previewScroll.isHidden { renderPreview() }
            isDirty = false
            refreshChrome()
            return true
        case .cancel: return false
        }
    }

    // MARK: The bar and the viewer's keys

    private func perform(_ action: ViewerHeaderView.Action) {
        switch action {
        case .zoom(let change): zoom(change)
        case .previous: onPrevious()
        case .next: onNext()
        case .follow(let on): onFollowChange(on)
        case .save: save()
        case .revert: revertToSaved()
        case .editing(let editing): setEditing(editing, chosen: true)
        case .preview(let preview): setPreview(preview)
        case .language(let id): setLanguage(id)
        case .find: showFind()
        case .openInEditor: if let path { onOpenInEditor(path) }
        case .close: onClose()
        case .settings(let change):
            var next = settings
            change(&next)
            settings = next
            onSettingsChange(next)
        case .tool(let command): if !runPictureCommand(command) { NSSound.beep() }
        case .barCommand(let command): if !runBarCommand(command) { NSSound.beep() }
        case .nextAfterTagKey(let on):
            showsNextAfterTagKey = on
            onShowsNextAfterTagKeyChange(on)
        }
    }

    /// A key pressed while the keyboard is in the viewer, before the view with it sees the key: the picture's tools'
    /// letters, Next Item and Previous Item (← and →) for every kind of file, and the file's own sideways movement
    /// (⌥← and ⌥→); text being edited and the find bar keep the keys they type and move the caret with. With the
    /// keyboard in a PDF, a picture, a movie or Quick Look's preview, the app's page and half-page keys move the
    /// pages, ↑ and ↓ step a presentation's slides, Space plays and pauses a movie, Tab goes on to the next pane and Esc
    /// ends Compare, then closes the viewer. Each view would take these for something else, or for nothing. False for
    /// any other key, and when the keyboard is elsewhere.
    func pagesKey(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown else { return false }
        // The keys of several shown first: their arrows move the lead, not a file shown.
        if pictures.showsSeveral, hasKeyboard, severalKey(event) {
            return true
        }
        let command = commandForKey(event)
        let inFindBar =
            findBarIfMade.map { (view.window?.firstResponder as? NSView)?.isDescendant(of: $0) == true }
            ?? false
        // The zoom keys the menu doesn't listen for (⌘=, ⌘+'s other key) would reach the window only through the view
        // with the keyboard, which keeps them: the text's too. Not the find bar's field, which types.
        if let command, let id = AppCommand(rawValue: command.rawValue), let zoom = ViewerZoom(id), hasKeyboard,
            !inFindBar
        {
            if !self.zoom(zoom) { NSSound.beep() }
            return true
        }
        // ⇧→ and ⇧←: the selection grows or shrinks by one item at each press, held down too, as ← and → step, the
        // items shown with it; at an end the key beeps. Over text being edited they go on to the text.
        if let command, Self.extendSelectionCommands.contains(command) {
            guard hasKeyboard, !keyStaysWithText(event), pictureCommandApplies(command) else { return false }
            if !runPictureCommand(command), !event.isARepeat { NSSound.beep() }
            return true
        }
        // The picture's tools, for every file: a tool that doesn't apply beeps.
        if let command, Self.pictureCommands.contains(command), hasKeyboard, !keyStaysWithText(event) {
            guard !event.isARepeat else { return true }
            if !runPictureCommand(command) { NSSound.beep() }
            return true
        }
        // What the bar does with a click, given a key: as the picture's tools, for every file.
        if let command, Self.barCommands.contains(command), hasKeyboard, !keyStaysWithText(event) {
            if !event.isARepeat, !runBarCommand(command) { NSSound.beep() }
            return true
        }
        // Next Item and Previous Item, ← and →, from whatever shows the file: before a movie or Quick Look's preview
        // can take the key for something else.
        if let step = fileStep(command, event), hasKeyboard {
            step()
            return true
        }
        let flags = event.modifierFlags.intersection([.command, .option, .shift, .control])
        // ⌥← and ⌥→: the file's own sideways movement, where text isn't being edited; ⌥↑ and ⌥↓ move within a
        // picture as they do, whatever its zoom.
        if flags == .option, let way = Self.pageStep(event), hasKeyboard, !keyStaysWithText(event),
            let plain = Self.withoutOption(event)
        {
            switch way {
            case .forward, .back: return sideways(plain, forward: way == .forward)
            case .up where shownBody == .image, .down where shownBody == .image:
                return !pictures.showsSeveral && zoomedPicture.arrowKeyDown(plain, horizontal: false)
            default: break
            }
        }
        guard keyboardInPages else { return false }
        if let pages = Self.pages(of: command) {
            if !page(pages) { NSSound.beep() }
            return true
        }
        switch Self.pageStep(event) {
        case .tab where flags.isEmpty || flags == .shift:
            // On to the next pane, as from the text: a web view would keep Tab for its links.
            onTab()
            return true
        case .forward where flags.isEmpty, .back where flags.isEmpty:
            // Where ← and → aren't Next and Previous Item (Settings gave those other keys), they step a PDF's page or
            // a document's slide, and move what is wider than the pane sideways.
            let forward = Self.pageStep(event) == .forward
            switch shownBody {
            case .pdf: return pdfView.stepPage(forward: forward) || pdfView.arrowKeyDown(event)
            case .quickLook: return quickLook.step(by: forward ? 1 : -1)
            default: return sideways(event, forward: forward)
            }
        case .up where flags.isEmpty, .down where flags.isEmpty:
            // ↑ and ↓ step a presentation's slides and Keynote's and Pages' pages; they glide a PDF or a picture, as a
            // web view's do.
            switch shownBody {
            case .pdf: return pdfView.arrowKeyDown(event)
            case .image: return zoomedPicture.arrowKeyDown(event, horizontal: false)
            case .quickLook where showsSlides || showsPictures:
                return quickLook.step(by: Self.pageStep(event) == .down ? 1 : -1)
            default: return false
            }
        case .space where flags.isEmpty && shownBody == .media:
            mediaView.togglePlaying()
            return true
        // Space and ⇧Space move a picture a page, as its canvas does, with the keyboard in text a press selected in it
        // (Live Text), which passes the keys on past the canvas.
        case .space
        where (flags.isEmpty || flags == .shift) && shownBody == .image && !pictures.showsSeveral
            && keyboardInPictureText:
            _ = zoomedPicture.scroll(pages: flags.isEmpty ? 1 : -1)
            return true
        case .escape where flags.isEmpty:
            return cancel()
        default:
            return false
        }
    }

    /// ⌥← and ⌥→: five seconds of a movie, and a picture or a PDF's page wider than the pane moved sideways; `event`
    /// is the arrow without ⌥. False for a file that has no such movement, whose view the key goes on to.
    private func sideways(_ event: NSEvent, forward: Bool) -> Bool {
        switch shownBody {
        case .pdf: return pdfView.arrowKeyDown(event)
        // Pictures shown together move by a drag only.
        case .image: return !pictures.showsSeveral && zoomedPicture.arrowKeyDown(event)
        case .media:
            mediaView.seek(by: (forward ? 1 : -1) * ViewerMediaView.seekStep)
            return true
        default: return false
        }
    }

    /// The commands of the picture's tools, taken while the viewer has the keyboard.
    static let pictureCommands: Set<ShortcutCommandID> = [
        .viewerZoom, .viewerZoomActual, .viewerZoomToFace, .viewerZoomToPreviousFace, .viewerRawPreview,
        .viewerUseSavedEdits, .viewerAutoAdjust, .viewerHistogram,
        .viewerExposureWarnings,
        .viewerFocusPeaking, .viewerFocusPoint, .viewerZoomToFocusPoint, .viewerScores, .viewerInfo, .viewerZoomTool,
        .viewerSelectArea, .viewerLiveText, .viewerNavigator, .viewerCompare, .viewerMakeSelect,
        .viewerSwapCompare,
        .viewerSyncPictures, .viewerExtendSelectionRight, .viewerExtendSelectionLeft, .viewerFilmstrip,
        .viewerRotateRight,
        .viewerRotateLeft,
    ]

    /// Extend Selection Right and Left (⇧→ and ⇧←), which run the selection to the next or previous file, the items
    /// shown with it; picture commands too, for the Picture menu and the palette, but run at each press of a key
    /// held down, as a step is.
    static let extendSelectionCommands: Set<ShortcutCommandID> = [
        .viewerExtendSelectionRight, .viewerExtendSelectionLeft,
    ]

    /// What the viewer's bar does with a click, and Esc, which keys can be given in Settings → Shortcuts (none has one
    /// to begin with).
    static let barCommands: Set<ShortcutCommandID> = [
        .firstViewerFile, .lastViewerFile, .closeViewer, .viewerEditing, .viewerFollow, .viewerZoom25, .viewerZoom50,
        .viewerZoom200,
    ]

    /// Whether one of `barCommands` would act now: First Item and Last Item, Read or Edit for
    /// text, Follow where the bar has it, the zooms where they change what shows.
    func barCommandApplies(_ command: ShortcutCommandID) -> Bool {
        switch command {
        case .closeViewer: true
        case .firstViewerFile, .lastViewerFile: true
        case .viewerEditing: canEdit || isEditing
        case .viewerFollow: canFollow()
        case .viewerZoom25, .viewerZoom50, .viewerZoom200: canZoom(to: Self.presetScale(command))
        default: false
        }
    }

    /// The scale of Zoom to 25%, 50% or 200%.
    private static func presetScale(_ command: ShortcutCommandID) -> CGFloat {
        zoomPresets.first { $0.command == command }?.scale ?? 1
    }

    /// Runs one of `barCommands` as its click in the bar would: Close Viewer as the ✕ does, without Esc's steps back
    /// from Edit or Compare first. False when it doesn't apply now, for the key to beep.
    @discardableResult
    func runBarCommand(_ command: ShortcutCommandID) -> Bool {
        guard barCommandApplies(command) else { return false }
        switch command {
        case .closeViewer: perform(.close)
        case .firstViewerFile: onStepToEnd(false)
        case .lastViewerFile: onStepToEnd(true)
        case .viewerEditing: perform(.editing(!isEditing))
        case .viewerFollow: perform(.follow(!follows))
        case .viewerZoom25, .viewerZoom50, .viewerZoom200: zoom(to: Self.presetScale(command))
        default: return false
        }
        return true
    }

    /// Whether a key stays with the text that has the keyboard: one it types or moves the caret with, in text being
    /// edited or the find bar's field. A function key types nothing, and goes on to the command Settings gave it.
    private func keyStaysWithText(_ event: NSEvent) -> Bool {
        guard let text = view.window?.firstResponder as? NSTextView, text.isEditable,
            let pressed = Shortcuts.fromKeyboardEvent(ContentKeyboard.shortcutEvent(event))
        else { return false }
        // A key without ⌘ types or moves in it (⌥Z types Ω, ⌃P moves up a line), whatever picture tool has it.
        let types = !event.modifierFlags.contains(.command) && !Shortcuts.isFunctionKeyShortcut(pressed)
        return ShortcutCommands.isViewerOnlyKey(pressed) || Shortcuts.isTextEditingShortcut(pressed) || types
    }

    /// The same arrow key without ⌥.
    private static func withoutOption(_ event: NSEvent) -> NSEvent? {
        NSEvent.keyEvent(
            with: event.type, location: event.locationInWindow, modifierFlags: event.modifierFlags.subtracting(.option),
            timestamp: event.timestamp, windowNumber: event.windowNumber, context: nil,
            characters: event.charactersIgnoringModifiers ?? "",
            charactersIgnoringModifiers: event
                .charactersIgnoringModifiers ?? "", isARepeat: event.isARepeat, keyCode: event.keyCode)
    }

    /// A key let go: an arrow held down in a PDF or a picture eases to a stop.
    func arrowKeyUp(_ event: NSEvent) {
        pdfViewIfMade?.arrowKeyUp(event)
        imageView.arrowKeyUp(event)
        pictures.candidate.imageView.arrowKeyUp(event)
        textView.arrowKeyUp(event)
        previewView.arrowKeyUp(event)
    }

    private enum PageStep { case forward, back, up, down, tab, escape, space }

    /// How far the app's page and half-page keys move what is shown.
    private static func pages(of command: ShortcutCommandID?) -> CGFloat? {
        switch command {
        case .pageDown: 1
        case .pageUp: -1
        case .halfPageDown: 0.5
        case .halfPageUp: -0.5
        default: nil
        }
    }

    /// The arrows; Tab and Shift-Tab go on to the next pane; Esc; Space.
    private static func pageStep(_ event: NSEvent) -> PageStep? {
        switch event.charactersIgnoringModifiers?.unicodeScalars.first.map({ Int($0.value) }) {
        case NSRightArrowFunctionKey: .forward
        case NSLeftArrowFunctionKey: .back
        case NSUpArrowFunctionKey: .up
        case NSDownArrowFunctionKey: .down
        case 0x09, 0x19: .tab
        case 0x1B: .escape
        case 0x20: .space
        default: nil
        }
    }

    /// Next Item or Previous Item, if `command` is one of them and the key is the viewer's now: a
    /// key text uses for itself (← and → move the caret) stays with text being edited, the file's in Edit or the find
    /// bar's. Not while several show, whose arrows move the lead (`severalKey`): the key goes on to it.
    private func fileStep(_ command: ShortcutCommandID?, _ event: NSEvent) -> (() -> Void)? {
        guard !pictures.showsSeveral else { return nil }
        let step: () -> Void
        switch command {
        case .nextViewerFile: step = onNext
        case .previousViewerFile: step = onPrevious
        default: return nil
        }
        return keyStaysWithText(event) ? nil : step
    }

    /// ⌘S, ⌘F, Next Item and Previous Item, while the keyboard is in the viewer. Save File's
    /// key, which may be a letter on its own, stays with text being edited that types it, as every viewer command's
    /// does. With nothing to save it does nothing in Edit, as an editor's Save does, and beeps in Read.
    private func handleKey(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .option, .shift, .control])
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        let command = commandForKey(event)
        if command == .saveViewerFile, !keyStaysWithText(event) {
            if isDirty { save() } else if !isEditing { saveKeyBeep() }
            return true
        }
        if let step = fileStep(command, event) {
            step()
            return true
        }
        switch (flags, key) {
        case ([], "\r") where keyboardOutsideText && shownCard == .folder:
            // A folder's card: Return goes into it, as its Open does.
            pressedCardButton()
            return true
        case ([], "\u{1b}") where keyboardOutsideText:
            // Quick Look's preview, a picture or a message has the keyboard: Esc is the viewer's, before the view
            // with the keyboard can keep it.
            return cancel()
        case ([.command], "f") where canFind:
            showFind()
            return true
        default:
            return false
        }
    }

    /// What the find bar finds in: a PDF, or the page Quick Look shows a Word document, a spreadsheet or a web archive
    /// in. Nil for text, which has the system's find bar, and for what has no text to find (a picture, a presentation's
    /// slides).
    var finder: ViewerFinding? {
        switch shownBody {
        case .pdf: pdfView.document != nil ? pdfView : nil
        case .preview: previewFind
        case .quickLook: showsPictures ? nil : quickLookFinder
        default: nil
        }
    }

    /// Quick Look's page or text of a document, whichever it shows it in.
    private var quickLookFinder: ViewerFinding? {
        if quickLook.webView != nil { return quickLook.pageFind }
        if quickLook.textView != nil { return quickLook.textFind }
        return nil
    }

    /// The file's type, by its extension.
    private var fileType: UTType? {
        filePath.flatMap { UTType(filenameExtension: String(NodePath.extname($0).dropFirst())) }
    }

    /// Quick Look shows a Keynote, Pages or Numbers document as pictures of its slides, pages and sheets, with no text
    /// to find.
    private var showsPictures: Bool { fileType?.identifier.hasPrefix("com.apple.iwork.") == true }

    /// Edit in Text Editor applies: to text, and to RTF, which Quick Look shows as the document it is.
    private var opensInEditor: Bool {
        isText || fileType.map { $0.conforms(to: .rtf) || $0.conforms(to: .rtfd) } == true
    }

    /// Whether ⌘F finds in what shows: the text, the Preview, a PDF or a document.
    var canFind: Bool { shownBody == .text || finder != nil }

    /// Whether ⌘F from the menu is the viewer's: its source has the keyboard, or the Preview, a PDF or a document
    /// with the keyboard in the viewer.
    var findTakesKeyboard: Bool {
        shownBody == .text ? textHasKeyboard : finder != nil && hasKeyboard
    }

    /// The marks a finder left in what was shown go.
    private func stopFinding(in body: Body) {
        switch body {
        case .pdf: pdfViewIfMade?.stopFinding()
        case .preview: previewFind.stopFinding()
        case .quickLook:
            quickLook.pageFind.stopFinding()
            quickLook.textFind.stopFinding()
        default: break
        }
    }

    /// The find bar over a PDF or a document, its text selected so typing replaces it.
    private func showDocumentFind() {
        let reopened = !findBarShows
        findBar.isHidden = false
        prepareFindBar()
        layoutViews()
        view.window?.makeFirstResponder(findBar.field)
        findBar.field.selectText(nil)
        if reopened, !findBar.field.stringValue.isEmpty { finder?.find(findBar.field.stringValue) }
        findChanged()
    }

    /// The find field says what it looks in.
    private func prepareFindBar() {
        let isSpreadsheet = fileType?.conforms(to: .spreadsheet)
        findBar.field.placeholderString =
            switch shownBody {
            case .pdf: "Find in PDF"
            case .preview: "Find in Preview"
            default: isSpreadsheet == true ? "Find in Spreadsheet" : "Find in Document"
            }
    }

    /// Done or Esc in the find bar: the marks go, and the keyboard goes back to the pages.
    func closeFind() {
        let hadKeyboard =
            findBarIfMade.map { (view.window?.firstResponder as? NSView)?.isDescendant(of: $0) == true }
            ?? false
        findBarIfMade?.isHidden = true
        for body in [Body.pdf, .preview, .quickLook] { stopFinding(in: body) }
        layoutViews()
        if hadKeyboard, [.pdf, .preview, .quickLook].contains(shownBody) {
            view.window?.makeFirstResponder(keyboardView)
        }
    }

    private func findChanged() {
        let finder = finder
        findBarIfMade?.show(
            match: finder?.matchIndex, of: finder?.matchCount ?? 0, searching: finder?.isFinding ?? false)
    }

    func showFind() {
        guard shownBody == .text else {
            if canFind { showDocumentFind() }
            return
        }
        view.window?.makeFirstResponder(textView)
        let item = NSMenuItem()
        item.tag = Int(NSTextFinder.Action.showFindInterface.rawValue)
        textView.performTextFinderAction(item)
    }

    /// The file as it is on disk in place of the edits, as one change Undo takes back.
    func revertToSaved() {
        guard isDirty else { return }
        guard let gone else {
            useFileOnDisk()
            return
        }
        // Nothing on disk to go back to: the edits go, and the viewer says the file went.
        isDirty = false
        conflictBarIfMade?.isHidden = true
        showMessage(.gone(gone, Self.goneTitle(gone, fileName ?? "")))
        refreshChrome()
    }

    // MARK: Changes on disk

    private func watch(_ path: String) {
        // The original's real path, as the watch's events spell the folder's names. A name that differs only by its
        // letter case or the way its accents are stored is let through: the file renamed to one is told of by its new
        // name, and whether it is the file is found by asking the disk.
        let folder = NodePath.dirname(path)
        let name = Self.nameAnySpelling(NodePath.basename(path))
        stopWatching = FSEventsFolderWatcher.watchFolder(
            path: folder,
            onChange: { [weak self] changed in
                guard changed.map({ Self.nameAnySpelling($0) == name }) ?? true else { return }
                self?.changedOnDisk()
            }, onFail: {},
            // The watch starts a moment after the file was read, and tells only of what changes from then on: a
            // change made in that moment is found by the file's date.
            onStart: { [weak self] in self?.changedOnDisk() })
    }

    /// A name with its letter case and the way its accents are stored set aside: what a disk that ignores them takes
    /// for one name.
    private static func nameAnySpelling(_ name: String) -> String {
        name.precomposedStringWithCanonicalMapping.lowercased()
    }

    /// Something changed in the file's folder, or its watch began, as it does for each file shown: the file changed
    /// where it is, was moved or renamed, or went. The disk is asked off the main thread, as a step through a
    /// folder on a slow disk or a server would otherwise wait for it; only the last answer asked for is taken.
    private func changedOnDisk() {
        // Several shown have no file of their own to check: their pictures are each read as theirs change.
        guard let path = filePath, !pictures.showsSeveral else { return }
        diskChecks += 1
        let number = diskChecks
        let identity = file?.identity
        let wasGone = gone != nil
        let trash = Self.trash
        Task { [weak self] in
            let check = await BlockingWork.run {
                DiskCheck(path, identity: identity, wasGone: wasGone, trash: trash)
            }
            guard let self, number == self.diskChecks, !self.pictures.showsSeveral,
                self.filePath.map({ samePath($0, path) }) == true
            else {
                return
            }
            // Gone or back meanwhile, by a write of this app's (`follow`): asked again as it stands now.
            guard (self.gone != nil) == wasGone else { return self.changedOnDisk() }
            self.changedOnDisk(path, check)
        }
    }

    /// What the disk says of the file shown, read off the main thread for `changedOnDisk`.
    private struct DiskCheck: Sendable {
        var exists: Bool
        /// The name the disk has for it now, for one that is there.
        var named: String?
        var modified: Date?
        /// For one no longer there, where it is found by what it is, and whether that is in the Trash.
        var found: String?
        var foundInTrash = false
        /// For one there again after it went, what it is now; for one there whose identity couldn't be taken as it
        /// was read, its identity taken now, so a move or a rename after is followed.
        var identity: ViewerFileIdentity?

        nonisolated init(_ path: String, identity: ViewerFileIdentity?, wasGone: Bool, trash: TrashFolders) {
            exists = access(path, F_OK) == 0
            guard exists else {
                found = identity?.currentPath
                foundInTrash = found.map(trash.holds) == true
                return
            }
            if wasGone {
                self.identity = ViewerFileIdentity(path: path)
                return
            }
            if identity == nil { self.identity = ViewerFileIdentity(path: path) }
            // Renamed to another spelling of its name (its letter case, the way its accents are stored): the path
            // still opens it on a disk that ignores those, so the disk is asked how it names the file now.
            named = DiskPath(path).namedAsOnDisk().string
            modified =
                (try? DiskPath(path).url(isDirectory: false).resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate
        }
    }

    /// What `changedOnDisk` found of the file shown at `path`.
    private func changedOnDisk(_ path: String, _ check: DiskCheck) {
        guard check.exists else {
            fileLeft(path, found: check.found, inTrash: check.foundInTrash)
            return
        }
        if gone != nil {
            // A file is there again (Undo of Move to Trash, another app writing it anew): it is the file shown, as
            // the disk has it now.
            gone = nil
            file?.identity = check.identity
            refreshChrome()
            if isDirty {
                knownModified = nil
                conflictBar.show(.changed)
                view.needsLayout = true
            } else {
                reload()
            }
            return
        }
        if file?.identity == nil { file?.identity = check.identity }
        if let named = check.named, !samePath(named, path) {
            fileMoved(from: path, to: named)
            return
        }
        guard check.modified != knownModified else { return }
        if isDirty {
            knownModified = check.modified
            conflictBar.show(.changed)
            view.needsLayout = true
        } else {
            reload()
        }
    }

    /// The Trash folders, to tell a file moved to the Trash from one moved elsewhere.
    private static let trash = TrashFolders()

    /// Nothing is at the file's path any more: it is found where it was moved or renamed to (`found`, by what it is),
    /// or it went. One that went keeps its edits on screen, if it has any; without, the viewer says so.
    private func fileLeft(_ path: String, found: String?, inTrash: Bool) {
        if let found, !samePath(found, path), !inTrash {
            fileMoved(from: path, to: found)
            return
        }
        // Several shown read no file of their own: the list's next read takes one that went out of the selection.
        if pictures.showsSeveral { return }
        let how: GoneFile = inTrash ? .trashed : .missing
        guard gone != how else { return }
        gone = how
        let title = Self.goneTitle(how, fileName ?? "")
        if isDirty {
            conflictBar.show(.gone(title + " Your changes haven\u{2019}t been saved."))
            view.needsLayout = true
        } else {
            showMessage(.gone(how, title))
        }
        refreshChrome()
        onGone()
    }

    /// File Trail renamed or moved items, the file shown or a folder it is in perhaps among them: the viewer goes
    /// along by what the write says, on any disk, with nothing asked of the disk. A file the watch already took for
    /// gone, on a disk that can't tell where it went, is shown again.
    func follow(_ moves: [PathMove]) {
        followPicturesBeside(moves)
        if pictures.showsSeveral {
            // Several shown read no file of their own: they follow theirs where they are now, kept as they show, and the
            // selection, read again there, shows them on.
            if let shown = path { path = ExplorerTabs.followMovedPath(shown, moves) }
            if let state = several {
                several = SeveralState(
                    selected: state.selected.map { ExplorerTabs.followMovedPath($0, moves) }, lead: path)
            }
            lookSeveral()
            refreshChrome()
            return
        }
        guard let old = filePath else { return }
        let new = ExplorerTabs.followMovedPath(old, moves)
        guard !samePath(new, old) else {
            // A link or an alias shown was renamed itself: its original stayed.
            if let shown = path, !samePath(shown, old) {
                let renamed = ExplorerTabs.followMovedPath(shown, moves)
                guard !samePath(renamed, shown) else { return }
                path = renamed
                refreshChrome()
                onMoved(shown, renamed)
            }
            return
        }
        guard file != nil else {
            // Still being read where it was: read where it is, the same file.
            if path.map({ samePath($0, old) }) == true { show(new) }
            return
        }
        let wasGone = gone != nil
        gone = nil
        fileMoved(from: old, to: new)
        // The file's identity is asked for where it is now: a disk without file ids knows it by its path alone.
        file?.identity = ViewerFileIdentity(path: new)
        guard wasGone else { return }
        if isDirty {
            conflictBarIfMade?.isHidden = true
            view.needsLayout = true
        } else {
            reload()
        }
    }

    /// The pictures shown beside the file (several shown together, Compare's candidate) renamed or moved by File
    /// Trail, or a folder they are in: each goes on where it is now, its zoom and place kept, its caption saying its
    /// new name. The window shows the selection under the new names next.
    private func followPicturesBeside(_ moves: [PathMove]) {
        guard pictures.showsSeveral || pictures.isComparing else { return }
        pictures.follow { ExplorerTabs.followMovedPath($0, moves) }
        labelPicture()
        lookSeveral()
        refreshChrome()
    }

    /// The file was moved or renamed: it is shown, read, watched and saved where it is now, its edits kept. A link or
    /// an alias shown keeps its own name: only its original moved.
    private func fileMoved(from old: String, to new: String) {
        let shownItself = path.map { samePath($0, old) } ?? false
        file?.path = new
        if shownItself {
            path = new
            if shownBody == .image { pictures.moved(from: old, to: new) }
        }
        stopWatching?()
        stopWatching = nil
        // Once it runs, the watch looks at the file's date: one changed meanwhile is read again.
        watch(new)
        refreshChrome()
        if shownItself { onMoved(old, new) }
    }

    private func keepMine() {
        conflictBarIfMade?.isHidden = true
        view.needsLayout = true
    }

    /// The file's text in place of the edits, as one change Undo takes back.
    private func useFileOnDisk() {
        conflictBarIfMade?.isHidden = true
        view.needsLayout = true
        guard let path = filePath else { return }
        let number = loadNumber
        let readFile = readFile
        Task { [weak self] in
            let file = await readFile(path)
            guard let self, number == self.loadNumber, case .text(let text, let format, _, _) = file.content else {
                return
            }
            self.format = format
            self.knownModified = file.modified
            let whole = NSRange(location: 0, length: self.textView.string.utf16.count)
            if self.textView.shouldChangeText(in: whole, replacementString: text) {
                self.textView.replaceCharacters(in: whole, with: text)
                self.textView.didChangeText()
            }
            self.savedText = NSString(string: text)
            self.isDirty = false
            self.refreshChrome()
        }
    }

    // MARK: Look

    private var appAppearance: ThemeAppearance { ChromeColors.appearance(of: view) }
    var currentTheme: TextViewerTheme { settings.theme(appAppearance: appAppearance) }

    private var typingAttributes: [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineHeightMultiple = 1.12
        return [
            .font: ThemeFonts.mono(settings.fontSize), .foregroundColor: NSColor(currentTheme.text),
            .paragraphStyle: paragraph,
        ]
    }

    func applyLook() {
        guard isViewLoaded else { return }
        let theme = currentTheme
        let textAppearance = NSAppearance(named: theme.appearance == .dark ? .darkAqua : .aqua)
        scrollView.appearance = textAppearance
        previewScroll.appearance = textAppearance
        message.appearance = textAppearance
        body.layer?.backgroundColor = NSColor(theme.background).cgColor
        textView.backgroundColor = NSColor(theme.background)
        scrollView.backgroundColor = NSColor(theme.background)
        textView.insertionPointColor = NSColor(theme.text)
        textView.selectionColor = NSColor(theme.selection)
        textView.foundMatchColor = NSColor(theme.findMatch)
        textView.currentLineColor = NSColor(theme.currentLine)
        textView.typingAttributes = typingAttributes
        if let storage = textView.textStorage, storage.length > 0 {
            storage.addAttributes(typingAttributes, range: NSRange(location: 0, length: storage.length))
        }
        ruler.backgroundColor = NSColor(theme.background)
        ruler.textColor = NSColor(theme.gutterText)
        ruler.font = ThemeFonts.mono(max(9, settings.fontSize - 2))
        scrollView.rulersVisible = settings.lineNumbers
        ruler.linesChanged()
        scrollView.tile()
        setWrapping(settings.wrapLines)
        previewView.backgroundColor = NSColor(theme.background)
        previewScroll.backgroundColor = NSColor(theme.background)
        message.theme = theme
        pictures.stage.background = pictureBackground.color
        cardIfMade?.background = pictureBackground
        updateFilmstripShown()
        updateChromeLook()
        coloring.theme = theme
        if !previewScroll.isHidden { renderPreview() }
        refreshChrome()
    }

    /// Long lines wrap at the visible width, or run on with a horizontal scroller. The text view's width is the
    /// scroll view's to set (`tile`), beside the line numbers: one set by hand ran under them.
    private func setWrapping(_ wraps: Bool) {
        guard let container = textView.textContainer else { return }
        scrollView.hasHorizontalScroller = !wraps
        textView.isHorizontallyResizable = !wraps
        textView.autoresizingMask = wraps ? [.width] : []
        container.widthTracksTextView = wraps
        container.containerSize = NSSize(
            width: wraps ? textView.bounds.width : CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        scrollView.tile()
    }

    // MARK: Header and footer

    /// Compare's candidate or the picture the zoom acts on among several shown zoomed, or moved: the bars follow once
    /// the zoom they say changed, not at every step of a drag or a pinch.
    private func toldPictureZoomed() {
        if zoomPercent != zoomPercentShown { refreshChrome() }
    }

    func refreshChrome() {
        guard isViewLoaded else { return }
        let percent = zoomPercent
        zoomPercentShown = percent
        // In Compare, the candidate: the file the arrows step, whose place among the folder's files the bar says; each
        // panel says which is the select. With several shown, the lead, as for one file.
        let name = comparePath.map(NodePath.basename) ?? fileName ?? ""
        // The tags of the item named: the lead among several shown, the candidate in Compare, whose panels each say
        // their own.
        let tags = targetPath.map(tagsOf) ?? (colors: [], names: [])
        shownCanFollow = canFollow()
        header.update(
            ViewerHeaderView.State(
                name: name, follows: follows, isText: isText, canEdit: canEdit,
                isEditing: isEditing, isDirty: isDirty, hasPreview: isText && language.hasPreview,
                showsPreview: showsPreview, languageID: language.id,
                position: position.map {
                    ViewerHeaderView.Position(index: $0.index, count: $0.count, ofSelection: positionIsOfSelection)
                },
                kind: shownKind, settings: settings, zoom: isText ? nil : zoomSteps,
                zoomPresets: zoomPresetsShown, canFind: canFind,
                keys: ViewerHeaderView.Keys(
                    save: keyLabel(.saveViewerFile), next: keyLabel(.nextViewerFile),
                    previous: keyLabel(.previousViewerFile),
                    zoom: Dictionary(
                        uniqueKeysWithValues: ViewerZoom.allCases.compactMap { zoom in
                            keyLabel(zoom.command).map { (zoom, $0) }
                        }), tools: pictureToolKeys), pictureBar: pictureBar, tools: pictureMenuTools,
                pictureMenu: showsPictureMenu,
                filmstrip: ViewerHeaderView.Tool(enabled: filmstripApplies, on: settings.pictureTools.filmstrip),
                showsNextAfterTagKey: showsNextAfterTagKey, opensInEditor: opensInEditor,
                rawFiles: settings.rawFiles, zoomPercent: percent,
                canFollow: shownCanFollow, tags: tags.colors, tagNames: tags.names, rating: namedRating))
        refreshFooter()
        onStateChange()
        view.needsLayout = true
    }

    /// A file is to show and isn't read yet.
    var isReadingFile: Bool { file == nil && path != nil && !pictures.showsSeveral }

    /// How long what was said of the file before stays while the next is read: past it, a slow read leaves the line
    /// empty rather than saying what the file before was.
    static let statusHoldTime: Duration = .milliseconds(400)
    /// The read whose wait holds the line, and whether that wait has run past `statusHoldTime`.
    private var statusHold: (load: Int, over: Bool)?

    private func refreshFooter() {
        guard isViewLoaded else { return }
        // A step to the next file says nothing of it until it is read, a few milliseconds: what was said of the one
        // before stays meanwhile, so the status bar doesn't blink to the folder's line and back at every step (the
        // owner, 2026-12-05).
        if isReadingFile, lastStatus?.isEmpty == false {
            if statusHold?.load != loadNumber {
                let number = loadNumber
                statusHold = (number, false)
                Task { [weak self] in
                    try? await Task.sleep(for: Self.statusHoldTime)
                    guard let self, self.statusHold?.load == number else { return }
                    self.statusHold?.over = true
                    self.refreshFooter()
                }
            }
            if statusHold?.over == false { return }
        } else {
            statusHold = nil
        }
        var parts: [String] = []
        if isText {
            let text = textView.string as NSString
            let location = min(textView.selectedRange().location, text.length)
            let line = coloring.line(at: location)
            let column = location - coloring.lineStarts[line] + 1
            if isEditing || textView.selectedRange().length > 0 || location > 0 {
                parts.append("Ln \(line + 1), Col \(column)")
            }
            // Counted as Info counts them: a line break ends a line, and a last line with no break counts, so a file
            // that ends with a break has no empty line after it, and an empty file has none.
            var lines = coloring.lineStarts.count
            if text.length == 0 || text.character(at: text.length - 1) == 10 { lines -= 1 }
            parts.append(lines == 1 ? "1 line" : "\(FormatLocale.count(lines)) lines")
            parts.append(language.name)
            parts.append(format.encodingName)
            if lines > 0 { parts.append(format.lineEnding.rawValue) }
            if let indentation { parts.append(indentation.label) }
            if !coloring.colorsOn, language.grammar.colors { parts.append("Colors off for a file this large") }
        } else if isOtherContent {
            if pageCount > 0, let index = pageIndex {
                let noun = showsSlides ? "Slide" : "Page"
                parts.append("\(noun) \(FormatLocale.count(index + 1)) of \(FormatLocale.count(pageCount))")
            }
            // In Compare, of the candidate, whose name the bar says, as its tags are.
            let picture =
                pictures.leadSlot?.imageView ?? (comparePath == nil ? imageView : pictures.candidate.imageView)
            if shownBody == .image, picture.image != nil {
                let size = picture.pixelSize
                parts.append("\(FormatLocale.count(Int(size.width))) × \(FormatLocale.count(Int(size.height)))")
            }
            if let percent = zoomPercent { parts.append("\(percent)%") }
            if shownBody == .image, let note = pictures.focusNote { parts.append(note) }
            if shownBody == .image, let note = pictures.walkNote { parts.append(note) }
        } else if severalLead != nil {
            // With several shown, of the lead, whose name the bar says: a picture's pixels and zoom.
            if let picture = pictures.leadSlot?.imageView, picture.image != nil {
                let size = picture.pixelSize
                parts.append("\(FormatLocale.count(Int(size.width))) × \(FormatLocale.count(Int(size.height)))")
                if let percent = zoomPercent { parts.append("\(percent)%") }
                if let note = pictures.focusNote { parts.append(note) }
                if let note = pictures.walkNote { parts.append(note) }
            }
        }
        // No size and no count: the status bar's right side, the selection's, has them, as in every view (the owner,
        // 2026-12-05).
        let status = parts.joined(separator: " · ")
        if status != lastStatus {
            lastStatus = status
            onStatusChange(status)
        }
    }

    /// The zoom the bars were last told, in whole percent.
    private var zoomPercentShown: Int?

    /// The zoom of a PDF, a picture or a document, for the bottom bar.
    private var zoomPercent: Int? {
        // In Compare, the candidate's, whose name, pixels and size the bars say: the two are zoomed by the share of
        // each picture, so their scales differ.
        // Over several, the picture the zoom acts on: the lead, or the first drawn where the lead is no picture.
        let picture =
            pictures.showsSeveral
            ? pictures.zoomTarget?.imageView ?? imageView
            : comparePath == nil ? imageView : pictures.candidate.imageView
        let scale: CGFloat? =
            switch shownBody {
            case .pdf: pdfView.document == nil ? nil : pdfView.scaleFactor
            case .image: picture.image == nil ? nil : picture.scale
            case .quickLook: quickLook.zoom
            default: nil
            }
        return scale.map { Int(($0 * 100).rounded()) }
    }

    // MARK: Full screen

    /// In full screen, a picture in a pane alone has the screen to itself: its bar and the filmstrip hide until the
    /// pointer nears the top or the foot of the viewer, and the window's toolbar hides with the menu bar, as the
    /// system hides them. The keys work as ever.
    func updateFullScreenBars(pointer: NSPoint? = nil) {
        guard isViewLoaded, let window = view.window else { return }
        let fullScreen = isInFullScreen(window) && showsPicture && hasScreenToItself()
        Self.autoHidesToolbar(fullScreen)
        var hidden = fullScreen
        if fullScreen, let pointer {
            let near = ViewerHeaderView.height + 16
            hidden = pointer.y > near && pointer.y < view.bounds.height - FilmstripView.height - 16
        } else if fullScreen {
            hidden = barsHidden
        }
        guard hidden != barsHidden || header.isHidden != hidden else { return }
        barsHidden = hidden
        header.isHidden = hidden
        updateFilmstripShown()
        view.needsLayout = true
    }

    @objc private func fullScreenChanged(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === view.window else { return }
        updateFullScreenBars()
        updateChromeLook()
    }

    /// The window lost the keyboard, or another picture shows: the mouse held on a picture (one of several too) lets go, as
    /// if released now.
    func letGoOfHolds() {
        // An area being drawn ends where it is, as a hold lets go.
        pictures.main.panel.area.cancelDrag()
        imageView.letGoOfHold()
        pictures.candidate.imageView.letGoOfHold()
        for slot in pictures.severalSlots { slot.imageView.letGoOfHold() }
    }

    /// Whether the bars take the dark look (the owner, 2026-12-03): over a picture, or the card of a file without one,
    /// on Neutral Grey or Black, and over a picture in full screen, so the picture isn't framed by light bars; the
    /// theme's over text, a PDF, a document and on Window.
    var chromeIsDark: Bool {
        guard isViewLoaded else { return false }
        if shownBody == .image || shownBody == .card, pictureBackground.wantsLightText { return true }
        guard shownBody == .image, let window = view.window else { return false }
        return isInFullScreen(window)
    }

    /// The bar, the filmstrip and the find bar take the look `chromeIsDark` says, and the pane's status bar is told.
    func updateChromeLook() {
        guard isViewLoaded else { return }
        let dark = chromeIsDark
        guard dark != chromeDark else { return }
        chromeDark = dark
        let look = dark ? NSAppearance(named: .darkAqua) : nil
        for bar in [header, filmstrip, findBarIfMade].compactMap({ $0 }) as [NSView] { bar.appearance = look }
        onChromeLookChange(dark)
    }

    override func viewDidDisappear() {
        super.viewDidDisappear()
        // The toolbar shows again once no picture has the screen.
        if barsHidden || header.isHidden { Self.autoHidesToolbar(false) }
    }

    /// The system hides the toolbar of a window in full screen with the menu bar, while a picture has the screen.
    private static func autoHidesToolbar(_ hides: Bool) {
        var options = NSApp.presentationOptions
        guard options.contains(.fullScreen), options.contains(.autoHideMenuBar),
            options.contains(.autoHideToolbar) != hides
        else { return }
        if hides { options.insert(.autoHideToolbar) } else { options.remove(.autoHideToolbar) }
        NSApp.presentationOptions = options
    }

    private func layoutViews() {
        let bounds = view.bounds
        let headerHeight = barsHidden ? 0 : ViewerHeaderView.height
        header.frame = NSRect(x: 0, y: 0, width: bounds.width, height: ViewerHeaderView.height)
        var top = headerHeight
        if let conflictBar = conflictBarIfMade, !conflictBar.isHidden {
            conflictBar.frame = NSRect(x: 0, y: top, width: bounds.width, height: ViewerConflictBar.height)
            top += ViewerConflictBar.height
        }
        if let findBar = findBarIfMade, !findBar.isHidden {
            findBar.frame = NSRect(x: 0, y: top, width: bounds.width, height: ViewerFindBar.height)
            top += ViewerFindBar.height
        }
        let strip = filmstrip.isHidden ? 0 : FilmstripView.height
        let bodyHeight = max(0, bounds.height - top - strip)
        body.frame = NSRect(x: 0, y: top, width: bounds.width, height: bodyHeight)
        filmstrip.frame = NSRect(x: 0, y: top + bodyHeight, width: bounds.width, height: FilmstripView.height)
        let parts: [NSView?] = [
            scrollView, previewScroll, message, quickLook, pdfViewIfMade, pictures.stage, mediaViewIfMade, cardIfMade,
        ]
        for child in parts.compactMap({ $0 }) {
            child.frame = body.bounds
        }
        scrollView.tile()
        // A document at its page's width stays so, as a PDF's pages do.
        if shownBody == .quickLook, documentFitsWidth, !quickLook.isHidden, let fit = quickLook.fitZoom,
            let zoom = quickLook.zoom, abs(zoom - fit) > 0.001
        {
            _ = quickLook.setZoom(fit)
            refreshChrome()
        }
        // What is on screen once the text has its size: a first layout may have shown none of it.
        coloring.colorVisible()
    }
}

extension SyntaxGrammar {
    /// Whether the grammar colors anything.
    var colors: Bool {
        if case .plain = self { return false }
        return true
    }
}

extension NSView {
    /// The viewer's root this view is in, or itself; nil outside a viewer.
    var enclosingViewer: ViewerRootView? {
        var view: NSView? = self
        while let each = view {
            if let root = each as? ViewerRootView { return root }
            view = each.superview
        }
        return nil
    }
}

/// The viewer's root: flipped, and laid out by its controller. It takes the viewer's own keys while the keyboard is
/// in the viewer, before the menu bar sees them.
/// What shows the file, under the bar: a right-click on what has no menu of its own (a picture, a scroller, a
/// message) has the file's.
final class ViewerBodyView: NSView {
    var onMenu: (NSEvent) -> NSMenu? = { _ in nil }

    override func menu(for event: NSEvent) -> NSMenu? { onMenu(event) }
}

final class ViewerRootView: NSView {
    var onLayout: () -> Void = {}
    var onKey: (NSEvent) -> Bool = { _ in false }
    /// The pointer moved over the viewer, to the point in it: bars hidden in full screen show near it.
    var onMouseMoved: (NSPoint) -> Void = { _ in }
    /// The pointer left the viewer.
    var onMouseExited: () -> Void = {}
    private var tracking: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseMoved(with event: NSEvent) {
        onMouseMoved(convert(event.locationInWindow, from: nil))
        super.mouseMoved(with: event)
    }

    override func mouseExited(with event: NSEvent) {
        onMouseExited()
        super.mouseExited(with: event)
    }
    /// Esc and Tab while the viewer itself has the keyboard, with no text shown, or from its preview.
    var onCancel: () -> Bool = { false }
    var onTab: () -> Void = {}
    var onFocusChange: () -> Void = {}
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became { onFocusChange() }
        return became
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned { onFocusChange() }
        return resigned
    }

    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection([.command, .option, .control])
        switch event.charactersIgnoringModifiers?.unicodeScalars.first?.value {
        case 0x09 where flags.isEmpty, 0x19 where flags.isEmpty: onTab()
        case 0x1B where flags.isEmpty: cancelOperation(nil)
        default: super.keyDown(with: event)
        }
    }

    override func cancelOperation(_ sender: Any?) {
        if onCancel() { return }
        super.cancelOperation(sender)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let responder = window?.firstResponder as? NSView, responder.isDescendant(of: self), onKey(event) {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func layout() {
        super.layout()
        onLayout()
    }
}

#if DEBUG
    extension TextViewerController {
        /// What the viewer draws now, in a line, for `ViewerOpeningProbe`.
        var probeState: String {
            let picture = pictures.main.drawn.map { "\($0.image.width)x\($0.image.height)" } ?? "none"
            // The parts made when first needed are read as made, so a probe makes none.
            let views: [(String, NSView?)] = [
                ("text", scrollView), ("preview", previewScroll), ("message", message), ("stage", pictures.stage),
                ("card", cardIfMade), ("pdf", pdfViewIfMade), ("media", mediaViewIfMade), ("quickLook", quickLook),
            ]
            let shown = views.filter { $0.1?.isHidden == false }.map(\.0)
            return [
                "body \(shownBody) visible [\(shown.joined(separator: ","))]",
                "bodyBG \(ViewerOpeningProbe.hex(body.layer?.backgroundColor.flatMap(NSColor.init(cgColor:))))",
                "stageBG \(ViewerOpeningProbe.hex(pictures.stage.background))",
                "picture \(picture) at \(ViewerOpeningProbe.rect(imageView.convert(imageView.pictureFrame, to: view)))",
                "bar tools \(pictureBar != nil) header \(header.isHidden ? "hidden" : "shown")",
                "status \(lastStatus ?? "-")",
                "strip \(filmstrip.probeState) at y \(Int(filmstrip.frame.minY))",
                "bodyFrame \(ViewerOpeningProbe.rect(body.frame))",
            ].joined(separator: " | ")
        }
    }
#endif
