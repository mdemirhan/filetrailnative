import AppKit
import FTFileSystem
import FTFoundation

/// A key of a command in Settings › Shortcuts, which is also its recorder: a click starts recording, and while it records
/// every key but a plain Tab is its answer, before the menu or the window sees it (`performKeyEquivalent`). Each
/// command has two, Key 1 and Key 2, always shown and as wide as each other on every row; an empty one is dashed and
/// named, Key 2 fainter.
final class ShortcutSlotView: TextControl {
    let slot: ShortcutSlot
    let commandLabel: String
    private(set) var shortcut: String?
    private(set) var isRecording = false
    /// Whether the focus ring shows: the last thing that reached this key was the keyboard, not a press.
    private(set) var focusIsVisible = false { didSet { needsDisplay = true } }
    /// The keyboard is on this key. The window names its new first responder only after these calls
    /// return, so this is what the remove badge goes by when the focus moves.
    private(set) var holdsKeyboard = false
    /// Told that the keyboard came or went.
    var onKeyboardChange: () -> Void = {}
    /// Told what to do; set by the tab.
    weak var owner: ShortcutSettingsView?

    private static var font: NSFont { ThemeFonts.sans(DesignTokens.typeScale.callout) }

    init(slot: ShortcutSlot, commandLabel: String, theme: Theme) {
        self.slot = slot
        self.commandLabel = commandLabel
        super.init(text: "", theme: theme)
        font = Self.font
        alignment = .center
        setAccessibilityRole(.button)
        setAccessibilityIdentifier("settings.shortcuts.key")
        target = self
        action = #selector(clicked(_:))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var acceptsFirstResponder: Bool { true }

    /// `keyCount`: how many keys the command has, which says what an empty place adds: a click on an empty Key 2 of
    /// a command with no key records Key 1 (`ShortcutSettingsModel.record`), so it is named for that.
    func configure(shortcut: String?, recording: Bool, keyCount: Int) {
        self.shortcut = shortcut
        isRecording = recording
        stringValue =
            recording ? "Press keys…" : shortcut.map(ShortcutLabels.format) ?? Self.emptyTitle(slot.index)
        let place = slot.index == 0 ? "shortcut" : "alternate shortcut"
        let addsFirst = min(slot.index, keyCount) == 0
        setAccessibilityLabel(
            recording
                ? "Press the \(place) for \(commandLabel)"
                : shortcut.map { "\(commandLabel), \(place): \(ShortcutLabels.format($0)). Change" }
                    ?? "Add \(addsFirst ? "a" : "an alternate") shortcut for \(commandLabel)")
        applyColors()
        needsDisplay = true
    }

    var isEmpty: Bool { shortcut == nil }

    /// An empty place: "Key 1", "Key 2".
    static func emptyTitle(_ index: Int) -> String { "Key \(index + 1)" }

    /// Every place is as wide, room for the longest keys (⌃⌥⇧⌘Space), so none moves.
    static let width = SettingsMetrics.slotWidth

    /// An empty Key 2 is fainter than an empty Key 1: most commands have one key or none.
    private var isFaint: Bool { isEmpty && !isRecording && slot.index > 0 }

    private func applyColors() {
        let palette = theme.palette
        let empty = palette.textTertiary
        textColor = NSColor(
            isEmpty && !isRecording
                ? (isFaint ? empty.withAlpha(empty.alpha * SettingsMetrics.faintSlotPercent) : empty)
                : palette.textPrimary)
    }

    override func applyTheme(_ theme: Theme) {
        super.applyTheme(theme)
        applyColors()
    }

    override func drawChrome() {
        let palette = theme.palette
        let radius = SettingsMetrics.slotRadius
        let inset = SettingsMetrics.slotBorder / 2
        let shape = NSBezierPath(
            roundedRect: bounds.insetBy(dx: inset, dy: inset), xRadius: radius - inset, yRadius: radius - inset)
        shape.lineWidth = SettingsMetrics.slotBorder
        if isRecording {
            NSColor(theme.accent.softBg).setFill()
            shape.fill()
            NSColor(theme.accent.solid).setStroke()
            shape.stroke()
        } else if isEmpty {
            // An empty key is clear, but under the pointer it takes the hover fill.
            if isHovering {
                NSColor(palette.textPrimary.withAlpha(palette.textPrimary.alpha * SettingsMetrics.slotHoverPercent))
                    .setFill()
                NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
            }
            NSColor(
                isFaint
                    ? palette.border.withAlpha(palette.border.alpha * SettingsMetrics.faintSlotPercent) : palette.border
            )
            .setStroke()
            shape.setLineDash(SettingsMetrics.slotDash, count: SettingsMetrics.slotDash.count, phase: 0)
            shape.stroke()
        } else {
            let fill =
                isHovering
                ? palette.textPrimary.withAlpha(palette.textPrimary.alpha * SettingsMetrics.slotHoverPercent)
                : palette.settingsKeycap
            NSColor(fill).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
        }
        if window?.firstResponder === self, !isRecording, focusIsVisible {
            SettingsGlyph.focusRing(around: bounds, radius: radius, theme: theme)
        }
    }

    @objc private func clicked(_ sender: Any?) {
        window?.makeFirstResponder(self)
        owner?.slotClicked(self)
    }

    override func mouseDown(with event: NSEvent) {
        focusIsVisible = false
        if track() { perform() }
    }

    override func becomeFirstResponder() -> Bool {
        if NSApp.currentEvent?.type == .keyDown { focusIsVisible = true }
        holdsKeyboard = true
        needsDisplay = true
        onKeyboardChange()
        return true
    }

    override func resignFirstResponder() -> Bool {
        focusIsVisible = false
        holdsKeyboard = false
        needsDisplay = true
        onKeyboardChange()
        // Leaving the key, as Tab or a click elsewhere does, stops recording.
        if isRecording { owner?.slotLeft(self) }
        return true
    }

    // MARK: Keys

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isRecording, window?.firstResponder === self else { return super.performKeyEquivalent(with: event) }
        return record(event)
    }

