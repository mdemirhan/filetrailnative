import AppKit
import FTFileSystem
import FTFoundation

/// The bar over a file in a pane. It holds only what applies now: the file's name and whether it has unsaved edits;
/// the steps to the previous and next file and its place among the folder's files, first, so the steps stay where they
/// are whatever the name or the count is, and a click after click goes on; with two panes, Follow; Save while there are edits; Source or Preview for Markdown; Read or Edit; the buttons Show in
/// Toolbar has ticked, where they apply (a right-click on the bar ticks them); for a picture its own menu, which holds
/// what acts on it; the viewer's menu (⋯), which holds the rest with its keys; and last, at the right end where it
/// never moves, the button that closes the viewer, as Esc does. The system's controls at the regular size, as the
/// panes' bars have them.
final class ViewerHeaderView: NSView {
    struct State: Equatable {
        var name: String
        /// The Viewer view shows what the other pane selects (Follow).
        var follows = false
        var isText: Bool
        /// The text may be edited: not one in the Trash.
        var canEdit = true
        var isEditing: Bool
        var isDirty: Bool
        var hasPreview: Bool
        var showsPreview: Bool
        var languageID: String
        var position: Position?
        /// What shows, for what Show in Toolbar lists.
        var kind = ViewerFileKind.other
        var settings: TextViewerSettings
        /// Which of Zoom In, Zoom Out, Actual Size and Zoom to Fit would change a PDF or Quick Look's preview; nil for
        /// a file that doesn't zoom, whose menu has none of them.
        var zoom: Set<ViewerZoom>?
        /// Zoom to 25%, 50% and 200% in the menu, each dimmed where it wouldn't change what shows: for a picture,
        /// several shown too, a PDF and a document that zooms; nil for anything else.
        var zoomPresets: [ShortcutCommandID: Bool]?
        /// Find… is in the menu: for the text, and for a PDF.
        var canFind = false
        /// The keys chosen in Settings → Shortcuts for Save, Next Item, Previous Item and the zoom, as the menu writes
        /// them.
        var keys = Keys()
        /// The picture's tools in the bar: nil for a file that isn't a picture, whose bar stays as it was.
        var pictureBar: PictureBar?
        /// The picture's tools in the ⋯ menu, while a picture shows: dimmed where they don't apply to it.
        var tools: [ShortcutCommandID: Tool] = [:]
        /// The Picture menu shows, with the picture's tools and what RAW files show, and ⋯ the picture's zooms: while a
        /// picture shows, several shown too.
        var pictureMenu = false
        /// The filmstrip, in the bar and the menu for every kind of file.
        var filmstrip: Tool?
        /// After a tag key, the next file shows.
        var showsNextAfterTagKey = false
        /// Edit in Text Editor applies: text, and a document a text editor edits (RTF).
        var opensInEditor = false
        var rawFiles = RawFilesOptions()
        /// The zoom of a picture, a PDF or a document, as the bottom bar says it; nil for a file that doesn't zoom.
        var zoomPercent: Int?
        /// Follow applies: the window shows two panes.
        var canFollow = false
        /// The tags of the file named, shown after its name: their colors (the dots) and every one's name.
        var tags: [FinderTagColor] = []
        var tagNames: [String] = []
        /// The rating of the picture named, as its XMP says: its stars after its tags; nil for none.
        var rating: XMPRating?
    }

    struct Keys: Equatable {
        var save: String?
        var next: String?
        var previous: String?
        var zoom: [ViewerZoom: String] = [:]
        /// The picture's tools' keys.
        var tools: [ShortcutCommandID: String] = [:]
    }

    /// A picture tool in the ⋯ menu.
    struct Tool: Equatable {
        var enabled: Bool
        var on: Bool
    }

    /// The tools the bar shows over a picture, and its badge.
    struct PictureBar: Equatable {
        /// The tools turned on, and those that can be used now.
        var on: Set<PictureTool>
        var enabled: Set<PictureTool>
        /// "Embedded JPEG", "RAW", "RAW · Edits", "RAW · Auto", "Not supported by macOS"; nil for a picture that isn't
        /// a RAW.
        var badge: String?
        /// What the badge's tooltip says (whose edits are applied); nil for none.
        var badgeTooltip: String?
        /// The RAW is being rendered: a spinner beside the badge.
        var rendering: Bool
    }

    /// The picture's zooms, which ⋯ lists after the zoom's steps.
    static let pictureZooms: [ShortcutCommandID] = [
        .viewerZoom, .viewerZoomActual, .viewerZoomToFace, .viewerZoomToPreviousFace, .viewerZoomToFocusPoint,
    ]

    /// The Picture menu's tools, a group between separators each: how the picture is looked at, where it is in focus
    /// and how it scores, Compare's moves and Sync Pictures, the selection's, the turn. RAW Files follows them.
    static let pictureMenuGroups: [[ShortcutCommandID]] = [
        [
            .viewerHistogram, .viewerExposureWarnings, .viewerFocusPeaking, .viewerInfo, .viewerNavigator,
            .viewerRawPreview,
        ],
        // The pointer tools, one at a time.
        [.viewerZoomTool, .viewerSelectArea, .viewerLiveText],
        [.viewerFocusPoint, .viewerZoomToFocusPoint, .viewerScores],
        [.viewerCompare, .viewerMakeSelect, .viewerSwapCompare, .viewerSyncPictures],
        [.viewerExtendSelectionRight, .viewerExtendSelectionLeft],
        [.viewerRotateRight, .viewerRotateLeft],
    ]

    /// How a pane's RAWs are rendered, under what they show in the Picture menu's RAW Files.
    static let rawFilesCommands: [ShortcutCommandID] = [.viewerUseSavedEdits, .viewerAutoAdjust]

    /// Live Text's command and button, left out on a Mac that doesn't read text in pictures.
    static let liveTextCommands: Set<ShortcutCommandID> = [.viewerLiveText]
    static let liveTextItems: Set<ViewerToolbarItem> = [.liveText]

    /// Every picture tool the two menus and the bar list, each once, with its state and its key (`State.tools`): Zoom
    /// to Focus Point is in both menus, with the picture's zooms in ⋯ and with the focus point in the Picture menu.
    static let menuTools: [ShortcutCommandID] = {
        var seen = Set<ShortcutCommandID>()
        return (pictureZooms + pictureMenuGroups.flatMap { $0 } + rawFilesCommands + [.viewerFilmstrip]).filter {
            seen.insert($0).inserted
        }
    }()

    struct Position: Equatable {
        var index: Int
        var count: Int
        /// Of the selected files the viewer steps through, not the folder's: "3 of 12 selected".
        var ofSelection = false
    }

    /// What the bar and its menu ask of the viewer.
    enum Action {
        case previous, next
        case follow(Bool)
        case save, revert
        case editing(Bool)
        case preview(Bool)
        case language(String)
        case find
        case zoom(ViewerZoom)
        case openInEditor, close
        case settings((inout TextViewerSettings) -> Void)
        /// A picture tool's command, from its button or its item.
        case tool(ShortcutCommandID)
        /// One of what the bar does that has no button of its own: Zoom to 25%, 50% or 200%.
        case barCommand(ShortcutCommandID)
        /// Show Next File After a Tag Key turned on or off.
        case nextAfterTagKey(Bool)
    }

    var onAction: (Action) -> Void = { _ in }

    static var height: Double { DesignTokens.paneContentTop + 24 + 8 + 1 }

