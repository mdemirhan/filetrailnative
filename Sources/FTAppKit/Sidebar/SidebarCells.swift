import AppKit
import CoreText
import FTFoundation

/// The box of a row: its fill, its ring, and the parts inside.
final class SidebarRowBox: SidebarPlainView, TextStyleSource {
    weak var label: NSTextField?
    var styleTextField: NSTextField? { label }
    var fill: NSColor?
    var border: NSColor?
    var borderWidth = 0.0
    var ring: NSColor?
    var ringWidth = 0.0
    var radius = DesignTokens.radii.control

    override func draw(_ dirtyRect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
        if let fill {
            fill.setFill()
            shape.fill()
        }
        if let border, borderWidth > 0 {
            let inset = NSBezierPath(
                roundedRect: bounds.insetBy(dx: borderWidth / 2, dy: borderWidth / 2),
                xRadius: radius - borderWidth / 2,
                yRadius: radius - borderWidth / 2)
            inset.lineWidth = borderWidth
            border.setStroke()
            inset.stroke()
        }
        if let ring, ringWidth > 0 {
            NSGraphicsContext.saveGraphicsState()
            shape.addClip()
            let inset = NSBezierPath(
                roundedRect: bounds.insetBy(dx: ringWidth / 2, dy: ringWidth / 2), xRadius: radius - ringWidth / 2,
                yRadius: radius - ringWidth / 2)
            inset.lineWidth = ringWidth
            ring.setStroke()
            inset.stroke()
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}

/// The text of a row: one line, ending in an ellipsis.
final class SidebarLabelField: NSTextField {
    override var isFlipped: Bool { true }

    /// Text that starts at the left edge of its frame, with no inset.
    override class var cellClass: AnyClass? {
        get { TextBoxCell.self }
        set {}
    }

    convenience init() {
        self.init(labelWithString: "")
        lineBreakMode = .byTruncatingTail
        cell?.usesSingleLineMode = true
        cell?.truncatesLastVisibleLine = true
        isBordered = false
        drawsBackground = false
        isSelectable = false
        focusRingType = .none
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Line heights of a font's normal line: its ascent, descent and gap, each rounded.
enum SidebarText {
    static func lineHeight(_ font: NSFont) -> Double {
        Double(font.ascender - font.descender + font.leading)
    }

    static func width(_ text: String, font: NSFont, kern: Double = 0) -> Double {
        // Core Text lays the line out with the font's pair kerning. An explicit kern of 0 turns that off.
        let attributes: [NSAttributedString.Key: Any] = kern == 0 ? [.font: font] : [.font: font, .kern: kern]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
        return CTLineGetTypographicBounds(line, nil, nil, nil)
    }
}

/// A row of the tree, the Favorites or the Locations.
final class SidebarItemCell: NSTableCellView {

    static let identifier = NSUserInterfaceItemIdentifier("SidebarItemCell")
    /// Finder's gray selection, not the system's opaque unemphasized color: the system fill in light mode (about 9.5%
    /// black over the sidebar); in dark mode white at 13.5%, measured from Finder's screenshots ((64, 70, 73) over
    /// (35, 41, 44)), where the system fill is only about 10%. Resolved as it is drawn, in either appearance.
    static let inactiveSelection = NSColor(name: "sidebarInactiveSelection") { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(white: 1, alpha: 0.135) : .systemFill
    }

    let box = SidebarRowBox()
    private let chevron = SidebarChevronView()
    let icon = SidebarIconView()
    let label = SidebarLabelField()
    private let badge = SidebarBadgeView()
    private let eject = SidebarEjectView()
    /// The copy or cut glyph after the name of an item on the clipboard.
    private let markGlyph = ClipboardMarkGlyph(identifier: "sidebar.row.clipboardMark")
    /// Which pane shows the folder, while the tab shows two.
    private let paneMark = SidebarPaneMarkView()
    /// A folded row's trail, after its name.
    let trail = SidebarTrailView()
    /// The pin of an open folder's row (Fold Folders You've Left).
    private let pin = SidebarPinView()
    /// A long folder's "N more".
    private let more = SidebarMoreView()
    private let loading = SidebarLabelField()
    private let error = SidebarLabelField()
    private(set) var state: SidebarRowState?
    private var noteHeight = 0.0
    /// The pointer is over the row: an open folder's pin shows.
    private var isHovered = false {
        didSet { if isHovered != oldValue { updatePin() } }
    }

    var onToggle: (() -> Void)?
    var onEject: (() -> Void)?
    var onMenu: ((NSEvent) -> Void)?
    var onPin: (() -> Void)?
    var onTrail: (() -> Void)?
    var onMore: (() -> Void)?

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        identifier = Self.identifier
        wantsLayer = true
        box.label = label
        label.cell?.lineBreakMode = .byTruncatingTail
        for (view, name) in [
            (box, "sidebar.row"), (chevron, "sidebar.row.chevron"), (icon, "sidebar.row.icon"),
            (label, "sidebar.row.label"), (badge, "sidebar.row.badge"), (eject, "sidebar.row.eject"),
            (trail, "sidebar.row.trail"), (more, "sidebar.row.more"),
        ] as [(NSView, String)] {
            view.setAccessibilityIdentifier(name)
        }
        for view in [
            chevron, icon, label, badge, eject, markGlyph, paneMark, trail, pin, more,
        ] as [NSView] {
            box.addSubview(view)
        }
        addSubview(box)
        for note in [loading, error] {
            note.lineBreakMode = .byWordWrapping
            note.cell?.usesSingleLineMode = false
            note.maximumNumberOfLines = 0
            addSubview(note)
        }
        loading.setAccessibilityIdentifier("sidebar.row.loading")
        error.setAccessibilityIdentifier("sidebar.row.error")
        chevron.onClick = { [weak self] in self?.onToggle?() }
        eject.onClick = { [weak self] in self?.onEject?() }
        pin.onClick = { [weak self] in self?.onPin?() }
        trail.onClick = { [weak self] in self?.onTrail?() }
        eject.onRightClick = { [weak self] event in self?.onMenu?(event) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: Contents

    /// The row just opened or closed.
    func turnChevron() { chevron.turnToWhereItIs() }

    func configure(_ state: SidebarRowState, width: Double) {
        self.state = state
        let layout = SidebarLayout(density: state.density)
        let theme = SidebarColors.theme(for: self)
        let palette = theme.palette
        let accent = theme.accent
        let item = state.item
        let isHeading = item.kind == .favoritesRoot || item.kind == .locationsRoot
        let selectedFocused = state.selection == .focused
        let selected = state.selection != .none
        let onSelection = ChromeColors.color(accent.onSelection)

        // The box
        box.radius = layout.rowRadius
        box.fill = nil
        box.border = nil
        box.borderWidth = 0
        box.ring = nil
        box.ringWidth = 0
        switch state.selection {
        case .focused: box.fill = ChromeColors.color(accent.selectionBg)
        case .inactive: box.fill = Self.inactiveSelection
        case .none: break
        }
        switch state.drop {
        case .valid:
            box.fill = ChromeColors.color(accent.softBg)
            box.border = ChromeColors.color(accent.border)
            box.borderWidth = 2
        case .invalid:
            box.fill = ChromeColors.color(palette.danger, percent: 10)
            box.border = ChromeColors.color(palette.danger, percent: 48)
            box.borderWidth = 2
        case nil: break
        }
        if state.menuTarget {
            box.ring = ChromeColors.color(accent.solid)
            box.ringWidth = layout.menuRingWidth
        }
        box.toolTip = item.kind == .location ? item.label : (item.path ?? item.label)
        box.setAccessibilityLabel(item.label)
        alphaValue = state.dragging ? CGFloat(layout.draggedRowOpacity) : 1

        // The disclosure button
        let canExpand = item.canExpand
        chevron.isHidden = !state.hasDisclosure
        chevron.iconSize = layout.chevronIcon
        chevron.strokeWidth = layout.chevronStroke
        chevron.expanded = item.expanded
        chevron.isEnabled = canExpand && !item.loading
        chevron.isVisibleGlyph = canExpand || item.loading
        chevron.color = selectedFocused ? onSelection : ChromeColors.color(palette.textSecondary)
        let isHeadingKind = isHeading
        chevron.toolTip =
            !canExpand
            ? (isHeadingKind ? "No favorites" : "No subfolders")
            : isHeadingKind
                ? "\(item.expanded ? "Collapse" : "Expand") \(item.label)"
                : (item.expanded ? "Collapse Folder" : "Expand Folder")
        chevron.setAccessibilityLabel(
            isHeadingKind
                ? "\(item.expanded ? "Collapse" : "Expand") \(item.label)"
                : (item.expanded ? "Collapse Folder" : "Expand Folder"))

        // The icon
        switch item.kind {
        case .favoritesRoot, .locationsRoot:
            icon.content = .heading(
                item.kind == .favoritesRoot ? .favorites : .locations,
                color: selectedFocused ? onSelection : ChromeColors.color(accent.solid))
        case .favorite:
            icon.content = .symbol(
                SidebarIcons.symbolName(for: item.icon ?? .folder), pointSize: layout.symbolPointSize,
                color: selectedFocused ? onSelection : ChromeColors.color(accent.solid))
        case .location:
            icon.content = .symbol(
                SidebarIcons.locationSymbolName(for: item.icon ?? .folder, path: item.path),
                pointSize: layout.symbolPointSize, color: selectedFocused ? onSelection : .secondaryLabelColor)
        case .filesystem:
            let image = item.path.flatMap { path in
                SidebarFolderIcons.shared.icon(path: path, alias: item.isSymlink) { [weak self] image in
                    // The cell may show another row by now.
                    guard let self, self.state?.item.id == item.id else { return }
                    self.icon.content = .folder(image)
                }
            }
            icon.content = .folder(image)
        case .more:
            icon.content = .none
        }

        icon.alphaValue = item.isHidden ? CGFloat(HiddenItemLook.iconAlpha) : 1

        // The label
        let headingStyle = isHeading
        let size = headingStyle ? layout.headingFontSize : layout.labelFontSize
        let weight = headingStyle ? 600 : (selected ? 600 : 400)
        var labelColor = headingStyle ? palette.textSecondary : palette.textPrimary
        var textColor = ChromeColors.color(labelColor)
        var labelWeight = weight
        if selectedFocused, !headingStyle {
            textColor = onSelection
        }
        if state.drop == .valid {
            textColor = ChromeColors.color(accent.border)
            labelWeight = 700
            labelColor = accent.border
        }
        label.font = ChromeColors.font(size: size, weight: labelWeight)
        label.textColor = textColor
        label.stringValue = item.label
        // On the clipboard: the glyph after the name, and a cut item's name dimmed.
        markGlyph.mark = state.clipboardMark
        markGlyph.color = selectedFocused ? onSelection : ChromeColors.color(accent.solidButton)
        label.alphaValue = state.clipboardMark == .cut ? CGFloat(ClipboardLayout.Mark.cutLabelAlpha) : 1
        paneMark.mark = state.paneMark
        paneMark.isHidden = state.paneMark == nil
        paneMark.color = selectedFocused ? onSelection : ChromeColors.color(accent.solidButton)

        // Tidying: a long folder's "N more", a folded row's trail and closed-looking chevron, an open folder's pin.
        let isMore = item.kind == .more
        label.isHidden = isMore
        more.isHidden = !isMore
        more.text = item.label
        more.font = ChromeColors.font(size: layout.noteFontSize)
        more.color = ChromeColors.color(palette.textSecondary)
        more.highlightColor = ChromeColors.color(accent.solid)
        more.isHighlighted = state.selection != .none
        if isMore {
            box.toolTip = "Show the \(item.moreCount) other folders here"
            box.setAccessibilityLabel("\(item.moreCount) more folders")
            chevron.isVisibleGlyph = false
        }
        trail.isHidden = !item.folded || item.trail == nil
        trail.names = item.trail ?? []
        trail.font = ChromeColors.font(size: layout.noteFontSize)
        trail.color = selectedFocused ? onSelection.withAlphaComponent(0.8) : ChromeColors.color(palette.textSecondary)
        trail.hoverColor = selectedFocused ? onSelection : ChromeColors.color(accent.solid)
        if item.folded {
            if !selectedFocused { chevron.color = ChromeColors.color(palette.textPrimary) }
            chevron.toolTip = "Unfold: bring back the folders that were open here"
            chevron.setAccessibilityLabel("Unfold Folder")
            box.toolTip = "\(item.path ?? item.label)\nFolded: unfold it to bring back the folders that were open in it"
        }
        pin.isOn = item.pinned
        pin.color = selectedFocused ? onSelection.withAlphaComponent(0.8) : ChromeColors.color(palette.textSecondary)
        pin.onColor = selectedFocused ? onSelection : ChromeColors.color(accent.solid)
        pin.hoverColor = selectedFocused ? onSelection : ChromeColors.color(palette.textPrimary)
        isHovered = isPointerInside
        updatePin()
        // What the pointer finds on the row, for assistive apps: the pin shows only under the pointer.
        var actions: [NSAccessibilityCustomAction] = []
        if isMore {
            actions.append(.init(name: "Show Them") { [weak self] in self?.onMore?() != nil })
        }
        if state.canPin {
            actions.append(
                .init(name: item.pinned ? "Let It Fold" : "Keep Open") { [weak self] in self?.onPin?() != nil })
        }
        box.setAccessibilityCustomActions(actions)

        // The Symlink badge, after a symbolic link's name
        badge.isHidden = !item.isSymlink
        badge.fill = ChromeColors.color(palette.bgHover)
        badge.textColor = ChromeColors.color(palette.textSecondary)
        badge.apply(title: "Symlink", font: ChromeColors.font(size: layout.badgeFontSize))

        // The eject button
        let showsEject = item.kind == .location && item.canEject && item.path != nil
        eject.isHidden = !showsEject
        eject.iconSize = layout.ejectIcon
        eject.color = selectedFocused ? onSelection : ChromeColors.color(palette.textSecondary)
        eject.hoverColor = selectedFocused ? onSelection : ChromeColors.color(palette.textPrimary)
        eject.isEnabled = !state.ejecting
        eject.toolTip = "Eject \u{201C}\(item.label)\u{201D}"
        eject.setAccessibilityLabel("Eject \u{201C}\(item.label)\u{201D}")

        // Loading and errors under the row
        let noteFont = ChromeColors.font(size: layout.noteFontSize)
        loading.isHidden = !(item.loading && state.showsLoading)
        loading.font = noteFont
        loading.textColor = ChromeColors.color(palette.textSecondary)
        loading.stringValue = "Loading folder\u{2026}"
        error.isHidden = item.error == nil
        error.font = noteFont
        error.textColor = ChromeColors.color(palette.danger)
        error.stringValue = item.error ?? ""

        noteHeight = Self.noteHeight(state, width: width)
        needsLayout = true
        needsDisplay = true
        // It has a layer of its own, which the cell's redraw leaves alone.
        box.needsDisplay = true
    }

    /// The row's item was just copied or cut: its box flashes.
    func flashClipboardMark() {
        guard let state, state.clipboardMark != nil else { return }
        let theme = SidebarColors.theme(for: self)
        let color = state.selection == .focused ? theme.accent.onSelection : theme.accent.solidButton
        ClipboardFlash.flash(
            box, color: ChromeColors.color(color), radius: CGFloat(SidebarLayout(density: state.density).rowRadius))
    }

    /// The height of the notes under a row: "Loading folder…" and an error, each in the padding of a note.
    static func noteHeight(_ state: SidebarRowState, width: Double) -> Double {
        let layout = SidebarLayout(density: state.density)
        let font = ChromeColors.font(size: layout.noteFontSize)
        var total = 0.0
        let textWidth = max(1, width - layout.noteLeading(depth: state.item.depth) - layout.notePadding.right)
        let line = SidebarText.lineHeight(font)
        if state.item.loading && state.showsLoading {
            total += layout.notePadding.top + line + layout.notePadding.bottom
        }
        if let error = state.item.error {
            let bounds = (error as NSString).boundingRect(
                with: NSSize(width: textWidth, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin], attributes: [.font: font])
            let lines = max(1, (bounds.height / (font.ascender - font.descender + font.leading)).rounded())
            total += layout.notePadding.top + lines * line + layout.notePadding.bottom
        }
        return total
    }

    // MARK: Layout

    override func layout() {
        super.layout()
        guard let state else { return }
        let layout = SidebarLayout(density: state.density)
        let item = state.item
        let rowHeight = layout.rowHeight
        let boxFrame = NSRect(
            x: layout.rowMarginX, y: 0, width: bounds.width - 2 * layout.rowMarginX, height: rowHeight)
        box.frame = boxFrame
        let width = boxFrame.width
        let leading = layout.contentLeading(depth: item.depth)
        var x = leading
        if state.hasDisclosure {
            chevron.frame = NSRect(
                x: x, y: ((rowHeight - layout.chevronBox) / 2), width: layout.chevronBox, height: layout.chevronBox)
            x += layout.chevronBox + layout.rowGap
        }
        var limit = width - layout.rowPaddingRight
        if !eject.isHidden {
            let ejectX = width - layout.rowPaddingRight - layout.ejectBox - layout.ejectMarginRight
            eject.frame = NSRect(
                x: ejectX, y: (rowHeight - layout.ejectBox) / 2, width: layout.ejectBox, height: layout.ejectBox)
            limit = ejectX - layout.rowGap
        }
        if !pin.isHidden {
            let size = layout.ejectBox
            let pinX = limit - size
            pin.frame = NSRect(x: pinX, y: (rowHeight - size) / 2, width: size, height: size)
            limit = pinX - layout.rowGap / 2
        }
        if !paneMark.isHidden {
            let size = SidebarPaneMarkView.size
            let markX = limit - size.width
            paneMark.frame = NSRect(
                x: markX, y: (rowHeight - size.height) / 2, width: size.width, height: size.height)
            limit = markX - layout.rowGap
        }
        // The icon, the name, and the badge
        icon.frame = NSRect(x: x, y: (rowHeight - layout.iconSize) / 2, width: layout.iconSize, height: layout.iconSize)
        var textX = x + layout.iconSize + layout.labelGap
        var textLimit = limit
        if !badge.isHidden {
            let badgeWidth = badge.fittingWidth(layout: layout)
            let badgeHeight =
                SidebarText.lineHeight(ChromeColors.font(size: layout.badgeFontSize)) + 2 * layout.badgePaddingY
            textLimit -= badgeWidth + layout.labelGap
            badge.frame = NSRect(
                x: max(
                    textX,
                    min(
                        textX + SidebarText.width(label.stringValue, font: label.font ?? .systemFont(ofSize: 14))
                            + layout.labelGap, textLimit + layout.labelGap)),
                y: (rowHeight - badgeHeight) / 2, width: badgeWidth, height: badgeHeight)
        }
        let font = label.font ?? ChromeColors.font(size: layout.labelFontSize)
        let lineHeight = SidebarText.lineHeight(font)
        let natural = SidebarText.width(label.stringValue, font: font)
        // The gap between the name and the glyph is the tree's, not the list's.
        let markRoom = markGlyph.isHidden ? 0 : layout.labelGap + ClipboardLayout.Mark.iconSize
        // A trail shares the room with the name, which keeps at least 60% of it.
        let room = max(0, textLimit - textX - markRoom)
        let trailWanted = trail.isHidden ? 0 : trail.fittingWidth()
        let textWidth = max(0, min(natural, max(room * 0.6, room - trailWanted)))
        label.frame = NSRect(x: textX, y: (rowHeight - lineHeight) / 2, width: textWidth, height: lineHeight)
        if !markGlyph.isHidden {
            let size = ClipboardLayout.Mark.iconSize
            markGlyph.frame = NSRect(
                x: label.frame.maxX + layout.labelGap, y: (rowHeight - size) / 2, width: size, height: size)
        }
        if !trail.isHidden {
            let trailX = (markGlyph.isHidden ? label.frame.maxX : markGlyph.frame.maxX) + layout.labelGap / 2
            let height = SidebarText.lineHeight(trail.font) + 4
            trail.frame = NSRect(
                x: trailX, y: (rowHeight - height) / 2, width: max(0, min(trailWanted, textLimit - trailX)),
                height: height)
        }
        if !more.isHidden {
            let height = SidebarText.lineHeight(more.font) + 2
            more.frame = NSRect(
                x: x, y: (rowHeight - height) / 2, width: min(more.fittingWidth(), max(0, limit - x)), height: height)
        }
        textX = 0
        textLimit = 0

        // Notes under the row
        var noteY = rowHeight
        let noteFont = ChromeColors.font(size: layout.noteFontSize)
        let line = SidebarText.lineHeight(noteFont)
        let noteX = layout.noteLeading(depth: item.depth)
        let noteWidth = max(1, bounds.width - noteX - layout.notePadding.right)
        if !loading.isHidden {
            noteY += layout.notePadding.top
            loading.frame = NSRect(x: noteX, y: noteY, width: noteWidth, height: line)
            noteY += line + layout.notePadding.bottom
        }
        if !error.isHidden {
            noteY += layout.notePadding.top
            let height = (error.stringValue as NSString).boundingRect(
                with: NSSize(width: noteWidth, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin],
                attributes: [.font: noteFont]
            ).height
            let lines = max(1, (height / (noteFont.ascender - noteFont.descender + noteFont.leading)).rounded())
            error.frame = NSRect(x: noteX, y: noteY, width: noteWidth, height: lines * line)
        }
    }

    // MARK: Mouse

    /// The pin shows under the pointer on an open folder's row, and stays while the folder is pinned.
    private func updatePin() {
        guard let state else { return }
        let shows = state.canPin && (state.item.pinned || isHovered)
        if pin.isHidden == shows {
            pin.isHidden = !shows
            needsLayout = true
        }
    }

    private var isPointerInside: Bool {
        guard let window else { return false }
        return bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil))
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self { removeTrackingArea(area) }
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }

    override func mouseExited(with event: NSEvent) { isHovered = false }

    override func menu(for event: NSEvent) -> NSMenu? {
        // The outline view above asks its owner.
        nil
    }
}

extension SidebarRowState {
    /// Shown selected: the selection, or the row just pressed.
    var isCurrentRow: Bool { selection != .none }
}

/// A section header of the separate layout: the title, and a chevron that shows on hover and stays while the section
/// is closed.
final class SidebarHeaderCell: NSTableCellView {

    static let identifier = NSUserInterfaceItemIdentifier("SidebarHeaderCell")

    private let button = SidebarHeaderButton()
    private(set) var state: SidebarHeaderState?
    var onToggle: (() -> Void)?
    var onPress: (() -> Void)?

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        identifier = Self.identifier
        addSubview(button)
        button.onClick = { [weak self] in self?.onToggle?() }
        button.onPress = { [weak self] in self?.onPress?() }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(_ state: SidebarHeaderState) {
        self.state = state
        button.configure(state)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard let state else { return }
        let layout = SidebarLayout(density: state.density)
        let top = state.first ? layout.sectionHeaderFirstMarginTop : layout.sectionHeaderMarginTop
        button.frame = NSRect(
            x: layout.sectionHeaderMarginX, y: top, width: bounds.width - 2 * layout.sectionHeaderMarginX,
            height: layout.sectionHeaderHeight)
    }
}

/// The button of a section header: a title and a chevron.
final class SidebarHeaderButton: SidebarPlainView, TextStyleSource {
    private let title = SidebarLabelField()
    private var state: SidebarHeaderState?
    private var isHovered = false
    var onClick: (() -> Void)?
    /// The button went down: counted as a press on empty space before the click toggles the section.
    var onPress: (() -> Void)?
    var styleTextField: NSTextField? { title }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(enclosingOutline)
        onPress?()
        var inside = true
        while let next = window?.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
            inside = bounds.contains(convert(next.locationInWindow, from: nil))
            if next.type == .leftMouseUp { break }
        }
        if inside { onClick?() }
    }

    private var enclosingOutline: NSView? {
        var view: NSView? = superview
        while let candidate = view, !(candidate is NSOutlineView) { view = candidate.superview }
        return view
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityIdentifier("sidebar.sectionHeader")
        title.setAccessibilityIdentifier("sidebar.sectionHeader.title")
        addSubview(title)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(_ state: SidebarHeaderState) {
        self.state = state
        let theme = SidebarColors.theme(for: self)
        let layout = SidebarLayout(density: state.density)
        title.font = ChromeColors.font(size: layout.headingFontSizeSmall, weight: 600)
        title.textColor = ChromeColors.color(theme.palette.textSecondary)
        title.stringValue = state.title
        toolTip = state.expanded ? "Hide \(state.title)" : "Show \(state.title)"
        setAccessibilityLabel(toolTip)
        needsLayout = true
        needsDisplay = true
    }

    override func layout() {
        super.layout()
        guard let state else { return }
        let layout = SidebarLayout(density: state.density)
        let font = title.font ?? ChromeColors.font(size: layout.headingFontSizeSmall, weight: 600)
        let height = SidebarText.lineHeight(font)
        title.frame = NSRect(
            x: layout.sectionHeaderPaddingLeft, y: (bounds.height - height) / 2,
            width: min(
                SidebarText.width(title.stringValue, font: font),
                max(
                    0,
                    bounds.width - layout.sectionHeaderPaddingLeft - layout.sectionHeaderPaddingRight
                        - layout.sectionChevron)),
            height: height)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self { removeTrackingArea(area) }
        addTrackingArea(
            NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow], owner: self))
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let state else { return }
        // The chevron shows under the pointer, and stays while the section is closed; turned 90° when open.
        guard isHovered || !state.expanded else { return }
        let layout = SidebarLayout(density: state.density)
        let theme = SidebarColors.theme(for: self)
        let size = layout.sectionChevron
        let rect = NSRect(
            x: bounds.width - layout.sectionHeaderPaddingRight - size, y: (bounds.height - size) / 2, width: size,
            height: size)
        SidebarIcons.drawChevron(
            in: rect, color: ChromeColors.color(theme.palette.textSecondary), stroke: layout.sectionChevronStroke,
            rotation: state.expanded ? .pi / 2 : 0)
    }
}

