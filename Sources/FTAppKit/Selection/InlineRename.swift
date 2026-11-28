import AppKit
import FTFoundation

/// The rename going on in a list, as the panes are told of it.
struct InlineRenameState: Equatable {
    /// The item being renamed, by its path as its row spells it: the row whose bytes these are has the field.
    var key: DiskPath
    var path: String { key.string }
    /// Why the last attempt was refused; the field stays open so the name can be fixed.
    var error: String?
    /// Goes up with every refusal: two names can be refused for the same reason in a row, and the field must hear of
    /// the second one too.
    var refusalCount = 0
    /// One rename of one item: a field drawn again for it carries on with what was typed.
    var sessionID: Int
}

/// What has been typed into a rename, kept outside the field: the list shows only the rows in view and draws a row again
/// when it moves (a re-sort, an item added before it), so the field can be replaced while the name is being edited. The
/// new one carries on from here.
@MainActor
enum RenameDrafts {
    struct Draft: Equatable {
        var value: String
        var selection: NSRange
    }

    private static var drafts: [(key: Int, draft: Draft)] = []

    static func draft(for key: Int?) -> Draft? {
        guard let key else { return nil }
        return drafts.first { $0.key == key }?.draft
    }

    static func keep(_ draft: Draft, for key: Int?) {
        guard let key else { return }
        drafts.removeAll { $0.key == key }
        drafts.append((key, draft))
        while drafts.count > SelectionLayout.Rename.maxKeptDrafts { drafts.removeFirst() }
    }

    static func forget(_ key: Int?) {
        guard let key else { return }
        drafts.removeAll { $0.key == key }
    }
}

/// Where a rename field goes, and how it grows with the name typed into it so the whole name is in view.
struct RenamePlacement: Equatable {
    enum Growth: Equatable {
        /// One line, longer to the right as the name needs (the List); moved left when there is no room to the right.
        case right
        /// Centered on the name's place and wider as the name needs up to `maxWidth`, then onto more lines (the Icons,
        /// Previews and Compact List views), up to `maxLines` or as many as the room has before it scrolls; moved up
        /// when there is no room below.
        case wrap(maxWidth: CGFloat, maxLines: Int)
    }

    /// The field for a short name: where the name is.
    var base: NSRect
    var growth: Growth
    /// What the field stays inside, in the same coordinates (the part of the list in view, less a margin).
    var room: NSRect
}

/// How much room a name takes in the rename field, laid out as the field's editor lays it out.
@MainActor
enum RenameText {
    /// The size of `text` laid out `width` wide (lines wrapped at words, or at letters in a word too long for a line).
    static func size(_ text: String, font: NSFont, width: CGFloat) -> NSSize {
        let storage = NSTextStorage(string: text, attributes: [.font: font])
        let manager = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: max(1, width), height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        manager.addTextContainer(container)
        storage.addLayoutManager(manager)
        manager.ensureLayout(for: container)
        let used = manager.usedRect(for: container)
        return NSSize(width: ceil(used.width), height: max(lineHeight(font), ceil(used.height)))
    }

    static func lineHeight(_ font: NSFont) -> CGFloat { ceil(NSLayoutManager().defaultLineHeight(for: font)) }
}

/// The cell of the rename field: the text starts 5 pt in from the field's edge, and is centered in its height.
final class RenameFieldCell: NSTextFieldCell {
    /// The name is wrapped onto lines (the Icons, Previews and Compact List views) rather than kept on one.
    var wrapsLines = false
    /// The name in the field, typed or not: what the text area is measured with.
    var currentText: () -> String = { "" }

    /// Where the text goes in a field of `rect`: 5 in from the sides (the editor adds 2 of its own to the 3 left here),
    /// centered in the height the text takes; in a field too short for it, as many whole lines as fit, so no part of a
    /// line shows under the last.
    func area(_ rect: NSRect) -> NSRect {
        let inset = CGFloat(SelectionLayout.Rename.paddingInline) - 2
        var area = rect.insetBy(dx: inset, dy: 0)
        guard let font else { return area }
        let textWidth = wrapsLines ? rect.width - CGFloat(SelectionLayout.Rename.paddingInline) * 2 : 10_000
        let text = RenameText.size(currentText(), font: font, width: textWidth).height
        var height = min(rect.height, text)
        if wrapsLines, text > rect.height {
            let line = RenameText.lineHeight(font)
            height = max(line, (rect.height / line).rounded(.down) * line)
        }
        area.origin.y += ((area.height - height) / 2).rounded()
        area.size.height = height
        return area
    }

