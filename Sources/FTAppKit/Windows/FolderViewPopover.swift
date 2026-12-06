// The folder view's popover: Folder View Options, with Save and Revert for what is changed on screen
import AppKit
import FTFoundation

/// The popover over the status bar's folder view symbol, laid out as macOS lays out its settings: a header with the
/// folder's icon and name; then two columns, on the left the View, with the view the Viewer closes to beside it where
/// it is the Viewer, the settings of every view, each a checkbox titled with its name and its control in a column that
/// starts at the same place in every row, and Apply to Subfolders; on the right each view's own options, one view at
/// a time, chosen by its icon (`ViewOptionsPanel`); and the buttons. What is changed in it, as anything changed on screen, shows at
/// once and is kept with Save; Revert drops it, and so does leaving the folder. A changed setting has a dot by its
/// name, and its tooltip says what is saved.
@MainActor
final class FolderViewPopover {
    private(set) weak var pane: BrowserPane?
    private weak var tab: MainWindowController?
    private let root = PopoverBackground()
    private var list: ToolbarListPopover?
    private let dismiss: () -> Void
    /// What Return does: the popover's default button, while it can be pressed.
    private var defaultAction: (() -> Void)?
    /// A preview view's size, which can be typed.
    private var sizeBox: SizeComboBox?
    /// Whose options each view's panel shows: the view chosen by its icon, for as long as the popover is up; until one
    /// is, the view on screen's.
    private var chosenView: ExplorerViewMode?
    /// The room over the status bar's symbol, up to the top of the screen it is on: past it, the settings scroll, the
    /// buttons staying at the foot. Nil until shown, and for a symbol in no window.
    private var room: Double?
    /// The settings, which scroll where the popover has no room for them all.
    private var scroll: NSScrollView?
    /// The content is being made again; and it was asked for again meanwhile (a size being typed, taken as its field
    /// goes), to be made once more after.
    private var building = false
    private var buildAgain = false
    /// The content just taken off, kept until the run loop's next turn: the control or gesture whose action made it
    /// again may still be delivering it.
    private var retired: [NSView] = []

    /// The popover's two columns (the View, the settings of every view and Apply to Subfolders on the left, each view's
    /// options on the right) and the gap between them; its width, and the margin round its content; a setting's row
    /// (Tab View Options' rows are this tall, the popover's a little less, as it hangs over the window). The right
    /// column is as wide as the Viewer's lines need, their controls being the widest.
    static let leftWidth = 376.0
    static let rightWidth = linesControlColumn + viewerLineWidth
    static let columnGap = 20.0
    static let margin = 16.0
    static let width = 2 * margin + leftWidth + columnGap + rightWidth
    static let rowHeight = 36.0
    static let settingRowHeight = 32.0
    /// A line of a view's options, and the least room the settings scroll in.
    static let lineHeight = 28.0
    static let leastRoom = 180.0
    /// Where every row's control starts, from the content's left edge (Tab View Options' too), and in the popover's
    /// right column, under each view's options, past a line's checkbox, its name and its dot: room for "Picture Tools"
    /// changed, whole.
    static let controlColumn = 128.0
    static let linesControlColumn = 146.0
    /// The room a name of a row needs before its control: its checkbox titled `title`, a changed dot after it, and the
    /// gap to the control.
    static func nameRoom(_ title: String) -> Double {
        NSButton(checkboxWithTitle: title, target: nil, action: nil).fittingSize.width + 5 + UnsavedDot.diameter + 8
    }
    /// A pop-up's width, the same for every choice so it doesn't change as one is chosen; Sort By's direction is
    /// narrower, beside its field. The popover's left column has them a little narrower.
    static let popUpWidth = 160.0
    /// The Viewer's lines' controls: wider, so RAW Files' title, "JPEG, Then RAW · Edits, Auto", fits whole (the owner,
    /// 2026-12-06), and the picture tools named are cut off less; no wider, so the lines' names fit whole beside them
    /// in a popover no wider (the owner, 2026-12-06).
    static let viewerLineWidth = 220.0
    static let directionWidth = 110.0
    static let leftPopUpWidth = 140.0
    static let leftDirectionWidth = 100.0
    /// Where a view's lines start, their checkboxes or names: under its checkbox's title; and the most lines a view
    /// has (the Viewer's six: Background, Sidecar Files, Read or Edit, Picture Tools, Pointer Tool and RAW Files), the
    /// room for which, as a line with a pop-up measures, the panel keeps whichever view shows.
    static let lineIndent = 20.0
    static let mostLines = 6.0
    /// Between the View's pop-up and the view the Viewer closes to.
    static let closesToGap = 16.0

    private var contentWidth: Double { Self.width - 2 * Self.margin }

    init(pane: BrowserPane, tab: MainWindowController, dismiss: @escaping () -> Void) {
        self.pane = pane
        self.tab = tab
        self.dismiss = dismiss
        root.setAccessibilityIdentifier("folderViewPopover")
        build()
    }

    func show(from anchor: NSView, in window: NSWindow) {
        room = Self.room(above: anchor, in: window)
        build()
        let list = ToolbarListPopover(
            content: root, size: root.frame.size,
            key: { [weak self] event in self?.key(event) ?? false },
            dismiss: dismiss)
        self.list = list
        // The status bar is at the foot of the window: the popover goes up from it.
        list.show(from: anchor, in: window, above: anchor.window === window && !anchor.isHidden)
        // No control starts with the keyboard (and its ring): the popover is read first, then clicked.
        root.window?.makeFirstResponder(nil)
        // The popover's own material, its arrow included, takes the content's color, so it is one color throughout.
        for case let material as NSVisualEffectView in root.window?.contentView?.superview?.subviews ?? [] {
            material.material = .contentBackground
        }
    }

    func close() {
        list?.close()
        list = nil
    }

    /// The pane's folder view changed: the popover shows it as it is now.
    func refresh() {
        guard pane != nil else { return }
        build()
        list?.setSize(root.frame.size)
    }

    private func key(_ event: NSEvent) -> Bool {
        // The size's list, while it is open, has Return and Escape.
        if let sizeBox, sizeBox.isListOpen { return false }
        switch event.keyCode {
        case 53:
            // What is typed in the size and not taken is dropped.
            if let sizeBox, sizeBox.isEditing { sizeBox.revert() }
            let tab = tab
            dismiss()
            tab?.keyboardBackFromPopover()
            return true
        case 36, 76:
            // Return takes a size typed; pressed again, it is the default button's.
            if let sizeBox, sizeBox.isEditing {
                takeTypedSize()
                return true
            }
            guard let defaultAction else { return false }
            defaultAction()
            return true
        default:
            return false
        }
    }

