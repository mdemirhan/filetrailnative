// Each view's own options as Folder View Options and Tab View Options show them: one view at a time, chosen by its icon
import AppKit
import FTFoundation

/// Each view's own options in one panel (Folder View Options, Tab View Options): a bar of the six views' icons, the
/// toolbar's, each marked with a check while its options are kept, a dash while some are, and a dot while they are
/// changed and not saved; under it, the chosen view's checkbox, which keeps its options or not, and a line for each of
/// them. A view with more than one line has a checkbox on each, which keeps that line alone, the view's checkbox over
/// them on, mixed or off. One view shows at a time, the panel as tall whichever it is, so it doesn't grow with the
/// views.
@MainActor
final class ViewOptionsPanel: NSView {
    /// The view whose options show.
    private(set) var shown: ExplorerViewMode
    /// A view's icon clicked: the window shows that view's options.
    var onChoose: (ExplorerViewMode) -> Void = { _ in }
    /// Keeps the shown view's options, or not: every line, or none.
    let keepBox: ClosureButton
    private let keepNote = NSTextField(labelWithString: "")
    private let keepTitle: NSStackView
    private var mark: NSView?
    private var tabs: [ExplorerViewMode: ViewOptionsTab] = [:]
    private let lines = NSStackView()
    /// The shown view's options as kept: all of them, some, none.
    private var shownKept: NSControl.StateValue = .off

    /// `id` names its parts for tests and the accessibility tree (`<id>.show.<view>`, `<id>.keepView`); `linesHeight`
    /// is the room for the tallest view's lines, as they measure, which the panel keeps whichever view shows (lines
    /// taller than it still fit: the panel grows rather than cut them); `keep` is given the shown view and whether to
    /// keep all its options (with some or none kept) or none (with all).
    init(
        id: String, shown: ExplorerViewMode, rowHeight: Double, linesHeight: Double,
        keep: @escaping (ExplorerViewMode, Bool) -> Void
    ) {
        self.shown = shown
        var showing: () -> (ExplorerViewMode, NSControl.StateValue) = { (shown, .off) }
        keepBox = ClosureButton(checkboxWithTitle: "") { _ in
            let (mode, kept) = showing()
            keep(mode, kept != .on)
        }
        keepBox.allowsMixedState = true
        keepBox.setAccessibilityIdentifier("\(id).keepView")
        keepTitle = NSStackView(views: [keepBox])
        super.init(frame: .zero)
        showing = { [unowned self] in (self.shown, self.shownKept) }
        translatesAutoresizingMaskIntoConstraints = false

        let bar = NSStackView()
        bar.orientation = .horizontal
        bar.distribution = .fillEqually
        bar.spacing = 0
        bar.setAccessibilityElement(true)
        bar.setAccessibilityRole(.radioGroup)
        bar.setAccessibilityLabel("Views")
        for mode in ExplorerViewMode.menuOrder {
            let tab = ViewOptionsTab(mode, id: "\(id).show.\(Self.name(of: mode))") { [weak self] in
                self?.onChoose(mode)
            }
            tabs[mode] = tab
            bar.addArrangedSubview(tab)
        }
        let line = NSBox()
        line.boxType = .separator

        keepTitle.orientation = .horizontal
        keepTitle.alignment = .centerY
        keepTitle.spacing = 5
        keepNote.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        keepNote.textColor = .tertiaryLabelColor
        keepNote.lineBreakMode = .byTruncatingTail
        keepNote.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        keepNote.setAccessibilityIdentifier("\(id).keepNote")
        let keepRow = NSView()
        for view in [keepTitle, keepNote] {
            view.translatesAutoresizingMaskIntoConstraints = false
            keepRow.addSubview(view)
            view.centerYAnchor.constraint(equalTo: keepRow.centerYAnchor).isActive = true
        }

        lines.orientation = .vertical
        lines.alignment = .leading
        lines.spacing = 0
        let linesRoom = NSView()
        lines.translatesAutoresizingMaskIntoConstraints = false
        linesRoom.addSubview(lines)

        let column = NSStackView(views: [bar, line, keepRow, linesRoom])
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = 0
        column.setCustomSpacing(4, after: line)
        column.edgeInsets = NSEdgeInsets(top: 4, left: 0, bottom: 0, right: 0)
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        for view in [bar, line, keepRow, linesRoom] {
            view.translatesAutoresizingMaskIntoConstraints = false
            view.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            column.leadingAnchor.constraint(equalTo: leadingAnchor),
            column.trailingAnchor.constraint(equalTo: trailingAnchor),
            column.topAnchor.constraint(equalTo: topAnchor),
            column.bottomAnchor.constraint(equalTo: bottomAnchor),
            bar.heightAnchor.constraint(equalToConstant: 30),
            keepRow.heightAnchor.constraint(equalToConstant: rowHeight),
            keepTitle.leadingAnchor.constraint(equalTo: keepRow.leadingAnchor),
            keepNote.leadingAnchor.constraint(greaterThanOrEqualTo: keepTitle.trailingAnchor, constant: 12),
            keepNote.trailingAnchor.constraint(equalTo: keepRow.trailingAnchor),
            linesRoom.heightAnchor.constraint(greaterThanOrEqualToConstant: linesHeight),
            lines.leadingAnchor.constraint(equalTo: linesRoom.leadingAnchor),
            lines.trailingAnchor.constraint(equalTo: linesRoom.trailingAnchor),
            lines.topAnchor.constraint(equalTo: linesRoom.topAnchor),
            lines.bottomAnchor.constraint(lessThanOrEqualTo: linesRoom.bottomAnchor),
        ])
        // Held to its lines' own heights, a view with fewer lines than the room leaves the room's foot empty rather
        // than stretching one of them.
        let hug = lines.heightAnchor.constraint(equalToConstant: 0)
        hug.priority = .defaultLow
        hug.isActive = true
        let room = linesRoom.heightAnchor.constraint(equalToConstant: linesHeight)
        room.priority = .defaultHigh
        room.isActive = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// What names a view in the parts' identifiers: the setting its options were before each line was one
    /// (`icons`, `columns`, `compactList`, `previewGrid`, `previewRows`, `viewer`).
    nonisolated static func name(of mode: ExplorerViewMode) -> String {
        switch mode {
        case .icons: "icons"
        case .details: "columns"
        case .list: "compactList"
        case .previewGrid: "previewGrid"
        case .previewRows: "previewRows"
        case .viewer: "viewer"
        }
    }