    override func drawingRect(forBounds rect: NSRect) -> NSRect { area(rect) }
    override func titleRect(forBounds rect: NSRect) -> NSRect { area(rect) }

    /// The editor keeps 2 pt at the sides of its lines, wrapped or not (the system gives a field that wraps 4), so the
    /// name breaks into lines where `RenameText` measured it to.
    override func setUpFieldEditorAttributes(_ textObj: NSText) -> NSText {
        let editor = super.setUpFieldEditorAttributes(textObj)
        (editor as? NSTextView)?.textContainer?.lineFragmentPadding = 2
        return editor
    }

    override func edit(
        withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, event: NSEvent?
    ) {
        super.edit(
            withFrame: area(rect), in: controlView, editor: textObj, delegate: delegate, event: event)
    }

    override func select(
        withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, start selStart: Int,
        length selLength: Int
    ) {
        super.select(
            withFrame: area(rect), in: controlView, editor: textObj, delegate: delegate, start: selStart,
            length: selLength)
    }
}

/// The reason a name was refused, shown under the field.
final class RenameErrorView: NSView {
    private let text = ListLabel()
    private var theme = AppearanceModel.shared.theme

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    init() {
        super.init(frame: .zero)
        text.lineBreakMode = .byWordWrapping
        text.cell?.wraps = true
        text.usesSingleLineMode = false
        text.maximumNumberOfLines = 0
        text.preferredMaxLayoutWidth = CGFloat(SelectionLayout.Rename.errorMaxWidth)
        setAccessibilityIdentifier("rename.error")
        setAccessibilityRole(.staticText)
        addSubview(text)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// The size the box takes for `message`.
    func configure(message: String, theme: Theme) -> NSSize {
        self.theme = theme
        let layout = SelectionLayout.Rename.self
        let font = ThemeFonts.sans(DesignTokens.typeScale.small)
        text.font = font
        text.textColor = NSColor(theme.palette.dangerText)
        text.stringValue = message
        text.setAccessibilityLabel(message)
        let padding = CGFloat(layout.errorPaddingHorizontal) * 2 + CGFloat(layout.errorBorderWidth) * 2
        let maxText = CGFloat(layout.errorMaxWidth) - padding
        let lineHeight = (CGFloat(font.pointSize) * CGFloat(layout.errorLineHeight))
        let bound = (message as NSString).boundingRect(
            with: NSSize(width: maxText, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin], attributes: [.font: font])
        let lines = max(1, (bound.height / max(1, font.ascender - font.descender + font.leading)).rounded())
        let textWidth = min(maxText, ceil(bound.width))
        let textHeight = lines * lineHeight
        let size = NSSize(
            width: textWidth + padding,
            height: textHeight + CGFloat(layout.errorPaddingVertical) * 2 + CGFloat(layout.errorBorderWidth) * 2)
        text.frame = NSRect(
            x: CGFloat(layout.errorPaddingHorizontal) + CGFloat(layout.errorBorderWidth),
            y: CGFloat(layout.errorPaddingVertical) + CGFloat(layout.errorBorderWidth), width: textWidth,
            height: textHeight)
        needsDisplay = true
        return size
    }

    override func draw(_ dirtyRect: NSRect) {
        let layout = SelectionLayout.Rename.self
        let shape = NSBezierPath(
            roundedRect: bounds.insetBy(
                dx: CGFloat(layout.errorBorderWidth) / 2, dy: CGFloat(layout.errorBorderWidth) / 2),
            xRadius: CGFloat(DesignTokens.radii.control), yRadius: CGFloat(DesignTokens.radii.control))
        NSColor(theme.palette.contextMenuBg).setFill()
        shape.fill()
        NSColor(theme.palette.danger.withAlpha(layout.errorBorderAlpha)).setStroke()
        shape.lineWidth = CGFloat(layout.errorBorderWidth)
        shape.stroke()
    }
}

/// The name of a list item, edited in place like Finder: Return (or clicking elsewhere) applies the new name and Escape
/// leaves it as it was. A file's extension starts outside the selection, so typing replaces the name and keeps the type.
final class InlineRenameField: NSTextField, NSTextFieldDelegate {
    override class var cellClass: AnyClass? {
        get { RenameFieldCell.self }
        set {}
    }

