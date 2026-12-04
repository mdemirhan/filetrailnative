import AppKit
import FTFileSystem
import FTFoundation

/// The bar over a file in a pane. It holds only what applies now: the file's name and whether it has unsaved edits;
/// for a file in place, the steps to the previous and next file and its place among the folder's files, first, so the
/// steps stay where they are whatever the name or the count is, and a click after click goes on; for a file beside
/// the list, Follow; Save while there are edits; Source or Preview for Markdown; Read or Edit; the viewer's own menu
/// (⋯), which holds the rest with its keys; and last, at the right end where it never moves, the button that closes
/// the viewer, as Esc does. The system's controls at the regular size, as the panes' bars have them.
final class ViewerHeaderView: NSView {
    struct State: Equatable {
        var name: String
        var mode: ViewerPreference.Mode
        var isText: Bool
        var isEditing: Bool
        var isDirty: Bool
        var hasPreview: Bool
        var showsPreview: Bool
        var languageID: String
        var position: Position?
        var settings: TextViewerSettings
        /// Which of Zoom In, Zoom Out, Actual Size and Zoom to Fit would change a PDF or Quick Look's preview; nil for
        /// a file that doesn't zoom, whose menu has none of them.
        var zoom: Set<ViewerZoom>?
        /// Find… is in the menu: for the text, and for a PDF.
        var canFind = false
        /// The keys chosen in Settings → Shortcuts for Save, Next File, Previous File and the zoom, as the menu writes
        /// them.
        var keys = Keys()
        /// The picture's tools in the bar: nil for a file that isn't a picture, whose bar stays as it was.
        var pictureBar: PictureBar?
        /// The picture's tools in the ⋯ menu, while a picture shows: dimmed where they don't apply to it.
        var tools: [ShortcutCommandID: Tool] = [:]
        /// The ⋯ menu has the picture's tools and what RAW files show: while a picture shows, Survey's pictures too,
        /// whose bar has no tools.
        var pictureMenu = false
        /// The filmstrip, in the bar and the menu for every kind of file in place of a folder; nil beside the list,
        /// where the list is the strip.
        var filmstrip: Tool?
        /// After a tag key, the next file shows.
        var showsNextAfterTagKey = false
        /// Edit in Text Editor applies: text, and a document a text editor edits (RTF).
        var opensInEditor = false
        var rawFiles = RawFilesShow.embeddedThenRaw
        /// The zoom of a picture, a PDF or a document, as the bottom bar says it; nil for a file that doesn't zoom.
        var zoomPercent: Int?
        /// Follow applies: the window has two panes and the other shows a folder, not a file.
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
        /// "Embedded JPEG", "RAW", "Not supported by macOS"; nil for a picture that isn't a RAW.
        var badge: String?
        /// The RAW is being rendered: a spinner beside the badge.
        var rendering: Bool
    }

