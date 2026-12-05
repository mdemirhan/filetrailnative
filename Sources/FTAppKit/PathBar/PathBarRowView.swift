// The path bar, its editor and the status text
import AppKit
import FTFileSystem
import FTFoundation

/// The status bar under the content and the Info panel: 28 tall with a line on top, the path bar on its left and the status
/// text on its right.
final class PathBarRowView: NSView {
    /// The row's height: a large control's, 28.
    static var height: Double { WindowMetrics.standard.controlHeights.large }
    /// Padding: 10 on each side.
    static let paddingInline = InfoMetrics.pathRowPaddingInline

    /// Opaque: the path bar lies over the bottom of the content and the Info panel.
    private let backdrop = ContentBackdrop()
    let status = TextBoxField(labelWithString: "")
    /// While the Viewer view shows a file: the file's line, language and format in place of the folder's path,
    /// its count and its size, the bar's room going to what is said of the file, but for the Viewer's options and the
    /// folder view's symbol at the right end, as in every view (the owner, 2026-12-05: a change made in the Viewer is
    /// the folder view's; the options as a preview view has them). Empty while the Viewer's next file is read past a
    /// moment: the folder's line doesn't show between two files.
    var fileStatus: String? {
        didSet {
            guard fileStatus != oldValue else { return }
            if fileStatus != nil, isEditing { endEditing(restoreFocus: false) }
            let showsFile = fileStatus != nil
            pathBar.isHidden = showsFile || isEditing
            status.isHidden = showsFile || isEditing
            if showsFile { for view in afterStatus { view.isHidden = true } }
            sizeSlider.isHidden = showsFile || !showsSizeSlider || isEditing
            previewOptions.isHidden = previewLook == nil || isEditing
            sizeLabel.isHidden = showsFile || sizeLabel.isHidden
            folderViewButton.isHidden = folderViewMark == nil || isEditing
            fileStatusLabel.isHidden = !showsFile
            fileStatusLabel.stringValue = fileStatus ?? ""
            needsLayout = true
        }
    }
    private let fileStatusLabel = TextBoxField(labelWithString: "")
    /// The view's size at the right of the bar: the Icons view's icon size, the Compact List's column width. The
    /// content pane sets its range and value for the view on screen.
    let sizeSlider = NSSlider(value: 0, minValue: 0, maxValue: 1, target: nil, action: nil)
    /// The slider moved to a value; `done` once it is let go, or when a click or a key set it.
    var onSizeSlide: (Double, Bool) -> Void = { _, _ in }
    var showsSizeSlider = false {
        didSet {
            guard showsSizeSlider != oldValue else { return }
            sizeSlider.isHidden = !showsSizeSlider || isEditing
            hideSizeValue(animated: false)
            needsLayout = true
        }
    }
    static let sizeSliderWidth = 96.0
    /// The preview view's options (its captions and how it shows sidecars), left of the slider while it shows; nil in
    /// the other views.
    let previewOptions = PreviewOptionsButton()
    var previewLook: PreviewLook? {
        didSet {
            guard previewLook != oldValue else { return }
            if let previewLook { previewOptions.look = previewLook }
            previewOptions.isHidden = previewLook == nil || isEditing
            needsLayout = true
        }
    }
    /// Captions chosen in the bar.
    var onPreviewLook: (PreviewLook) -> Void = { _ in }
    /// How the pane shows sidecar files, which the options check.
    var sidecarMode = SidecarMode.files {
        didSet { previewOptions.sidecarMode = sidecarMode }
    }
    /// A way of showing sidecars chosen in the bar.
    var onSidecarMode: (SidecarMode) -> Void = { _ in }
    /// The size the slider sets, in points ("64 pt"): it shows over the status text while the slider moves, and fades
    /// shortly after it stops.
    let sizeLabel = TextBoxField(labelWithString: "")
    /// How long the size stays after the slider last moved, in seconds.
    static let sizeValueLinger: TimeInterval = 1.2
    private var sizeValueHide: TimerToken?
    /// What waits out `sizeValueLinger`; tests move it by hand.
    var timers: any TimerScheduling = TaskTimerScheduler()
    var sizeValue = 0 {
        didSet {
            guard sizeValue != oldValue else { return }
            sizeLabel.stringValue = sizeText(sizeValue)
            needsLayout = true
        }
    }
    /// How the size reads: points, or the Previews view's count of previews.
    var sizeText: (Int) -> String = { "\($0) pt" } {
        didSet {
            sizeLabel.stringValue = sizeText(sizeValue)
            needsLayout = true
        }
    }
    /// The gap between the size and its slider.
    static let sizeLabelGap = 6.0