    /// The state of a view's checkbox, and of its icon's mark, for `kept` of its `of` lines: on with all of them,
    /// mixed with some, off with none.
    static func state(kept: Int, of count: Int) -> NSControl.StateValue {
        kept == 0 ? .off : kept >= count ? .on : .mixed
    }

    /// Shows `mode`'s options (`lines`, a row each, made by the window), how much of each view is kept (`kept`, absent
    /// for none) and which are changed (`changed`, each dot's tooltip), a dot by the view's checkbox while
    /// `changedView` (the view's one line changed, where its lines have no checkbox of their own), and while none of
    /// the shown view's options are kept, `notKept` beside its checkbox. Nothing is changed that is as it was.
    func show(
        _ mode: ExplorerViewMode, lines shownLines: [NSView], kept: [ExplorerViewMode: NSControl.StateValue],
        changed: [ExplorerViewMode: String] = [:], changedView: String? = nil, notKept: String
    ) {
        shown = mode
        for (view, tab) in tabs {
            tab.show(selected: view == mode, kept: kept[view] ?? .off, changed: changed[view])
        }
        let name = mode.menuName
        if keepBox.title != name { keepBox.title = name }
        keepBox.setAccessibilityLabel("Keep \(name)\u{2019}s options")
        let state = kept[mode] ?? .off
        shownKept = state
        if keepBox.state != state { keepBox.state = state }
        let note = state == .off ? notKept : ""
        if keepNote.stringValue != note { keepNote.stringValue = note }
        if let text = changedView {
            if let mark {
                mark.toolTip = text
            } else {
                let dot = ViewOptionsControls.changedMark(text)
                keepTitle.addArrangedSubview(dot)
                mark = dot
            }
        } else if let mark {
            mark.removeFromSuperview()
            self.mark = nil
        }
        guard lines.arrangedSubviews != shownLines else { return }
        // A size being typed in the lines going out of sight is ended first, whatever shows another view's: its field
        // takes what is typed, and stops taking keys it no longer shows. The keyboard stays where it is otherwise, on
        // an icon of the bar among them.
        if let responder = window?.firstResponder as? NSView, responder.isDescendant(of: lines) {
            window?.makeFirstResponder(nil)
        }
        for view in lines.arrangedSubviews { view.removeFromSuperview() }
        for view in shownLines {
            lines.addArrangedSubview(view)
            view.translatesAutoresizingMaskIntoConstraints = false
            view.widthAnchor.constraint(equalTo: lines.widthAnchor).isActive = true
        }
    }