    private let originalName: String
    private let draftKey: Int?
    private let isFolder: Bool
    private let stem: String
    private var theme: Theme
    /// Set once a name has been handed over, so the field losing the keyboard afterwards does not submit again.
    private var submitted = false
    /// The name the last error is about; it is not sent again until it has been edited.
    private var refusedName: String?
    private var shownRefusalCount = 0
    private var errorView: RenameErrorView?
    private let ring = CALayer()
    private let ringClip = CALayer()
    /// The List's Name cell is no taller than the field and cuts the ring off above and below it.
    var ringClippedToHeight = false {
        didSet { updateRing() }
    }

    /// Where the field goes and how it grows; set by `place(_:)`.
    private(set) var placement: RenamePlacement?

    private(set) var error: String?
    var onSubmit: (String) -> Void = { _ in }
    var onCancel: () -> Void = {}

    init(
        name: String, fileExtension: String, isFolder: Bool, draftKey: Int?, font: NSFont, theme: Theme,
        wrapsLines: Bool = false
    ) {
        originalName = name
        self.draftKey = draftKey
        self.isFolder = isFolder
        stem = DisplayName.split(name, extension: fileExtension).stem
        self.theme = theme
        super.init(frame: .zero)
        isEditable = true
        isSelectable = true
        isBordered = false
        drawsBackground = false
        focusRingType = .none
        if wrapsLines {
            usesSingleLineMode = false
            cell?.isScrollable = false
            cell?.wraps = true
            lineBreakMode = .byWordWrapping
            maximumNumberOfLines = 0
        } else {
            usesSingleLineMode = true
            cell?.isScrollable = true
            cell?.wraps = false
            lineBreakMode = .byClipping
        }
        if let cell = cell as? RenameFieldCell {
            cell.wrapsLines = wrapsLines
            cell.currentText = { [weak self, weak cell] in
                (self?.currentEditor() as? NSTextView)?.string ?? cell?.stringValue ?? ""
            }
        }
        self.font = font
        stringValue = RenameDrafts.draft(for: draftKey)?.value ?? name
        delegate = self
        wantsLayer = true
        layer?.cornerRadius = CGFloat(DesignTokens.radii.xs)
        layer?.masksToBounds = false
        ringClip.masksToBounds = true
        ringClip.addSublayer(ring)
        layer?.addSublayer(ringClip)
        setAccessibilityLabel("Rename \(name)")
        setAccessibilityIdentifier("rename.field")
        applyTheme(theme)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    /// A list adds its row views when it lays them out, which for a row that has just come (a new folder's) or scrolled
    /// back is after the field went in: they would cover it. Sorted, not added again: that would end the editing.
    static func keepOnTop(in list: NSView) {
        list.sortSubviews(
            { first, second, _ in
                if first is InlineRenameField { return .orderedDescending }
                return second is InlineRenameField ? .orderedAscending : .orderedSame
            }, context: nil)
    }

    // The row underneath selects, opens and drags on these; the field keeps them.
    override func rightMouseDown(with event: NSEvent) { super.rightMouseDown(with: event) }

    func applyTheme(_ theme: Theme) {
        self.theme = theme
        textColor = NSColor(theme.palette.textPrimary)
        layer?.backgroundColor = NSColor(theme.palette.bgBase).cgColor
        updateRing()
    }

    /// The edge and the ring: the focus ring of every text field, or the red ring of a refused name.
    private func updateRing() {
        let layout = SelectionLayout.Rename.self
        let ringWidth = CGFloat(layout.ringWidth)
        let reach = ringClippedToHeight ? 0 : ringWidth
        ringClip.frame = bounds.insetBy(dx: -ringWidth, dy: -reach)
        ring.frame = ringClip.bounds.insetBy(dx: 0, dy: reach - ringWidth)
        ring.cornerRadius = CGFloat(DesignTokens.radii.xs) + ringWidth
        ring.borderWidth = ringWidth
        let color =
            error != nil ? theme.palette.danger.withAlpha(layout.invalidRingAlpha) : theme.accent.solid.withAlpha(0.5)
        ring.borderColor = NSColor(color).cgColor
        let edge = error != nil ? theme.palette.danger : theme.palette.borderActive
        layer?.borderWidth = CGFloat(layout.edgeWidth)
        layer?.borderColor = NSColor(edge).cgColor
    }

    override func layout() {
        super.layout()
        updateRing()
    }

    // MARK: Size

    /// Puts the field where `placement` says, as big as the name in it needs.
    func place(_ placement: RenamePlacement) {
        self.placement = placement
        fitName()
    }

    /// The frame for `text` in `placement`. Kept inside the room only while the name's place is in it: an item
    /// scrolled out of view takes its field with it, rather than leaving it at the edge over another item.
    static func frame(for text: String, font: NSFont, in placement: RenamePlacement) -> NSRect {
        let layout = SelectionLayout.Rename.self
        let padding = CGFloat(layout.paddingInline) * 2
        let base = placement.base
        let inView = base.intersects(placement.room)
        let room = inView ? placement.room : .infinite
        let measured = RenameText.size(text, font: font, width: .greatestFiniteMagnitude).width
        let needed = measured + padding + CGFloat(layout.caretRoom)
        switch placement.growth {
        case .right:
            let width = min(max(base.width, needed), max(base.width, room.width))
            var x = base.minX
            if width > base.width, x + width > room.maxX { x = min(base.minX, max(room.minX, room.maxX - width)) }
            return NSRect(x: x, y: base.minY, width: width, height: base.height)
        case .wrap(let maxWidth, let maxLines):
            let widest = max(base.width, min(maxWidth, room.width))
            let width = min(max(base.width, needed), widest)
            let line = RenameText.lineHeight(font)
            let textHeight = RenameText.size(text, font: font, width: width - padding).height
            // No more lines than the room has: a field taller than what is in view would be cut off.
            let fitting = max(1, ((room.height - base.height) / line).rounded(.down) + 1)
            let lines = min(CGFloat(maxLines), fitting, max(1, (textHeight / line).rounded()))
            let height = base.height + (lines - 1) * line
            var x = (base.midX - width / 2).rounded()
            if width <= room.width { x = min(max(x, room.minX), room.maxX - width) }
            var y = base.minY
            if y + height > room.maxY { y = max(room.minY, room.maxY - height) }
            return NSRect(x: x, y: y, width: width, height: height)
        }
    }

    /// Sizes the field to the name in it, and lays its editor out in it.
    private func fitName() {
        guard let placement, let font else { return }
        let frame = Self.frame(for: stringValue, font: font, in: placement)
        // Laid out again only when the field changes size: the editor keeps its own scroll as the list scrolls.
        guard self.frame != frame else { return }
        self.frame = frame
        fitEditor()
        repositionError()
    }

    /// The editor goes exactly where the text is drawn: the system places it a few points off that, wider than the
    /// text area and taller than the field, and leaves it there as the field grows, so the end of a long name was cut
    /// off. It is laid out again whenever the field changes size.
    private func fitEditor() {
        guard let editor = currentEditor() as? NSTextView, let clip = editor.superview as? NSClipView,
            clip.superview === self, let cell = cell as? RenameFieldCell
        else { return }
        let area = cell.area(bounds)
        if clip.frame != area { clip.frame = area }
        editor.minSize = area.size
        editor.frame.origin = .zero
        if cell.wrapsLines {
            editor.maxSize = NSSize(width: area.width, height: .greatestFiniteMagnitude)
            editor.frame.size.width = area.width
            editor.textContainer?.containerSize = NSSize(width: area.width, height: .greatestFiniteMagnitude)
        }
        editor.sizeToFit()
        clip.scroll(to: .zero)
        editor.scrollRangeToVisible(editor.selectedRange())
    }

    // MARK: Editing

    /// Takes the keyboard and selects the name without its extension (a folder's whole name), or carries on where a
    /// draft of this rename left off.
    func beginEditing() {
        guard let window else { return }
        window.makeFirstResponder(self)
        fitEditor()
        guard let editor = currentEditor() else { return }
        if let kept = RenameDrafts.draft(for: draftKey) {
            editor.selectedRange = NSRange(
                location: min(kept.selection.location, (stringValue as NSString).length),
                length: min(kept.selection.length, max(0, (stringValue as NSString).length - kept.selection.location)))
            return
        }
        let length = isFolder ? (originalName as NSString).length : (stem as NSString).length
        editor.selectedRange = NSRange(location: 0, length: length)
    }

    private func rememberDraft() {
        guard let editor = currentEditor() else { return }
        RenameDrafts.keep(RenameDrafts.Draft(value: stringValue, selection: editor.selectedRange), for: draftKey)
    }

    func controlTextDidChange(_ notification: Notification) {
        keepOnOneLine()
        rememberDraft()
        hideError()
        fitName()
    }

    /// A name has no line breaks: one pasted into a field that wraps becomes a space, as a field of one line has it.
    private func keepOnOneLine() {
        guard let editor = currentEditor() as? NSTextView,
            editor.string.unicodeScalars.contains(where: { CharacterSet.newlines.contains($0) })
        else { return }
        let selection = editor.selectedRange()
        editor.string = String(
            String.UnicodeScalarView(
                editor.string.unicodeScalars.map { CharacterSet.newlines.contains($0) ? " " : $0 }))
        editor.setSelectedRange(selection)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        // Return and Escape while text is being composed (Japanese, Chinese, Korean input) confirm or cancel the
        // composition, not the rename.
        if textView.hasMarkedText() { return false }
        switch commandSelector {
        case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)):
            commit(.enter)
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            submitted = true
            cancel()
            return true
        default:
            return false
        }
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        rememberDraft()
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        // Leaving the field (a click elsewhere) commits a changed name just as Return does.
        commit(.blur)
    }