    /// The focus ring follows a key only without ⌘, ⌃ or ⌥: a click and then ⌘D draws no ring, a plain N before it
    /// does.
    private func keyReached(_ event: NSEvent) {
        if event.modifierFlags.intersection([.command, .control, .option]).isEmpty { focusIsVisible = true }
    }

    override func keyDown(with event: NSEvent) {
        keyReached(event)
        if isRecording {
            if !record(event) { super.keyDown(with: event) }
            return
        }
        // ⌫ on a key removes it without recording first.
        if shortcut != nil, event.keyCode == 51 || event.keyCode == 117 {
            owner?.removeKey(slot)
            return
        }
        if event.charactersIgnoringModifiers == " " || event.keyCode == 36 {
            perform()
            return
        }
        super.keyDown(with: event)
    }

    /// A key while recording: false only for a plain Tab, which leaves the key as in any control.
    func record(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option])
        if event.keyCode == 48, modifiers.isEmpty { return false }
        // Everything else is the answer, and must not reach the menu or close the window.
        if event.isARepeat { return true }
        keyReached(event)
        // ⌘⇧= is recorded as ⌘+, as Make Bigger's default shows it.
        let pressed = Shortcuts.fromKeyboardEvent(ContentKeyboard.shortcutEvent(event)).map(
            Shortcuts.plusForShiftEquals)
        owner?.recorderPressed(slot, pressed)
        return true
    }
}

/// Restore Default on a row whose keys differ from the default: ↺ before its keys, named by its tooltip, and hidden on
/// a row with its default keys.
final class RestoreDefaultButton: NSButton, ThemeApplying {
    static let size: CGFloat = 20

    init(theme: Theme) {
        super.init(frame: NSRect(x: 0, y: 0, width: Self.size, height: Self.size))
        image = NSImage(systemSymbolName: "arrow.uturn.backward", accessibilityDescription: "Restore Default")?
            .withSymbolConfiguration(.init(pointSize: 12, weight: .medium))
        imagePosition = .imageOnly
        title = ""
        isBordered = false
        toolTip = "Restore Default"
        setAccessibilityIdentifier("settings.shortcuts.restore")
        applyTheme(theme)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func applyTheme(_ theme: Theme) {
        contentTintColor = NSColor(theme.palette.textSecondary)
    }
}

/// A command's row: its label (and hint), Restore Default (↺) when it differs from the default, its keys, and the note
/// under it. A tag key's row has its tag's picker after the label, and says under it when no item has that tag. A
/// command with a key of the viewer's too (`ViewerKeyRows.viewerCommand`) has two lines of keys, "App" and "Viewer".
final class ShortcutRowView: ThemedView {
    let command: ShortcutCommandDefinition
    /// The command whose keys are this row's in the viewer.
    let viewerCommand: ShortcutCommandDefinition?
    let labelText: ThemedText
    private(set) var hintText: ThemedText?
    /// A tag key's tag (`TagKeys`).
    let tagPicker: TagKeyPicker?
    private(set) var slots: [ShortcutSlotView] = []
    private(set) var viewerSlots: [ShortcutSlotView] = []
    private(set) var fixedKeys: [ShortcutFixedKey] = []
    private(set) var clearButtons: [ClearButton] = []
    /// "App" and "Viewer" before the two lines of keys, on a row with a viewer's command.
    let appCaption: ThemedText?
    let viewerCaption: ThemedText?
    let restoreButton: RestoreDefaultButton
    private(set) var noteText: ThemedText?
    private(set) var reassignButton: SystemButton?
    private(set) var cancelButton: SystemButton?
    private(set) var note: ShortcutRowNote?
    var drawsTopLine = true { didSet { needsDisplay = true } }
    private var customized = false
    private weak var owner: ShortcutSettingsView?
    private var trackingArea: NSTrackingArea?
    private var hovered = false {
        didSet {
            syncClearButtons()
        }
    }

