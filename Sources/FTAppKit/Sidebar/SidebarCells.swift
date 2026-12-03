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

/// The letters of a row's name the tree's filter matched, drawn behind its label as the list marks them
/// (`MarkedName`): a box of the mark's color behind each run, or on the accent's selection a line under it, which keeps
/// the name's contrast. The label's text starts at the left edge of its frame, so the marks are measured from there.
final class SidebarNameMarks: NSView {
    var text = "" { didSet { if text != oldValue { needsDisplay = true } } }
    var marks: [HighlightRange] = [] { didSet { if marks != oldValue { needsDisplay = true } } }
    var font = NSFont.systemFont(ofSize: 13) { didSet { if font != oldValue { needsDisplay = true } } }
    var underlined = false { didSet { if underlined != oldValue { needsDisplay = true } } }
    var underlineColor = NSColor.white { didSet { needsDisplay = true } }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// How far into the text the UTF-16 offset `index` is.
    private func offset(_ index: Int) -> CGFloat {
        let units = text as NSString
        let length = min(max(0, index), units.length)
        return CGFloat(SidebarText.width(units.substring(to: length), font: font))
    }

    override func draw(_ dirtyRect: NSRect) {
        let boxHeight = font.ascender - font.descender
        let top = ((bounds.height - boxHeight) / 2).rounded()
        // A name cut with an ellipsis shows its letters up to where the ellipsis starts: marks stop there.
        let shown =
            offset((text as NSString).length) > bounds.width + 0.5
            ? bounds.width - CGFloat(SidebarText.width("\u{2026}", font: font)) : bounds.width
        for mark in marks {
            let left = offset(mark.start)
            let right = min(shown, offset(mark.end))
            guard right > left else { continue }
            if underlined {
                underlineColor.setFill()
                NSRect(x: left, y: top + font.ascender + 1.5, width: right - left, height: 1.5).fill()
            } else {
                MarkedName.markColor.setFill()
                let rect = NSRect(x: left - 1, y: top, width: right - left + 2, height: boxHeight)
                let radius = CGFloat(DesignTokens.radii.xs)
                NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            }
        }
    }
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
    /// The letters the tree's filter matched, behind the label.
    let nameMarks = SidebarNameMarks()
    private let badge = SidebarBadgeView()
    private let eject = SidebarEjectView()
    /// The copy or cut glyph after the name of an item on the clipboard.
    private let markGlyph = ClipboardMarkGlyph(identifier: "sidebar.row.clipboardMark")
    /// Which pane shows the folder, while the tab shows two.
    private let paneMark = SidebarPaneMarkView()
    /// A folded row's trail, after its name.
    let trail = SidebarTrailView()
    /// A long folder's "N more".
    private let more = SidebarMoreView()
    private let loading = SidebarLabelField()
    private let error = SidebarLabelField()
    private(set) var state: SidebarRowState?
    private var noteHeight = 0.0

    var onToggle: (() -> Void)?
    var onEject: (() -> Void)?
    var onMenu: ((NSEvent) -> Void)?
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
            (trail, "sidebar.row.trail"), (more, "sidebar.row.more"), (nameMarks, "sidebar.row.marks"),
        ] as [(NSView, String)] {
            view.setAccessibilityIdentifier(name)
        }
        for view in [
            chevron, icon, nameMarks, label, badge, eject, markGlyph, paneMark, trail, more,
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
        // A row the filter keeps only for the rows under it, or as the way to the folder on screen, is dimmed.
        if item.isFilterContext, !selectedFocused {
            icon.alphaValue *= CGFloat(SidebarLayout.filterContextAlpha)
        }

        // The label
        let headingStyle = isHeading
        let size = headingStyle ? layout.headingFontSize : layout.labelFontSize
        let weight = headingStyle ? 600 : (selected ? 600 : 400)
        var labelColor = headingStyle ? palette.textSecondary : palette.textPrimary
        var textColor = ChromeColors.color(labelColor)
        var labelWeight = weight
        if selectedFocused, !headingStyle {
            textColor = onSelection
        } else if item.isFilterContext {
            textColor = ChromeColors.color(palette.textSecondary)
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
        nameMarks.isHidden = item.marks.isEmpty
        nameMarks.text = item.label
        nameMarks.marks = item.marks
        nameMarks.font = label.font ?? ChromeColors.font(size: size)
        nameMarks.underlined = selectedFocused
        nameMarks.underlineColor = onSelection
        paneMark.mark = state.paneMark
        paneMark.isHidden = state.paneMark == nil
        paneMark.color = selectedFocused ? onSelection : ChromeColors.color(accent.solidButton)

        // Tidying: a long folder's "N more", a folded row's trail.
        let isMore = item.kind == .more
        label.isHidden = isMore
        more.isHidden = !isMore
        more.text = item.label
        more.font = ChromeColors.font(size: layout.noteFontSize)
        // On the selection's fill it takes the selection's text color, as a selected row's name does; an inactive
        // selection's grey fill keeps the label's own color, stronger.
        more.color =
            selectedFocused
            ? onSelection
            : ChromeColors.color(state.selection == .inactive ? palette.textPrimary : palette.textSecondary)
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
        // A folded row with no trail is drawn as a closed one, and is told as one.
        if item.folded, item.trail != nil {
            chevron.toolTip = "Unfold: bring back the folders that were open here"
            chevron.setAccessibilityLabel("Unfold Folder")
            box.toolTip = "\(item.path ?? item.label)\nFolded: unfold it to bring back the folders that were open in it"
        }
        // What a click on a "N more" does, for assistive apps.
        box.setAccessibilityCustomActions(
            isMore ? [.init(name: "Show Them") { [weak self] in self?.onMore?() != nil }] : [])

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
        nameMarks.frame = label.frame
        if !markGlyph.isHidden {
            let size = ClipboardLayout.Mark.iconSize
            markGlyph.frame = NSRect(
                x: label.frame.maxX + layout.labelGap, y: (rowHeight - size) / 2, width: size, height: size)
        }
        if !trail.isHidden {
            let trailX = (markGlyph.isHidden ? label.frame.maxX : markGlyph.frame.maxX) + layout.labelGap / 2
            let height = SidebarText.lineHeight(trail.font) + 4
            // Centered on the name's capitals, so the trail's text sits on the name's line and its pill around both.
            let nameMiddle = Double(label.frame.minY + font.ascender - font.capHeight / 2)
            trail.frame = NSRect(
                x: trailX, y: (nameMiddle - height / 2).rounded(), width: max(0, min(trailWanted, textLimit - trailX)),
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

    override func menu(for event: NSEvent) -> NSMenu? {
        // The outline view above asks its owner.
        nil
    }
}

extension SidebarRowState {
    /// Shown selected: the selection, or the row just pressed.
    var isCurrentRow: Bool { selection != .none }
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