    private func commit(_ trigger: InlineRenameRules.Trigger) {
        if submitted { return }
        let draft = stringValue
        switch InlineRenameRules.decide(draft: draft, original: originalName, refused: refusedName, trigger: trigger) {
        case .cancel: cancel()
        case .keepOpen: break
        case .submit:
            submitted = true
            onSubmit(draft)
        }
    }

    private func cancel() {
        submitted = true
        RenameDrafts.forget(draftKey)
        hideError()
        onCancel()
    }

    /// Ends the field without committing or cancelling (its item left the list).
    func close() {
        submitted = true
        RenameDrafts.forget(draftKey)
        hideError()
    }

    // MARK: Refusals

    /// A refused name hands the keyboard back to the field, with the explanation under it. `count` goes up with every
    /// refusal, so a second one that reads the same as the first is still heard.
    func showRefusal(_ message: String?, count: Int) {
        guard message != error || count != shownRefusalCount else { return }
        error = message
        shownRefusalCount = count
        updateRing()
        guard let message else {
            hideError()
            return
        }
        submitted = false
        refusedName = stringValue
        // A field still being typed in keeps its editor: taking the keyboard again would end that editing first, and
        // losing the keyboard would cancel the rename it is refusing.
        if currentEditor() == nil { window?.makeFirstResponder(self) }
        presentError(message)
    }