    /// The height `lines` take, one under another, as they lay out.
    static func height(of lines: [NSView]) -> Double {
        lines.reduce(0) { $0 + ceil($1.fittingSize.height) }
    }

    #if DEBUG
        /// What the panel marks, as a test reads it: the views whose options are all kept, some, and changed.
        var keptMarksForTesting: Set<ExplorerViewMode> { Set(tabs.filter { $0.value.showsKept == .on }.keys) }
        var partlyKeptMarksForTesting: Set<ExplorerViewMode> {
            Set(tabs.filter { $0.value.showsKept == .mixed }.keys)
        }
        var changedMarksForTesting: Set<ExplorerViewMode> { Set(tabs.filter(\.value.showsChanged).keys) }
        var showsChangedMark: Bool { mark != nil }
        var linesForTesting: [NSView] { lines.arrangedSubviews }
        /// The check, the dash and the dot over a view's icon.
        func badgesForTesting(_ mode: ExplorerViewMode) -> [NSView] { tabs[mode]?.badges ?? [] }
        var keepNoteForTesting: String { keepNote.stringValue }
        /// A view's icon clicked, as a person clicks it.
        func choose(_ mode: ExplorerViewMode) { tabs[mode]?.button.performClick(nil) }
    #endif
}

/// A view's icon in a view-options panel's bar: accent on a rounded fill while its options show, as a segmented
/// control's chosen segment, with a check while they are kept, a dash while some are (as a checkbox shows it), and an
/// orange dot while they are changed and not saved; to VoiceOver, one of the bar's radio buttons, saying whether it is
/// kept and changed.
@MainActor
private final class ViewOptionsTab: NSView {
    let button: ClosureButton
    private let mode: ExplorerViewMode
    private let check = BadgeImage()
    private let some = BadgeImage()
    private let dot = UnsavedDot(passesClicks: true)
    private let fill = NSBox()
    var badges: [NSView] { [check, some, dot] }
    private(set) var showsKept: NSControl.StateValue = .off
    private(set) var showsChanged = false