    /// What the path keeps before the controls beside the slider give way: this many points, or this share of the
    /// room, whichever is more.
    static let pathKeeps = 160.0
    static let pathKeepsShare = 0.3
    /// The status text as the pane gives it: the count, and what stands in the size's place.
    struct StatusLine: Equatable {
        /// The count, and what is said with it ("7 items · 6 with sidecars").
        var text: String
        var size: StatusSizeSlot?
        /// What Calculate size measures, said in its tooltip.
        var calculateTooltip = "Calculate Size"
        /// The room left on the disk ("1.3 TB available"), after the size: the first of the details to give way.
        var available: String?
        /// Whose size the place says: what stood there stays through a measurement's first moment only for the same.
        var sizeOf: StatusSizeOf?
    }

    /// Whose size the status bar's place says: the folder on screen, or the items selected, each path told apart byte
    /// for byte, as two names that differ only in how an accent is spelled are two items.
    enum StatusSizeOf: Equatable {
        case folder(DiskPath)
        case items(Set<DiskPath>)
    }

    /// The status text; it shows whole, its first part, or not at all, as the room allows. The size's place has its
    /// control after it (Calculate size, the refresh button, Stop) while the text shows whole.
    var statusLine = StatusLine(text: "") {
        didSet {
            guard statusLine != oldValue else { return }
            switch statusLine.size {
            case .calculating?:
                // What stood there stays for the same items only.
                if settled?.sizeOf != statusLine.sizeOf { settled = nil }
            case let size?:
                settled = (statusLine.sizeOf, size)
            case nil:
                settled = nil
            }
            var measuring = false
            if case .calculating? = statusLine.size { measuring = true }
            calculatingShown.update(active: measuring, delay: InfoMetrics.calculatingDelay)
            // Whole at once; the layout shortens it where the room is short.
            status.stringValue = Self.statusForms(statusLine.text, sizePlace: shownSize?.place).full
            availableField.stringValue = statusLine.available.map { " · " + $0 } ?? ""
            if case .calculating(let waiting)? = statusLine.size { stopButton.isWaiting = waiting }
            if case .calculate(let failure)? = statusLine.size {
                calculateLink.toolTip =
                    failure.map { "Couldn\u{2019}t calculate: \($0)" } ?? statusLine.calculateTooltip
            }
            needsLayout = true
        }
    }
    /// Calculate size, the refresh button and Stop: what the size's place offers.
    var onCalculateSize: () -> Void = {}
    var onRecalculateSize: () -> Void = {}
    var onStopSize: () -> Void = {}
    let calculateLink = TextLinkView(identifier: "statusBar.calculate")
    let refreshButton = InfoIconButton(
        glyph: .refresh, iconSize: PathBarRowView.refreshIconSize, cornerRadius: 0,
        identifier: "statusBar.refresh", label: "Recalculate folder size")
    /// A measurement under way, and Stop: in the refresh button's place, as large.
    let stopButton = SizeStopRing(diameter: SizeStopRing.arrowDiameter, identifier: "statusBar.stop")
    /// The room left on the disk, after the size and its control.
    let availableField = TextBoxField(labelWithString: "")
    /// The status text as it shows, with Calculate size and the room left where they show ("12 items · Calculate size
    /// · 1.3 TB available").
    var shownStatusText: String {
        var text = status.isHidden ? "" : status.stringValue
        if !calculateLink.isHidden { text += " " + calculateLink.text }
        if !availableField.isHidden { text += availableField.stringValue }
        return text
    }

    /// What follows the status text (the size's control and the room left), fading and hiding with it.
    private var afterStatus: [NSView] { [calculateLink, refreshButton, stopButton, availableField] }
    /// A measurement shows (the stop ring, after the size or Calculate size that stood there) once it has run
    /// `InfoMetrics.calculatingDelay`, so a quick one shows only its size.
    private let calculatingShown = DelayedFlag()
    /// The refresh button's box and its arrow, and the gap before it and Stop.
    static let refreshWidth = 14.0
    static let refreshIconSize = 11.0
    static let sizeControlGap = 4.0
    /// The slider gave way in a narrow pane: the size it would show doesn't show either.
    private(set) var sliderGaveWay = false