    init(command: ShortcutCommandDefinition, hint: String?, owner: ShortcutSettingsView, theme: Theme) {
        self.command = command
        self.owner = owner
        viewerCommand = ViewerKeyRows.viewerCommand(of: command.id).map(ShortcutCommands.definition)
        let label = ShortcutSettingsText.withoutEllipsis(command.label)
        labelText = ThemedText(
            label,
            style: SettingsStyle.style(DesignTokens.typeScale.body) {
                command.fixed ? $0.palette.textTertiary : $0.palette.textPrimary
            })
        hintText = hint.map { ThemedText($0, style: ShortcutSettingsView.hintStyle, wrapping: true) }
        tagPicker = TagKeys.slot(of: command.id) != nil ? TagKeyPicker(label: "Tag for \(label)") : nil
        if viewerCommand != nil {
            var style = ShortcutSettingsView.hintStyle
            style.alignment = .right
            appCaption = ThemedText(ShortcutSettingsText.appKeysCaption, style: style)
            viewerCaption = ThemedText(ShortcutSettingsText.viewerKeysCaption, style: style)
        } else {
            appCaption = nil
            viewerCaption = nil
        }
        restoreButton = RestoreDefaultButton(theme: theme)
        super.init(theme: theme)
        labelText.setAccessibilityIdentifier("settings.shortcuts.label")
        hintText?.setAccessibilityIdentifier("settings.shortcuts.hint")
        appCaption?.setAccessibilityIdentifier("settings.shortcuts.caption")
        viewerCaption?.setAccessibilityIdentifier("settings.shortcuts.caption")
        restoreButton.setAccessibilityLabel("Restore Default for \(label)")
        restoreButton.target = self
        restoreButton.action = #selector(restorePressed(_:))
        showRestoreButton(false)
        setAccessibilityIdentifier("settings.shortcuts.row")
        addSubview(labelText)
        if let hintText { addSubview(hintText) }
        if let tagPicker {
            tagPicker.onChange = { [weak self] tag in
                guard let self else { return }
                self.owner?.tagChosen(tag, for: self.command.id)
            }
            addSubview(tagPicker)
        }
        for caption in [appCaption, viewerCaption].compactMap({ $0 }) { addSubview(caption) }
        addSubview(restoreButton)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    var label: String { ShortcutSettingsText.withoutEllipsis(command.label) }

    /// The keys of the row: the command's, then the viewer's.
    var allSlots: [ShortcutSlotView] { slots + viewerSlots }

    /// Whether `id` is this row's command or its viewer's.
    func shows(_ id: ShortcutCommandID) -> Bool { id == command.id || id == viewerCommand?.id }

    /// The text under the label: a tag key's "Not in use", which comes and goes with its tag.
    func setHint(_ text: String?) {
        guard text != hintText?.stringValue else { return }
        hintText?.removeFromSuperview()
        hintText = text.map { ThemedText($0, style: ShortcutSettingsView.hintStyle, wrapping: true) }
        hintText?.setAccessibilityIdentifier("settings.shortcuts.hint")
        if let hintText { addSubview(hintText) }
    }

    /// The width of a tag key's label, the same for each so their pickers line up.
    private static var tagLabelColumn: CGFloat {
        ceil(SettingsGlyph.textWidth("Tag Key 5", ThemeFonts.sans(DesignTokens.typeScale.body)))
    }

    /// Only a changed row shows ↺, and hidden it is no stop for Tab; its column stays, so the keys don't move.
    private func showRestoreButton(_ shows: Bool) {
        restoreButton.isHidden = !shows
        restoreButton.refusesFirstResponder = !shows
    }

    /// The keys, the place recorded and the note as they are now. The key views are kept where they can be, so the one
    /// recording keeps the keyboard. `tagChanged`: a tag key's tag is not its default, which ↺ restores with the keys.
    func update(model: ShortcutSettingsModel, tagChanged: Bool = false) {
        if command.fixed {
            for key in fixedKeys { key.removeFromSuperview() }
            fixedKeys = model.shortcuts(command.id).map { ShortcutFixedKey(shortcut: $0, theme: theme) }
            restoreButton.isHidden = true
            for key in fixedKeys { addSubview(key) }
            setNote(nil)
            return
        }
        customized =
            tagChanged || model.isCustomized(command.id) || viewerCommand.map { model.isCustomized($0.id) } ?? false
        showRestoreButton(customized)
        slots = syncSlots(slots, of: command, model: model)
        if let viewerCommand { viewerSlots = syncSlots(viewerSlots, of: viewerCommand, model: model) }
        for clear in clearButtons { clear.removeFromSuperview() }
        clearButtons = allSlots.enumerated().map { index, slot in
            let clear = ClearButton(theme: theme)
            clear.setAccessibilityLabel(
                "Remove \(slot.shortcut.map(ShortcutLabels.format) ?? "") from \(slot.commandLabel)")
            clear.setAccessibilityIdentifier("settings.shortcuts.clear")
            clear.toolTip = nil
            clear.target = self
            clear.action = #selector(clearPressed(_:))
            clear.tag = index
            addSubview(clear)
            return clear
        }
        syncClearButtons()
        setNote(model.note.flatMap { shows($0.commandID) ? $0 : nil })
    }

    /// The places of `definition`'s keys: one for each key it has, and one more while there is room.
    private func syncSlots(
        _ current: [ShortcutSlotView], of definition: ShortcutCommandDefinition, model: ShortcutSettingsModel
    ) -> [ShortcutSlotView] {
        var views = current
        let shortcuts = model.shortcuts(definition.id)
        let count = ShortcutCommands.perCommand
        while views.count > count { views.removeLast().removeFromSuperview() }
        let label = ShortcutSettingsText.withoutEllipsis(definition.label)
        while views.count < count {
            let slot = ShortcutSlotView(
                slot: ShortcutSlot(id: definition.id, index: views.count), commandLabel: label, theme: theme)
            slot.owner = owner
            slot.onKeyboardChange = { [weak self] in self?.syncClearButtons() }
            views.append(slot)
            addSubview(slot)
        }
        for (index, slot) in views.enumerated() {
            slot.configure(
                shortcut: shortcuts.indices.contains(index) ? shortcuts[index] : nil,
                recording: model.recording == slot.slot, keyCount: shortcuts.count)
        }
        return views
    }

    private func syncClearButtons() {
        let slots = allSlots
        for (index, clear) in clearButtons.enumerated() {
            let slot = slots[index]
            clear.isHidden = slot.shortcut == nil || slot.isRecording || !(hovered || slot.holdsKeyboard)
        }
    }

    private func setNote(_ next: ShortcutRowNote?) {
        guard next != note || (next == nil && noteText != nil) else { return }
        note = next
        noteText?.removeFromSuperview()
        reassignButton?.removeFromSuperview()
        cancelButton?.removeFromSuperview()
        noteText = nil
        reassignButton = nil
        cancelButton = nil
        guard let next else { return }
        var style = ShortcutSettingsView.noteStyle(
            refused: { if case .refused = next { return true } else { return false } }())
        style.alignment = .right
        let text = ThemedText(next.text, style: style, wrapping: true)
        text.setAccessibilityIdentifier("settings.shortcuts.note")
        addSubview(text)
        noteText = text
        if case .conflict = next {
            let reassign = SystemButton.small("Reassign", theme: theme)
            reassign.isDefault = true
            reassign.target = self
            reassign.action = #selector(reassignPressed(_:))
            let cancel = SystemButton.small("Cancel", theme: theme)
            cancel.target = self
            cancel.action = #selector(cancelPressed(_:))
            addSubview(reassign)
            addSubview(cancel)
            reassignButton = reassign
            cancelButton = cancel
        }
    }

    @objc private func restorePressed(_ sender: Any?) { owner?.resetCommand(command.id) }
    @objc private func reassignPressed(_ sender: Any?) {
        if case .conflict(let id, let index, let shortcut, _) = note {
            owner?.reassign(ShortcutSlot(id: id, index: index), shortcut)
        }
    }
    @objc private func cancelPressed(_ sender: Any?) { owner?.dismissNote() }
    @objc private func clearPressed(_ sender: ClearButton) {
        let slots = allSlots
        guard slots.indices.contains(sender.tag) else { return }
        owner?.removeKey(slots[sender.tag].slot)
    }

    // MARK: Layout

    func arrange(width: CGFloat) -> CGFloat {
        let border: CGFloat = drawsTopLine ? SettingsMetrics.separatorWidth : 0
        let padding = SettingsMetrics.shortcutRowPadding
        // Fixed columns at the right, the same on every row so nothing moves: ↺ (shown on a changed row), Key 1, Key 2. A row with a viewer's
        // command has a second line of keys for the viewer, "App" and "Viewer" before the two lines, and ↺ for both.
        let gap = SettingsMetrics.slotGap
        let line = SettingsMetrics.slotHeight
        let key = ShortcutSlotView.width
        let restoreX = width - 2 * key - 2 * gap - RestoreDefaultButton.size
        var lines: [[NSView]] = [command.fixed ? fixedKeys : slots]
        if viewerCommand != nil { lines.append(viewerSlots) }
        let captionWidth = [appCaption, viewerCaption].compactMap { $0?.naturalWidth }.max().map(ceil) ?? 0
        let keysLeft = restoreX - (captionWidth > 0 ? captionWidth + gap : 0)
        let keysHeight = CGFloat(lines.count) * line + CGFloat(lines.count - 1) * gap
        var textWidth = max(0, keysLeft - SettingsMetrics.shortcutLineGap)
        // A tag key's picker comes after its label, as wide as every other's where the keys leave room.
        var pickerSize = NSSize.zero
        if let tagPicker {
            let column = min(textWidth, Self.tagLabelColumn)
            let room = max(0, textWidth - column - SettingsMetrics.shortcutLineGap)
            pickerSize = tagPicker.preferredSize
            pickerSize.width = min(pickerSize.width, room)
            textWidth = column
        }
        let labelHeight = labelText.height(forWidth: textWidth)
        let hintHeight = hintText?.height(forWidth: textWidth) ?? 0
        let rowHeight = max(
            SettingsMetrics.shortcutLineMinHeight, labelHeight + hintHeight, keysHeight, pickerSize.height)
        let top = border + padding
        let keysTop = top + ((rowHeight - keysHeight) / 2).rounded()
        tagPicker?.frame = NSRect(
            x: textWidth + SettingsMetrics.shortcutLineGap, y: top + ((rowHeight - pickerSize.height) / 2).rounded(),
            width: pickerSize.width, height: pickerSize.height)
        let textTop = top + ((rowHeight - labelHeight - hintHeight) / 2).rounded()
        labelText.frame = NSRect(x: 0, y: textTop, width: min(textWidth, labelText.naturalWidth), height: labelHeight)
        hintText?.frame = NSRect(x: 0, y: textTop + labelHeight, width: textWidth, height: hintHeight)
        // ↺ in the middle of the keys, one for both lines.
        let restoreSize = RestoreDefaultButton.size
        restoreButton.frame = NSRect(
            x: restoreX, y: keysTop + ((keysHeight - restoreSize) / 2).rounded(), width: restoreSize,
            height: restoreSize)
        for (index, views) in lines.enumerated() {
            let lineTop = keysTop + CGFloat(index) * (line + gap)
            for (place, view) in views.prefix(ShortcutCommands.perCommand).enumerated() {
                view.frame = NSRect(
                    x: width - CGFloat(2 - place) * key - CGFloat(1 - place) * gap, y: lineTop, width: key,
                    height: line)
            }
            if let caption = index == 0 ? appCaption : viewerCaption {
                let height = caption.height(forWidth: captionWidth)
                caption.frame = NSRect(
                    x: restoreX - gap - captionWidth, y: lineTop + ((line - height) / 2).rounded(),
                    width: captionWidth, height: height)
            }
        }
        for (index, clear) in clearButtons.enumerated() {
            let slot = allSlots[index].frame
            let size = CGFloat(ClearButton.size)
            clear.frame = NSRect(
                x: slot.maxX + SettingsMetrics.slotClearOffset - size, y: slot.minY - SettingsMetrics.slotClearOffset,
                width: size, height: size)
        }
        var height = top + rowHeight
        if let noteText {
            height += SettingsMetrics.noteMarginTop
            var actionsWidth: CGFloat = 0
            let buttons = [reassignButton, cancelButton].compactMap { $0 }
            if !buttons.isEmpty {
                actionsWidth =
                    buttons.reduce(0) { $0 + $1.smallWidth } + CGFloat(buttons.count - 1)
                    * SettingsMetrics.noteButtonGap
            }
            let textRoom = width - (actionsWidth > 0 ? actionsWidth + SettingsMetrics.noteGap : 0)
            let textWidth = min(textRoom, noteText.naturalWidth)
            let textHeight = noteText.height(forWidth: textWidth)
            let buttonHeight = CGFloat(DesignTokens.controlHeights.small)
            let noteHeight = max(textHeight, buttons.isEmpty ? 0 : buttonHeight)
            var x = width - actionsWidth
            for button in buttons {
                button.frame = NSRect(
                    x: x, y: height + ((noteHeight - buttonHeight) / 2).rounded(), width: button.smallWidth,
                    height: buttonHeight)
                x += button.smallWidth + SettingsMetrics.noteButtonGap
            }
            let textRight = width - (actionsWidth > 0 ? actionsWidth + SettingsMetrics.noteGap : 0)
            // Centred on the buttons, unrounded (15.4 on 22 is 3.3 down).
            noteText.frame = NSRect(
                x: textRight - textWidth, y: height + (noteHeight - textHeight) / 2, width: textWidth,
                height: textHeight)
            height += noteHeight
        }
        return height + padding
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard drawsTopLine else { return }
        NSColor(theme.palette.settingsSeparator).setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: SettingsMetrics.separatorWidth).fill()
    }