    init(_ mode: ExplorerViewMode, id: String, chosen: @escaping () -> Void) {
        self.mode = mode
        button = ClosureButton(title: "", action: chosen)
        super.init(frame: .zero)
        button.image = NSImage(
            systemSymbolName: ViewOptionsControls.symbol(of: mode), accessibilityDescription: mode.menuName)
        button.imagePosition = .imageOnly
        button.isBordered = false
        button.bezelStyle = .regularSquare
        button.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        button.setAccessibilityIdentifier(id)
        button.setAccessibilityRole(.radioButton)
        fill.boxType = .custom
        fill.borderWidth = 0
        fill.cornerRadius = 6
        fill.fillColor = .quaternaryLabelColor
        check.image = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil)
        check.symbolConfiguration =
            NSImage.SymbolConfiguration(pointSize: 9, weight: .bold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [.white, .controlAccentColor]))
        some.image = NSImage(systemSymbolName: "minus.circle.fill", accessibilityDescription: nil)
        some.symbolConfiguration = check.symbolConfiguration
        // The button says what they mark.
        check.setAccessibilityElement(false)
        some.setAccessibilityElement(false)
        dot.setAccessibilityElement(false)
        for view in [fill, button, check, some, dot] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            button.centerXAnchor.constraint(equalTo: centerXAnchor),
            button.centerYAnchor.constraint(equalTo: centerYAnchor),
            button.widthAnchor.constraint(equalToConstant: 32),
            button.heightAnchor.constraint(equalToConstant: 26),
            fill.centerXAnchor.constraint(equalTo: button.centerXAnchor),
            fill.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            fill.widthAnchor.constraint(equalToConstant: 40),
            fill.heightAnchor.constraint(equalTo: button.heightAnchor),
            check.centerXAnchor.constraint(equalTo: button.centerXAnchor, constant: 12),
            check.centerYAnchor.constraint(equalTo: button.centerYAnchor, constant: 7),
            some.centerXAnchor.constraint(equalTo: check.centerXAnchor),
            some.centerYAnchor.constraint(equalTo: check.centerYAnchor),
            dot.centerXAnchor.constraint(equalTo: button.centerXAnchor, constant: 12),
            dot.centerYAnchor.constraint(equalTo: button.centerYAnchor, constant: -8),
        ])
        show(selected: false, kept: .off, changed: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(selected: Bool, kept: NSControl.StateValue, changed: String?) {
        let tint: NSColor = selected ? .controlAccentColor : .secondaryLabelColor
        if button.contentTintColor != tint { button.contentTintColor = tint }
        fill.isHidden = !selected
        showsKept = kept
        showsChanged = changed != nil
        check.isHidden = kept != .on
        some.isHidden = kept != .mixed
        dot.isHidden = changed == nil
        let name = mode.menuName
        let keptSays = kept == .on ? "kept" : kept == .mixed ? "partly kept" : "not kept"
        let says = [keptSays, changed.map { _ in "changed" }].compactMap { $0 }.joined(separator: ", ")
        button.toolTip = "\(name): \(says)" + (changed.map { " (\($0))" } ?? "")
        button.setAccessibilityLabel("\(name), \(says)")
        button.setAccessibilityValue(NSNumber(value: selected ? 1 : 0))
    }
}

/// A badge over a view's icon: drawn only, so a click or the pointer over it is the icon's.
@MainActor
private final class BadgeImage: NSImageView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// The orange dot of a change not saved, drawn at one size wherever it shows: by a setting's name, over a view's icon,
/// over the status bar's folder view symbol. Never squeezed by a row short of room, so every dot looks the same.
@MainActor
final class UnsavedDot: NSView {
    /// Its width and height.
    static let diameter = 7.0
    /// Drawn only, so a click or the pointer over it goes to what is under it (a view's icon).
    private let passesClicks: Bool

    /// `tooltip` says what is saved.
    init(tooltip: String? = nil, passesClicks: Bool = false) {
        self.passesClicks = passesClicks
        super.init(frame: NSRect(x: 0, y: 0, width: Self.diameter, height: Self.diameter))
        toolTip = tooltip
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: Self.diameter).isActive = true
        heightAnchor.constraint(equalToConstant: Self.diameter).isActive = true
        for axis in [NSLayoutConstraint.Orientation.horizontal, .vertical] {
            setContentHuggingPriority(.required, for: axis)
            setContentCompressionResistancePriority(.required, for: axis)
        }
        setAccessibilityElement(!passesClicks)
        setAccessibilityRole(.image)
        setAccessibilityLabel("Not saved")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var intrinsicContentSize: NSSize { NSSize(width: Self.diameter, height: Self.diameter) }

    override func hitTest(_ point: NSPoint) -> NSView? { passesClicks ? nil : super.hitTest(point) }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.systemOrange.setFill()
        NSBezierPath(ovalIn: bounds).fill()
    }
}

/// What Folder View Options and Tab View Options make alike.
@MainActor
enum ViewOptionsControls {
    /// The views the Viewer can close to, in the menus' order: every view but the Viewer.
    static let viewsAfterViewer = ExplorerViewMode.menuOrder.filter { $0 != .viewer }

    /// A small dot by a setting's name while it is changed and not saved; its tooltip says what is saved.
    static func changedMark(_ tooltip: String) -> NSView {
        UnsavedDot(tooltip: tooltip)
    }