    /// The status text whole, with what its size's place says after it (`sizePlace`: " · 2.4 MB", or " ·" before
    /// Calculate size), and its first part ("3 of 12 selected").
    static func statusForms(_ text: String, sizePlace: String? = nil) -> (full: String, short: String) {
        let short = text.components(separatedBy: " · ").first ?? text
        return (text + (sizePlace ?? ""), short)
    }

    private enum SizeControl { case calculate, refresh, stop }

    /// What the size's place shows: its text after the count's dot, and the control after it.
    private struct ShownSize {
        var text: String?
        var control: SizeControl?

        var place: String { text.map { " · " + $0 } ?? " ·" }
    }

    /// What stood in the size's place last, other than a measurement, and for whose size.
    private var settled: (sizeOf: StatusSizeOf?, slot: StatusSizeSlot)?

    /// What the size's place shows now. While the same folder or selection is measured, what stood there stays and
    /// only the control after it changes, so the line doesn't move (the owner, 2026-12-03). For the measurement's
    /// first `InfoMetrics.calculatingDelay` the size or Calculate size shows as it was, with its refresh button or
    /// link, so a quick one shows only its new size; clicked again then, it joins the measurement under way and starts
    /// nothing (`WindowFolderSizes.calculate`). After that moment, the size it had, or Calculate size as plain text
    /// where it had none, with the turning stop ring in place of its control. Other items, which showed nothing before,
    /// show nothing for that first moment, then Calculate size as plain text with the stop ring.
    private var shownSize: ShownSize? {
        guard let size = statusLine.size else { return nil }
        guard case .calculating = size else { return Self.shown(size) }
        let held = settled?.slot
        guard calculatingShown.value else { return held.map(Self.shown) }
        if case .size? = held { return ShownSize(text: held?.text, control: .stop) }
        return ShownSize(text: calculateLink.text, control: .stop)
    }

    /// What stands in the size's place for a size, Calculate size, or (unheld) a measurement.
    private static func shown(_ size: StatusSizeSlot) -> ShownSize {
        switch size {
        case .size(_, let canRefresh): ShownSize(text: size.text, control: canRefresh ? .refresh : nil)
        case .calculate: ShownSize(text: nil, control: .calculate)
        case .calculating: ShownSize(text: nil, control: .stop)
        }
    }

    /// The room a control takes after the status text, its gap included.
    private func sizeControlWidth(_ control: SizeControl?) -> Double {
        switch control {
        case .calculate?: textExtent(" ", calculateLink.font) + calculateLink.naturalWidth
        case .refresh?: Self.sizeControlGap + Self.refreshWidth
        case .stop?: Self.sizeControlGap + Self.refreshWidth
        case nil: 0
        }
    }

    /// The widths of what gives way, nil once it has (or isn't there), and the room they take together.
    struct GiveWay {
        var options: Double?
        var slider: Double?
        var gap: Double

        var width: Double { [options, slider].compactMap { $0 }.reduce(0) { $0 + $1 + gap } }
    }