    /// A size typed and not yet taken is taken, before a button acts on what the popover shows.
    private func takeTypedSize() {
        guard let sizeBox, sizeBox.isEditing else { return }
        root.window?.makeFirstResponder(nil)
    }

    #if DEBUG
        /// The popover's content, for tests and pictures of it.
        var contentView: NSView { root }
        /// The popover made again as it is with `room` over its symbol, as a test sets it.
        func setRoomForTesting(_ room: Double?) {
            self.room = room
            build()
        }
        /// Where its settings scroll, as a test reads it.
        var scrollForTesting: NSScrollView? { scroll }
    #endif

    /// The room over `anchor` up to the top of its screen, less the popover's arrow and a margin; nil for an anchor
    /// in no window on screen.
    static func room(above anchor: NSView, in window: NSWindow) -> Double? {
        guard anchor.window === window, let screen = window.screen else { return nil }
        let anchorFrame = window.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        return screen.visibleFrame.maxY - anchorFrame.maxY - 24
    }

    // MARK: Building

    /// The content made again, as the pane's folder view is now: once more after, where that asks for it again (a size
    /// being typed is taken as its field goes, which changes the view), never within itself.
    private func build() {
        guard !building else {
            buildAgain = true
            return
        }
        building = true
        defer { building = false }
        repeat {
            buildAgain = false
            makeContent()
        } while buildAgain
    }