    /// The tools of the ⋯ menu, in its order, with the separator before Rotate.
    static let menuTools: [ShortcutCommandID] = [
        .viewerZoom, .viewerZoomActual, .viewerZoomToFace, .viewerZoomToPreviousFace, .viewerRawPreview,
        .viewerHistogram,
        .viewerExposureWarnings,
        .viewerFocusPeaking, .viewerInfo, .viewerNavigator, .viewerCompare, .viewerMakeSelect, .viewerSwapCompare,
        .viewerLinkAgain, .viewerExtendSurveyRight, .viewerExtendSurveyLeft, .viewerFilmstrip, .viewerRotateRight,
        .viewerRotateLeft,
    ]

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
        /// Show Next File After a Tag Key turned on or off.
        case nextAfterTagKey(Bool)
    }

    var onAction: (Action) -> Void = { _ in }

    static var height: Double { DesignTokens.paneContentTop + 24 + 8 + 1 }

    private let backdrop = ContentBackdrop()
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
    private let closeButton = NSButton()
    /// Zoom Out, the zoom (100% or Fit, as Z), Zoom In: for a picture, a PDF or a document that zooms.
    private let zoomOutButton = NSButton()
    private let zoomLevelButton = NSButton(title: "", target: nil, action: nil)
    private let zoomInButton = NSButton()
    /// Turn the picture on screen, left and right.
    private let rotateLeftButton = NSButton()
    private let rotateRightButton = NSButton()
    private let style = ViewerBarStyle.current
    /// The picture's tools, in the order the bar shows them.
    private let toolButtons: [PictureTool: NSButton] = Dictionary(
        uniqueKeysWithValues: PictureTool.allCases.map { ($0, NSButton()) })
    private let badge = FlushTextField(labelWithString: "")
    private let spinner = NSProgressIndicator()
    private var state: State?
    /// The state changed only in its zoom since the ⋯ menu was made: it is made again as it opens.
    private var menuIsStale = false
    /// The controls the state shows; layout leaves out those that don't fit.
    private var stateShown = Set<ObjectIdentifier>()
    private var tools: [NSView] { PictureTool.allCases.compactMap { toolButtons[$0] } }
    private var managed: [NSView] {
        [
            editedLabel, tagsView, ratingLabel, previousButton, positionLabel, nextButton, followButton, saveButton,
            previewSwitch,
            editSwitch, menuButton, closeButton, badge, spinner,
        ] + tools + zoomGroup + rotateGroup
    }
    private var zoomGroup: [NSView] { [zoomOutButton, zoomLevelButton, zoomInButton] }
    private var rotateGroup: [NSView] { [rotateLeftButton, rotateRightButton] }

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityIdentifier("textViewer.header")
        addSubview(backdrop)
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

        configure(previousButton, symbol: "arrow.left", tip: "Previous File", action: #selector(previous))
        configure(nextButton, symbol: "arrow.right", tip: "Next File", action: #selector(next))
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

        menuButton.controlSize = .regular
        menuButton.bezelStyle = .push
        menuButton.toolTip = "Save, other files, find, zoom, the picture’s tools, language and the viewer’s look"
        menuButton.setAccessibilityIdentifier("textViewer.menu")
        menuButton.setAccessibilityLabel("Viewer")
        addSubview(menuButton)

        for tool in PictureTool.allCases {
            guard let button = toolButtons[tool] else { continue }
            configure(button, symbol: tool.symbol, tip: tool.label, action: #selector(toolPressed(_:)))
            button.setButtonType(.pushOnPushOff)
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
        configure(rotateLeftButton, symbol: "rotate.left", tip: "Rotate Left", action: #selector(rotateLeft))
        configure(rotateRightButton, symbol: "rotate.right", tip: "Rotate Right", action: #selector(rotateRight))
        for (button, id) in [
            (zoomOutButton, "zoomOut"), (zoomLevelButton, "zoomLevel"), (zoomInButton, "zoomIn"),
            (rotateLeftButton, "rotateLeft"), (rotateRightButton, "rotateRight"),
        ] {
            button.setAccessibilityIdentifier("textViewer.\(id)")
            button.isHidden = true
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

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
        let onlyZoomChanged = state != nil && unzoomed == state && (next.zoom == nil) == (state?.zoom == nil)
        state = next
        showZoom(next)
        if onlyZoomChanged {
            // The ⋯ menu's zoom items follow it as the menu opens.
            menuIsStale = true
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
        let inPlace = next.mode == .inPlace
        previousButton.isHidden = !inPlace || next.position == nil
        nextButton.isHidden = previousButton.isHidden
        // Dimmed at the ends: the steps stop there.
        previousButton.isEnabled = next.position.map { $0.index > 0 } ?? false
        nextButton.isEnabled = next.position.map { $0.index < $0.count - 1 } ?? false
        positionLabel.isHidden = previousButton.isHidden
        // The keys the buttons have now, chosen in Settings.
        previousButton.toolTip = Tooltips.format("Previous File", shortcutLabel: next.keys.previous)
        nextButton.toolTip = Tooltips.format("Next File", shortcutLabel: next.keys.next)
        if let position = next.position {
            positionLabel.stringValue =
                "\(FormatLocale.count(position.index + 1)) of \(FormatLocale.count(position.count))"
                + (position.ofSelection ? " selected" : "")
        }
        // Beside a folder only: in place too, where it turns the file into one that follows the other pane.
        followButton.isHidden = !next.canFollow
        followButton.state = next.mode == .following ? .on : .off
        saveButton.isHidden = !next.isDirty
        previewSwitch.isHidden = !next.hasPreview || next.isEditing
        previewSwitch.selectedSegment = next.showsPreview ? 1 : 0
        editSwitch.isHidden = !next.isText
        editSwitch.selectedSegment = next.isEditing ? 1 : 0
        // The tools' symbols while a picture shows, each with its key in its tooltip.
        for tool in PictureTool.allCases {
            guard let button = toolButtons[tool] else { continue }
            if tool == .filmstrip {
                // Every file's, in place of a folder.
                button.isHidden = next.filmstrip == nil
                button.state = next.filmstrip?.on == true ? .on : .off
                button.isEnabled = next.filmstrip?.enabled == true
            } else {
                button.isHidden = next.pictureBar == nil
                button.state = next.pictureBar?.on.contains(tool) == true ? .on : .off
                button.isEnabled = next.pictureBar?.enabled.contains(tool) == true
            }
            button.toolTip = Tooltips.format(tool.label, shortcutLabel: next.keys.tools[tool.command])
        }
        badge.stringValue = next.pictureBar?.badge ?? ""
        badge.isHidden = next.pictureBar?.badge == nil
        spinner.isHidden = next.pictureBar?.rendering != true
        if spinner.isHidden { spinner.stopAnimation(nil) } else { spinner.startAnimation(nil) }
        // Rotate, for a picture: its keys in the tooltips.
        rotateLeftButton.isHidden = next.pictureBar == nil
        rotateRightButton.isHidden = next.pictureBar == nil
        rotateLeftButton.toolTip = Tooltips.format("Rotate Left", shortcutLabel: next.keys.tools[.viewerRotateLeft])
        rotateRightButton.toolTip = Tooltips.format("Rotate Right", shortcutLabel: next.keys.tools[.viewerRotateRight])
        menuButton.menu = viewerMenu(next)
        menuButton.menu?.delegate = self
        menuIsStale = false
        stateShown = Set(managed.filter { !$0.isHidden }.map(ObjectIdentifier.init))
        needsLayout = true
    }

    /// The zoom group, for a picture, a PDF or a document that zooms (text's size is in the ⋯ menu): Zoom Out and In
    /// dimmed where they can't go further, and the zoom, which a click sets to 100% or back to fit, as Z does.
    private func showZoom(_ next: State) {
        let zooms = next.zoom != nil && !next.isText
        for button in zoomGroup { button.isHidden = !zooms }
        guard zooms, let steps = next.zoom else { return }
        zoomOutButton.isEnabled = steps.contains(.zoomOut)
        zoomInButton.isEnabled = steps.contains(.zoomIn)
        zoomOutButton.toolTip = Tooltips.format("Zoom Out", shortcutLabel: next.keys.zoom[.zoomOut])
        zoomInButton.toolTip = Tooltips.format("Zoom In", shortcutLabel: next.keys.zoom[.zoomIn])
        zoomLevelButton.title = next.zoomPercent.map { "\(FormatLocale.count($0))%" } ?? "Fit"
        zoomLevelButton.toolTip =
            steps.contains(.actualSize)
            ? Tooltips.format(
                "Actual Size (100%)", shortcutLabel: next.keys.tools[.viewerZoom] ?? next.keys.zoom[.actualSize])
            : Tooltips.format("Zoom to Fit", shortcutLabel: next.keys.tools[.viewerZoom] ?? next.keys.zoom[.fit])
        zoomLevelButton.setAccessibilityLabel("Zoom \(zoomLevelButton.title)")
    }

    // MARK: The viewer's menu

    private func viewerMenu(_ state: State) -> NSMenu {
        let menu = NSMenu()
        let title = NSMenuItem()
        title.image = NSImage(systemSymbolName: "ellipsis.circle", accessibilityDescription: "Viewer")
        menu.addItem(title)
        func add(_ title: String, _ action: Action, key: String? = nil, enabled: Bool = true, on: Bool = false) {
            let item = ClosureMenuItem(title: title) { [weak self] in self?.onAction(action) }
            // The key is the item's only while the menu is open, shown as every menu shows keys, lined up with the
            // submenus' arrows: a pop-up button's menu takes its items' keys wherever the keyboard is in the window,
            // so ⌘S in the list saved and ⌘F found in the text. The viewer takes its keys itself while it has the
            // keyboard (`ViewerRootView`).
            if let key, !key.isEmpty {
                if let equivalent = MenuKeyEquivalent.fromLabel(key) {
                    item.shownKey = equivalent
                } else {
                    item.attributedTitle = Self.titleWithKey(title, key: key)
                }
            }
            item.isEnabled = enabled
            item.state = on ? .on : .off
            menu.addItem(item)
        }
        menu.autoenablesItems = false
        // Only what applies to the file shown: text's items for text, a picture's for a picture.
        func separate() {
            if let last = menu.items.last, !last.isSeparatorItem, menu.items.count > 1 { menu.addItem(.separator()) }
        }
        if state.isText {
            add("Save", .save, key: state.keys.save, enabled: state.isDirty)
            add("Revert to Saved", .revert, enabled: state.isDirty)
        }
        // Markdown's Source or Preview, which a narrow bar leaves out.
        if state.hasPreview, !state.isEditing {
            separate()
            add("Source", .preview(false), on: !state.showsPreview)
            add("Preview", .preview(true), on: state.showsPreview)
        }
        if state.mode == .inPlace {
            separate()
            let atLast = state.position.map { $0.index >= $0.count - 1 } ?? true
            let atFirst = state.position.map { $0.index <= 0 } ?? true
            add("Next File", .next, key: state.keys.next, enabled: !atLast)
            add("Previous File", .previous, key: state.keys.previous, enabled: !atFirst)
        }
        if state.canFind {
            separate()
            add("Find…", .find, key: "⌘F")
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
        if let zoom = state.zoom {
            separate()
            for each in ViewerZoom.allCases {
                add(each.title, .zoom(each), key: state.keys.zoom[each], enabled: zoom.contains(each))
            }
        }
        // A picture's tools while a picture shows, dimmed where they don't apply to it, then what pictures show.
        if state.pictureMenu {
            separate()
            for command in Self.menuTools where command != .viewerFilmstrip {
                if command == .viewerRotateRight { menu.addItem(.separator()) }
                let tool = state.tools[command] ?? Tool(enabled: false, on: false)
                add(
                    ShortcutCommands.definition(command).label, .tool(command), key: state.keys.tools[command],
                    enabled: tool.enabled, on: tool.on)
            }
            // What a RAW shows, in the menu itself rather than a submenu, to be found.
            separate()
            menu.addItem(.sectionHeader(title: "RAW Files Show"))
            for shown in RawFilesShow.allCases {
                add(shown.label, .settings { $0.rawFiles = shown }, on: state.rawFiles == shown)
            }
        }
        // What every file has.
        separate()
        if let filmstrip = state.filmstrip {
            add(
                ShortcutCommands.definition(.viewerFilmstrip).label, .tool(.viewerFilmstrip),
                key: state.keys.tools[.viewerFilmstrip], enabled: filmstrip.enabled, on: filmstrip.on)
        }
        add(
            "Show Next File After a Tag Key", .nextAfterTagKey(!state.showsNextAfterTagKey),
            on: state.showsNextAfterTagKey)
        if state.isText {
            separate()
            menu.addItem(appearanceItem(state.settings))
            // View ▸ Zoom In and Zoom Out's keys while text shows.
            add(
                "Bigger Text",
                .settings { $0.fontSize = min(TextViewerSettings.fontSizes.upperBound, $0.fontSize + 1) },
                key: state.keys.zoom[.zoomIn])
            add(
                "Smaller Text",
                .settings { $0.fontSize = max(TextViewerSettings.fontSizes.lowerBound, $0.fontSize - 1) },
                key: state.keys.zoom[.zoomOut])
            add("Wrap Lines", .settings { $0.wrapLines.toggle() }, on: state.settings.wrapLines)
            add("Line Numbers", .settings { $0.lineNumbers.toggle() }, on: state.settings.lineNumbers)
        }
        separate()
        if state.opensInEditor { add("Edit in Text Editor", .openInEditor) }
        add("Close Viewer", .close, key: "⎋")
        return menu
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
        let on = tool == .filmstrip ? state?.filmstrip?.on == true : state?.pictureBar?.on.contains(tool) == true
        sender.state = on ? .on : .off
        onAction(.tool(tool.command))
    }

    @objc private func zoomOut() { onAction(.zoom(.zoomOut)) }
    @objc private func zoomIn() { onAction(.zoom(.zoomIn)) }
    /// 100% where the file isn't at it, otherwise fit, as Z does.
    @objc private func zoomLevelPressed() {
        onAction(.zoom(state?.zoom?.contains(.actualSize) == true ? .actualSize : .fit))
    }
    @objc private func rotateLeft() { onAction(.tool(.viewerRotateLeft)) }
    @objc private func rotateRight() { onAction(.tool(.viewerRotateRight)) }
    @objc private func previous() { onAction(.previous) }
    @objc private func next() { onAction(.next) }
    @objc private func followChanged() { onAction(.follow(followButton.state == .on)) }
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
        let iconButtons =
            tools + [previousButton, nextButton, closeButton, zoomOutButton, zoomInButton]
            + rotateGroup
        func width(of view: NSView) -> Double {
            if view === menuButton { return style.menuWidth }
            if view === spinner { return 16 }
            if view === zoomLevelButton { return zoomLevelWidth(fitting: fitting(view)) }
            if view === tagsView { return Double(tagsView.fittingWidth) }
            if iconButtons.contains(where: { $0 === view }) { return style.buttonWidth }
            return fitting(view)
        }
        // The groups of buttons that belong together sit closer, a group's gap between them.
        let groups: [[NSView]] = [
            [toolButtons[.histogram], toolButtons[.exposureWarnings], toolButtons[.focusPeaking], toolButtons[.info]]
                .compactMap { $0 },
            [toolButtons[.compare], toolButtons[.filmstrip]].compactMap { $0 },
            zoomGroup, rotateGroup,
        ]
        func group(of view: NSView) -> Int? { groups.firstIndex { $0.contains { $0 === view } } }
        // Right to left: the gap after placing `view` before the next shown one.
        func spacing(after view: NSView, before next: NSView?) -> Double {
            guard let next, let mine = group(of: view) else { return style.gap }
            return group(of: next) == mine ? style.inGroupGap : style.groupGap
        }
        // The name keeps at least this much; what doesn't fit beside it is left out a group at a time, the least
        // needed first: Rotate, the zoom's steps, the zoom, Source or Preview, the badge, each picture tool, the file's
        // tags with its stars, the place among the folder's files and its steps. The ⋯ menu holds all of it. Close Viewer is never left out.
        let nameMinimum = 90.0
        let rightViews: [NSView] =
            [closeButton, menuButton] + rotateGroup.reversed() + zoomGroup.reversed()
            + groups[1].reversed() + groups[0].reversed() + [editSwitch, saveButton, previewSwitch]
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
        // Focus peaking's button first of the tools, kept only where the bar has room for it: ⌃P and the ⋯ menu
        // have it.
        let peaking: [NSView] = toolButtons[.focusPeaking].map { [$0] } ?? []
        let firstOut: [[NSView]] = [
            peaking, rotateGroup, [zoomOutButton, zoomInButton], [zoomLevelButton], [previewSwitch], [spinner, badge],
        ]
        let tools: [NSView] = groups[0].reversed().filter { tool in !peaking.contains { $0 === tool } }
        let others: [NSView] = groups[1].reversed()
        let leftOut: [[NSView]] =
            firstOut + tools.map { [$0] } + others.map { [$0] }
            + [[tagsView, ratingLabel], [positionLabel], [previousButton, nextButton]]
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

    init(title: String, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not used") }

    @objc private func fire() { run() }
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

/// What the viewer shows in place of text: nothing selected, a folder, a file too large, one that can't be read.
final class ViewerMessageView: NSView {
    enum Kind {
        case empty
        case folder(String)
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

    func show(_ kind: Kind) {
        button.isHidden = true
        switch kind {
        case .empty:
            icon.image = NSImage(systemSymbolName: "doc.text", accessibilityDescription: nil)
            title.stringValue = "No File Selected"
            detail.stringValue = "Select a file in the other pane to see it here."
        case .folder(let name):
            icon.image = NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
            title.stringValue = name
            detail.stringValue = "A folder. Select a file in it to see it here."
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
    var menuWidth = 44.0
    var zoomLevelMinWidth = 52.0
    /// Between buttons of one group (the picture's tools, the zoom, Rotate), between groups, and between the rest.
    var inGroupGap = 4.0
    var groupGap = 10.0
    var gap = 8.0

    static let current = ViewerBarStyle()

    @MainActor func configure(_ button: NSButton) {
        button.bezelStyle = bezel
        button.controlSize = controlSize
    }
}

extension ViewerHeaderView: NSMenuDelegate {
    /// The ⋯ menu's items take their keys as it opens, to show them, and give them up as it closes: closed, the
    /// viewer acts on them itself.
    func menuWillOpen(_ menu: NSMenu) {
        guard menu === menuButton.menu else { return }
        for case let item as ClosureMenuItem in menu.items {
            item.keyEquivalent = item.shownKey?.key ?? ""
            item.keyEquivalentModifierMask = item.shownKey?.modifiers ?? []
        }
    }

    func menuDidClose(_ menu: NSMenu) {
        guard menu === menuButton.menu else { return }
        for case let item as ClosureMenuItem in menu.items { item.keyEquivalent = "" }
    }

    /// The ⋯ menu made again as it opens when only the zoom changed since it was made.
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menuIsStale, let state, menu === menuButton.menu else { return }
        menuIsStale = false
        let fresh = viewerMenu(state)
        menu.removeAllItems()
        for item in fresh.items {
            fresh.removeItem(item)
            menu.addItem(item)
        }
    }
}