    private let backdrop = ContentBackdrop()
    /// The shape behind each group of buttons.
    private let groupBackdrop = GroupBackdrop()
    /// The buttons that are on or off, the only ones in a group that draw a bezel, while on.
    private var toggles = Set<ObjectIdentifier>()
    private let nameLabel = FlushTextField(labelWithString: "")
    private let editedLabel = FlushTextField(labelWithString: "Edited")
    private let tagsView = ViewerTagsView()
    /// The picture's stars, at the end of its tags: their coming moves nothing before them.
    private let ratingLabel = FlushTextField(labelWithString: "")
    /// The tags after the name as they read, "" while none show.
    var tagsShown: String { tagsView.isHidden ? "" : tagsView.text }
    /// The stars shown, for a test; "" for none.
    var ratingShown: String { ratingLabel.isHidden ? "" : ratingLabel.stringValue }
    private let previousButton = NSButton()
    private let nextButton = NSButton()
    private let positionLabel = FlushTextField(labelWithString: "")
    private let followButton = NSButton(checkboxWithTitle: "Follow", target: nil, action: nil)
    private let saveButton = NSButton(title: "Save", target: nil, action: nil)
    private let previewSwitch = NSSegmentedControl(
        labels: ["Source", "Preview"], trackingMode: .selectOne, target: nil, action: nil)
    private let editSwitch = NSSegmentedControl(
        labels: ["Read", "Edit"], trackingMode: .selectOne, target: nil, action: nil)
    private let menuButton = ViewerMenuButton(frame: .zero, pullsDown: true)
    /// The ⋯ menu's items' titles, for a test.
    var menuTitles: [String] { menuButton.menu?.items.map(\.title) ?? [] }
    /// The Picture menu, left of ⋯ while a picture shows: the picture's tools, Compare's moves and Sync Pictures, the turn
    /// and what RAW files show.
    private let pictureMenuButton = ViewerMenuButton(frame: .zero, pullsDown: true)
    /// The Picture menu's items' titles, for a test; none while it isn't shown.
    var pictureMenuTitles: [String] {
        pictureMenuButton.isHidden ? [] : pictureMenuButton.menu?.items.map(\.title) ?? []
    }
    private let closeButton = NSButton()
    /// Zoom to Next Face or Subject, before the zoom, for a picture: ⌥-click for the previous one, as ⌥⇧Z is.
    private let facesButton = NSButton()
    /// Zoom Out, the zoom (100% or Fit, as Z), Zoom In: for a picture, a PDF or a document that zooms.
    private let zoomOutButton = NSButton()
    private let zoomLevelButton = NSButton(title: "", target: nil, action: nil)
    private let zoomInButton = NSButton()
    /// Turn the picture on screen, left and right.
    private let rotateLeftButton = NSButton()
    private let rotateRightButton = NSButton()
    /// The buttons of the items that have no button of their own above, each with what its click does.
    private var itemButtons: [ViewerToolbarItem: [NSButton]] = [:]
    private var presses: [ObjectIdentifier: (NSButton) -> Void] = [:]
    private let style = ViewerBarStyle.current
    /// The picture's tools, in the order the bar shows them.
    private let toolButtons: [PictureTool: NSButton] = Dictionary(
        uniqueKeysWithValues: PictureTool.allCases.map { ($0, NSButton()) })
    private let badge = FlushTextField(labelWithString: "")
    private let spinner = NSProgressIndicator()
    private var state: State?
    /// The state changed only in its zoom since the ⋯ menu and the Picture menu were made: each is made again as it
    /// opens, the zoom's items (Zoom to 25%, 50% and 200%) as they apply now.
    private var menuIsStale = false
    private var pictureMenuIsStale = false
    /// The controls the state shows; layout leaves out those that don't fit.
    private var stateShown = Set<ObjectIdentifier>()
    private var managed: [NSView] {
        [
            editedLabel, tagsView, ratingLabel, previousButton, positionLabel, nextButton, followButton, saveButton,
            previewSwitch,
            editSwitch, pictureMenuButton, menuButton, closeButton, badge, spinner,
        ] + itemViews
    }
    private var zoomGroup: [NSView] { [zoomOutButton, zoomLevelButton, zoomInButton] }
    private var rotateGroup: [NSView] { [rotateLeftButton, rotateRightButton] }

    /// The controls of `item` on the bar, from left to right.
    private func controls(_ item: ViewerToolbarItem) -> [NSView] {
        switch item {
        case .histogram: toolButtons[.histogram].map { [$0] } ?? []
        case .exposureWarnings: toolButtons[.exposureWarnings].map { [$0] } ?? []
        case .focusPeaking: toolButtons[.focusPeaking].map { [$0] } ?? []
        case .focusPoint: toolButtons[.focusPoint].map { [$0] } ?? []
        case .scores: toolButtons[.scores].map { [$0] } ?? []
        case .info: toolButtons[.info].map { [$0] } ?? []
        case .zoomTool: toolButtons[.zoomTool].map { [$0] } ?? []
        case .selectArea: toolButtons[.selectArea].map { [$0] } ?? []
        case .liveText: toolButtons[.liveText].map { [$0] } ?? []
        case .compare: toolButtons[.compare].map { [$0] } ?? []
        case .sync: toolButtons[.sync].map { [$0] } ?? []
        case .filmstrip: toolButtons[.filmstrip].map { [$0] } ?? []
        case .faces: [facesButton]
        case .zoom: zoomGroup
        case .rotate: rotateGroup
        case .navigator, .rawPreview, .useSavedEdits, .autoAdjust, .find, .wrapLines, .lineNumbers, .textSize,
            .openInEditor, .makeSelect, .swapCompare, .extendSelection, .nextAfterTagKey, .focusZoom:
            itemButtons[item] ?? []
        }
    }

    /// Every item's controls, in the bar's order from left to right.
    private var itemViews: [NSView] { ViewerToolbarItem.allCases.flatMap(controls) }