    /// The settings, made again as they are now, over the buttons; scrolled as they were where they scroll.
    private func makeContent() {
        let scrolled = scroll?.contentView.bounds.origin.y ?? 0
        // The control the keyboard is on (Full Keyboard Access), to be on its new self after: a view's icon pressed
        // with Space, a checkbox, a pop-up.
        let focused = (root.window?.firstResponder as? NSControl).flatMap {
            $0.isDescendant(of: root) ? $0.accessibilityIdentifier() : nil
        }
        let takenOff = root.subviews
        for view in takenOff { view.removeFromSuperview() }
        if !takenOff.isEmpty {
            if retired.isEmpty {
                DispatchQueue.main.async { [weak self] in self?.retired = [] }
            }
            retired += takenOff
        }
        scroll = nil
        defaultAction = nil
        sizeBox = nil
        guard let pane, let tab else { return }
        let body = stack(NSEdgeInsets(top: Self.margin, left: Self.margin, bottom: 4, right: Self.margin))
        let foot = stack(NSEdgeInsets(top: 0, left: Self.margin, bottom: Self.margin, right: Self.margin))
        buildOptions(pane, tab, into: body, foot: foot)
        let bodyHeight = ceil(body.fittingSize.height)
        let footHeight = ceil(foot.fittingSize.height)
        let whole = bodyHeight + footHeight
        let height = room.map { min(whole, max($0, footHeight + Self.leastRoom)) } ?? whole
        let bodyRoom = height - footHeight

        let document = PopoverDocument(frame: NSRect(x: 0, y: 0, width: Self.width, height: bodyHeight))
        body.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(body)
        NSLayoutConstraint.activate([
            body.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            body.topAnchor.constraint(equalTo: document.topAnchor),
            body.widthAnchor.constraint(equalToConstant: Self.width),
        ])
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: Self.width, height: bodyRoom))
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = bodyHeight > bodyRoom
        scroll.autohidesScrollers = true
        // Up and down only: a scroller always shown takes its room from the right margin, which the rows clear.
        scroll.horizontalScrollElasticity = .none
        document.frame.size.width = scroll.contentSize.width
        scroll.documentView = document
        root.addSubview(scroll)
        root.addSubview(foot)
        NSLayoutConstraint.activate([
            foot.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            foot.topAnchor.constraint(equalTo: root.topAnchor, constant: bodyRoom),
        ])
        root.frame.size = NSSize(width: Self.width, height: height)
        // A view's options chosen or a value chosen leaves the settings where they were scrolled.
        let top = min(scrolled, max(0, bodyHeight - bodyRoom))
        if top > 0 {
            scroll.contentView.scroll(to: NSPoint(x: 0, y: top))
            scroll.reflectScrolledClipView(scroll.contentView)
        }
        self.scroll = scroll
        if let focused, !focused.isEmpty, let window = root.window,
            let control = Self.control(focused, in: root), control.canBecomeKeyView
        {
            window.makeFirstResponder(control)
        }
    }

    /// The control under `root` named `id`.
    private static func control(_ id: String, in root: NSView) -> NSControl? {
        if let control = root as? NSControl, control.accessibilityIdentifier() == id { return control }
        for child in root.subviews {
            if let found = control(id, in: child) { return found }
        }
        return nil
    }

    /// A column of the popover's parts, its width the popover's, `insets` round them.
    private func stack(_ insets: NSEdgeInsets) -> NSStackView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = insets
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
        return stack
    }

    /// Takes `width`: the stack's, less its margins, unless another is given (a column's).
    private func add(_ view: NSView, to stack: NSStackView, width: Double? = nil, spacingAfter: Double? = nil) {
        stack.addArrangedSubview(view)
        view.widthAnchor.constraint(equalToConstant: width ?? contentWidth).isActive = true
        if let spacingAfter { stack.setCustomSpacing(spacingAfter, after: view) }
    }

    /// The folder's icon, the popover's title, and the folder's name (its path in the tooltip).
    private func header(_ title: String, _ pane: BrowserPane) -> NSView {
        let path = pane.shownFolderPath
        let icon = NSImageView(image: NSWorkspace.shared.icon(forFile: path))
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 32).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 32).isActive = true
        let titleField = NSTextField(labelWithString: title)
        titleField.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        let name = NSTextField(labelWithString: FolderViewText.name(path))
        name.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        name.textColor = .secondaryLabelColor
        name.lineBreakMode = .byTruncatingMiddle
        name.toolTip = path
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let texts = NSStackView(views: [titleField, name])
        texts.orientation = .vertical
        texts.alignment = .leading
        texts.spacing = 1
        let row = NSStackView(views: [icon, texts])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 10
        return row
    }

    /// A group's title over its rows, as Settings titles its groups.
    private func sectionTitle(_ text: String) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
        field.textColor = .secondaryLabelColor
        return field
    }

    /// A group's rows, with a hairline between each two, `width` wide.
    private func card(_ rows: [NSView], width: Double) -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        // As tall as its rows: a column with room to spare doesn't spread it inside the group.
        stack.setHuggingPriority(.defaultHigh, for: .vertical)
        for (index, row) in rows.enumerated() {
            if index > 0 {
                let line = NSBox()
                line.boxType = .separator
                stack.addArrangedSubview(line)
                line.widthAnchor.constraint(equalToConstant: width).isActive = true
            }
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalToConstant: width).isActive = true
        }
        return stack
    }

    /// One row: what it is on the left and its control, centred in the row's height. The control starts at `column`,
    /// or with `atEnd` sits at the right end (a switch, a button).
    private func row(
        _ leading: NSView, _ control: NSView?, atEnd: Bool = false, height: Double = FolderViewPopover.settingRowHeight,
        column: Double = FolderViewPopover.controlColumn
    ) -> NSView {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: height).isActive = true
        // As tall as `height` unless its content needs more: a column taller than its rows takes the room elsewhere.
        let snug = row.heightAnchor.constraint(equalToConstant: height)
        snug.priority = NSLayoutConstraint.Priority(700)
        snug.isActive = true
        for view in [leading] + (control.map { [$0] } ?? []) {
            view.translatesAutoresizingMaskIntoConstraints = false
            row.addSubview(view)
            view.centerYAnchor.constraint(equalTo: row.centerYAnchor).isActive = true
            view.topAnchor.constraint(greaterThanOrEqualTo: row.topAnchor, constant: 6).isActive = true
            view.bottomAnchor.constraint(lessThanOrEqualTo: row.bottomAnchor, constant: -6).isActive = true
        }
        leading.leadingAnchor.constraint(equalTo: row.leadingAnchor).isActive = true
        if let control {
            if atEnd {
                control.trailingAnchor.constraint(equalTo: row.trailingAnchor).isActive = true
                control.leadingAnchor.constraint(greaterThanOrEqualTo: leading.trailingAnchor, constant: 12)
                    .isActive = true
            } else {
                control.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: column).isActive = true
                leading.trailingAnchor.constraint(lessThanOrEqualTo: control.leadingAnchor, constant: -8).isActive =
                    true
            }
            leading.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        } else {
            leading.trailingAnchor.constraint(lessThanOrEqualTo: row.trailingAnchor).isActive = true
        }
        return row
    }

    private func button(
        _ title: String, primary: Bool = false, enabled: Bool = true, _ action: @escaping () -> Void
    ) -> NSButton {
        let button = ClosureButton(title: title) { [weak self] in
            self?.takeTypedSize()
            action()
        }
        button.bezelStyle = .push
        button.controlSize = .regular
        button.isEnabled = enabled
        if primary {
            button.keyEquivalent = "\r"
            if enabled {
                defaultAction = { [weak self] in
                    self?.takeTypedSize()
                    action()
                }
            }
        }
        return button
    }

    /// Buttons along the popover's foot: those of `leading` on the left, of `trailing` on the right.
    private func footer(_ leading: [NSView], _ trailing: [NSView]) -> NSView {
        let row = NSStackView(views: leading + [NSView()] + trailing)
        row.orientation = .horizontal
        row.spacing = 8
        return row
    }

    /// A pop-up of a fixed width, so its width doesn't follow the choice.
    private func popUp(_ titles: [String], selected: Int, width: Double, _ action: @escaping (Int) -> Void)
        -> ClosurePopUp
    {
        let popup = ClosurePopUp(titles: titles, action: action)
        popup.selectItem(at: selected)
        popup.translatesAutoresizingMaskIntoConstraints = false
        popup.widthAnchor.constraint(equalToConstant: width).isActive = true
        return popup
    }

    /// A row's name with a dot after it while `changed`. The name is never squeezed: the controls' column leaves it
    /// room, its dot included (`nameRoom`).
    private func named(_ name: NSView, changed: String?) -> NSView {
        name.setContentCompressionResistancePriority(.required, for: .horizontal)
        guard let changed else { return name }
        let stack = NSStackView(views: [name, ViewOptionsControls.changedMark(changed)])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 5
        return stack
    }

    // MARK: Folder View Options

    private func buildOptions(
        _ pane: BrowserPane, _ tab: MainWindowController, into stack: NSStackView, foot: NSStackView
    ) {
        let view = pane.shownFolderView
        let fromAbove = view.map { !$0.use.own } ?? false
        let owner = view.map { FolderViewText.name($0.use.view.path) } ?? ""
        let here = FolderViewText.name(pane.shownFolderPath)
        let changed = view?.hasUnsavedChanges == true
        add(header("Folder View Options", pane), to: stack, spacingAfter: 10)
        // A folder whose settings come from a folder above says so, and that a change here is its own; the folder
        // above is changed there.
        if fromAbove, let view {
            let ownerPath = view.use.view.path
            let go = button("Go to \u{201C}\(owner)\u{201D}") { [weak self, weak tab, weak pane] in
                self?.dismiss()
                tab?.keyboardBackFromPopover()
                pane?.go(to: ownerPath, cause: .command)
            }
            go.controlSize = .small
            let note = NSTextField(
                wrappingLabelWithString:
                    "These settings come from \u{201C}\(owner)\u{201D}. Changes here give \u{201C}\(here)\u{201D} a view of its own."
            )
            note.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            note.textColor = .secondaryLabelColor
            note.preferredMaxLayoutWidth = contentWidth - 130
            add(row(note, go, atEnd: true, height: 30), to: stack, spacingAfter: 8)
        }

        // The folder's view: under a passing look, the view Esc goes back to and Save keeps. The look itself shows the
        // Viewer's lines.
        let current = pane.shownKeeps
        let keeps = view?.shown ?? FolderViewKeeps()
        let unsaved = Set(view?.unsaved ?? [])
        func unsavedNote(_ setting: FolderViewSetting) -> String? {
            guard let view, unsaved.contains(setting) else { return nil }
            return FolderViewText.saved(setting, of: view)
        }

        // Left: the View, the settings of every view, and Apply to Subfolders.
        // Its settings from the top and Apply to Subfolders at the foot, level with the right column's last line; the
        // room between them is the only part that grows, so the settings keep their own spacing.
        let left = column()
        let leftFoot = column()
        let leftWidth = Self.leftWidth
        add(
            card(
                [viewRow(pane, current: current, kept: keeps.keeps(.view), changed: unsavedNote(.view))],
                width: leftWidth),
            to: left, width: leftWidth, spacingAfter: 10)
        add(sectionTitle("In Every View"), to: left, width: leftWidth, spacingAfter: 2)
        let everyView = Self.everyView.map { setting in
            keepRow(
                setting, valueControl(setting, pane: pane, current: current), pane: pane, kept: keeps,
                changed: unsavedNote(setting))
        }
        add(card(everyView, width: leftWidth), to: left, width: leftWidth)
        add(divider(), to: leftFoot, width: leftWidth, spacingAfter: 0)

        let apply = ClosureSwitch(on: view?.shownSubfolders == true) { [weak pane] on in
            pane?.setFolderViewSubfolders(on)
        }
        apply.setAccessibilityIdentifier("folderViewPopover.subfolders")
        apply.setAccessibilityLabel("Apply to Subfolders")
        // With nothing kept there is nothing to apply, unless a view from above is there for the folders inside to
        // stop using; one already on can always be turned off.
        let keepsNothing = view?.shown.isEmpty ?? true
        let stopped = keepsNothing ? pane.viewStoppedForSubfolders : nil
        apply.isEnabled = pane.canApplyToSubfolders || apply.state == .on
        let does: String
        if let stopped {
            does =
                "Folders inside \u{201C}\(here)\u{201D} stop using the view of "
                + "\u{201C}\(FolderViewText.name(stopped.path))\u{201D}, unless they have a view of their own."
        } else if keepsNothing {
            does = "Check a setting to have the folders inside \u{201C}\(here)\u{201D} look the same."
        } else {
            does =
                "Folders inside \u{201C}\(here)\u{201D} look the same, unless they have a view of their own."
        }
        let title = named(
            label("Apply to Subfolders"),
            changed: view?.subfoldersUnsaved == true
                ? (view?.savedSubfolders == true ? "Saved: on" : "Saved: off") : nil)
        add(
            row(titled(title, does, room: leftWidth - 64), apply, atEnd: true, height: 50), to: leftFoot,
            width: leftWidth)

        // Right: each view's own options, one view at a time, chosen by its icon, each line kept on its own.
        let right = column()
        let rightWidth = Self.rightWidth
        let eachView = FolderViewSetting.eachView
        let keptLines = eachView.filter(keeps.keeps)
        let all = ViewOptionsControls.allViewsBox(id: "folderViewPopover.keep.eachView") { [weak self, weak pane] in
            self?.takeTypedSize()
            pane?.setFolderViewKeeps(eachView, keptLines.count < eachView.count)
        }
        all.state = ViewOptionsControls.allViewsState(kept: keptLines.count)
        add(all, to: right, width: rightWidth, spacingAfter: 2)
        let shown = chosenView ?? pane.shownMode
        let measured = lineRow(
            .viewerBackground, popUp(["Window"], selected: 0, width: Self.popUpWidth) { _ in }, pane: pane,
            kept: true, changed: nil)
        let panel = ViewOptionsPanel(
            id: "folderViewPopover", shown: shown, rowHeight: Self.settingRowHeight,
            linesHeight: Self.mostLines * ViewOptionsPanel.height(of: [measured])
        ) { [weak self, weak pane] mode, on in
            self?.takeTypedSize()
            pane?.setFolderViewKeeps(FolderViewSetting.options(of: mode), on)
        }
        panel.onChoose = { [weak self] mode in
            // A size typed and not taken is taken first, as a button takes it.
            self?.takeTypedSize()
            self?.chosenView = mode
            self?.refresh()
        }
        var keptViews: [ExplorerViewMode: NSControl.StateValue] = [:]
        var changedViews: [ExplorerViewMode: String] = [:]
        for mode in ExplorerViewMode.menuOrder {
            let lines = FolderViewSetting.options(of: mode)
            keptViews[mode] = ViewOptionsPanel.state(kept: lines.filter(keeps.keeps).count, of: lines.count)
            let notes = lines.compactMap { setting in unsavedNote(setting).map { (setting, $0) } }
            if !notes.isEmpty {
                changedViews[mode] =
                    notes.count == 1 && lines.count == 1
                    ? notes[0].1 : notes.map { "\($0.0.lineTitle): \($0.1)" }.joined(separator: "; ")
            }
        }
        let shownLines = FolderViewSetting.options(of: shown)
        // Only the shown view's lines are made: the popover is made again with every change.
        panel.show(
            shown,
            lines: optionLines(
                shown, pane: pane, current: current, kept: keeps,
                changed: Dictionary(uniqueKeysWithValues: shownLines.compactMap { s in unsavedNote(s).map { (s, $0) } })
            ),
            kept: keptViews, changed: changedViews,
            changedView: shownLines.count == 1 ? shownLines.first.flatMap(unsavedNote) : nil,
            notKept: "Follows the pane")
        add(panel, to: right, width: rightWidth)

        let leftColumn = NSView()
        leftColumn.translatesAutoresizingMaskIntoConstraints = false
        for part in [left, leftFoot] {
            part.translatesAutoresizingMaskIntoConstraints = false
            part.setHuggingPriority(.required, for: .vertical)
            leftColumn.addSubview(part)
            part.leadingAnchor.constraint(equalTo: leftColumn.leadingAnchor).isActive = true
        }
        left.topAnchor.constraint(equalTo: leftColumn.topAnchor).isActive = true
        leftFoot.bottomAnchor.constraint(equalTo: leftColumn.bottomAnchor).isActive = true
        leftFoot.topAnchor.constraint(greaterThanOrEqualTo: left.bottomAnchor, constant: 6).isActive = true
        let tight = leftFoot.topAnchor.constraint(equalTo: left.bottomAnchor, constant: 6)
        tight.priority = NSLayoutConstraint.Priority(1)
        tight.isActive = true
        leftColumn.widthAnchor.constraint(equalToConstant: leftWidth).isActive = true
        let columns = NSStackView(views: [leftColumn, right])
        columns.orientation = .horizontal
        columns.alignment = .top
        leftColumn.heightAnchor.constraint(greaterThanOrEqualTo: right.heightAnchor).isActive = true
        columns.spacing = Self.columnGap
        add(columns, to: stack, spacingAfter: 4)
        add(divider(), to: foot, spacingAfter: 10)

        // The same buttons in every folder. Reset is on screen until Save, as every change here: nothing kept, and
        // Save removes the customization.
        let cleared = view.map { $0.shown.isEmpty && !$0.shownSubfolders } ?? true
        let reset = button("Reset", enabled: view?.isOwnSaved == true && !cleared) { [weak pane] in
            pane?.clearFolderViewOnScreen()
        }
        reset.toolTip = "Unchecks everything; Save removes this folder\u{2019}s view."
        reset.setAccessibilityIdentifier("folderViewPopover.reset")
        let manage = button("All Folder Views\u{2026}") { [weak self, weak tab] in
            self?.dismiss()
            tab?.performFolderViewCommand(.manageFolderViews)
        }
        manage.toolTip = "Every folder with a view of its own, in Folder Views"
        let revert = button("Revert", enabled: changed) { [weak pane] in pane?.revertFolderView() }
        revert.setAccessibilityIdentifier("folderViewPopover.revert")
        let save = button("Save", primary: true, enabled: changed) { [weak pane] in pane?.updateFolderView() }
        save.toolTip =
            fromAbove
            ? "Gives \u{201C}\(here)\u{201D} a view of its own, as on screen."
            : "Saves this folder\u{2019}s view."
        save.setAccessibilityIdentifier("folderViewPopover.update")
        add(footer([reset, manage], [revert, save]), to: foot)
    }

    // MARK: The view

    /// The View row: its checkbox over the view's pop-up and, where the view is the Viewer, "Closes To" over the view
    /// it closes to, beside it. Both are kept with the checkbox, and dimmed while it is off.
    private func viewRow(_ pane: BrowserPane, current: FolderViewKeeps, kept: Bool, changed: String?) -> NSView {
        let keep = ClosureButton(checkboxWithTitle: "View") { [weak self, weak pane] box in
            self?.takeTypedSize()
            pane?.setFolderViewKeeps(.view, box.state == .on)
        }
        keep.state = kept ? .on : .off
        keep.setAccessibilityIdentifier("folderViewPopover.keep.view")
        let shownView = current.view ?? .details
        let modes = ExplorerViewMode.menuOrder
        let view = popUp(
            modes.map(\.menuName), selected: modes.firstIndex(of: shownView) ?? 0, width: Self.leftPopUpWidth
        ) { [weak pane] index in
            // Into the Viewer, it closes to the view on screen now, or to the one saved with it.
            guard let pane else { return }
            pane.setFolderViewValue(.view) {
                $0.setView(modes[index], closingTo: pane.viewerClosesTo(leaving: $0.view))
            }
        }
        ViewOptionsControls.dress(view, modes)
        view.setAccessibilityIdentifier("folderViewPopover.view")
        view.setAccessibilityLabel("View")
        view.isEnabled = kept
        let after = ViewOptionsControls.viewsAfterViewer
        let closesTo = popUp(
            after.map(\.menuName),
            selected: after.firstIndex(of: current.viewerClosesTo ?? FolderViewKeeps.viewerClosesToFirst) ?? 0,
            width: Self.leftPopUpWidth
        ) { [weak pane] index in
            pane?.setFolderViewValue(.view) { $0.setViewerClosesTo(after[index]) }
        }
        ViewOptionsControls.dress(closesTo, after)
        closesTo.setAccessibilityIdentifier("folderViewPopover.viewerClosesTo")
        closesTo.setAccessibilityLabel("Closes To")
        closesTo.isEnabled = kept
        let closesTitle = label("Closes To")
        if !kept { closesTitle.textColor = .disabledControlTextColor }
        // The Viewer's own: hidden with any other view, its place kept so the row doesn't change.
        let viewer = shownView == .viewer
        closesTo.isHidden = !viewer
        closesTitle.isHidden = !viewer
        return ViewChoiceRow(
            title: named(keep, changed: changed), view: view, closesTitle: closesTitle, closesTo: closesTo,
            indent: Self.lineIndent, gap: Self.closesToGap)
    }

    /// A column of the popover's two, top down.
    private func column() -> NSStackView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        return stack
    }

    /// A view's lines in each view's options: a control for each of its options, dimmed while it isn't kept; where
    /// the view has more than one, each with a checkbox of its own, a dot by it while it is changed (`changed`).
    private func optionLines(
        _ mode: ExplorerViewMode, pane: BrowserPane, current: FolderViewKeeps, kept: FolderViewKeeps,
        changed: [FolderViewSetting: String]
    ) -> [NSView] {
        switch mode {
        case .icons, .list:
            let setting: FolderViewSetting = mode == .icons ? .icons : .compactList
            guard let size = setting.size else { return [] }
            let isKept = kept.keeps(setting)
            let now = (size == .icons ? current.sizes.iconSize : current.sizes.compactListWidth) ?? size.defaultValue
            let choices = Self.sizeChoices(size.view, current: now)
            let popup = popUp(
                choices.map(\.title), selected: choices.firstIndex { $0.value == now } ?? 0, width: Self.popUpWidth
            ) { [weak pane] index in
                let value = choices[index].value
                pane?.setFolderViewValue(setting) {
                    if size == .icons { $0.sizes.iconSize = value } else { $0.sizes.compactListWidth = value }
                }
            }
            popup.setAccessibilityIdentifier("folderViewPopover.size.\(size.rawValue)")
            popup.setAccessibilityLabel(setting.lineTitle)
            popup.isEnabled = isKept
            return [plainLine(setting.lineTitle, popup, kept: isKept)]
        case .details:
            let note = NSTextField(
                wrappingLabelWithString: "Which show, their order and their widths, as set on the List\u{2019}s header."
            )
            note.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            note.textColor = kept.keeps(.columns) ? .secondaryLabelColor : .tertiaryLabelColor
            note.preferredMaxLayoutWidth = Self.rightWidth - Self.lineIndent
            let indented = NSStackView(views: [note])
            indented.edgeInsets = NSEdgeInsets(top: 0, left: Self.lineIndent, bottom: 0, right: 0)
            return [row(indented, nil, height: Self.lineHeight)]
        case .previewGrid, .previewRows:
            guard let layout = mode.previewsLayout, let preview = current.sizes[layout] else { return [] }
            return previewLines(preview, layout, pane: pane, kept: kept, changed: changed)
        case .viewer:
            return viewerLines(current.viewer ?? ViewerKeeps(), pane: pane, kept: kept, changed: changed)
        }
    }

    /// The settings of every view's group, in the order Finder's View Options has them: Group By before Sort By.
    static let everyView: [FolderViewSetting] = [.groupBy, .sort, .foldersFirst]

    /// A setting's row: a checkbox titled with its name (a click on the name checks it, as anywhere on the Mac), a
    /// dot while it is changed, and its control in the controls' column, dimmed while the setting isn't kept.
    private func keepRow(
        _ setting: FolderViewSetting, _ control: NSView?, pane: BrowserPane, kept: FolderViewKeeps, changed: String?
    ) -> NSView {
        let keep = ClosureButton(checkboxWithTitle: title(of: setting)) { [weak self, weak pane] box in
            self?.takeTypedSize()
            pane?.setFolderViewKeeps(setting, box.state == .on)
        }
        keep.state = kept.keeps(setting) ? .on : .off
        keep.setAccessibilityIdentifier("folderViewPopover.keep.\(setting.rawValue)")
        if !kept.keeps(setting) {
            for inner in (control.map { [$0] + $0.subviews } ?? []) {
                (inner as? NSControl)?.isEnabled = false
            }
        }
        return row(named(keep, changed: changed), control)
    }

    private func label(_ text: String) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.font = .systemFont(ofSize: NSFont.systemFontSize)
        return field
    }

    /// What a setting of every view's group is called.
    private func title(of setting: FolderViewSetting) -> String {
        switch setting {
        case .groupBy: "Group By"
        case .sort: "Sort By"
        case .foldersFirst: "Folders First"
        default: setting.label
        }
    }

    /// A hairline between groups.
    private func divider() -> NSView {
        let line = NSBox()
        line.boxType = .separator
        return line
    }

    /// The sizes the pop-up offers for a view, each as it reads: every step of the slider, and the size on screen
    /// where it is between two (a default of the Compact List is).
    static func sizeChoices(_ mode: ExplorerViewMode, current: Int) -> [(value: Int, title: String)] {
        switch mode {
        case .icons:
            let steps = Array(
                stride(
                    from: AppPreferenceLimits.iconSizeRange.lowerBound,
                    through: AppPreferenceLimits.iconSizeRange.upperBound, by: AppPreferenceLimits.iconSizeStep))
            return Set(steps + [current]).sorted().map { ($0, "\($0) pt") }
        case .list:
            let steps = Array(
                stride(
                    from: AppPreferenceLimits.compactListWidthRange.lowerBound,
                    through: AppPreferenceLimits.compactListWidthRange.upperBound,
                    by: AppPreferenceLimits.compactListWidthStep))
            return Set(steps + [current]).sorted().map { ($0, "\($0) pt") }
        case .previewGrid, .previewRows:
            // Every fourth step of the slider, so the list stays short, and the size on screen where it is between.
            let steps = Array(
                stride(
                    from: AppPreferenceLimits.previewSizeRange.lowerBound,
                    through: AppPreferenceLimits.previewSizeRange.upperBound,
                    by: AppPreferenceLimits.previewSizeStep * 4))
            return Set(steps + [current]).sorted().map { ($0, "\($0) pt") }
        case .details, .viewer:
            return []
        }
    }

    /// The control that shows and sets a setting of every view's group.
    private func valueControl(
        _ setting: FolderViewSetting, pane: BrowserPane, current: FolderViewKeeps
    ) -> NSView? {
        switch setting {
        case .groupBy:
            // None, then every field a folder groups by, as View ▸ Group By has them; beside it the groups' direction,
            // as Sort By has its own.
            let fields = [GroupByPreference.none] + GroupByPreference.menuOrder
            let reversed = current.groupReversed == true
            let field = popUp(
                fields.map(\.title), selected: fields.firstIndex(of: current.groupBy ?? .none) ?? 0,
                width: Self.leftPopUpWidth
            ) { [weak pane] index in
                pane?.setFolderViewValue(.groupBy) {
                    $0.groupBy = fields[index]
                    $0.groupReversed = fields[index] != .none && reversed ? true : nil
                }
            }
            field.setAccessibilityIdentifier("folderViewPopover.groupBy")
            field.setAccessibilityLabel("Group By")
            let direction = popUp(
                ["In Order", "Reversed"], selected: reversed ? 1 : 0, width: Self.leftDirectionWidth
            ) { [weak pane] index in
                pane?.setFolderViewValue(.groupBy) { $0.groupReversed = index == 1 ? true : nil }
            }
            direction.setAccessibilityIdentifier("folderViewPopover.groupDirection")
            direction.setAccessibilityLabel("Group order")
            // Nothing to turn around while nothing is grouped.
            direction.isEnabled = (current.groupBy ?? .none) != .none
            let pair = NSStackView(views: [field, direction])
            pair.orientation = .horizontal
            pair.spacing = 8
            return pair
        case .sort:
            let sort = current.sort ?? FolderViewSort(by: .name, direction: .asc)
            // Every field, as View ▸ Sort By has them: a folder may be ordered by a column it doesn't show.
            let fields = SortByPreference.menuOrder
            let field = popUp(
                fields.map(\.title), selected: fields.firstIndex(of: sort.by) ?? 0, width: Self.leftPopUpWidth
            ) { [weak pane] index in
                pane?.setFolderViewValue(.sort) {
                    $0.sort = FolderViewSort(by: fields[index], direction: sort.direction)
                }
            }
            field.setAccessibilityIdentifier("folderViewPopover.sort")
            field.setAccessibilityLabel("Sort By")
            let direction = popUp(
                ["Ascending", "Descending"], selected: sort.direction == .asc ? 0 : 1, width: Self.leftDirectionWidth
            ) { [weak pane] index in
                pane?.setFolderViewValue(.sort) {
                    $0.sort = FolderViewSort(by: sort.by, direction: index == 0 ? .asc : .desc)
                }
            }
            direction.setAccessibilityIdentifier("folderViewPopover.direction")
            direction.setAccessibilityLabel("Sort order")
            let pair = NSStackView(views: [field, direction])
            pair.orientation = .horizontal
            pair.spacing = 8
            return pair
        case .foldersFirst:
            let control = popUp(
                ["Before Files", "Mixed with Files"], selected: current.foldersFirst == false ? 1 : 0,
                width: Self.leftPopUpWidth
            ) { [weak pane] index in
                pane?.setFolderViewValue(.foldersFirst) { $0.foldersFirst = index == 0 }
            }
            control.setAccessibilityIdentifier("folderViewPopover.foldersFirst")
            control.setAccessibilityLabel("Folders First")
            return control
        default:
            return nil
        }
    }

    /// The captions' two pop-ups, what they show and where, side by side.
    static let previewCaptionWidth = 112.0
    static let previewPlaceWidth = 84.0

    /// A preview view's lines, each kept on its own: its size, which can be typed, its captions (what, then where),
    /// the background behind its pictures and how it shows sidecars, in the order the toolbar's view menu and the
    /// status bar list them.
    private func previewLines(
        _ preview: PreviewViewKeeps, _ layout: PreviewsLayout, pane: BrowserPane, kept: FolderViewKeeps,
        changed: [FolderViewSetting: String]
    ) -> [NSView] {
        let sizeSetting = FolderViewSetting.preview(layout, .size)
        let size = preview.size ?? AppPreferenceLimits.previewSizeDefault(layout)
        // A preview view's size can be typed too: its list has every fourth step only.
        let box = SizeComboBox(valid: AppPreferenceLimits.clampPreviewSize)
        box.show(Self.sizeChoices(layout.view, current: size).map(\.value), value: size)
        box.chosen = { [weak pane] value in
            pane?.setFolderViewValue(sizeSetting) { $0.sizes[layout]?.size = value }
        }
        box.setAccessibilityIdentifier("folderViewPopover.size.\(ViewOptionsPanel.name(of: layout.view))")
        box.setAccessibilityLabel("\(layout.title) Size")
        box.translatesAutoresizingMaskIntoConstraints = false
        box.widthAnchor.constraint(equalToConstant: Self.popUpWidth).isActive = true
        box.isEnabled = kept.keeps(sizeSetting)
        sizeBox = box
        let look = preview.look(over: PreviewLooks.defaults[layout])
        let captionsSetting = FolderViewSetting.preview(layout, .captions)
        let captions = PreviewCaption.allCases
        let caption = popUp(
            captions.map(\.title), selected: captions.firstIndex(of: look.caption) ?? 0,
            width: Self.previewCaptionWidth
        ) { [weak pane] index in
            pane?.setFolderViewValue(captionsSetting) { $0.sizes[layout]?.captions?.caption = captions[index] }
        }
        caption.setAccessibilityIdentifier("folderViewPopover.previewCaptions")
        caption.setAccessibilityLabel("\(layout.title) Captions")
        let places = PreviewCaptionPlace.allCases
        let place = popUp(
            places.map(\.title), selected: places.firstIndex(of: look.captionPlace) ?? 0, width: Self.previewPlaceWidth
        ) { [weak pane] index in
            pane?.setFolderViewValue(captionsSetting) { $0.sizes[layout]?.captions?.place = places[index] }
        }
        place.setAccessibilityIdentifier("folderViewPopover.previewCaptionPlace")
        place.setAccessibilityLabel("\(layout.title) Captions Place")
        let backgroundSetting = FolderViewSetting.preview(layout, .background)
        let backgrounds = PictureBackground.allCases
        let background = popUp(
            backgrounds.map(\.title), selected: backgrounds.firstIndex(of: look.background) ?? 0,
            width: Self.popUpWidth
        ) { [weak pane] index in
            pane?.setFolderViewValue(backgroundSetting) { $0.sizes[layout]?.background = backgrounds[index] }
        }
        background.setAccessibilityIdentifier("folderViewPopover.previewBackground")
        background.setAccessibilityLabel("\(layout.title) Background")
        let sidecarsSetting = FolderViewSetting.preview(layout, .sidecars)
        let modes = SidecarMode.allCases
        let sidecars = popUp(
            modes.map(\.title), selected: modes.firstIndex(of: preview.sidecars ?? .files) ?? 0,
            width: Self.popUpWidth
        ) { [weak pane] index in
            pane?.setFolderViewValue(sidecarsSetting) { $0.sizes[layout]?.sidecars = modes[index] }
        }
        sidecars.setAccessibilityIdentifier("folderViewPopover.previewSidecars")
        sidecars.setAccessibilityLabel("\(layout.title) Sidecar Files")
        let pair = NSStackView(views: [caption, place])
        pair.orientation = .horizontal
        pair.spacing = 6
        let captionsKept = kept.keeps(captionsSetting)
        caption.isEnabled = captionsKept
        // Where nothing shows, there is no place to choose.
        place.isEnabled = captionsKept && look.caption != .none
        background.isEnabled = kept.keeps(backgroundSetting)
        sidecars.isEnabled = kept.keeps(sidecarsSetting)
        return [
            (sizeSetting, box), (captionsSetting, pair), (backgroundSetting, background), (sidecarsSetting, sidecars),
        ]
        .map { setting, control in
            lineRow(setting, control, pane: pane, kept: kept.keeps(setting), changed: changed[setting])
        }
    }

    /// The Viewer's lines, each kept on its own: the background behind its pictures, how its strip shows sidecar
    /// files, whether a text opens to be read or edited, the picture tools shown, the pointer tool and how RAW files
    /// show. Follow is how two panes go together, not the folder's: a tab view keeps it.
    private func viewerLines(
        _ look: ViewerKeeps, pane: BrowserPane, kept: FolderViewKeeps, changed: [FolderViewSetting: String]
    ) -> [NSView] {
        let backgrounds = PictureBackground.allCases
        let background = popUp(
            backgrounds.map(\.title), selected: backgrounds.firstIndex(of: look.background ?? .window) ?? 0,
            width: Self.viewerLineWidth
        ) { [weak pane] index in
            pane?.setFolderViewValue(.viewerBackground) { $0.viewer?.background = backgrounds[index] }
        }
        background.setAccessibilityIdentifier("folderViewPopover.viewerBackground")
        background.setAccessibilityLabel("Viewer Background")
        let modes = SidecarMode.allCases
        let sidecars = popUp(
            modes.map(\.title), selected: modes.firstIndex(of: look.sidecars ?? .fold) ?? 0,
            width: Self.viewerLineWidth
        ) { [weak pane] index in
            pane?.setFolderViewValue(.viewerSidecars) { $0.viewer?.sidecars = modes[index] }
        }
        sidecars.setAccessibilityIdentifier("folderViewPopover.viewerSidecars")
        sidecars.setAccessibilityLabel("Viewer Sidecar Files")
        let editing = popUp(["Read", "Edit"], selected: look.editing == true ? 1 : 0, width: Self.viewerLineWidth) {
            [weak pane] index in
            pane?.setFolderViewValue(.viewerEditing) { $0.viewer?.editing = index == 1 }
        }
        editing.setAccessibilityIdentifier("folderViewPopover.viewerEditing")
        editing.setAccessibilityLabel("Read or Edit")
        let shown = look.pictureTools ?? PictureToolsShown()
        let tools = ViewOptionsControls.pictureToolsPullDown(
            width: Self.viewerLineWidth, id: "folderViewPopover.pictureTools"
        ) { [weak pane] tool in
            pane?.setFolderViewValue(.pictureTools) { keeps in
                var next = keeps.viewer?.pictureTools ?? shown
                next[keyPath: tool].toggle()
                keeps.viewer?.pictureTools = next
            }
        }
        ViewOptionsControls.show(shown, in: tools)
        let pointers = ViewOptionsControls.pointerTools
        let pointer = popUp(
            pointers.map(\.label), selected: pointers.firstIndex(of: look.pointerTool ?? .none) ?? 0,
            width: Self.viewerLineWidth
        ) { [weak pane] index in
            guard pointers.indices.contains(index) else { return }
            pane?.setFolderViewValue(.pointerTool) { $0.viewer?.pointerTool = pointers[index] }
        }
        pointer.setAccessibilityIdentifier("folderViewPopover.pointerTool")
        pointer.setAccessibilityLabel("Pointer Tool")
        let rawShown = look.rawFiles ?? RawFilesOptions()
        let raw = ViewOptionsControls.rawFilesPullDown(width: Self.viewerLineWidth, id: "folderViewPopover.rawFiles") {
            [weak pane] choice in
            pane?.setFolderViewValue(.rawFiles) { keeps in
                let current = keeps.viewer?.rawFiles ?? rawShown
                keeps.viewer?.rawFiles = choice.applied(to: current)
            }
        }
        ViewOptionsControls.show(rawShown, in: raw)
        let lines: [(FolderViewSetting, NSControl)] = [
            (.viewerBackground, background), (.viewerSidecars, sidecars), (.viewerEditing, editing),
            (.pictureTools, tools), (.pointerTool, pointer), (.rawFiles, raw),
        ]
        return lines.map { setting, control in
            control.isEnabled = kept.keeps(setting)
            return lineRow(setting, control, pane: pane, kept: kept.keeps(setting), changed: changed[setting])
        }
    }

    /// A line of a view's options with a checkbox of its own, titled with its name and lined up under the view's
    /// checkbox's title, which keeps it alone; a dot after it while it is changed; and its control in the lines'
    /// controls' column, dimmed while it isn't kept.
    private func lineRow(
        _ setting: FolderViewSetting, _ control: NSView, pane: BrowserPane, kept: Bool, changed: String?
    ) -> NSView {
        let keep = ClosureButton(checkboxWithTitle: setting.lineTitle) { [weak self, weak pane] box in
            self?.takeTypedSize()
            pane?.setFolderViewKeeps(setting, box.state == .on)
        }
        keep.state = kept ? .on : .off
        keep.setAccessibilityIdentifier("folderViewPopover.keep.\(setting.rawValue)")
        let indented = NSStackView(views: [named(keep, changed: changed)])
        indented.edgeInsets = NSEdgeInsets(top: 0, left: Self.lineIndent, bottom: 0, right: 0)
        return row(indented, control, height: Self.lineHeight, column: Self.linesControlColumn)
    }

    /// A view's one line, kept with the view's checkbox: its name lined up with the checkbox's title, dimmed with it
    /// while it isn't kept, and its control in the lines' controls' column.
    private func plainLine(_ title: String, _ control: NSView, kept: Bool) -> NSView {
        let name = label(title)
        if !kept { name.textColor = .disabledControlTextColor }
        let indented = NSStackView(views: [name])
        indented.edgeInsets = NSEdgeInsets(top: 0, left: Self.lineIndent, bottom: 0, right: 0)
        return row(indented, control, height: Self.lineHeight, column: Self.linesControlColumn)
    }

    /// A row's name with an explanation under it, wrapped to `room`, what the row leaves beside its control.
    private func titled(_ name: NSView, _ detail: String, room: Double) -> NSView {
        let line = NSTextField(wrappingLabelWithString: detail)
        line.preferredMaxLayoutWidth = room
        line.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        line.textColor = .secondaryLabelColor
        let stack = NSStackView(views: [name, line])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 1
        return stack
    }
}