    // MARK: Pointer

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area)
        trackingArea = area
    }

    /// The pointer came onto the row; it is on no other row.
    override func mouseEntered(with event: NSEvent) {
        hovered = true
        owner?.rowEntered(self)
    }

    override func mouseExited(with event: NSEvent) { hovered = false }

    /// Hovers the row and its keys by where the pointer is (in the window's coordinates; nil, nowhere on them).
    func hover(at point: NSPoint?) {
        func contains(_ view: NSView) -> Bool {
            guard let point else { return false }
            return view.bounds.contains(view.convert(point, from: nil))
        }
        hovered = contains(self)
        for slot in allSlots { slot.isHovering = hovered && contains(slot) }
    }

    /// Leaves the row: another row has the pointer.
    func unhover() {
        guard hovered else { return }
        hovered = false
        for slot in allSlots { slot.isHovering = false }
    }
}

/// A key of a Standard command, which Settings can't change: written in the keys' column as a place's key is, with no
/// button.
final class ShortcutFixedKey: TextControl {
    private static var font: NSFont { ThemeFonts.sans(DesignTokens.typeScale.callout) }

    init(shortcut: String, theme: Theme) {
        super.init(text: ShortcutLabels.format(shortcut), theme: theme)
        font = Self.font
        alignment = .center
        textColor = NSColor(theme.palette.textTertiary)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(stringValue)
        setAccessibilityIdentifier("settings.shortcuts.fixedKey")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func applyTheme(_ theme: Theme) {
        super.applyTheme(theme)
        textColor = NSColor(theme.palette.textTertiary)
    }
}

/// A group of commands: its title over a card of rows; the Standard and Tags groups start with their notes. A card of
/// settings of the group's own may follow (the tag keys' next item).
final class ShortcutGroupView: ThemedView, SettingsBlock {
    let group: ShortcutGroup
    let titleText: ThemedText
    let card = ThemedView()
    let edge = SettingsCardEdge()
    let groupNote: ThemedText?
    private(set) var rows: [ShortcutRowView] = []