    /// The cluster of buttons an item sits in: those of one cluster side by side sit closer, a group's gap between
    /// clusters. The menus are one of their own.
    private func cluster(_ item: ViewerToolbarItem) -> Int {
        switch item {
        case .histogram, .exposureWarnings, .focusPeaking, .focusPoint, .scores, .info, .navigator, .rawPreview,
            .useSavedEdits, .autoAdjust:
            0
        // One control of their own, as one turning the others off.
        case .zoomTool, .selectArea, .liveText: 5
        case .find, .wrapLines, .lineNumbers, .textSize, .openInEditor: 1
        case .compare, .makeSelect, .swapCompare, .sync, .extendSelection: 2
        case .faces, .focusZoom, .zoom: 3
        case .rotate: 4
        case .filmstrip, .nextAfterTagKey: 6
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityIdentifier("textViewer.header")
        addSubview(backdrop)
        addSubview(groupBackdrop)
        nameLabel.font = ThemeFonts.sans(DesignTokens.typeScale.body, .semibold)
        nameLabel.lineBreakMode = .byTruncatingMiddle
        nameLabel.setAccessibilityIdentifier("textViewer.name")
        editedLabel.font = ThemeFonts.sans(DesignTokens.typeScale.callout)
        positionLabel.font = ThemeFonts.sans(DesignTokens.typeScale.callout)
        positionLabel.setAccessibilityIdentifier("textViewer.position")
        for label in [nameLabel, editedLabel, positionLabel] { addSubview(label) }
        addSubview(tagsView)
        ratingLabel.setAccessibilityIdentifier("textViewer.rating")
        ratingLabel.setAccessibilityLabel("Rating")
        addSubview(ratingLabel)

        configure(previousButton, symbol: "arrow.left", tip: "Previous Item", action: #selector(previous))
        configure(nextButton, symbol: "arrow.right", tip: "Next Item", action: #selector(next))
        previousButton.setAccessibilityIdentifier("textViewer.previous")
        nextButton.setAccessibilityIdentifier("textViewer.next")
        configure(closeButton, symbol: "xmark", tip: "Close Viewer", action: #selector(close))
        // Esc in Edit goes to Read first; the button closes in either, asking about edits as Close Viewer does.
        closeButton.toolTip = "Close Viewer (Esc)"
        closeButton.setAccessibilityIdentifier("textViewer.close")
        followButton.target = self
        followButton.action = #selector(followChanged)
        followButton.toolTip = "Show the file selected in the other pane as the selection moves"
        followButton.setAccessibilityIdentifier("textViewer.follow")
        addSubview(followButton)
        saveButton.bezelStyle = .push
        saveButton.controlSize = .regular
        saveButton.target = self
        saveButton.action = #selector(save)
        saveButton.toolTip = "Save (⌘S)"
        saveButton.setAccessibilityIdentifier("textViewer.save")
        addSubview(saveButton)

        for control in [previewSwitch, editSwitch] {
            control.controlSize = .regular
            control.segmentStyle = .rounded
            control.target = self
            addSubview(control)
        }
        previewSwitch.action = #selector(previewChanged)
        previewSwitch.setAccessibilityIdentifier("textViewer.preview")
        editSwitch.action = #selector(editChanged)
        editSwitch.setAccessibilityIdentifier("textViewer.edit")
        editSwitch.setToolTip("Show the text without changing it", forSegment: 0)
        editSwitch.setToolTip("Change the text; Save writes it", forSegment: 1)

        for (button, id, label) in [
            (pictureMenuButton, "textViewer.pictureMenu", "Picture"), (menuButton, "textViewer.menu", "Viewer"),
        ] {
            button.controlSize = .regular
            button.bezelStyle = .push
            button.setAccessibilityIdentifier(id)
            button.setAccessibilityLabel(label)
            ViewerMenuButton.prepare(button)
            addSubview(button)
        }
        menuButton.toolTip = "Save, other files, find, zoom, the filmstrip, language and the viewer’s look"
        pictureMenuButton.toolTip = "The picture’s tools, Compare and Sync Pictures, rotating, and what RAW files show"
        pictureMenuButton.isHidden = true

        for tool in PictureTool.allCases {
            guard let button = toolButtons[tool] else { continue }
            configure(button, symbol: tool.symbol, tip: tool.label, action: #selector(toolPressed(_:)))
            button.setButtonType(.pushOnPushOff)
            toggles.insert(ObjectIdentifier(button))
            button.setAccessibilityIdentifier("textViewer.tool.\(tool.rawValue)")
            button.isHidden = true
        }
        badge.font = ThemeFonts.sans(DesignTokens.typeScale.callout)
        badge.setAccessibilityIdentifier("textViewer.badge")
        badge.isHidden = true
        addSubview(badge)
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        spinner.isHidden = true
        spinner.toolTip = "Rendering the RAW"
        addSubview(spinner)

        configure(zoomOutButton, symbol: "minus.magnifyingglass", tip: "Zoom Out", action: #selector(zoomOut))
        configure(zoomInButton, symbol: "plus.magnifyingglass", tip: "Zoom In", action: #selector(zoomIn))
        style.configure(zoomLevelButton)
        zoomLevelButton.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        zoomLevelButton.target = self
        zoomLevelButton.action = #selector(zoomLevelPressed)
        addSubview(zoomLevelButton)
        configure(
            facesButton, symbol: "person.crop.rectangle", tip: "Zoom to Next Face or Subject",
            action: #selector(facesPressed))
        makeItemButtons()
        configure(rotateLeftButton, symbol: "rotate.left", tip: "Rotate Left", action: #selector(rotateLeft))
        configure(rotateRightButton, symbol: "rotate.right", tip: "Rotate Right", action: #selector(rotateRight))
        for (button, id) in [
            (facesButton, "zoomToFace"), (zoomOutButton, "zoomOut"), (zoomLevelButton, "zoomLevel"),
            (zoomInButton, "zoomIn"),
            (rotateLeftButton, "rotateLeft"), (rotateRightButton, "rotateRight"),
        ] {
            button.setAccessibilityIdentifier("textViewer.\(id)")
            button.isHidden = true
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    /// The buttons of the items with none above, each with its symbol, its accessibility identifier and what its click
    /// asks of the viewer. A button that is on or off shows what the viewer says, as a picture tool's does.
    private func makeItemButtons() {
        func button(
            _ item: ViewerToolbarItem, _ part: String? = nil, symbol: String, tip: String, toggles: Bool = false,
            press: @escaping (NSButton) -> Void
        ) -> NSButton {
            let button = NSButton()
            configure(button, symbol: symbol, tip: tip, action: #selector(itemPressed(_:)))
            if toggles {
                button.setButtonType(.pushOnPushOff)
                self.toggles.insert(ObjectIdentifier(button))
            }
            button.setAccessibilityIdentifier("textViewer.item.\(item.rawValue)" + (part.map { ".\($0)" } ?? ""))
            button.isHidden = true
            presses[ObjectIdentifier(button)] = press
            return button
        }
        func command(_ id: ShortcutCommandID) -> (NSButton) -> Void { { [weak self] _ in self?.onAction(.tool(id)) } }
        func label(_ id: ShortcutCommandID) -> String { ShortcutCommands.definition(id).label }
        func textSize(by step: Double) -> (NSButton) -> Void {
            { [weak self] _ in
                self?.onAction(
                    .settings { settings in
                        let sizes = TextViewerSettings.fontSizes
                        settings.fontSize = min(sizes.upperBound, max(sizes.lowerBound, settings.fontSize + step))
                    })
            }
        }
        itemButtons = [
            .navigator: [
                button(
                    .navigator, symbol: "rectangle.inset.topleft.filled", tip: label(.viewerNavigator), toggles: true,
                    press: command(.viewerNavigator))
            ],
            .rawPreview: [
                button(
                    .rawPreview, symbol: "arrow.triangle.2.circlepath.camera", tip: label(.viewerRawPreview),
                    toggles: true, press: command(.viewerRawPreview))
            ],
            .useSavedEdits: [
                button(
                    .useSavedEdits, symbol: "slider.horizontal.3", tip: label(.viewerUseSavedEdits), toggles: true,
                    press: command(.viewerUseSavedEdits))
            ],
            .autoAdjust: [
                button(
                    .autoAdjust, symbol: "wand.and.stars", tip: label(.viewerAutoAdjust), toggles: true,
                    press: command(.viewerAutoAdjust))
            ],
            .find: [button(.find, symbol: "magnifyingglass", tip: "Find") { [weak self] _ in self?.onAction(.find) }],
            .wrapLines: [
                button(.wrapLines, symbol: "arrow.turn.down.left", tip: "Wrap Lines", toggles: true) { [weak self] _ in
                    self?.onAction(.settings { $0.wrapLines.toggle() })
                }
            ],
            .lineNumbers: [
                button(.lineNumbers, symbol: "list.number", tip: "Line Numbers", toggles: true) { [weak self] _ in
                    self?.onAction(.settings { $0.lineNumbers.toggle() })
                }
            ],
            .textSize: [
                button(
                    .textSize, "smaller", symbol: "textformat.size.smaller", tip: "Smaller Text",
                    press: textSize(by: -1)),
                button(
                    .textSize, "bigger", symbol: "textformat.size.larger", tip: "Bigger Text", press: textSize(by: 1)),
            ],
            .openInEditor: [
                button(.openInEditor, symbol: "square.and.pencil", tip: "Edit in Text Editor") { [weak self] _ in
                    self?.onAction(.openInEditor)
                }
            ],
            .makeSelect: [
                button(
                    .makeSelect, symbol: "checkmark.rectangle", tip: label(.viewerMakeSelect),
                    press: command(.viewerMakeSelect))
            ],
            .focusZoom: [
                button(
                    .focusZoom, symbol: "plus.viewfinder", tip: label(.viewerZoomToFocusPoint),
                    press: command(.viewerZoomToFocusPoint))
            ],
            .swapCompare: [
                button(
                    .swapCompare, symbol: "arrow.left.arrow.right", tip: label(.viewerSwapCompare),
                    press: command(.viewerSwapCompare))
            ],
            .extendSelection: [
                button(
                    .extendSelection, "left", symbol: "rectangle.lefthalf.inset.filled.arrow.left",
                    tip: label(.viewerExtendSelectionLeft), press: command(.viewerExtendSelectionLeft)),
                button(
                    .extendSelection, "right", symbol: "rectangle.righthalf.inset.filled.arrow.right",
                    tip: label(.viewerExtendSelectionRight), press: command(.viewerExtendSelectionRight)),
            ],
            .nextAfterTagKey: [
                button(.nextAfterTagKey, symbol: "forward", tip: "Show Next File After a Tag Key", toggles: true) {
                    [weak self] _ in
                    guard let self, let state = self.state else { return }
                    self.onAction(.nextAfterTagKey(!state.showsNextAfterTagKey))
                }
            ],
        ]
    }

    /// A click on an item's button: it keeps showing what the viewer says, which the viewer's next state sets, so a
    /// click that does nothing leaves it as it was.
    @objc private func itemPressed(_ sender: NSButton) {
        guard let press = presses[ObjectIdentifier(sender)] else { return }
        if let state, let on = itemIsOn(sender, in: state) { sender.state = on ? .on : .off }
        showBezels()
        press(sender)
    }

    /// Whether the item `button` belongs to is on, for one that is on or off; nil for one that is only clicked.
    private func itemIsOn(_ button: NSButton, in state: State) -> Bool? {
        guard let item = itemButtons.first(where: { $0.value.contains { $0 === button } })?.key else { return nil }
        return switch item {
        case .navigator: state.tools[.viewerNavigator]?.on ?? false
        case .rawPreview: state.tools[.viewerRawPreview]?.on ?? false
        case .useSavedEdits: state.tools[.viewerUseSavedEdits]?.on ?? false
        case .autoAdjust: state.tools[.viewerAutoAdjust]?.on ?? false
        case .wrapLines: state.settings.wrapLines
        case .lineNumbers: state.settings.lineNumbers
        case .nextAfterTagKey: state.showsNextAfterTagKey
        default: nil
        }
    }

    /// Whether `item`, ticked, shows on the bar for `state`: every picture button over every picture shown, one alone,
    /// Compare's two or several, dimmed where it doesn't act, so the bar keeps its place as Compare begins and ends (the
    /// histogram and the info over several, Select Area and Live Text in Compare, Compare's moves and Sync Pictures over
    /// one picture); Live Text only on a Mac that reads text in pictures. The zoom over what zooms, text's over text,
    /// Find where it finds, the filmstrip in place of a folder.
    private static func applies(_ item: ViewerToolbarItem, to state: State) -> Bool {
        switch item {
        case .histogram, .exposureWarnings, .focusPeaking, .focusPoint, .scores, .info, .navigator, .rawPreview,
            .useSavedEdits, .autoAdjust, .zoomTool, .selectArea, .compare, .makeSelect, .swapCompare, .sync,
            .extendSelection, .faces, .focusZoom, .rotate:
            state.pictureBar != nil
        case .liveText: state.pictureBar != nil && PictureTextReader.isSupported
        case .zoom: state.zoom != nil && !state.isText
        case .find: state.canFind
        case .wrapLines, .lineNumbers, .textSize: state.isText
        case .openInEditor: state.opensInEditor
        case .filmstrip: state.filmstrip != nil
        case .nextAfterTagKey: true
        }
    }

    /// The state, tooltip and whether it can be clicked now of each button of the items with none above.
    private func showItemButtons(_ next: State) {
        func show(_ item: ViewerToolbarItem, _ index: Int = 0, enabled: Bool = true, on: Bool? = nil, key: String?) {
            guard let button = itemButtons[item]?[index] else { return }
            button.isEnabled = enabled
            if let on { button.state = on ? .on : .off }
            let tip = button.accessibilityLabel() ?? ""
            button.toolTip = Tooltips.format(tip, shortcutLabel: key)
        }
        func tool(_ id: ShortcutCommandID) -> Tool { next.tools[id] ?? Tool(enabled: false, on: false) }
        show(
            .navigator, enabled: tool(.viewerNavigator).enabled, on: tool(.viewerNavigator).on,
            key: next.keys.tools[.viewerNavigator])
        for (item, id) in [
            (ViewerToolbarItem.rawPreview, ShortcutCommandID.viewerRawPreview), (.useSavedEdits, .viewerUseSavedEdits),
            (.autoAdjust, .viewerAutoAdjust),
        ] {
            show(item, enabled: tool(id).enabled, on: tool(id).on, key: next.keys.tools[id])
        }
        show(.find, key: "⌘F")
        show(.wrapLines, on: next.settings.wrapLines, key: nil)
        show(.lineNumbers, on: next.settings.lineNumbers, key: nil)
        let sizes = TextViewerSettings.fontSizes
        show(.textSize, 0, enabled: next.settings.fontSize > sizes.lowerBound, key: next.keys.zoom[.zoomOut])
        show(.textSize, 1, enabled: next.settings.fontSize < sizes.upperBound, key: next.keys.zoom[.zoomIn])
        show(.openInEditor, key: nil)
        for (item, id) in [
            (ViewerToolbarItem.makeSelect, ShortcutCommandID.viewerMakeSelect), (.swapCompare, .viewerSwapCompare),
            (.focusZoom, .viewerZoomToFocusPoint),
        ] {
            show(item, enabled: tool(id).enabled, key: next.keys.tools[id])
        }
        show(
            .extendSelection, 0, enabled: tool(.viewerExtendSelectionLeft).enabled,
            key: next.keys.tools[.viewerExtendSelectionLeft])
        show(
            .extendSelection, 1, enabled: tool(.viewerExtendSelectionRight).enabled,
            key: next.keys.tools[.viewerExtendSelectionRight])
        show(.nextAfterTagKey, on: next.showsNextAfterTagKey, key: nil)
    }

    private func configure(_ button: NSButton, symbol: String, tip: String, action: Selector) {
        style.configure(button)
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tip)
        button.imagePosition = .imageOnly
        button.toolTip = tip
        button.setAccessibilityLabel(tip)
        button.target = self
        button.action = action
        addSubview(button)
    }

    func update(_ next: State) {
        guard next != state else { return }
        // A zoom changing alone (a pinch, a scroll of the wheel) writes the zoom's level, and nothing else: the menu
        // isn't made again for each step of a pinch.
        var unzoomed = next
        unzoomed.zoomPercent = state?.zoomPercent
        unzoomed.zoom = state?.zoom
        unzoomed.zoomPresets = state?.zoomPresets
        let onlyZoomChanged =
            state != nil && unzoomed == state && (next.zoom == nil) == (state?.zoom == nil)
            && (next.zoomPresets == nil) == (state?.zoomPresets == nil)
        state = next
        showZoom(next)
        if onlyZoomChanged {
            // The menus' zoom items follow it as each opens.
            menuIsStale = true
            pictureMenuIsStale = true
            needsLayout = true
            return
        }
        nameLabel.stringValue = next.name
        tagsView.tags = (next.tags, next.tagNames)
        tagsView.isHidden = next.tagNames.isEmpty
        if let rating = next.rating {
            ratingLabel.attributedStringValue = RatingText.attributed(
                rating, font: ThemeFonts.sans(DesignTokens.typeScale.callout))
            ratingLabel.setAccessibilityValue(rating.spoken)
        }
        ratingLabel.isHidden = next.rating == nil
        editedLabel.isHidden = !next.isDirty
        previousButton.isHidden = next.position == nil
        nextButton.isHidden = previousButton.isHidden
        // Dimmed at the ends: the steps stop there.
        previousButton.isEnabled = next.position.map { $0.index > 0 } ?? false
        nextButton.isEnabled = next.position.map { $0.index < $0.count - 1 } ?? false
        positionLabel.isHidden = previousButton.isHidden
        // The keys the buttons have now, chosen in Settings.
        previousButton.toolTip = Tooltips.format("Previous Item", shortcutLabel: next.keys.previous)
        nextButton.toolTip = Tooltips.format("Next Item", shortcutLabel: next.keys.next)
        if let position = next.position {
            positionLabel.stringValue =
                "\(FormatLocale.count(position.index + 1)) of \(FormatLocale.count(position.count))"
                + (position.ofSelection ? " selected" : "")
        }
        // With two panes only: on, the Viewer view shows what the other pane selects.
        followButton.isHidden = !next.canFollow
        followButton.state = next.follows ? .on : .off
        saveButton.isHidden = !next.isDirty
        previewSwitch.isHidden = !next.hasPreview || next.isEditing
        previewSwitch.selectedSegment = next.showsPreview ? 1 : 0
        editSwitch.isHidden = !next.isText || !next.canEdit
        editSwitch.selectedSegment = next.isEditing ? 1 : 0
        // The tools' symbols while a picture shows, each with its key in its tooltip.
        for tool in PictureTool.allCases {
            guard let button = toolButtons[tool] else { continue }
            if tool == .filmstrip {
                // Every file's, in place of a folder.
                button.state = next.filmstrip?.on == true ? .on : .off
                button.isEnabled = next.filmstrip?.enabled == true
            } else if tool == .sync {
                // The pictures shown together's, in Compare and with several selected alike.
                let sync = next.tools[.viewerSyncPictures]
                button.state = sync?.on == true ? .on : .off
                button.isEnabled = sync?.enabled == true
            } else {
                button.state = next.pictureBar?.on.contains(tool) == true ? .on : .off
                button.isEnabled = next.pictureBar?.enabled.contains(tool) == true
            }
            button.toolTip = Tooltips.format(tool.label, shortcutLabel: next.keys.tools[tool.command])
        }
        showItemButtons(next)
        badge.stringValue = next.pictureBar?.badge ?? ""
        badge.isHidden = next.pictureBar?.badge == nil
        badge.toolTip = next.pictureBar?.badgeTooltip
        spinner.isHidden = next.pictureBar?.rendering != true
        if spinner.isHidden { spinner.stopAnimation(nil) } else { spinner.startAnimation(nil) }
        // Rotate, for a picture: its keys in the tooltips.
        rotateLeftButton.toolTip = Tooltips.format("Rotate Left", shortcutLabel: next.keys.tools[.viewerRotateLeft])
        rotateRightButton.toolTip = Tooltips.format("Rotate Right", shortcutLabel: next.keys.tools[.viewerRotateRight])
        // The faces: ⌥-click is the previous face.
        facesButton.isEnabled = next.tools[.viewerZoomToFace]?.enabled ?? false
        facesButton.toolTip =
            Tooltips.format("Zoom to Next Face or Subject", shortcutLabel: next.keys.tools[.viewerZoomToFace])
            + "; Option-click for the previous one"
        // Each item ticked where it applies; the zoom's three also with `showZoom`, which a zoom alone changes.
        let ticked = ViewerToolbar.shown(next.settings.toolbarItems)
        for item in ViewerToolbarItem.allCases {
            let shows = ticked.contains(item) && Self.applies(item, to: next)
            for view in controls(item) { view.isHidden = !shows }
        }
        menuButton.menu = viewerMenu(next)
        menuButton.menu?.delegate = self
        pictureMenuButton.isHidden = !next.pictureMenu
        pictureMenuButton.menu = next.pictureMenu ? pictureMenu(next) : nil
        pictureMenuButton.menu?.delegate = self
        menuIsStale = false
        pictureMenuIsStale = false
        stateShown = Set(managed.filter { !$0.isHidden }.map(ObjectIdentifier.init))
        showBezels()
        needsLayout = true
    }

    /// A button in a group draws no bezel of its own, its group's shape behind it, but one that is on, which keeps the
    /// accent's fill, as a toolbar's group shows the item chosen.
    private func showBezels() {
        for case let button as NSButton in itemViews {
            let bordered = toggles.contains(ObjectIdentifier(button)) && button.state == .on
            if button.isBordered != bordered { button.isBordered = bordered }
        }
    }

    /// The zoom group, for a picture, a PDF or a document that zooms (text's size is in the ⋯ menu): Zoom Out and In
    /// dimmed where they can't go further, and the zoom, which a click sets to 100% or back to fit, as Z does.
    private func showZoom(_ next: State) {
        let zooms =
            Self.applies(.zoom, to: next) && ViewerToolbar.shown(next.settings.toolbarItems).contains(.zoom)
        for button in zoomGroup { button.isHidden = !zooms }
        guard zooms, let steps = next.zoom else { return }
        zoomOutButton.isEnabled = steps.contains(.zoomOut)
        zoomInButton.isEnabled = steps.contains(.zoomIn)
        zoomOutButton.toolTip = Tooltips.format("Zoom Out", shortcutLabel: next.keys.zoom[.zoomOut])
        zoomInButton.toolTip = Tooltips.format("Zoom In", shortcutLabel: next.keys.zoom[.zoomIn])
        zoomLevelButton.title = next.zoomPercent.map { "\(FormatLocale.count($0))%" } ?? "Fit"
        // The key that does what the click does: over a picture Zoom to 100% or to Fit (⌃Z), elsewhere Actual Size
        // or Zoom to Fit (⌘0, ⌘9); not Z, which goes to the zoom last chosen.
        let toActualSize = steps.contains(.actualSize)
        let viewKey = next.keys.zoom[toActualSize ? .actualSize : .fit]
        let key = next.kind == .picture ? next.keys.tools[.viewerZoomActual] ?? viewKey : viewKey
        zoomLevelButton.toolTip = Tooltips.format(
            toActualSize ? "Actual Size (100%)" : "Zoom to Fit", shortcutLabel: key)
        zoomLevelButton.setAccessibilityLabel("Zoom \(zoomLevelButton.title)")
    }

    // MARK: The viewer's menu

    /// A menu of the bar's: its first item is the button's face, and its items are added by `add`, each with its key
    /// shown while the menu is open.
    @MainActor private struct BarMenu {
        let menu = NSMenu()
        let onAction: (Action) -> Void

        init(face: NSImage?, onAction: @escaping (Action) -> Void) {
            self.onAction = onAction
            // The face shows on the button alone: the item has no title for the button or VoiceOver to read, the
            // button's own label naming it.
            let title = NSMenuItem(title: "", action: nil, keyEquivalent: "")
            title.image = face
            menu.addItem(title)
            menu.autoenablesItems = false
        }

        func add(_ title: String, _ action: Action, key: String? = nil, enabled: Bool = true, on: Bool = false) {
            let onAction = onAction
            let item = ClosureMenuItem(title: title) { onAction(action) }
            // The key is the item's only while the menu is open, shown as every menu shows keys, lined up with the
            // submenus' arrows: a pop-up button's menu takes its items' keys wherever the keyboard is in the window,
            // so ⌘S in the list saved and ⌘F found in the text. The viewer takes its keys itself while it has the
            // keyboard (`ViewerRootView`).
            if let key, !key.isEmpty {
                if let equivalent = MenuKeyEquivalent.fromLabel(key) {
                    item.shownKey = equivalent
                } else {
                    item.attributedTitle = ViewerHeaderView.titleWithKey(title, key: key)
                }
            }
            item.isEnabled = enabled
            item.state = on ? .on : .off
            menu.addItem(item)
        }

        /// A picture tool's item: its name, its key, dimmed where it doesn't apply, checked where it is on.
        func add(_ command: ShortcutCommandID, in state: State) {
            let tool = state.tools[command] ?? Tool(enabled: false, on: false)
            add(
                ShortcutCommands.definition(command).label, .tool(command), key: state.keys.tools[command],
                enabled: tool.enabled, on: tool.on)
        }

        /// A separator, unless the menu has no item yet past its face or ends with one.
        func separate() {
            if let last = menu.items.last, !last.isSeparatorItem, menu.items.count > 1 { menu.addItem(.separator()) }
        }
    }

    private func viewerMenu(_ state: State) -> NSMenu {
        let bar = BarMenu(face: ViewerMenuButton.face("ellipsis", "Viewer")) { [weak self] in self?.onAction($0) }
        let menu = bar.menu
        // Only what applies to the file shown: text's items for text, a picture's zooms for a picture.
        if state.isText {
            bar.add("Save", .save, key: state.keys.save, enabled: state.isDirty)
            bar.add("Revert to Saved", .revert, enabled: state.isDirty)
        }
        // Markdown's Source or Preview, which a narrow bar leaves out.
        if state.hasPreview, !state.isEditing {
            bar.separate()
            bar.add("Source", .preview(false), on: !state.showsPreview)
            bar.add("Preview", .preview(true), on: state.showsPreview)
        }
        bar.separate()
        let atLast = state.position.map { $0.index >= $0.count - 1 } ?? true
        let atFirst = state.position.map { $0.index <= 0 } ?? true
        bar.add("Next Item", .next, key: state.keys.next, enabled: !atLast)
        bar.add("Previous Item", .previous, key: state.keys.previous, enabled: !atFirst)
        if state.canFind {
            bar.separate()
            bar.add("Find…", .find, key: "⌘F")
        }
        if state.isText {
            let language = NSMenuItem(title: "Language", action: nil, keyEquivalent: "")
            language.submenu = NSMenu()
            for each in TextLanguage.all {
                let item = ClosureMenuItem(title: each.name) { [weak self] in self?.onAction(.language(each.id)) }
                item.state = each.id == state.languageID ? .on : .off
                language.submenu?.addItem(item)
            }
            menu.addItem(language)
        }
        // The zoom's steps for what zooms with the scales of their own among them, smallest first (the owner,
        // 2026-12-04), then a picture's own zooms (several shown too), the faces among them.
        if state.zoom != nil || state.zoomPresets != nil || state.pictureMenu { bar.separate() }
        func step(_ each: ViewerZoom) {
            guard let zoom = state.zoom else { return }
            bar.add(each.title, .zoom(each), key: state.keys.zoom[each], enabled: zoom.contains(each))
        }
        func preset(_ command: ShortcutCommandID) {
            guard let enabled = state.zoomPresets?[command] else { return }
            bar.add(
                ShortcutCommands.definition(command).label, .barCommand(command), key: state.keys.tools[command],
                enabled: enabled)
        }
        step(.zoomIn)
        step(.zoomOut)
        preset(.viewerZoom25)
        preset(.viewerZoom50)
        step(.actualSize)
        preset(.viewerZoom200)
        step(.fit)
        if state.pictureMenu {
            for command in Self.pictureZooms { bar.add(command, in: state) }
        }
        // What every file has.
        bar.separate()
        if let filmstrip = state.filmstrip {
            bar.add(
                ShortcutCommands.definition(.viewerFilmstrip).label, .tool(.viewerFilmstrip),
                key: state.keys.tools[.viewerFilmstrip], enabled: filmstrip.enabled, on: filmstrip.on)
        }
        bar.add(
            "Show Next File After a Tag Key", .nextAfterTagKey(!state.showsNextAfterTagKey),
            on: state.showsNextAfterTagKey)
        if state.isText {
            bar.separate()
            menu.addItem(appearanceItem(state.settings))
            // View ▸ Zoom In and Zoom Out's keys while text shows.
            bar.add(
                "Bigger Text",
                .settings { $0.fontSize = min(TextViewerSettings.fontSizes.upperBound, $0.fontSize + 1) },
                key: state.keys.zoom[.zoomIn])
            bar.add(
                "Smaller Text",
                .settings { $0.fontSize = max(TextViewerSettings.fontSizes.lowerBound, $0.fontSize - 1) },
                key: state.keys.zoom[.zoomOut])
            bar.add("Wrap Lines", .settings { $0.wrapLines.toggle() }, on: state.settings.wrapLines)
            bar.add("Line Numbers", .settings { $0.lineNumbers.toggle() }, on: state.settings.lineNumbers)
        }
        // Show in Toolbar, so it is found without a right-click on the bar.
        bar.separate()
        let toolbar = NSMenuItem(title: "Toolbar", action: nil, keyEquivalent: "")
        toolbar.submenu = toolbarMenu(state)
        menu.addItem(toolbar)
        bar.separate()
        if state.opensInEditor { bar.add("Edit in Text Editor", .openInEditor) }
        bar.add("Close Viewer", .close, key: "⎋")
        return menu
    }

    /// The Picture menu, while a picture shows: its tools in groups, dimmed where they don't apply to it and checked
    /// where they are on, then RAW Files: what RAW files show, then Use Saved Edits and Auto-Adjust, in the menu itself
    /// rather than a submenu, to be found.
    private func pictureMenu(_ state: State) -> NSMenu {
        let bar = BarMenu(face: ViewerMenuButton.face("camera.aperture", "Picture")) { [weak self] in
            self?.onAction($0)
        }
        for group in Self.pictureMenuGroups {
            bar.separate()
            // Live Text only on a Mac that reads text in pictures.
            for command in group where PictureTextReader.isSupported || !Self.liveTextCommands.contains(command) {
                bar.add(command, in: state)
            }
        }
        bar.separate()
        bar.menu.addItem(.sectionHeader(title: "RAW Files"))
        for shown in RawFilesShow.allCases {
            bar.add(shown.label, .settings { $0.rawFiles.show = shown }, on: state.rawFiles.show == shown)
        }
        for command in Self.rawFilesCommands { bar.add(command, in: state) }
        return bar.menu
    }

    /// Show in Toolbar: the buttons the bar can show for the kind of file shown, each under its section's heading and
    /// checked while ticked; then Restore Default Toolbar, while the bar isn't the default. A click ticks or unticks
    /// for every viewer, as the app keeps it.
    func toolbarMenu(_ state: State) -> NSMenu {
        let menu = NSMenu(title: "Toolbar")
        menu.autoenablesItems = false
        let ticked = ViewerToolbar.shown(state.settings.toolbarItems)
        for section in ViewerToolbarSection.sections(for: state.kind) {
            menu.addItem(.sectionHeader(title: section.title))
            for item in section.items where PictureTextReader.isSupported || !Self.liveTextItems.contains(item) {
                let entry = ClosureMenuItem(title: item.label) { [weak self] in
                    self?.onAction(.settings { $0.toolbarItems = ViewerToolbar.toggling(item, in: $0.toolbarItems) })
                }
                entry.state = ticked.contains(item) ? .on : .off
                menu.addItem(entry)
            }
        }
        menu.addItem(.separator())
        let restore = ClosureMenuItem(title: "Restore Default Toolbar") { [weak self] in
            self?.onAction(.settings { $0.toolbarItems = nil })
        }
        restore.isEnabled = state.settings.toolbarItems != nil
        menu.addItem(restore)
        return menu
    }

    /// A right-click anywhere on the bar, its buttons too, shows Show in Toolbar, as a right-click on a Mac's toolbar
    /// does.
    override func menu(for event: NSEvent) -> NSMenu? {
        guard let state else { return nil }
        return toolbarMenu(state)
    }

    private func appearanceItem(_ settings: TextViewerSettings) -> NSMenuItem {
        let item = NSMenuItem(title: "Appearance", action: nil, keyEquivalent: "")
        let menu = NSMenu()
        func add(_ title: String, on: Bool, _ change: @escaping (inout TextViewerSettings) -> Void) {
            let entry = ClosureMenuItem(title: title) { [weak self] in self?.onAction(.settings(change)) }
            entry.state = on ? .on : .off
            menu.addItem(entry)
        }
        for appearance in TextViewerAppearance.allCases {
            add(appearance.label, on: settings.viewerAppearance == appearance) { $0.viewerAppearance = appearance }
        }
        menu.addItem(.sectionHeader(title: "Light Theme"))
        for theme in TextViewerTheme.light {
            add(theme.name, on: settings.lightTheme == theme.id) { $0.lightTheme = theme.id }
        }
        menu.addItem(.sectionHeader(title: "Dark Theme"))
        for theme in TextViewerTheme.dark {
            add(theme.name, on: settings.darkTheme == theme.id) { $0.darkTheme = theme.id }
        }
        item.submenu = menu
        return item
    }

    @objc private func toolPressed(_ sender: NSButton) {
        guard let tool = toolButtons.first(where: { $0.value === sender })?.key else { return }
        // The button shows the tool's state, which the viewer sets: a press that does nothing leaves it as it was.
        let on =
            switch tool {
            case .filmstrip: state?.filmstrip?.on == true
            case .sync: state?.tools[.viewerSyncPictures]?.on == true
            default: state?.pictureBar?.on.contains(tool) == true
            }
        sender.state = on ? .on : .off
        showBezels()
        onAction(.tool(tool.command))
    }

    @objc private func zoomOut() { onAction(.zoom(.zoomOut)) }
    @objc private func zoomIn() { onAction(.zoom(.zoomIn)) }
    /// 100% where the file isn't at it, otherwise fit, as Z does.
    @objc private func zoomLevelPressed() {
        onAction(.zoom(state?.zoom?.contains(.actualSize) == true ? .actualSize : .fit))
    }
    /// The next face, or with ⌥ held as it is clicked the one before: only a click's ⌥ counts, not a key's left in
    /// the event at hand (VoiceOver's ⌃⌥ pressing the button).
    @objc private func facesPressed() {
        let event = NSApp.currentEvent
        let clicked = event.map { [.leftMouseDown, .leftMouseUp].contains($0.type) } ?? false
        let back = clicked && event?.modifierFlags.contains(.option) == true
        onAction(.tool(back ? .viewerZoomToPreviousFace : .viewerZoomToFace))
    }
    @objc private func rotateLeft() { onAction(.tool(.viewerRotateLeft)) }
    @objc private func rotateRight() { onAction(.tool(.viewerRotateRight)) }
    @objc private func previous() { onAction(.previous) }
    @objc private func next() { onAction(.next) }
    /// The checkbox asks for Follow and shows it as the viewer has it: put back at once, it is turned on or off only
    /// as the viewer's Follow is (not at all on Cancel to a question about edits).
    @objc private func followChanged() {
        let on = followButton.state == .on
        followButton.state = state?.follows == true ? .on : .off
        onAction(.follow(on))
    }
    @objc private func save() { onAction(.save) }
    @objc private func close() { onAction(.close) }
    @objc private func previewChanged() { onAction(.preview(previewSwitch.selectedSegment == 1)) }
    @objc private func editChanged() { onAction(.editing(editSwitch.selectedSegment == 1)) }

    override func draw(_ dirtyRect: NSRect) {
        ChromeColors.color(infoTheme.palette.borderLight).setFill()
        NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()
    }

    override func layout() {
        super.layout()
        let palette = infoTheme.palette
        nameLabel.textColor = ChromeColors.color(palette.textPrimary)
        for label in [editedLabel, positionLabel, badge] {
            label.textColor = ChromeColors.color(palette.textSecondary)
        }
        tagsView.textColor = ChromeColors.color(palette.textSecondary)
        backdrop.frame = NSRect(x: 0, y: 0, width: bounds.width, height: max(0, bounds.height - 1))
        let centerY = DesignTokens.paneContentTop + style.buttonHeight / 2
        func place(_ view: NSView, x: Double, width: Double) {
            let height =
                view is NSTextField ? view.intrinsicContentSize.height : view === spinner ? 16 : style.buttonHeight
            view.frame = NSRect(x: x.rounded(), y: (centerY - height / 2).rounded(), width: width, height: height)
        }
        func fitting(_ view: NSView) -> Double { Double(ceil(view.fittingSize.width)) }
        let iconButtons = itemViews.filter { $0 !== zoomLevelButton } + [previousButton, nextButton, closeButton]
        func width(of view: NSView) -> Double {
            if view === menuButton || view === pictureMenuButton { return style.menuWidth }
            if view === spinner { return 16 }
            if view === zoomLevelButton { return zoomLevelWidth(fitting: fitting(view)) }
            if view === tagsView { return Double(tagsView.fittingWidth) }
            if iconButtons.contains(where: { $0 === view }) { return style.buttonWidth }
            return fitting(view)
        }
        // The buttons of one cluster sit closer, a group's gap between clusters; the two menus are a cluster too.
        let menus: [NSView] = [pictureMenuButton, menuButton]
        func group(of view: NSView) -> Int? {
            if menus.contains(where: { $0 === view }) { return -1 }
            return ViewerToolbarItem.allCases.first { item in controls(item).contains { $0 === view } }.map(cluster)
        }
        // Right to left: the gap after placing `view` before the next shown one.
        func spacing(after view: NSView, before next: NSView?) -> Double {
            guard let next, let mine = group(of: view) else { return style.gap }
            return group(of: next) == mine ? style.inGroupGap : style.groupGap
        }
        // The name keeps at least this much; what doesn't fit beside it is left out a step at a time, the least
        // needed first (`leftOut`). The Picture menu and ⋯ hold all of it, so they and Close Viewer are never left
        // out.
        let nameMinimum = 90.0
        let rightViews: [NSView] =
            [closeButton, menuButton, pictureMenuButton] + itemViews.reversed()
            + [editSwitch, saveButton, previewSwitch]
        // The steps to the previous and next file come first, at a place that doesn't move: after them the count and
        // the name, whose widths change from file to file.
        let beforeName: [NSView] = [previousButton, nextButton, positionLabel]
        let afterName: [NSView] = [tagsView, ratingLabel, editedLabel, followButton, badge, spinner]
        var shown = stateShown
        func shownOnly(_ views: [NSView]) -> [NSView] { views.filter { shown.contains(ObjectIdentifier($0)) } }
        func total(_ views: [NSView], spaced: Bool = false) -> Double {
            let visible = shownOnly(views)
            return visible.enumerated().reduce(0) { sum, item in
                let next = item.offset + 1 < visible.count ? visible[item.offset + 1] : nil
                return sum + width(of: item.element) + (spaced ? spacing(after: item.element, before: next) : style.gap)
            }
        }
        // Focus Peaking first, then the Zoom tool (Z and a double-click do what it does), the buttons Show in Toolbar
        // adds to the default's, Rotate, text's buttons, the zoom's steps, the faces, the zoom, Source or Preview, the
        // badge, Find, the picture's tools (the focus point first, Select Area and Live Text among them), Sync Pictures, the filmstrip, Compare, the file's tags with its stars, the place among the folder's
        // files and its steps.
        let leftOut: [[NSView]] = [
            controls(.focusPeaking), controls(.zoomTool), controls(.navigator), controls(.autoAdjust),
            controls(.useSavedEdits), controls(.rawPreview), controls(.scores),
            controls(.focusZoom), controls(.makeSelect),
            controls(.swapCompare), controls(.extendSelection), controls(.nextAfterTagKey),
            controls(.rotate), controls(.textSize), controls(.lineNumbers), controls(.wrapLines),
            controls(.openInEditor), [zoomOutButton, zoomInButton], controls(.faces), [zoomLevelButton],
            [previewSwitch], [spinner, badge], controls(.find), controls(.focusPoint), controls(.selectArea),
            controls(.liveText),
            controls(.info),
            controls(.exposureWarnings),
            controls(.histogram), controls(.sync), controls(.filmstrip), controls(.compare), [tagsView, ratingLabel],
            [positionLabel],
            [previousButton, nextButton],
        ]
        for views in leftOut {
            if 24 + total(rightViews, spaced: true) + total(beforeName) + total(afterName) + nameMinimum
                <= Double(bounds.width)
            {
                break
            }
            for view in views { shown.remove(ObjectIdentifier(view)) }
        }
        for view in managed { view.isHidden = !shown.contains(ObjectIdentifier(view)) }

        var right = Double(bounds.width) - 12
        let rightShown = shownOnly(rightViews)
        for (index, view) in rightShown.enumerated() {
            let size = width(of: view)
            right -= size
            place(view, x: right, width: size)
            right -= spacing(after: view, before: index + 1 < rightShown.count ? rightShown[index + 1] : nil)
        }
        // One shape behind each run of shown buttons of one group, a little larger than they are.
        var shapes: [NSRect] = []
        var run: (group: Int, frame: NSRect)?
        for view in rightShown.reversed() {
            guard let mine = group(of: view), mine >= 0 else {
                if let done = run { shapes.append(done.frame) }
                run = nil
                continue
            }
            if let current = run, current.group == mine {
                run = (mine, current.frame.union(view.frame))
            } else {
                if let done = run { shapes.append(done.frame) }
                run = (mine, view.frame)
            }
        }
        if let done = run { shapes.append(done.frame) }
        groupBackdrop.frame = bounds
        groupBackdrop.shapes = shapes.map { $0.insetBy(dx: -style.groupPadding, dy: -style.groupPadding) }
        groupBackdrop.radius = style.groupRadius
        var left = 14.0
        for view in shownOnly(beforeName) {
            let size = width(of: view)
            place(view, x: left, width: size)
            left += size + style.gap
        }
        let available = max(40, right - left - total(afterName))
        let nameWidth = min(fitting(nameLabel), available)
        place(nameLabel, x: left, width: nameWidth)
        left += nameWidth + style.gap
        for view in shownOnly(afterName) {
            let size = width(of: view)
            place(view, x: left, width: size)
            left += size + style.gap
        }
    }

    /// The zoom's width: that of the widest level it can say, so the buttons beside it stay where they are as the
    /// zoom goes from 99% to 100% or to 1,600%.
    private func zoomLevelWidth(fitting: Double) -> Double {
        let font =
            zoomLevelButton.font ?? .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        func text(_ title: String) -> Double {
            Double(ceil((title as NSString).size(withAttributes: [.font: font]).width))
        }
        let padding = fitting - text(zoomLevelButton.title)
        let widest = Int((ViewerImageView.scales.upperBound * 100).rounded())
        return max(style.zoomLevelMinWidth, padding + text("\(FormatLocale.count(widest))%"), fitting)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsLayout = true
        needsDisplay = true
    }
}

/// The viewer's ⋯ menu. Its items have their keys only while it is open (`menuWillOpen`), so a key pressed in the list
/// (⌘F, Find Files; ⌘S) never reaches an item of this menu.
final class ViewerMenuButton: NSPopUpButton {
    override func performKeyEquivalent(with event: NSEvent) -> Bool { false }

    /// A right-click shows the bar's Show in Toolbar, as on its other buttons, not the button's own menu.
    override func menu(for event: NSEvent) -> NSMenu? { superview?.menu(for: event) }

    /// The button shows its menu's first item's image alone, centered (`face`), with no arrow of the pop-up's own at
    /// its far edge.
    static func prepare(_ button: NSPopUpButton) {
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleNone
        (button.cell as? NSPopUpButtonCell)?.arrowPosition = .noArrow
    }

    /// A menu button's face: `symbol` at the size of the bar's other symbols and, close beside it, a small chevron that
    /// says a menu opens, the two centered as one, as a toolbar's menu draws them. A template, so it takes the
    /// button's color, dimmed and in either appearance.
    static func face(_ symbol: String, _ description: String) -> NSImage? {
        if let made = faces[symbol] { return made }
        let size = NSFont.systemFontSize(for: .regular)
        guard
            let main = NSImage(systemSymbolName: symbol, accessibilityDescription: description)?
                .withSymbolConfiguration(.init(pointSize: size, weight: .regular)),
            let chevron = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: size * 0.62, weight: .semibold))
        else { return nil }
        let gap = 3.0
        let whole = NSSize(
            width: main.size.width + gap + chevron.size.width, height: max(main.size.height, chevron.size.height))
        let image = NSImage(size: whole, flipped: false) { _ in
            main.draw(in: NSRect(origin: NSPoint(x: 0, y: (whole.height - main.size.height) / 2), size: main.size))
            chevron.draw(
                in: NSRect(
                    origin: NSPoint(x: main.size.width + gap, y: (whole.height - chevron.size.height) / 2),
                    size: chevron.size))
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = description
        faces[symbol] = image
        return image
    }

    @MainActor private static var faces: [String: NSImage] = [:]
}

extension ViewerHeaderView {
    /// "Save" with "⌘S" at the menu's right edge, in the secondary color, as a menu shows an item's key.
    static func titleWithKey(_ title: String, key glyphs: String) -> NSAttributedString {
        let font = NSFont.menuFont(ofSize: 0)
        let paragraph = NSMutableParagraphStyle()
        paragraph.tabStops = [NSTextTab(textAlignment: .right, location: 230)]
        let text = NSMutableAttributedString(
            string: title + "\t", attributes: [.font: font, .paragraphStyle: paragraph])
        text.append(
            NSAttributedString(
                string: glyphs,
                attributes: [.font: font, .paragraphStyle: paragraph, .foregroundColor: NSColor.secondaryLabelColor]))
        return text
    }
}

/// A menu item that runs a closure.
final class ClosureMenuItem: NSMenuItem {
    private let run: () -> Void
    /// The key the item shows while its menu is open, where the menu gives keys only then.
    var shownKey: MenuKeyEquivalent?
    /// Whether the item can be chosen, asked as a menu that enables its own items opens; nil, always.
    var available: (() -> Bool)?

    init(title: String, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not used") }

    @objc private func fire() { run() }
}

extension ClosureMenuItem: NSMenuItemValidation {
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool { available?() ?? true }
}

/// Over the text when another app changed the file while it has edits.
final class ViewerConflictBar: NSView {
    /// Another app changed the file under the edits, or the file went.
    enum Kind: Equatable {
        case changed
        /// What happened to the file: Save puts it back where it was.
        case gone(String)
    }

    static let height = 34.0
    var onKeepMine: () -> Void = {}
    var onUseDisk: () -> Void = {}
    /// Keep My Edits only puts the bar away: the next Save writes the edits over the other app's change.
    private static let changedText =
        "Another app changed this file while you were editing it. Saving your edits replaces that version."
    private let label = FlushTextField(labelWithString: changedText)
    private let useDisk = NSButton(title: "Use Their Version", target: nil, action: nil)
    private let keepMine = NSButton(title: "Keep My Edits", target: nil, action: nil)

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        setAccessibilityIdentifier("textViewer.conflict")
        label.font = ThemeFonts.sans(DesignTokens.typeScale.callout)
        label.lineBreakMode = .byTruncatingTail
        for button in [useDisk, keepMine] {
            button.bezelStyle = .push
            button.controlSize = .regular
            button.target = self
            addSubview(button)
        }
        useDisk.action = #selector(useDiskPressed)
        keepMine.action = #selector(keepMinePressed)
        keepMine.keyEquivalent = ""
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    /// Shown as `kind` says: a file that went has no file on disk to use, nor anything to keep edits over.
    func show(_ kind: Kind) {
        switch kind {
        case .changed:
            label.stringValue = Self.changedText
            label.toolTip = Self.changedText
            useDisk.isHidden = false
            keepMine.isHidden = false
        case .gone(let text):
            label.stringValue = text
            label.toolTip = text
            useDisk.isHidden = true
            keepMine.isHidden = true
        }
        isHidden = false
        needsLayout = true
    }

    @objc private func useDiskPressed() { onUseDisk() }
    @objc private func keepMinePressed() { onKeepMine() }

    override func layout() {
        super.layout()
        layer?.backgroundColor = NSColor.systemYellow.withAlphaComponent(0.18).cgColor
        label.textColor = ChromeColors.color(infoTheme.palette.textPrimary)
        var right = Double(bounds.width) - 10
        for button in [keepMine, useDisk] where !button.isHidden {
            let width = Double(ceil(button.fittingSize.width))
            right -= width
            button.frame = NSRect(x: right, y: 5, width: width, height: 24)
            right -= 8
        }
        let height = label.intrinsicContentSize.height
        label.frame = NSRect(x: 14, y: (Self.height - height) / 2, width: max(0, right - 14), height: height)
    }
}

/// What the viewer shows in place of a file: no file in the folder, a file too large, one that can't be read.
final class ViewerMessageView: NSView {
    enum Kind {
        /// The Viewer view on a folder with nothing in it.
        case noFiles
        /// The Viewer view with nothing selected, as every view shows nothing selected (the owner, 2026-12-05).
        case noSelection
        case tooLarge(String, Int64)
        case unreadable(String)
        /// The file went while shown, and what the title says of it.
        case gone(TextViewerController.GoneFile, String)
    }

    var theme: TextViewerTheme? {
        didSet { needsLayout = true }
    }
    var onOpenInEditor: () -> Void = {}
    private let icon = NSImageView()
    private let title = FlushTextField(labelWithString: "")
    private let detail = FlushTextField(wrappingLabelWithString: "")
    private let button = NSButton(title: "Edit in Text Editor", target: nil, action: nil)

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityIdentifier("textViewer.message")
        title.font = ThemeFonts.sans(DesignTokens.typeScale.title3, .semibold)
        title.alignment = .center
        detail.font = ThemeFonts.sans(DesignTokens.typeScale.callout)
        detail.alignment = .center
        button.bezelStyle = .push
        button.target = self
        button.action = #selector(openInEditor)
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 40, weight: .light)
        for view in [icon, title, detail, button] { addSubview(view) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    @objc private func openInEditor() { onOpenInEditor() }

    /// The title shown, as it reads.
    var shownTitle: String { title.stringValue }

    func show(_ kind: Kind) {
        button.isHidden = true
        switch kind {
        case .noFiles:
            icon.image = NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
            title.stringValue = "No Files Here"
            detail.stringValue = "This folder is empty."
        case .noSelection:
            icon.image = NSImage(systemSymbolName: "square.dashed", accessibilityDescription: nil)
            title.stringValue = "No Selection"
            detail.stringValue = "Choose an item in the strip, or press → for the first item and ← for the last."
        case .tooLarge(let name, let size):
            icon.image = NSImage(systemSymbolName: "doc.text", accessibilityDescription: nil)
            title.stringValue = "“\(name)” is too large to view here"
            let limit = SizeText.size(ViewerFile.viewLimit)
            detail.stringValue =
                "It is \(SizeText.size(size)). Files up to \(limit) are shown."
            button.isHidden = false
        case .unreadable(let text):
            icon.image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
            title.stringValue = "Can’t Show This File"
            detail.stringValue = text
        case .gone(let how, let text):
            icon.image = NSImage(systemSymbolName: how == .trashed ? "trash" : "doc", accessibilityDescription: nil)
            title.stringValue = text
            detail.stringValue =
                how == .trashed
                ? "It isn’t where it was any more." : "It was deleted, or moved where it can’t be followed."
        }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let text = theme.map { NSColor($0.text) } ?? .labelColor
        let secondary = theme.map { NSColor($0.gutterText) } ?? .secondaryLabelColor
        title.textColor = text
        detail.textColor = secondary
        icon.contentTintColor = secondary
        let width = min(Double(bounds.width) - 40, 420)
        let detailHeight = Double(
            detail.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: width, height: 400)).height ?? 18)
        let total = 52 + 12 + 22 + 6 + detailHeight + (button.isHidden ? 0 : 36)
        var y = max(20, (Double(bounds.height) - total) / 2)
        let x = (Double(bounds.width) - width) / 2
        icon.frame = NSRect(x: (Double(bounds.width) - 52) / 2, y: y, width: 52, height: 52)
        y += 64
        title.frame = NSRect(x: x, y: y, width: width, height: 22)
        y += 28
        detail.frame = NSRect(x: x, y: y, width: width, height: detailHeight)
        y += detailHeight + 12
        let buttonWidth = Double(ceil(button.fittingSize.width))
        button.frame = NSRect(x: (Double(bounds.width) - buttonWidth) / 2, y: y, width: buttonWidth, height: 24)
    }
}

/// How the viewer's bar looks, in one place: the bar asks it for its buttons' kind, sizes and gaps, so another look is a
/// change here and nowhere else. Today's: the system's bordered buttons at the regular size, as the panes' bars have.
struct ViewerBarStyle: Sendable {
    var bezel: NSButton.BezelStyle = .push
    var controlSize: NSControl.ControlSize = .regular
    var buttonWidth = 28.0
    var buttonHeight = 24.0
    var menuWidth = 38.0
    var zoomLevelMinWidth = 52.0
    /// Between buttons of one group (the picture's tools, the zoom, Rotate), between groups, and between the rest.
    var inGroupGap = 4.0
    var groupGap = 12.0
    var gap = 8.0
    /// The shape behind a group: how far it reaches past its buttons, and its corners.
    var groupPadding = 2.0
    var groupRadius = 8.0
    /// The shape's color, the system's for a grouped control's track.
    var groupFill: NSColor { .tertiarySystemFill }

    static let current = ViewerBarStyle()

    @MainActor func configure(_ button: NSButton) {
        button.bezelStyle = bezel
        button.controlSize = controlSize
    }
}

/// The shapes behind the bar's groups of buttons, drawn under them; a press goes to what is under it.
private final class GroupBackdrop: NSView {
    var shapes: [NSRect] = [] {
        didSet { if shapes != oldValue { needsDisplay = true } }
    }
    var radius = 8.0 {
        didSet { if radius != oldValue { needsDisplay = true } }
    }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        ViewerBarStyle.current.groupFill.setFill()
        for shape in shapes where shape.intersects(dirtyRect) {
            NSBezierPath(roundedRect: shape, xRadius: radius, yRadius: radius).fill()
        }
    }
}

extension ViewerHeaderView: NSMenuDelegate {
    /// The ⋯ menu's items take their keys as it opens, to show them, and give them up as it closes: closed, the
    /// viewer acts on them itself.
    func menuWillOpen(_ menu: NSMenu) {
        guard menu === menuButton.menu || menu === pictureMenuButton.menu else { return }
        for case let item as ClosureMenuItem in menu.items {
            item.keyEquivalent = item.shownKey?.key ?? ""
            item.keyEquivalentModifierMask = item.shownKey?.modifiers ?? []
        }
    }

    func menuDidClose(_ menu: NSMenu) {
        guard menu === menuButton.menu || menu === pictureMenuButton.menu else { return }
        for case let item as ClosureMenuItem in menu.items { item.keyEquivalent = "" }
    }

    /// The ⋯ menu or the Picture menu made again as it opens when only the zoom changed since it was made.
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let state else { return }
        let fresh: NSMenu
        if menuIsStale, menu === menuButton.menu {
            menuIsStale = false
            fresh = viewerMenu(state)
        } else if pictureMenuIsStale, menu === pictureMenuButton.menu, state.pictureMenu {
            pictureMenuIsStale = false
            fresh = pictureMenu(state)
        } else {
            return
        }
        menu.removeAllItems()
        for item in fresh.items {
            fresh.removeItem(item)
            menu.addItem(item)
        }
    }
}
