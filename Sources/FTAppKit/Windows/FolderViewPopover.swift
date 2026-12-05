// The folder view's popover: Folder View Options, with Save and Revert for what is changed on screen
import AppKit
import FTFoundation

/// The popover over the status bar's folder view symbol, laid out as macOS lays out its settings: a header with the
/// folder's icon and name; a row for each setting, a checkbox titled with its name and its control in a column that
/// starts at the same place in every row; Apply to Subfolders; and the buttons. What is changed in it, as anything
/// changed on screen, shows at once and is kept with Save; Revert drops it, and so does leaving the folder. A changed
/// setting has a dot by its name, and its tooltip says what is saved. Its height doesn't follow the view chosen: the
/// fourth row is the List's columns in the List, the size in the other views.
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

    /// The popover's width, the margin round its content, and a setting's row.
    static let width = 440.0
    static let margin = 16.0
    static let rowHeight = 36.0
    /// Where every row's control starts, from the content's left edge.
    static let controlColumn = 128.0
    /// A pop-up's width, the same for every choice so it doesn't change as one is chosen; Sort By's direction is
    /// narrower, beside its field.
    static let popUpWidth = 160.0
    static let directionWidth = 110.0

    private var contentWidth: Double { Self.width - 2 * Self.margin }

    init(pane: BrowserPane, tab: MainWindowController, dismiss: @escaping () -> Void) {
        self.pane = pane
        self.tab = tab
        self.dismiss = dismiss
        root.setAccessibilityIdentifier("folderViewPopover")
        build()
    }

    func show(from anchor: NSView, in window: NSWindow) {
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
    #endif

    // MARK: Building

    private func build() {
        for view in root.subviews { view.removeFromSuperview() }
        defaultAction = nil
        sizeBox = nil
        guard let pane, let tab else { return }
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.edgeInsets = NSEdgeInsets(top: Self.margin, left: Self.margin, bottom: Self.margin, right: Self.margin)
        buildOptions(pane, tab, into: stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            stack.topAnchor.constraint(equalTo: root.topAnchor),
            stack.widthAnchor.constraint(equalToConstant: Self.width),
        ])
        stack.layoutSubtreeIfNeeded()
        root.frame.size = NSSize(width: Self.width, height: ceil(stack.fittingSize.height))
    }

    /// Takes the stack's width, less its margins.
    private func add(_ view: NSView, to stack: NSStackView, spacingAfter: Double? = nil) {
        stack.addArrangedSubview(view)
        view.widthAnchor.constraint(equalToConstant: contentWidth).isActive = true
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

    /// A group's rows, with a hairline between each two.
    private func card(_ rows: [NSView]) -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        for (index, row) in rows.enumerated() {
            if index > 0 {
                let line = NSBox()
                line.boxType = .separator
                stack.addArrangedSubview(line)
                line.widthAnchor.constraint(equalToConstant: contentWidth).isActive = true
            }
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalToConstant: contentWidth).isActive = true
        }
        return stack
    }

    /// One row: what it is on the left and its control, centred in the row's height. The control starts at the
    /// controls' column, or with `atEnd` sits at the right end (a switch, a button).
    private func row(
        _ leading: NSView, _ control: NSView?, atEnd: Bool = false, height: Double = FolderViewPopover.rowHeight
    ) -> NSView {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: height).isActive = true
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
                control.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: Self.controlColumn).isActive =
                    true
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

    /// A small dot by a setting's name while it is changed and not saved; its tooltip says what is saved.
    private func changedMark(_ tooltip: String) -> NSView {
        let dot = NSImageView(
            image: NSImage(systemSymbolName: "circle.fill", accessibilityDescription: "Not saved") ?? NSImage())
        dot.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 6, weight: .regular)
        dot.contentTintColor = .systemOrange
        dot.toolTip = tooltip
        return dot
    }

    /// A row's name with a dot after it while `changed`.
    private func named(_ name: NSView, changed: String?) -> NSView {
        guard let changed else { return name }
        let stack = NSStackView(views: [name, changedMark(changed)])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 5
        return stack
    }

    // MARK: Folder View Options

    private func buildOptions(_ pane: BrowserPane, _ tab: MainWindowController, into stack: NSStackView) {
        let view = pane.shownFolderView
        let fromAbove = view.map { !$0.use.own } ?? false
        let owner = view.map { FolderViewText.name($0.use.view.path) } ?? ""
        let here = FolderViewText.name(pane.shownFolderPath)
        let changed = view?.hasUnsavedChanges == true
        add(header("Folder View Options", pane), to: stack, spacingAfter: 12)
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

        let current = pane.shownKeeps
        let keeps = view?.shown ?? FolderViewKeeps()
        // The folder's view: under a passing look, the view Esc goes back to, whose look a look over a preview view
        // shows, and which Save keeps.
        let mode = pane.carriedMode
        var rows: [NSView] = []
        for setting in Self.settings(for: mode) {
            let control = valueControl(setting, pane: pane, current: current)
            let note =
                view.flatMap { view in
                    view.unsaved.contains(setting)
                        ? FolderViewText.saved(setting, of: view, mode: mode) : nil
                }
            let row = keepRow(setting, control, pane: pane, kept: keeps, changed: note)
            // The Viewer view has no size of its own (the file's zoom isn't the folder's): its row's place is left
            // empty, so the popover keeps its height from view to view.
            if setting == .size, mode == .viewer {
                let blank = NSView()
                blank.heightAnchor.constraint(equalToConstant: row.fittingSize.height).isActive = true
                rows.append(blank)
                continue
            }
            // The Viewer's background, sidecars, Read or Edit and picture tools, on lines of their own under its row.
            if setting == .viewer, let look = current.viewer {
                rows.append(lineGroup([row] + viewerLines(look, pane: pane, kept: keeps.keeps(.viewer))))
                continue
            }
            // A preview view's captions, background and sidecars, kept with its size, on lines of their own under it.
            if setting == .size, let layout = mode.previewsLayout, let sizes = current.size {
                rows.append(lineGroup([row] + previewLines(sizes, layout, pane: pane, kept: keeps.keeps(.size))))
            } else {
                rows.append(row)
            }
        }
        add(sectionTitle("Keep for This Folder"), to: stack, spacingAfter: 2)
        add(card(rows), to: stack, spacingAfter: 8)
        add(divider(), to: stack)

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
            does = "Check a setting above to have the folders inside \u{201C}\(here)\u{201D} look the same."
        } else {
            does =
                "Folders inside \u{201C}\(here)\u{201D} look the same, unless they have a view of their own."
        }
        let title = named(
            label("Apply to Subfolders"),
            changed: view?.subfoldersUnsaved == true
                ? (view?.savedSubfolders == true ? "Saved: on" : "Saved: off") : nil)
        add(
            row(
                titled(title, does, room: contentWidth - 64),
                apply, atEnd: true, height: 50), to: stack, spacingAfter: 8)
        add(divider(), to: stack)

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
        add(footer([reset, manage], [revert, save]), to: stack)
    }

    /// The settings a view has rows for: always six, so the popover keeps its height as the view changes but for
    /// the preview views' three lines under the size (captions, background and sidecars). Group By comes before Sort
    /// By, as in Finder's View Options. The fifth is the List's columns in the List, and the size in the others; the
    /// sixth the Viewer's, in every view, as the Viewer opens over each.
    static func settings(for mode: ExplorerViewMode) -> [FolderViewSetting] {
        [.view, .groupBy, .sort, .foldersFirst, mode == .details ? .columns : .size, .viewer]
    }

    /// A setting's row: a checkbox titled with its name (a click on the name checks it, as anywhere on the Mac), a
    /// dot while it is changed, and its control in the controls' column, dimmed while the setting isn't kept.
    private func keepRow(
        _ setting: FolderViewSetting, _ control: NSView?, pane: BrowserPane, kept: FolderViewKeeps, changed: String?
    ) -> NSView {
        let keep = ClosureButton(checkboxWithTitle: title(of: setting, pane.carriedMode)) { [weak pane] box in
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

    /// What a setting's row is called, in the view on screen.
    private func title(of setting: FolderViewSetting, _ mode: ExplorerViewMode) -> String {
        switch setting {
        case .view: "View"
        case .groupBy: "Group By"
        case .sort: "Sort By"
        case .foldersFirst: "Folders First"
        case .columns: "Column Visibility, Order and Sizes"
        case .viewer: "Viewer"
        case .size:
            switch mode {
            case .icons: "Icon Size"
            case .list: "Column Width"
            case .previewGrid: "Preview Grid"
            case .previewRows: "Preview Rows"
            case .details, .viewer: "Size"
            }
        }
    }

    /// A hairline between groups.
    private func divider() -> NSView {
        let line = NSBox()
        line.boxType = .separator
        return line
    }

    /// The toolbar's symbol for a view.
    private static func icon(of mode: ExplorerViewMode) -> CommandIcon {
        switch mode {
        case .icons: .icons
        case .details: .details
        case .list: .list
        case .previewGrid: .previewGrid
        case .previewRows: .previewRows
        case .viewer: .viewer
        }
    }

    /// The sizes the pop-up offers for the view on screen, each as it reads: every step of the slider, and the size
    /// on screen where it is between two (a default of the Compact List is).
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

    /// The control that shows and sets a setting's value; nil for the List's columns, which the List's header sets.
    private func valueControl(
        _ setting: FolderViewSetting, pane: BrowserPane, current: FolderViewKeeps
    ) -> NSView? {
        switch setting {
        case .viewer:
            // Its background, sidecars, Read or Edit and picture tools are on lines of their own under it.
            return nil
        case .view:
            // The six views with the toolbar's symbols; a preview view's count is the size row's.
            let modes = ExplorerViewMode.menuOrder
            let popup = popUp(
                modes.map(\.menuName), selected: modes.firstIndex(of: current.view ?? .details) ?? 0,
                width: Self.popUpWidth
            ) { [weak pane] index in
                pane?.setFolderViewValue(.view) { $0.view = modes[index] }
            }
            for (index, mode) in modes.enumerated() {
                popup.item(at: index)?.image = NSImage(
                    systemSymbolName: Self.icon(of: mode).symbolName, accessibilityDescription: nil)
            }
            popup.setAccessibilityIdentifier("folderViewPopover.view")
            return popup
        case .groupBy:
            // None, then every field a folder groups by, as View ▸ Group By has them; beside it the groups' direction,
            // as Sort By has its own.
            let fields = [GroupByPreference.none] + GroupByPreference.menuOrder
            let reversed = current.groupReversed == true
            let field = popUp(
                fields.map(\.title), selected: fields.firstIndex(of: current.groupBy ?? .none) ?? 0,
                width: Self.popUpWidth
            ) { [weak pane] index in
                pane?.setFolderViewValue(.groupBy) {
                    $0.groupBy = fields[index]
                    $0.groupReversed = fields[index] != .none && reversed ? true : nil
                }
            }
            field.setAccessibilityIdentifier("folderViewPopover.groupBy")
            let direction = popUp(
                ["In Order", "Reversed"], selected: reversed ? 1 : 0, width: Self.directionWidth
            ) { [weak pane] index in
                pane?.setFolderViewValue(.groupBy) { $0.groupReversed = index == 1 ? true : nil }
            }
            direction.setAccessibilityIdentifier("folderViewPopover.groupDirection")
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
                fields.map(\.title), selected: fields.firstIndex(of: sort.by) ?? 0, width: Self.popUpWidth
            ) { [weak pane] index in
                pane?.setFolderViewValue(.sort) {
                    $0.sort = FolderViewSort(by: fields[index], direction: sort.direction)
                }
            }
            field.setAccessibilityIdentifier("folderViewPopover.sort")
            let direction = popUp(
                ["Ascending", "Descending"], selected: sort.direction == .asc ? 0 : 1, width: Self.directionWidth
            ) { [weak pane] index in
                pane?.setFolderViewValue(.sort) {
                    $0.sort = FolderViewSort(by: sort.by, direction: index == 0 ? .asc : .desc)
                }
            }
            direction.setAccessibilityIdentifier("folderViewPopover.direction")
            let pair = NSStackView(views: [field, direction])
            pair.orientation = .horizontal
            pair.spacing = 8
            return pair
        case .foldersFirst:
            let control = popUp(
                ["Before Files", "Mixed with Files"], selected: current.foldersFirst == false ? 1 : 0,
                width: Self.popUpWidth
            ) { [weak pane] index in
                pane?.setFolderViewValue(.foldersFirst) { $0.foldersFirst = index == 0 }
            }
            control.setAccessibilityIdentifier("folderViewPopover.foldersFirst")
            return control
        case .columns:
            return nil
        case .size:
            let mode = pane.carriedMode
            guard let size = current.size, mode != .details, mode != .viewer else { return nil }
            // A preview view's own: each has its own.
            let layout = mode.previewsLayout ?? .grid
            let now =
                switch mode {
                case .icons: size.iconSize
                case .list: size.compactListWidth
                default: size.previewSizes[layout]
                }
            let choices = Self.sizeChoices(mode, current: now)
            if mode.isPreviews {
                // A preview view's size can be typed too: its list has every fourth step only.
                let box = SizeComboBox(valid: AppPreferenceLimits.clampPreviewSize)
                box.show(choices.map(\.value), value: now)
                box.chosen = { [weak pane] value in
                    pane?.setFolderViewValue(.size) { $0.size?.previewSizes[layout] = value }
                }
                box.setAccessibilityIdentifier("folderViewPopover.size")
                box.setAccessibilityLabel(title(of: .size, mode) + " Size")
                box.translatesAutoresizingMaskIntoConstraints = false
                box.widthAnchor.constraint(equalToConstant: Self.popUpWidth).isActive = true
                sizeBox = box
                return box
            }
            let popup = popUp(
                choices.map(\.title), selected: choices.firstIndex { $0.value == now } ?? 0,
                width: Self.popUpWidth
            ) { [weak pane] index in
                let value = choices[index].value
                pane?.setFolderViewValue(.size) { keeps in
                    switch mode {
                    case .icons: keeps.size?.iconSize = value
                    case .list: keeps.size?.compactListWidth = value
                    default: keeps.size?.previewSizes[layout] = value
                    }
                }
            }
            popup.setAccessibilityIdentifier("folderViewPopover.size")
            return popup
        }
    }

    /// The captions' two pop-ups, what they show and where, side by side.
    static let previewCaptionWidth = 110.0
    static let previewPlaceWidth = 100.0

    /// The lines under a preview view's size, kept with it: its captions (what, then where), the background behind its
    /// pictures and how it shows sidecars, their names lined up with the row's title, dimmed while it isn't kept. In the order the toolbar's view menu and
    /// the status bar list them.
    private func previewLines(_ sizes: FolderViewSizes, _ layout: PreviewsLayout, pane: BrowserPane, kept: Bool)
        -> [NSView]
    {
        let look = sizes.previewLooks[layout]
        let captions = PreviewCaption.allCases
        let caption = popUp(
            captions.map(\.title), selected: captions.firstIndex(of: look.caption) ?? 0,
            width: Self.previewCaptionWidth
        ) { [weak pane] index in
            pane?.setFolderViewValue(.size) { $0.size?.previewLooks[layout].caption = captions[index] }
        }
        caption.setAccessibilityIdentifier("folderViewPopover.previewCaptions")
        let places = PreviewCaptionPlace.allCases
        let place = popUp(
            places.map(\.title), selected: places.firstIndex(of: look.captionPlace) ?? 0, width: Self.previewPlaceWidth
        ) { [weak pane] index in
            pane?.setFolderViewValue(.size) { $0.size?.previewLooks[layout].captionPlace = places[index] }
        }
        place.setAccessibilityIdentifier("folderViewPopover.previewCaptionPlace")
        let backgrounds = PictureBackground.allCases
        let background = popUp(
            backgrounds.map(\.title), selected: backgrounds.firstIndex(of: look.background) ?? 0,
            width: Self.popUpWidth
        ) { [weak pane] index in
            pane?.setFolderViewValue(.size) { $0.size?.previewLooks[layout].background = backgrounds[index] }
        }
        background.setAccessibilityIdentifier("folderViewPopover.previewBackground")
        let modes = SidecarMode.allCases
        let sidecars = popUp(
            modes.map(\.title), selected: modes.firstIndex(of: sizes.previewSidecars[layout]) ?? 0,
            width: Self.popUpWidth
        ) { [weak pane] index in
            pane?.setFolderViewValue(.size) { $0.size?.previewSidecars[layout] = modes[index] }
        }
        sidecars.setAccessibilityIdentifier("folderViewPopover.previewSidecars")
        let pair = NSStackView(views: [caption, place])
        pair.orientation = .horizontal
        pair.spacing = 8
        caption.isEnabled = kept
        // Where nothing shows, there is no place to choose.
        place.isEnabled = kept && look.caption != .none
        background.isEnabled = kept
        sidecars.isEnabled = kept
        return [
            lineRow("Captions", pair, kept: kept), lineRow("Background", background, kept: kept),
            lineRow("Sidecar Files", sidecars, kept: kept),
        ]
    }

    /// The lines under the Viewer's row, kept with it: the background behind its pictures, how its strip shows
    /// sidecar files, whether a text opens to be read or edited, and the picture tools shown, dimmed while it isn't
    /// kept. Follow is how two panes go together, not the folder's: a tab view keeps it.
    private func viewerLines(_ look: ViewerKeeps, pane: BrowserPane, kept: Bool) -> [NSView] {
        let backgrounds = PictureBackground.allCases
        let background = popUp(
            backgrounds.map(\.title), selected: backgrounds.firstIndex(of: look.background) ?? 0,
            width: Self.popUpWidth
        ) { [weak pane] index in
            pane?.setFolderViewValue(.viewer) { $0.viewer?.background = backgrounds[index] }
        }
        background.setAccessibilityIdentifier("folderViewPopover.viewerBackground")
        let modes = SidecarMode.allCases
        let sidecars = popUp(
            modes.map(\.title), selected: modes.firstIndex(of: look.sidecars) ?? 0, width: Self.popUpWidth
        ) { [weak pane] index in
            pane?.setFolderViewValue(.viewer) { $0.viewer?.sidecars = modes[index] }
        }
        sidecars.setAccessibilityIdentifier("folderViewPopover.viewerSidecars")
        let editing = popUp(["Read", "Edit"], selected: look.editing == true ? 1 : 0, width: Self.popUpWidth) {
            [weak pane] index in
            pane?.setFolderViewValue(.viewer) { $0.viewer?.editing = index == 1 }
        }
        editing.setAccessibilityIdentifier("folderViewPopover.viewerEditing")
        let tools = pictureToolsPullDown(look.pictureTools ?? PictureToolsShown()) { [weak pane] shown in
            pane?.setFolderViewValue(.viewer) { $0.viewer?.pictureTools = shown }
        }
        for control in [background, sidecars, editing, tools] { control.isEnabled = kept }
        return [
            lineRow("Background", background, kept: kept), lineRow("Sidecar Files", sidecars, kept: kept),
            lineRow("Read or Edit", editing, kept: kept), lineRow("Picture Tools", tools, kept: kept),
        ]
    }

    /// The picture tools in one pull-down, as the Picture menu ticks them: its title names those shown, and a tool
    /// chosen turns on or off.
    private func pictureToolsPullDown(
        _ shown: PictureToolsShown, _ change: @escaping (PictureToolsShown) -> Void
    ) -> ClosurePopUp {
        let tools = PictureToolsShown.rows
        let on = tools.filter { shown[keyPath: $0.tool] }.map(\.title)
        let title =
            on.isEmpty ? "None" : on.count == tools.count ? "All" : on.joined(separator: ", ")
        let pullDown = ClosurePopUp(pullDownTitle: title, items: tools.map(\.title)) { index in
            var next = shown
            next[keyPath: tools[index].tool].toggle()
            change(next)
        }
        for (index, tool) in tools.enumerated() {
            pullDown.item(at: index + 1)?.state = shown[keyPath: tool.tool] ? .on : .off
        }
        pullDown.toolTip = on.isEmpty ? "No picture tools shown" : on.joined(separator: ", ")
        pullDown.setAccessibilityIdentifier("folderViewPopover.pictureTools")
        pullDown.translatesAutoresizingMaskIntoConstraints = false
        pullDown.widthAnchor.constraint(equalToConstant: Self.popUpWidth).isActive = true
        return pullDown
    }

    /// A setting's row with the lines under it, as one group of the card.
    private func lineGroup(_ views: [NSView]) -> NSView {
        let group = NSStackView(views: views)
        group.orientation = .vertical
        group.alignment = .leading
        group.spacing = 0
        group.edgeInsets = NSEdgeInsets(top: 0, left: 0, bottom: 4, right: 0)
        for view in group.arrangedSubviews {
            view.widthAnchor.constraint(equalToConstant: contentWidth).isActive = true
        }
        return group
    }

    /// A line under a setting's row: its name lined up with the checkbox's title, dimmed with it while the setting
    /// isn't kept, and its control in the controls' column.
    private func lineRow(_ title: String, _ control: NSView, kept: Bool) -> NSView {
        let name = label(title)
        if !kept { name.textColor = .disabledControlTextColor }
        let indented = NSStackView(views: [name])
        indented.edgeInsets = NSEdgeInsets(top: 0, left: 20, bottom: 0, right: 0)
        return row(indented, control, height: 30)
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

    private func titled(_ name: NSTextField, _ detail: String) -> NSView {
        titled(name as NSView, detail, room: contentWidth - 96)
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