/// A switch that runs a closure with its new state.
final class ClosureSwitch: NSSwitch {
    private var run: (Bool) -> Void = { _ in }

    convenience init(on: Bool, action: @escaping (Bool) -> Void) {
        self.init(frame: .zero)
        state = on ? .on : .off
        controlSize = .small
        run = action
        target = self
        self.action = #selector(fire)
    }

    @objc private func fire() { run(state == .on) }
}

/// A button that runs a closure, for the popovers built in code.
final class ClosureButton: NSButton {
    /// What a press does.
    var run: (ClosureButton) -> Void = { _ in }

    convenience init(title: String, action: @escaping () -> Void) {
        self.init(frame: .zero)
        self.title = title
        run = { _ in action() }
        target = self
        self.action = #selector(fire)
    }

    convenience init(checkboxWithTitle title: String, action: @escaping (ClosureButton) -> Void) {
        self.init(frame: .zero)
        setButtonType(.switch)
        self.title = title
        run = action
        target = self
        self.action = #selector(fire)
    }

    @objc private func fire() { run(self) }
}

/// A pop-up button that runs a closure with the item chosen.
final class ClosurePopUp: NSPopUpButton {
    private var run: (Int) -> Void = { _ in }

    convenience init(titles: [String], action: @escaping (Int) -> Void) {
        self.init(frame: .zero, pullsDown: false)
        addItems(withTitles: titles)
        run = action
        target = self
        self.action = #selector(fire)
    }

    /// A pull-down: `title` on the button, then `items`, the action given an item's place among them.
    convenience init(pullDownTitle title: String, items: [String], action: @escaping (Int) -> Void) {
        self.init(frame: .zero, pullsDown: true)
        // Added to the menu itself: the button's own adding drops an item of the same title, and the title may be an
        // item's (one tool shown).
        for title in [title] + items { menu?.addItem(NSMenuItem(title: title, action: nil, keyEquivalent: "")) }
        run = { index in
            guard index >= 1, index <= items.count else { return }
            action(index - 1)
        }
        target = self
        self.action = #selector(fire)
    }

    @objc private func fire() { run(indexOfSelectedItem) }
}

/// The popover's content on one color: white in the light appearance, the system's matching gray in the dark.
final class PopoverBackground: NSView {
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.controlBackgroundColor.setFill()
        dirtyRect.fill()
    }
}

/// The popover's settings, top down, in the scroll view they scroll in where there is no room for them all.
private final class PopoverDocument: NSView {
    override var isFlipped: Bool { true }
}