    init(group: ShortcutGroup, rows: [ShortcutRowView], theme: Theme) {
        self.group = group
        self.rows = rows
        titleText = ThemedText(ShortcutSettingsText.groupTitle(group), style: SettingsStyle.sectionTitle)
        groupNote = ShortcutSettingsText.groupNote(group).map {
            ThemedText($0, style: ShortcutSettingsView.hintStyle, wrapping: true)
        }
        super.init(theme: theme)
        card.fill = { $0.palette.settingsCardBg }
        card.cornerRadius = SettingsMetrics.cardRadius
        card.wantsLayer = true
        card.layer?.cornerRadius = SettingsMetrics.cardRadius
        card.layer?.masksToBounds = false
        titleText.setAccessibilityIdentifier("settings.sectionTitle")
        groupNote?.setAccessibilityIdentifier("settings.shortcuts.groupNote")
        setAccessibilityIdentifier("settings.group")
        addSubview(titleText)
        addSubview(card)
        if let groupNote { card.addSubview(groupNote) }
        for row in rows { card.addSubview(row) }
        card.addSubview(edge)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func arrange(width: CGFloat) -> CGFloat {
        let side = SettingsMetrics.sectionHeaderPaddingSide
        let titleHeight = titleText.height(forWidth: width - 2 * side)
        let header = max(
            SettingsMetrics.sectionHeaderMinHeight, titleHeight + SettingsMetrics.sectionHeaderPaddingBottom)
        titleText.frame = NSRect(
            x: side, y: ((header - SettingsMetrics.sectionHeaderPaddingBottom - titleHeight) / 2).rounded(),
            width: titleText.naturalWidth, height: titleHeight)
        let inner = width - 2 * SettingsMetrics.cardPadding
        var y: CGFloat = 0
        if let groupNote {
            y += SettingsMetrics.groupNoteMargin
            let height = groupNote.height(forWidth: inner)
            groupNote.frame = NSRect(x: SettingsMetrics.cardPadding, y: y, width: inner, height: height)
            y += height + SettingsMetrics.groupNoteMargin
        }
        for (index, row) in rows.enumerated() {
            // A group's first row has no line above it, unless the group's note comes before it.
            row.drawsTopLine = index > 0 || groupNote != nil
            let height = row.arrange(width: inner)
            row.frame = NSRect(x: SettingsMetrics.cardPadding, y: y, width: inner, height: height)
            y += height
        }
        card.frame = NSRect(x: 0, y: header, width: width, height: y)
        edge.frame = card.bounds
        return header + y
    }
}

/// The button beside the shortcuts' search that searches by keys instead of words: pressed, it takes the keys pressed
/// next, before the menu or the window sees them, and the list shows the command that has them, or with modifiers
/// alone every key with just those. Esc, the button again, or the keyboard going elsewhere stops it.
final class KeySearchButton: NSButton {
    /// Told what to do; set by the tab.
    weak var owner: ShortcutSettingsView?
    /// Taking the keys pressed.
    private(set) var isListening = false