    /// The toolbar's symbol for each view, on `popup`'s items, which are `modes` in order.
    static func dress(_ popup: NSPopUpButton, _ modes: [ExplorerViewMode]) {
        for (index, mode) in modes.enumerated() {
            popup.item(at: index)?.image = NSImage(
                systemSymbolName: symbol(of: mode), accessibilityDescription: nil)
        }
    }

    /// The toolbar's symbol for a view.
    static func symbol(of mode: ExplorerViewMode) -> String {
        switch mode {
        case .icons: CommandIcon.icons.symbolName
        case .details: CommandIcon.details.symbolName
        case .list: CommandIcon.list.symbolName
        case .previewGrid: CommandIcon.previewGrid.symbolName
        case .previewRows: CommandIcon.previewRows.symbolName
        case .viewer: CommandIcon.viewer.symbolName
        }
    }

    /// The picture tools in one pull-down, as the Picture menu ticks them: its title names those shown (`show`), and
    /// a tool chosen is given to `toggle`, to turn on or off.
    static func pictureToolsPullDown(
        width: Double, id: String, _ toggle: @escaping (WritableKeyPath<PictureToolsShown, Bool>) -> Void
    ) -> ClosurePopUp {
        let tools = PictureToolsShown.rows
        let pullDown = ClosurePopUp(pullDownTitle: "", items: tools.map(\.title)) { index in
            guard tools.indices.contains(index) else { return }
            toggle(tools[index].tool)
        }
        pullDown.setAccessibilityIdentifier(id)
        pullDown.setAccessibilityLabel("Picture Tools")
        pullDown.translatesAutoresizingMaskIntoConstraints = false
        pullDown.widthAnchor.constraint(equalToConstant: width).isActive = true
        return pullDown
    }

    /// The Pointer Tool pop-up's choices: every pointer tool, Live Text only on a Mac that reads text in pictures.
    @MainActor static var pointerTools: [PointerTool] {
        PointerTool.allCases.filter { $0 != .liveText || PictureTextReader.isSupported }
    }

    /// `pullDown`, made by `pictureToolsPullDown`, shows `shown`: its title, its tooltip and its items' ticks.
    static func show(_ shown: PictureToolsShown, in pullDown: NSPopUpButton) {
        let tools = PictureToolsShown.rows
        let on = tools.filter { shown[keyPath: $0.tool] }.map(\.title)
        let title = on.isEmpty ? "None" : on.count == tools.count ? "All" : on.joined(separator: ", ")
        if pullDown.item(at: 0)?.title != title { pullDown.item(at: 0)?.title = title }
        for (index, tool) in tools.enumerated() {
            let state: NSControl.StateValue = shown[keyPath: tool.tool] ? .on : .off
            if pullDown.item(at: index + 1)?.state != state { pullDown.item(at: index + 1)?.state = state }
        }
        pullDown.toolTip = on.isEmpty ? "No picture tools shown" : on.joined(separator: ", ")
    }

    /// What is chosen in the RAW Files pull-down: what RAW files show, or one of the two switches, to turn.
    enum RawFilesChoice: Equatable {
        case show(RawFilesShow)
        case savedEdits
        case autoAdjust

        /// `options` with this chosen.
        func applied(to options: RawFilesOptions) -> RawFilesOptions {
            var next = options
            switch self {
            case .show(let shown): next.show = shown
            case .savedEdits: next.savedEdits.toggle()
            case .autoAdjust: next.autoAdjust.toggle()
            }
            return next
        }
    }