    private func presentError(_ message: String) {
        guard let host = window?.contentView else { return }
        let view = errorView ?? RenameErrorView()
        errorView = view
        let size = view.configure(message: message, theme: theme)
        place(view, size: size, in: host)
        if view.superview !== host { host.addSubview(view, positioned: .above, relativeTo: nil) }
        view.isHidden = false
    }

    /// The window or the pane changed size: the box on screen stays under the field. One that scrolling
    /// hid stays hidden.
    func repositionError() {
        guard isShowingError, let view = errorView, let host = window?.contentView else { return }
        place(view, size: view.frame.size, in: host)
    }

    private func place(_ view: RenameErrorView, size: NSSize, in host: NSView) {
        let field = host.convert(bounds, from: self)
        let layout = SelectionLayout.Rename.self
        let belowTop = host.isFlipped ? field.maxY : field.minY
        var left = Double(field.minX)
        var top =
            Double(belowTop)
            + (host.isFlipped ? Double(layout.errorGap) : -Double(layout.errorGap) - Double(size.height))
        // Kept inside the window.
        let placed = MenuPlacement.keepInViewport(
            left: left, top: host.isFlipped ? top : Double(host.bounds.height) - top - Double(size.height),
            width: Double(size.width), height: Double(size.height), viewportWidth: Double(host.bounds.width),
            viewportHeight: Double(host.bounds.height))
        left = placed.left
        top = host.isFlipped ? placed.top : Double(host.bounds.height) - placed.top - Double(size.height)
        view.frame = NSRect(x: left, y: top, width: Double(size.width), height: Double(size.height))
    }

    /// Scrolling moves the row away from the explanation, so it is dropped until the next try.
    func hideError() {
        errorView?.isHidden = true
    }

    /// The reason box is on screen.
    var isShowingError: Bool { errorView.map { !$0.isHidden && $0.superview != nil } ?? false }

    func removeFromWindow() {
        errorView?.removeFromSuperview()
        errorView = nil
        removeFromSuperview()
    }
}