    init() {
        super.init(frame: .zero)
        let image = NSImage(
            systemSymbolName: "keyboard", accessibilityDescription: ShortcutSettingsText.keySearchButton)
        self.image = image
        imagePosition = .imageOnly
        title = ""
        bezelStyle = .accessoryBarAction
        setButtonType(.pushOnPushOff)
        toolTip = ShortcutSettingsText.keySearchButton
        setAccessibilityLabel(ShortcutSettingsText.keySearchButton)
        setAccessibilityIdentifier("settings.shortcuts.keySearch")
        target = self
        action = #selector(pressed(_:))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var acceptsFirstResponder: Bool { true }

    func setListening(_ listening: Bool) {
        isListening = listening
        state = listening ? .on : .off
    }

    @objc private func pressed(_ sender: Any?) {
        // The button's own push turned it on or off; the page says which it is.
        state = isListening ? .on : .off
        owner?.keySearchPressed()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isListening, window?.firstResponder === self else { return super.performKeyEquivalent(with: event) }
        return keyPressed(event)
    }

    override func keyDown(with event: NSEvent) {
        if isListening, keyPressed(event) { return }
        super.keyDown(with: event)
    }

    override func flagsChanged(with event: NSEvent) {
        guard isListening else { return super.flagsChanged(with: event) }
        let flags = event.modifierFlags
        owner?.keySearchModifiers(
            control: flags.contains(.control), option: flags.contains(.option), shift: flags.contains(.shift),
            command: flags.contains(.command))
    }

    override func resignFirstResponder() -> Bool {
        if isListening { owner?.keySearchLeft() }
        return true
    }

    /// A key while listening: false only for a plain Tab, which moves on as in any control.
    private func keyPressed(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if event.keyCode == 48, modifiers.isEmpty { return false }
        if event.isARepeat { return true }
        if event.keyCode == 53, modifiers.isEmpty {
            owner?.endKeySearch()
            return true
        }
        // ⌘⇧= is ⌘+, as the recorder takes it.
        if let pressed = Shortcuts.fromKeyboardEvent(ContentKeyboard.shortcutEvent(event)).map(
            Shortcuts.plusForShiftEquals)
        {
            owner?.keySearchPressed(pressed)
        }
        return true
    }
}

/// Settings › Shortcuts: every command that can have keys, with them. Click a key and press the new one; Esc cancels and
/// ⌫ removes the key. Each change is saved as it is made.
final class ShortcutSettingsView: ThemedView, SettingsBlock {
    private(set) var model: ShortcutSettingsModel
    /// The views where Return renames (Settings → Files), which Rename's hint names.
    private(set) var returnRenamesIn: [OpeningViews]
    /// The tag of each tag key, and the tags in use on this Mac they are chosen from (`tagsInUseRead`).
    private(set) var tagKeys: TagKeyTags
    private(set) var tagsInUse: [FinderTag]
    /// The seven colors' names as macOS gives them: the pickers' colors, and the tag keys' default tags.
    let tagColorNames: TagColorNames
    /// Spotlight has answered: before, no tag is said to be not in use.
    private(set) var tagsInUseKnown = false
    let searchField: ThemedSearchField
    let keySearchButton = KeySearchButton()
    /// The keys pressed since the last time every key was let go: modifiers let go after them don't search again.
    private var keysHeld = false
    private let intro: ThemedText
    private var empty: ThemedText?
    private(set) var groups: [ShortcutGroupView] = []
    let restoreAllButton: SystemButton
    /// Saves the overrides.
    var onChange: (ShortcutOverrides) -> Void = { _ in }
    /// Saves the tag keys' tags.
    var onTagKeysChange: (TagKeyTags) -> Void = { _ in }
    /// The page's height changed (a note came or went, the search changed the rows).
    var onLayoutChange: () -> Void = {}
    private var shownCommands: [ShortcutCommandID] = []
    /// Where the pointer is in the window, while the window has the keyboard (the rows' hover goes with it).
    var pointerLocation: () -> NSPoint? = { nil }

    static var hintStyle: TextStyle {
        SettingsStyle.style(DesignTokens.typeScale.small, lineHeight: SettingsMetrics.noteLineHeight) {
            $0.palette.textSecondary
        }
    }

    static func noteStyle(refused: Bool) -> TextStyle {
        SettingsStyle.style(DesignTokens.typeScale.small, lineHeight: SettingsMetrics.noteLineHeight) {
            refused ? $0.palette.dangerText : $0.palette.textSecondary
        }
    }