    /// How RAW files show, in one pull-down holding what the Picture menu's RAW Files holds: what they show, then Use
    /// Saved Edits and Auto-Adjust, ticked as there and dimmed as there while only the embedded JPEG shows; its title
    /// says them all (`show`). What is chosen is given to `choose`.
    static func rawFilesPullDown(width: Double, id: String, _ choose: @escaping (RawFilesChoice) -> Void)
        -> NSPopUpButton
    {
        let pullDown = NSPopUpButton(frame: .zero, pullsDown: true)
        pullDown.autoenablesItems = false
        pullDown.menu?.addItem(NSMenuItem(title: "", action: nil, keyEquivalent: ""))
        for shown in RawFilesShow.allCases {
            pullDown.menu?.addItem(ClosureMenuItem(title: shown.label) { choose(.show(shown)) })
        }
        pullDown.menu?.addItem(.separator())
        pullDown.menu?.addItem(
            ClosureMenuItem(title: ShortcutCommands.definition(.viewerUseSavedEdits).label) { choose(.savedEdits) })
        pullDown.menu?.addItem(
            ClosureMenuItem(title: ShortcutCommands.definition(.viewerAutoAdjust).label) { choose(.autoAdjust) })
        (pullDown.cell as? NSPopUpButtonCell)?.lineBreakMode = .byTruncatingTail
        pullDown.setAccessibilityIdentifier(id)
        pullDown.setAccessibilityLabel("RAW Files")
        pullDown.translatesAutoresizingMaskIntoConstraints = false
        pullDown.widthAnchor.constraint(equalToConstant: width).isActive = true
        return pullDown
    }

    /// `pullDown`, made by `rawFilesPullDown`, shows `options`: its title and tooltip, its items' ticks, and the
    /// switches dimmed while only the embedded JPEG shows.
    static func show(_ options: RawFilesOptions, in pullDown: NSPopUpButton) {
        if pullDown.item(at: 0)?.title != options.title { pullDown.item(at: 0)?.title = options.title }
        for (index, shown) in RawFilesShow.allCases.enumerated() {
            pullDown.item(at: index + 1)?.state = options.show == shown ? .on : .off
        }
        let switches = RawFilesShow.allCases.count + 2
        for (offset, on) in [options.savedEdits, options.autoAdjust].enumerated() {
            let item = pullDown.item(at: switches + offset)
            item?.state = on ? .on : .off
            item?.isEnabled = options.show != .embeddedOnly
        }
        pullDown.toolTip = options.title
    }

    /// The "Each View's Options" checkbox over the views' rows: on with every view's kept, off with none, mixed with
    /// some.
    static func allViewsBox(id: String, _ toggled: @escaping () -> Void) -> ClosureButton {
        let box = ClosureButton(checkboxWithTitle: "Each View\u{2019}s Options") { _ in toggled() }
        box.allowsMixedState = true
        // Titled as the sheets and popovers title their groups.
        box.attributedTitle = NSAttributedString(
            string: box.title,
            attributes: [
                .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold),
                .foregroundColor: NSColor.secondaryLabelColor,
            ])
        box.setAccessibilityIdentifier(id)
        return box
    }

    /// The "Each View's Options" checkbox's state for `kept` of every view's lines, `of` in all.
    static func allViewsState(kept: Int, of count: Int = FolderViewSetting.eachView.count) -> NSControl.StateValue {
        ViewOptionsPanel.state(kept: kept, of: count)
    }
}

/// The View row of Folder View Options and Starts In of Tab View Options: the checkbox, titled with the setting, over
/// the view's pop-up; and beside it, where the view is the Viewer, "Closes To" over the view it closes to. Two short
/// columns, so the row is no wider than the others.
@MainActor
final class ViewChoiceRow: NSView {
    /// `indent` puts the pop-ups under the checkbox's title; `gap` is between the two columns.
    init(title: NSView, view: NSView, closesTitle: NSView, closesTo: NSView, indent: Double, gap: Double) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        for part in [title, view, closesTitle, closesTo] {
            part.translatesAutoresizingMaskIntoConstraints = false
            addSubview(part)
        }
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: leadingAnchor),
            title.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            view.leadingAnchor.constraint(equalTo: leadingAnchor, constant: indent),
            view.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 5),
            view.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            closesTo.leadingAnchor.constraint(equalTo: view.trailingAnchor, constant: gap),
            closesTo.topAnchor.constraint(equalTo: view.topAnchor),
            closesTo.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            // Its title starts where the pop-up's face does, as the View's checkbox title is over its pop-up.
            closesTitle.leadingAnchor.constraint(equalTo: closesTo.leadingAnchor, constant: 3),
            closesTitle.firstBaselineAnchor.constraint(equalTo: title.firstBaselineAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}