/// A tree row's mark while the tab shows two panes: a small frame with the half filled for the pane that shows the folder,
/// left or right, or both halves when both do.
final class SidebarPaneMarkView: NSView {
    static let size = NSSize(width: 15, height: 11)

    var mark: SidebarPaneMark? {
        didSet {
            guard mark != oldValue else { return }
            needsDisplay = true
            let sides = [mark?.left == true ? "left" : nil, mark?.right == true ? "right" : nil].compactMap { $0 }
            setAccessibilityLabel("Shown in the \(sides.joined(separator: " and ")) pane")
        }
    }
    var color = NSColor.controlAccentColor {
        didSet { if color != oldValue { needsDisplay = true } }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityIdentifier("sidebar.row.paneMark")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let mark else { return }
        let outline = bounds.insetBy(dx: 0.6, dy: 0.6)
        let frame = NSBezierPath(roundedRect: outline, xRadius: 2.5, yRadius: 2.5)
        frame.lineWidth = 1.1
        color.withAlphaComponent(0.75).setStroke()
        frame.stroke()
        color.setFill()
        let inner = bounds.insetBy(dx: 1.8, dy: 1.8)
        let half = (inner.width - 1) / 2
        if mark.left {
            NSBezierPath(
                roundedRect: NSRect(x: inner.minX, y: inner.minY, width: half, height: inner.height),
                xRadius: 1, yRadius: 1
            ).fill()
        }
        if mark.right {
            NSBezierPath(
                roundedRect: NSRect(x: inner.maxX - half, y: inner.minY, width: half, height: inner.height),
                xRadius: 1, yRadius: 1
            ).fill()
        }
    }
}