    /// While the slider's size shows in place of the status text, the text's controls are faded out: unseen, they take
    /// no click (it goes to the bar), until the size goes again.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        guard let hit, !sizeLabel.isHidden, afterStatus.contains(where: { hit === $0 || hit.isDescendant(of: $0) })
        else { return hit }
        return self
    }

    /// The size shows, in place of the status text, until the slider has been still for `sizeValueLinger`; not while
    /// the slider has given way to the path and the count.
    func flashSizeValue() {
        guard !sliderGaveWay else { return }
        sizeValueHide?.cancel()
        sizeLabel.isHidden = false
        sizeLabel.alphaValue = 1
        for view in [status] + afterStatus { view.alphaValue = 0 }
        sizeValueHide = timers.schedule(after: Self.sizeValueLinger) { [weak self] in
            self?.hideSizeValue(animated: true)
        }
    }

    func hideSizeValue(animated: Bool) {
        sizeValueHide?.cancel()
        sizeValueHide = nil
        guard !sizeLabel.isHidden else {
            for view in [status] + afterStatus { view.alphaValue = 1 }
            return
        }
        guard animated else {
            sizeLabel.isHidden = true
            for view in [status] + afterStatus { view.alphaValue = 1 }
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            sizeLabel.animator().alphaValue = 0
            for view in [status] + afterStatus { view.animator().alphaValue = 1 }
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.sizeValueHide == nil else { return }
                self.sizeLabel.isHidden = true
            }
        }
    }
    /// How the folder's view shows beside the status text (View ▸ Folder View): in the accent when it is the folder's
    /// own, grey when it comes from a folder above, faint when the folder has none (it opens Folder View Options all
    /// the same), with a dot while something of it is unsaved.
    struct FolderViewMark: Equatable {
        enum Whose: Equatable {
            case noView, own, above
        }

        var whose: Whose
        var changed: Bool
        var tooltip: String
    }

    /// Nil: no folder is shown (search results, a pane that let go of its folder), and nothing shows.
    var folderViewMark: FolderViewMark? {
        didSet {
            guard folderViewMark != oldValue else { return }
            folderViewButton.mark = folderViewMark
            folderViewButton.isHidden = folderViewMark == nil || isEditing
            needsLayout = true
        }
    }
    /// The folder view's symbol was clicked.
    var onFolderViewClick: (NSView) -> Void = { _ in }
    let folderViewButton = FolderViewButton()
    /// The symbol's width.
    static let folderViewWidth = 18.0

    let pathBar = PathBarView()
    let editor = PathEditorView()
    private let folderMenu = PathFolderMenuController()
    private var interceptor: Int?
    private weak var interceptedWindow: NSWindow?
    /// Whether the window heard the pointer move before the bar expanded, to go back to once it folds.
    private var windowAcceptedMouseMoves = false

    /// The path the bar shows (the folder on screen).
    var path = "" {
        didSet {
            guard path != oldValue else { return }
            pathBar.cancelPendingClick()
            pathBar.setExpanded(false)
            folderMenu.close()
            if isEditing { endEditing(restoreFocus: false) }
            showSegments()
        }
    }

    /// What the startup disk is called.
    var startupDiskName: () -> String = { VolumePaths.defaultStartupDiskName }

    private(set) var isEditing = false
    var onNavigate: (String) -> Void = { _ in }
    /// Opens a path typed in the editor, which may spell a folder any way; without it a typed path goes to
    /// `onNavigate` as a path of the bar's own does.
    var onTyped: ((String) -> Void)?
    var onOpenInNewTab: (String) -> Void = { _ in }
    var onFocusContent: () -> Void = {}
    var requestFolders: (@MainActor (String) async throws -> [PathbarFolder])? {
        didSet { pathBar.hasFolderMenus = requestFolders != nil }
    }
    var requestSuggestions: @MainActor (String) async -> [PathSuggestionRow] {
        get { editor.requestSuggestions }
        set { editor.requestSuggestions = newValue }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        setAccessibilityIdentifier("pathBarRow")
        backdrop.isLifted = true
        addSubview(backdrop)
        status.font = tabularFont(DesignTokens.typeScale.small)
        status.alignment = .left
        status.lineBreakMode = .byTruncatingTail
        status.setAccessibilityIdentifier("statusBar")
        sizeSlider.controlSize = .small
        sizeSlider.isContinuous = true
        sizeSlider.isHidden = true
        sizeSlider.setAccessibilityIdentifier("statusBar.sizeSlider")
        sizeSlider.target = self
        sizeSlider.action = #selector(sizeSlid(_:))
        sizeLabel.font = tabularFont(DesignTokens.typeScale.small)
        sizeLabel.alignment = .right
        sizeLabel.isHidden = true
        sizeLabel.setAccessibilityIdentifier("statusBar.sizeValue")
        addSubview(pathBar)
        addSubview(status)
        availableField.font = status.font
        availableField.alignment = .left
        availableField.lineBreakMode = .byTruncatingTail
        availableField.setAccessibilityIdentifier("statusBar.available")
        calculateLink.text = "Calculate size"
        calculateLink.font = status.font ?? tabularFont(DesignTokens.typeScale.small)
        calculateLink.onClick = { [weak self] in
            self?.onCalculateSize()
            self?.onFocusContent()
        }
        refreshButton.tooltip = "Calculate Size Again"
        refreshButton.normalColor = { $0.palette.textDim }
        refreshButton.hoverColor = { $0.accent.solid }
        refreshButton.onClick = { [weak self] in
            self?.onRecalculateSize()
            self?.onFocusContent()
        }
        stopButton.onClick = { [weak self] in
            self?.onStopSize()
            self?.onFocusContent()
        }
        for view in afterStatus {
            view.isHidden = true
            addSubview(view)
        }
        calculatingShown.onChange = { [weak self] in self?.needsLayout = true }
        fileStatusLabel.font = tabularFont(DesignTokens.typeScale.small)
        fileStatusLabel.lineBreakMode = .byTruncatingTail
        fileStatusLabel.isHidden = true
        fileStatusLabel.setAccessibilityIdentifier("pathBarRow.fileStatus")
        addSubview(fileStatusLabel)
        addSubview(sizeSlider)
        addSubview(sizeLabel)
        previewOptions.isHidden = true
        // The bar's controls never take the keyboard (with Full Keyboard Access a click would give it them, and the
        // list's arrows would then move the slider), and using one gives it to the pane's list, as a click on the
        // bar does: the list keeps the keyboard.
        for control in [
            sizeSlider, previewOptions.button, folderViewButton,
        ] as [NSControl] {
            control.refusesFirstResponder = true
        }
        previewOptions.onLook = { [weak self] look in
            self?.onPreviewLook(look)
            self?.onFocusContent()
        }
        previewOptions.onSidecarMode = { [weak self] mode in
            self?.onSidecarMode(mode)
            self?.onFocusContent()
        }
        addSubview(previewOptions)
        folderViewButton.isHidden = true
        folderViewButton.setAccessibilityIdentifier("statusBar.folderView")
        folderViewButton.target = self
        folderViewButton.action = #selector(folderViewClicked(_:))
        addSubview(folderViewButton)
        addSubview(editor)
        editor.isHidden = true
        showSegments()
        pathBar.onNavigate = { [weak self] in self?.onNavigate($0) }
        pathBar.onOpenInNewTab = { [weak self] in self?.onOpenInNewTab($0) }
        pathBar.onEdit = { [weak self] in self?.beginEditing() }
        pathBar.onPress = { [weak self] in self?.onFocusContent() }
        pathBar.onExpandedChange = { [weak self] expanded in self?.expandedChanged(expanded) }
        pathBar.onSeparator = { [weak self] parent, active, button in
            guard let self, let request = self.requestFolders else { return }
            self.folderMenu.toggle(from: button, parent: parent, active: active.path, request: request)
        }
        folderMenu.onNavigate = { [weak self] path in
            self?.pathBar.setExpanded(false)
            self?.onNavigate(path)
        }
        editor.onSubmit = { [weak self] target in
            guard let self else { return }
            // The field holding the keyboard goes: the list takes it, as on Esc, and keeps it if the path leads
            // nowhere.
            self.endEditing(restoreFocus: true)
            (self.onTyped ?? self.onNavigate)(target)
        }
        editor.onClose = { [weak self] in self?.endEditing(restoreFocus: true) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    /// The startup disk was renamed: the segments say its new name.
    func namesChanged() {
        showSegments()
    }

    private func showSegments() {
        let name = startupDiskName()
        let home = DiskPath.home.string
        pathBar.startupDiskName = name
        pathBar.homePath = home
        pathBar.segments = PathBarModel.segments(path, homePath: home, startupDiskName: name)
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsLayout = true
    }

    @objc private func folderViewClicked(_ sender: NSButton) {
        onFolderViewClick(sender)
    }

    @objc private func sizeSlid(_ slider: NSSlider) {
        let dragging = NSApp.currentEvent?.type == .leftMouseDragged
        onSizeSlide(slider.doubleValue, !dragging)
        flashSizeValue()
        // Let go: the keyboard is the list's, as after any use of the bar.
        if !dragging { onFocusContent() }
    }

    // MARK: Editing

    func beginEditing() {
        guard !isEditing, fileStatus == nil else { return }
        isEditing = true
        folderMenu.close()
        pathBar.isHidden = true
        status.isHidden = true
        for view in afterStatus { view.isHidden = true }
        sizeSlider.isHidden = true
        previewOptions.isHidden = true
        folderViewButton.isHidden = true
        hideSizeValue(animated: false)
        editor.isHidden = false
        needsLayout = true
        layoutSubtreeIfNeeded()
        editor.open(currentPath: path)
    }

    private func endEditing(restoreFocus: Bool) {
        guard isEditing else { return }
        isEditing = false
        editor.close()
        editor.isHidden = true
        pathBar.isHidden = false
        status.isHidden = false
        sizeSlider.isHidden = !showsSizeSlider
        previewOptions.isHidden = previewLook == nil
        folderViewButton.isHidden = folderViewMark == nil
        needsLayout = true
        if restoreFocus { onFocusContent() }
    }

    // MARK: The expanded bar folds back

    private func expandedChanged(_ expanded: Bool) {
        guard let window else { return }
        if expanded {
            // The window hears the pointer move while the bar is expanded, to fold it once the pointer leaves.
            if interceptor == nil { windowAcceptedMouseMoves = window.acceptsMouseMovedEvents }
            window.acceptsMouseMovedEvents = true
            interceptedWindow = window
            interceptor = WindowEventRouting.add(window) { [weak self] event in
                MainActor.assumeIsolated { self?.watch(event) ?? false }
            }
        } else if let interceptor, let interceptedWindow {
            WindowEventRouting.remove(interceptor, from: interceptedWindow)
            self.interceptor = nil
            interceptedWindow.acceptsMouseMovedEvents = windowAcceptedMouseMoves
        }
    }

    private func watch(_ event: NSEvent) -> Bool {
        guard pathBar.expanded else { return false }
        switch event.type {
        case .mouseMoved, .leftMouseDown, .rightMouseDown:
            if pathBar.contains(windowPoint: event.locationInWindow) { return false }
            // A separator's menu belongs to the bar, though it is drawn outside it.
            if folderMenu.isOpen { return false }
            pathBar.setExpanded(false)
            return false
        default:
            return false
        }
    }

    // MARK: Layout

    override func layout() {
        super.layout()
        let left = Self.paddingInline
        if fileStatus != nil {
            // Whatever showed them again meanwhile, the folder's path and its controls stay hidden under a file; the
            // folder view's symbol keeps the right end, the Viewer's options before it.
            for view in [
                pathBar, status, sizeSlider, sizeLabel, editor,
            ] + afterStatus
                as [NSView]
            {
                view.isHidden = true
            }
            var right = bounds.width - left
            folderViewButton.isHidden = folderViewMark == nil
            if folderViewMark != nil {
                right -= Self.folderViewWidth
                folderViewButton.frame = NSRect(
                    x: right, y: 1 + ((bounds.height - 1 - Self.folderViewWidth) / 2), width: Self.folderViewWidth,
                    height: Self.folderViewWidth)
                right -= InfoMetrics.pathRowGap
            }
            previewOptions.isHidden = previewLook == nil
            if previewLook != nil {
                let width = Double(previewOptions.fittingWidth)
                right -= width
                previewOptions.frame = NSRect(x: right, y: 1, width: width, height: max(0, bounds.height - 1))
                right -= InfoMetrics.pathRowGap
            }
            fileStatusLabel.isHidden = false
            let height = lineBox(fileStatusLabel.font)
            fileStatusLabel.frame = NSRect(
                x: left, y: 1 + ((bounds.height - 1 - height) / 2), width: max(0, right - left), height: height)
            fileStatusLabel.textColor = ChromeColors.color(infoTheme.palette.textSecondary)
            backdrop.frame = NSRect(x: 0, y: 1, width: bounds.width, height: max(0, bounds.height - 1))
            needsDisplay = true
            return
        }
        let contentTop = 1.0
        let contentHeight = bounds.height - contentTop
        // The folder view's symbol takes the right end, where nothing that comes and goes (the slider) moves it, nor
        // the popover that hangs from it; the slider comes next, and the path bar and the status text share the rest.
        var right = bounds.width - Self.paddingInline
        if folderViewMark != nil && !isEditing {
            right -= Self.folderViewWidth
            folderViewButton.frame = NSRect(
                x: right, y: contentTop + ((contentHeight - Self.folderViewWidth) / 2), width: Self.folderViewWidth,
                height: Self.folderViewWidth)
            right -= InfoMetrics.pathRowGap
        }
        // What gives way where the pane is narrow, in this order: the Previews view's options, the slider, then the
        // status text's details, then the status text (the owner, 2026-11-30). Each is in the
        // toolbar's view menu and the View menu too. The path keeps at least `pathKeeps`, or its share of the room.
        let gap = InfoMetrics.pathRowGap
        let room = max(0, right - left)
        let pathKeeps = min(room, max(Self.pathKeeps, room * Self.pathKeepsShare))
        // The size's place and its control go with the status text's details.
        let shown = shownSize
        let sizeControl = shown?.control
        let statusForms = Self.statusForms(statusLine.text, sizePlace: shown?.place)
        let statusSpacing = InfoMetrics.pathRowGap + InfoMetrics.statusMarginLeft
        let available = availableField.stringValue
        func statusWidth(_ text: String, available withAvailable: Bool) -> Double {
            guard !text.isEmpty else { return 0 }
            let control = text == statusForms.full ? sizeControlWidth(sizeControl) : 0
            let room = withAvailable && !available.isEmpty ? textExtent(available, status.font) : 0
            return statusSpacing + textExtent(text, status.font) + control + room
        }
        var giveWay = GiveWay(
            options: previewLook != nil && !isEditing ? Double(previewOptions.fittingWidth) : nil,
            slider: showsSizeSlider && !isEditing ? Self.sizeSliderWidth : nil, gap: gap)
        var shownStatus = statusForms.full
        var showsAvailable = !available.isEmpty
        let order: [WritableKeyPath<GiveWay, Double?>] = [\.options, \.slider]
        var next = 0
        while giveWay.width + pathKeeps + statusWidth(shownStatus, available: showsAvailable) > room {
            if next < order.count {
                giveWay[keyPath: order[next]] = nil
                next += 1
            } else if showsAvailable {
                // The room left on the disk goes first of the details.
                showsAvailable = false
            } else if shownStatus == statusForms.full, statusForms.short != statusForms.full {
                shownStatus = statusForms.short
            } else if !shownStatus.isEmpty {
                shownStatus = ""
            } else {
                break
            }
        }
        if status.stringValue != shownStatus { status.stringValue = shownStatus }
        sliderGaveWay = showsSizeSlider && !isEditing && giveWay.slider == nil
        if sliderGaveWay { hideSizeValue(animated: false) }
        sizeSlider.isHidden = isEditing || !showsSizeSlider || sliderGaveWay
        if let width = giveWay.slider {
            let height = sizeSlider.intrinsicContentSize.height
            right -= width
            sizeSlider.frame = NSRect(
                x: right, y: contentTop + ((contentHeight - height) / 2), width: width, height: height)
            right -= gap
        }
        let optionsShown = giveWay.options != nil
        previewOptions.isHidden = isEditing || previewLook == nil || !optionsShown
        if let width = giveWay.options {
            right -= width
            previewOptions.frame = NSRect(x: right, y: contentTop, width: width, height: contentHeight)
            right -= gap
        }
        // Whether the size label sits next to the slider, or left of the options beside it.
        let controlsBesideSlider = optionsShown
        if giveWay.slider != nil {
            // Over the end of the status text, right of it and left of the options beside the slider (the Previews
            // view's): it takes no room of its own, and the status text fades while it shows.
            // As wide as the size it shows, and at least the widest in points.
            let labelWidth = ceil(
                max(textExtent("600 pt", sizeLabel.font), textExtent(sizeLabel.stringValue, sizeLabel.font)))
            let labelHeight = lineBox(sizeLabel.font)
            // Next to the slider, or a row's gap left of the controls.
            let labelRight = controlsBesideSlider ? right : right + InfoMetrics.pathRowGap - Self.sizeLabelGap
            sizeLabel.frame = NSRect(
                x: labelRight - labelWidth, y: contentTop + ((contentHeight - labelHeight) / 2), width: labelWidth,
                height: labelHeight)
        }
        let width = max(0, right - left)
        let control = !isEditing && !shownStatus.isEmpty && shownStatus == statusForms.full ? sizeControl : nil
        calculateLink.isHidden = control != .calculate
        refreshButton.isHidden = control != .refresh
        stopButton.isHidden = control != .stop
        availableField.isHidden = isEditing || !showsAvailable
        if isEditing {
            // Where the segments were, short of the right end by its focus ring, which stays in the bar.
            editor.frame = NSRect(
                x: left, y: contentTop, width: max(0, width - DesignTokens.focusRingWidth), height: contentHeight)
        } else {
            let size = NSSize(width: 0, height: lineBox(status.font))
            let text: Double? = status.stringValue.isEmpty ? nil : textExtent(status.stringValue, status.font)
            let controlWidth = sizeControlWidth(control)
            let availableWidth = showsAvailable ? textExtent(available, status.font) : 0
            let split = PathBarModel.rowLayout(
                contentWidth: width, statusWidth: text.map { $0 + controlWidth + availableWidth },
                pathKeeps: pathKeeps)
            pathBar.frame = NSRect(x: left, y: contentTop, width: split.path, height: contentHeight)
            status.isHidden = text == nil
            status.frame = NSRect(
                x: left + split.path + statusSpacing, y: contentTop + ((contentHeight - size.height) / 2),
                width: max(0, split.status - controlWidth - availableWidth), height: size.height)
            // The control right after the text: Calculate size a space after its dot, the refresh button or the stop
            // ring its gap after the size, or after Calculate size as plain text while that is measured.
            let after = status.frame.maxX
            func centered(_ side: Double) -> Double { contentTop + ((contentHeight - side) / 2) }
            switch control {
            case .calculate?:
                calculateLink.frame = NSRect(
                    x: after + textExtent(" ", calculateLink.font), y: status.frame.minY,
                    width: calculateLink.naturalWidth, height: size.height)
            case .refresh?:
                refreshButton.frame = NSRect(
                    x: after + Self.sizeControlGap, y: centered(Self.refreshWidth), width: Self.refreshWidth,
                    height: Self.refreshWidth)
            case .stop?:
                stopButton.frame = NSRect(
                    x: after + Self.sizeControlGap, y: centered(Self.refreshWidth), width: Self.refreshWidth,
                    height: Self.refreshWidth)
            case nil:
                break
            }
            if showsAvailable {
                // After the size and its control: the end of the status text.
                availableField.frame = NSRect(
                    x: after + controlWidth, y: status.frame.minY, width: availableWidth, height: size.height)
            }
        }
        let theme = infoTheme
        status.textColor = ChromeColors.color(theme.palette.textSecondary)
        availableField.textColor = status.textColor
        sizeLabel.textColor = status.textColor
        // Under the 1 pt edge drawn above it.
        backdrop.frame = NSRect(x: 0, y: 1, width: bounds.width, height: max(0, bounds.height - 1))
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        ChromeColors.color(infoTheme.palette.border).setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsLayout = true
    }

    override func mouseDown(with event: NSEvent) { onFocusContent() }

    isolated deinit {
        folderMenu.close()
    }
}

/// The folder view's symbol in the status bar: a folder with a slider, in the accent for the folder's own view, the
/// label's color for one from a folder above and grey for none (it was faint, and easy to miss as the way to the
/// options), with an orange dot while something of it is unsaved.
final class FolderViewButton: NSButton {
    var mark: PathBarRowView.FolderViewMark? {
        didSet {
            guard mark != oldValue else { return }
            toolTip = mark?.tooltip
            setAccessibilityLabel(mark?.tooltip)
            switch mark?.whose {
            case .own: contentTintColor = .controlAccentColor
            case .above: contentTintColor = .labelColor
            case .noView, nil: contentTintColor = .secondaryLabelColor
            }
            needsDisplay = true
        }
    }

    init() {
        super.init(frame: .zero)
        isBordered = false
        bezelStyle = .regularSquare
        imagePosition = .imageOnly
        let configuration = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .regular)
        image =
            (NSImage(systemSymbolName: "folder.badge.gearshape", accessibilityDescription: "Folder View")
            ?? NSImage(systemSymbolName: "folder", accessibilityDescription: "Folder View"))?
            .withSymbolConfiguration(configuration)
        contentTintColor = .secondaryLabelColor
        setButtonType(.momentaryChange)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard mark?.changed == true else { return }
        let dot = NSRect(x: bounds.maxX - 6, y: isFlipped ? 0 : bounds.maxY - 6, width: 6, height: 6)
        NSColor.windowBackgroundColor.setFill()
        NSBezierPath(ovalIn: dot.insetBy(dx: -1.5, dy: -1.5)).fill()
        NSColor.systemOrange.setFill()
        NSBezierPath(ovalIn: dot).fill()
    }
}