    init(
        overrides: ShortcutOverrides, openingFiles: AppPreferences = .defaults(), tagKeys: TagKeyTags = [:],
        tagsInUse: [FinderTag] = [], tagColorNames: TagColorNames, theme: Theme
    ) {
        model = ShortcutSettingsModel(overrides: overrides)
        returnRenamesIn = openingFiles.viewsWhereReturnRenames
        self.tagKeys = tagKeys
        self.tagsInUse = tagsInUse
        self.tagColorNames = tagColorNames
        searchField = ThemedSearchField(placeholder: ShortcutSettingsText.searchPlaceholder, theme: theme)
        intro = ThemedText(
            ShortcutSettingsText.intro,
            style: SettingsStyle.style(DesignTokens.typeScale.small) { $0.palette.textSecondary }, wrapping: true)
        restoreAllButton = SystemButton(title: "Restore Defaults", theme: theme)
        super.init(theme: theme)
        searchField.setAccessibilityIdentifier("settings.shortcuts.search")
        searchField.input.setAccessibilityLabel("Search shortcuts")
        searchField.onChange = { [weak self] text in self?.search(text) }
        keySearchButton.owner = self
        intro.setAccessibilityIdentifier("settings.shortcuts.intro")
        restoreAllButton.setAccessibilityLabel("Restore Default Shortcuts")
        restoreAllButton.setAccessibilityIdentifier("settings.shortcuts.restoreAll")
        restoreAllButton.target = self
        restoreAllButton.action = #selector(restoreAllPressed(_:))
        model.tagNames = Self.tagNames(tagKeys)
        setAccessibilityIdentifier("settings.shortcuts")
        addSubview(intro)
        addSubview(restoreAllButton)
        pointerLocation = { [weak self] in
            guard let window = self?.window, window.isKeyWindow else { return nil }
            return window.mouseLocationOutsideOfEventStream
        }
        rebuild()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: Rows

    private func rebuild() {
        for group in groups { group.removeFromSuperview() }
        empty?.removeFromSuperview()
        empty = nil
        let found = model.groups
        groups = found.map { entry in
            let rows = entry.commands.map { command in
                ShortcutRowView(
                    command: command,
                    hint: ShortcutSettingsText.hint(command.id, returnRenamesIn: returnRenamesIn), owner: self,
                    theme: theme)
            }
            return ShortcutGroupView(group: entry.group, rows: rows, theme: theme)
        }
        shownCommands = found.flatMap { $0.commands.map(\.id) }
        if found.isEmpty {
            let text = ThemedText(
                model.keyQuery.map(ShortcutSettingsText.noMatch) ?? ShortcutSettingsText.noMatch(model.query),
                style: SettingsStyle.style(DesignTokens.typeScale.callout) { $0.palette.textSecondary }, wrapping: true)
            text.setAccessibilityIdentifier("settings.shortcuts.empty")
            addSubview(text)
            empty = text
        }
        for group in groups { addSubview(group) }
        refreshRows()
    }

    /// Every row shows the model as it is now, and a tag key's row its tag.
    private func refreshRows() {
        let names = tagColorNames
        let choices = TagKeyChoices.choices(inUse: tagsInUse, saved: Array(tagKeys.values), colorNames: names)
        for group in groups {
            for row in group.rows {
                row.update(model: model, tagChanged: TagKeys.isChanged(row.command.id, in: tagKeys, colorNames: names))
                guard let picker = row.tagPicker else { continue }
                let tag = TagKeys.tag(of: row.command.id, in: tagKeys)
                picker.update(choices: choices, tag: tag)
                let gone = tag.map { tagsInUseKnown && !TagKeyChoices.isInUse($0, inUse: tagsInUse, colorNames: names) }
                row.setHint(gone == true ? ShortcutSettingsText.tagNotInUse : nil)
            }
        }
        restoreAllButton.isEnabled = model.anyCustomized || TagKeys.anyChanged(tagKeys, colorNames: names)
        if let slot = model.recording, let view = slotView(slot), window?.firstResponder !== view {
            window?.makeFirstResponder(view)
        }
        onLayoutChange()
    }

    /// The model changed: the rows follow; a search by keys may show other rows now.
    private func modelChanged() {
        let ids = model.groups.flatMap { $0.commands.map(\.id) }
        if ids != shownCommands { rebuild() } else { refreshRows() }
    }

    var rows: [ShortcutRowView] { groups.flatMap(\.rows) }

    /// The row of `id`: its own, or for a key of the viewer's the row of the command it is shown with.
    func row(_ id: ShortcutCommandID) -> ShortcutRowView? { rows.first { $0.shows(id) } }

    func slotView(_ slot: ShortcutSlot) -> ShortcutSlotView? {
        row(slot.id)?.allSlots.first { $0.slot == slot }
    }

    /// The keys, the Return key setting or the tag keys' tags changed elsewhere.
    func update(overrides: ShortcutOverrides, openingFiles: AppPreferences, tagKeys: TagKeyTags? = nil) {
        let renames = openingFiles.viewsWhereReturnRenames
        let hintsChanged = renames != returnRenamesIn
        let tagsChanged = tagKeys.map { $0 != self.tagKeys } ?? false
        returnRenamesIn = renames
        if let tagKeys { self.tagKeys = tagKeys }
        model.tagNames = Self.tagNames(self.tagKeys)
        let next = ShortcutCommands.resolve(overrides).bindings
        guard next != model.bindings || hintsChanged || tagsChanged else { return }
        model.setOverrides(overrides)
        if hintsChanged { rebuild() } else { modelChanged() }
    }

    /// Spotlight answered with the tags in use on this Mac: the pickers list them, and a tag key's tag no item has any
    /// more says so.
    func tagsInUseRead(_ tags: [FinderTag]) {
        tagsInUse = tags
        tagsInUseKnown = true
        refreshRows()
    }

    private static func tagNames(_ tags: TagKeyTags) -> [ShortcutCommandID: String] {
        TagKeys.names(tags)
    }

    // MARK: What the rows ask

    private func save(_ overrides: ShortcutOverrides?) {
        modelChanged()
        if let overrides { onChange(overrides) }
    }

    func slotClicked(_ slot: ShortcutSlotView) {
        model.record(slot.isRecording ? nil : slot.slot)
        modelChanged()
    }

    func slotLeft(_ slot: ShortcutSlotView) {
        guard model.recording == slot.slot else { return }
        model.record(nil)
        modelChanged()
    }

    func recorderPressed(_ slot: ShortcutSlot, _ pressed: String?) {
        switch model.recorderAction(pressed, slot: slot) {
        case nil: return
        case .cancel:
            model.record(nil)
            save(nil)
        case .remove: save(model.remove(slot))
        case .press(let shortcut): save(model.press(slot, shortcut))
        }
    }

    func removeKey(_ slot: ShortcutSlot) { save(model.remove(slot)) }

    /// A tag chosen for a tag key, or None: saved, and the rows follow.
    func tagChosen(_ tag: TagKeyTag?, for id: ShortcutCommandID) {
        var next = tagKeys
        next[id.rawValue] = tag
        setTagKeys(next)
    }

    private func setTagKeys(_ next: TagKeyTags) {
        guard next != tagKeys else { return }
        tagKeys = next
        model.tagNames = Self.tagNames(next)
        modelChanged()
        onTagKeysChange(next)
    }

    func rowEntered(_ entered: ShortcutRowView) {
        for row in rows where row !== entered { row.unhover() }
    }

    /// Restore Default: the row's keys, its keys in the viewer, and a tag key's default tag. The keys are saved first:
    /// saving one refreshes the page from what is saved, which would take back the other if it were not saved yet.
    func resetCommand(_ id: ShortcutCommandID) {
        guard let viewer = ViewerKeyRows.viewerCommand(of: id) else { return save(model.reset(id)) }
        _ = model.reset(id)
        let note = model.note
        let saved = model.reset(viewer)
        if model.note == nil { model.note = note }
        save(saved)
        if TagKeys.slot(of: id) != nil { tagChosen(TagKeys.defaultTag(of: id, colorNames: tagColorNames), for: id) }
    }

    func reassign(_ slot: ShortcutSlot, _ shortcut: String) { save(model.give(slot, shortcut)) }

    func dismissNote() {
        model.note = nil
        save(nil)
    }

    /// Restore Defaults: every key, and every tag key's default tag.
    @objc private func restoreAllPressed(_ sender: Any?) {
        save(model.resetAll())
        setTagKeys(TagKeys.defaultsInUse(colorNames: tagColorNames))
    }

    // MARK: Search

    private func search(_ text: String) {
        // Typing, or clearing the field, leaves a search by keys.
        if model.keyQuery != nil || keySearchButton.isListening {
            model.keyQuery = nil
            keySearchButton.setListening(false)
            searchField.placeholder = ShortcutSettingsText.searchPlaceholder
            searchField.input.isEditable = true
        }
        model.query = text
        rebuild()
    }

    // MARK: Search by keys

    /// The keyboard button: starts taking keys, or stops and goes back to the words searched before.
    func keySearchPressed() {
        if keySearchButton.isListening {
            endKeySearch()
        } else {
            keySearchButton.setListening(true)
            keysHeld = false
            searchField.placeholder = ShortcutSettingsText.keySearchPlaceholder
            searchField.input.isEditable = false
            if model.keyQuery == nil { searchField.text = "" }
            window?.makeFirstResponder(keySearchButton)
        }
    }

    /// A key pressed while the button listens: the list shows what has it.
    func keySearchPressed(_ shortcut: String) {
        keysHeld = true
        showKeySearch(.shortcut(shortcut))
    }

    /// Modifiers held while the button listens, before any key: the list shows every key with just those.
    func keySearchModifiers(control: Bool, option: Bool, shift: Bool, command: Bool) {
        guard control || option || shift || command else {
            keysHeld = false
            return
        }
        guard !keysHeld else { return }
        showKeySearch(.modifiers(control: control, option: option, shift: shift, command: command))
    }

    private func showKeySearch(_ keys: ShortcutKeyQuery) {
        guard keys != model.keyQuery else { return }
        model.keyQuery = keys
        searchField.text = keys.label
        rebuild()
    }

    /// The keyboard went elsewhere: the keys found stay in the field, which takes typing again; with no key pressed
    /// yet, the words searched before come back to it, as the list still shows what they find.
    func keySearchLeft() {
        keySearchButton.setListening(false)
        searchField.placeholder = ShortcutSettingsText.searchPlaceholder
        searchField.input.isEditable = true
        if model.keyQuery == nil { searchField.text = model.query }
    }

    /// Esc or the button: back to every command, or the words searched before.
    func endKeySearch() {
        keySearchButton.setListening(false)
        searchField.placeholder = ShortcutSettingsText.searchPlaceholder
        searchField.input.isEditable = true
        let wasSearching = model.keyQuery != nil
        model.keyQuery = nil
        searchField.text = model.query
        if wasSearching { rebuild() }
    }

    /// Types into the search field, as typing does.
    func setQuery(_ text: String) {
        searchField.text = text
        search(text)
    }

    /// Every command shown again: no words searched and no keys, and the keyboard button no longer taking keys.
    func clearSearch() {
        guard !model.query.isEmpty || model.keyQuery != nil || keySearchButton.isListening else { return }
        setQuery("")
    }

    // MARK: Pointer

    /// The page scrolled: a scroll moves the rows, not the pointer, and the rows' own enter and exit miss a row
    /// scrolled away from under it. The row under the pointer is hovered again, and no other.
    func scrolled() {
        // A pointer over the page's part scrolled out of sight is on none of its rows.
        let point = pointerLocation().flatMap { point -> NSPoint? in
            guard let clip = enclosingScrollView?.contentView else { return point }
            return clip.bounds.contains(clip.convert(point, from: nil)) ? point : nil
        }
        for row in rows { row.hover(at: point) }
    }

    // MARK: Layout

    func arrange(width: CGFloat) -> CGFloat {
        let side = SettingsMetrics.introMarginSide
        let introHeight = intro.height(forWidth: width - 2 * side)
        intro.frame = NSRect(x: side, y: 0, width: width - 2 * side, height: introHeight)
        var y = introHeight + SettingsMetrics.introMarginBottom
        if let empty {
            let height = empty.height(forWidth: width - 2 * side)
            empty.frame = NSRect(x: side, y: y, width: width - 2 * side, height: height)
            y += height + SettingsMetrics.introMarginBottom
        }
        for group in groups {
            let height = group.arrange(width: width)
            group.frame = NSRect(x: 0, y: y, width: width, height: height)
            y += height + SettingsMetrics.sectionGap
        }
        // The footer's 10 above collapses into the 20 under the last group (or the 12 under the text).
        let size = restoreAllButton.intrinsicContentSize
        restoreAllButton.frame = NSRect(x: width - size.width, y: y, width: size.width, height: size.height)
        return y + size.height
    }
}
