import AppKit
import FTFoundation

/// The viewer's text, and Markdown's Preview, which is always in Read: the window treats it as a text field while it
/// has the keyboard, so ⌘C, ⌘V, ⌘A and ⌘Z act on the text and not on files.
final class ViewerTextView: NSTextView {
    /// Esc: Read from Edit, and from Read the viewer closes.
    var onCancel: (() -> Bool)?
    /// The keyboard came to the text or left it.
    var onFocusChange: () -> Void = {}
    /// Tab while reading: the next pane, as from a list.
    var onTab: () -> Void = {}
    /// Return while reading: Edit, as Esc in Edit is Read.
    var onEdit: () -> Void = {}
    /// The command of the app's own keys a key press is: the page keys move the text in Read and in Edit.
    var commandForKey: (NSEvent) -> ShortcutCommandID? = { _ in nil }
    /// A link clicked, its `.link` value: the viewer's to follow. Without it, the system opens the link's address.
    var onLink: ((Any) -> Void)?
    /// The text's own right-click menu with what the viewer adds below it, the file's items.
    var onMenu: ((NSMenu?) -> NSMenu?)?

    override func menu(for event: NSEvent) -> NSMenu? {
        let own = super.menu(for: event).map { isEditable ? $0 : Self.readOnly($0) }
        return onMenu.map { $0(own) } ?? own
    }

    /// The editing items a text being read can't use, by what they do: Cut and the Pastes, and the submenus of Font,
    /// Substitutions, Transformations and Spelling. Copy, Look Up, Translate, Search and Speech stay (the owner,
    /// 2026-12-04).
    private static let editingActions: Set<Selector> = [
        #selector(NSText.cut(_:)), #selector(NSText.paste(_:)), #selector(NSTextView.pasteAsPlainText(_:)),
        #selector(NSTextView.pasteAsRichText(_:)), #selector(NSText.delete(_:)),
        #selector(NSFontManager.orderFrontFontPanel(_:)), #selector(NSTextView.orderFrontSubstitutionsPanel(_:)),
        #selector(NSTextView.toggleAutomaticQuoteSubstitution(_:)), #selector(NSText.uppercaseWord(_:)),
        #selector(NSText.showGuessPanel(_:)), #selector(NSText.checkSpelling(_:)),
        #selector(NSTextView.toggleContinuousSpellChecking(_:)), #selector(NSText.underline(_:)),
        #selector(NSFontManager.addFontTrait(_:)),
    ]

    /// `menu` without what only editing does, and the separators left doubled or at an end.
    static func readOnly(_ menu: NSMenu) -> NSMenu {
        func edits(_ item: NSMenuItem) -> Bool {
            if let action = item.action, editingActions.contains(action) { return true }
            return item.submenu?.items.contains(where: edits) ?? false
        }
        for item in menu.items where edits(item) { menu.removeItem(item) }
        var previousWasSeparator = true
        for item in menu.items {
            if item.isSeparatorItem, previousWasSeparator {
                menu.removeItem(item)
            } else {
                previousWasSeparator = item.isSeparatorItem
            }
        }
        while let last = menu.items.last, last.isSeparatorItem { menu.removeItem(last) }
        return menu
    }

    override func clicked(onLink link: Any, at charIndex: Int) {
        guard let onLink else { return super.clicked(onLink: link, at: charIndex) }
        onLink(link)
    }

    /// In Read, the keys a reader uses move the text, not an invisible caret: the arrows a line or a column, Space and
    /// Shift-Space a page, Home and End to the top and the bottom. The app's page and half-page keys move the text in
    /// Read, and the text and the caret with it in Edit.
    override func keyDown(with event: NSEvent) {
        switch commandForKey(event) {
        case .pageDown:
            page(1)
            return
        case .pageUp:
            page(-1)
            return
        case .halfPageDown:
            page(0.5)
            return
        case .halfPageUp:
            page(-0.5)
            return
        default:
            break
        }
        guard !isEditable else {
            super.keyDown(with: event)
            return
        }
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let key = event.charactersIgnoringModifiers.flatMap(\.unicodeScalars.first).map { Int($0.value) } ?? 0
        switch (key, flags) {
        case (NSUpArrowFunctionKey, []), (NSDownArrowFunctionKey, []):
            // A press glides a short way and a key held goes faster, as a PDF's arrows do; one line a repeat was slow.
            if !keyScroller.keyDown(event, horizontal: false) { scroll(lines: key == NSUpArrowFunctionKey ? -1 : 1) }
        case (NSLeftArrowFunctionKey, []): scroll(columns: -4)
        case (NSRightArrowFunctionKey, []): scroll(columns: 4)
        case (0x20, []): scroll(pages: 1)
        case (0x20, [.shift]): scroll(pages: -1)
        case (NSHomeFunctionKey, []), (NSUpArrowFunctionKey, [.command]): scrollToEdge(top: true)
        case (NSEndFunctionKey, []), (NSDownArrowFunctionKey, [.command]): scrollToEdge(top: false)
        case (0x09, []), (0x19, _), (0x09, [.shift]): onTab()
        case (0x0D, []), (0x03, []):
            caretOnScreen()
            onEdit()
        default: super.keyDown(with: event)
        }
    }

    /// A caret left off screen while reading goes to the first line shown, where editing begins.
    func caretOnScreen() {
        guard let manager = layoutManager, let container = textContainer else { return }
        let visible = visibleRect
        let glyphs = manager.glyphRange(forBoundingRect: visible, in: container)
        let shown = manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let caret = selectedRange()
        if caret.location < shown.location || caret.location > NSMaxRange(shown) {
            setSelectedRange(NSRange(location: shown.location, length: 0))
        }
    }

    private var lineHeight: CGFloat {
        guard let font, let manager = layoutManager else { return 16 }
        return manager.defaultLineHeight(for: font)
    }

    func scroll(lines: CGFloat) { scrollBy(dx: 0, dy: lines * lineHeight) }

    private lazy var keyScroller = ViewerKeyScroller { [weak self] in self?.enclosingScrollView }

    /// Whether an arrow held down, or let go a moment ago, still moves the text.
    var isGliding: Bool { keyScroller.isMoving }

    /// An arrow let go: a glide eases to a stop.
    func arrowKeyUp(_ event: NSEvent) { keyScroller.keyUp(event) }

    /// A glide stops at once: another file is shown, or the text is edited.
    func stopGliding() { keyScroller.stop() }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { keyScroller.stop() }
        super.viewWillMove(toWindow: newWindow)
    }

    func scroll(pages: CGFloat) {
        scrollBy(dx: 0, dy: distance(pages: pages))
    }

    private func distance(pages: CGFloat) -> CGFloat {
        let height = enclosingScrollView?.contentView.bounds.height ?? 400
        return pages * max(lineHeight, height - lineHeight * 2)
    }

    /// The column a caret moved a page at a time keeps, across lines shorter than it.
    private var pageColumn: CGFloat?
    private var movingByPage = false

    /// A page or part of one: in Edit the caret moves as far as the text, keeping its place on screen and its column;
    /// at the top or the bottom it goes to the first or the last line. In Read only the text moves.
    func page(_ pages: CGFloat) {
        let dy = distance(pages: pages)
        guard isEditable, let manager = layoutManager, let container = textContainer else {
            scrollBy(dx: 0, dy: dy)
            return
        }
        caretOnScreen()
        let text = string as NSString
        let location = min(selectedRange().location, text.length)
        let caret: NSPoint
        if manager.numberOfGlyphs == 0 {
            caret = .zero
        } else if location >= text.length, !manager.extraLineFragmentRect.isEmpty {
            caret = NSPoint(x: manager.extraLineFragmentRect.minX, y: manager.extraLineFragmentRect.midY)
        } else {
            let glyph = min(manager.glyphIndexForCharacter(at: location), manager.numberOfGlyphs - 1)
            let line = manager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            let x =
                location >= text.length
                ? manager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container).maxX
                : line.minX + manager.location(forGlyphAt: glyph).x
            caret = NSPoint(x: x, y: line.midY)
        }
        let column = pageColumn ?? caret.x
        let y = caret.y + dy
        let used = manager.usedRect(for: container)
        let target: Int
        if y < used.minY {
            target = 0
        } else if y > used.maxY {
            target = text.length
        } else {
            let origin = textContainerOrigin
            target = characterIndexForInsertion(at: NSPoint(x: column + origin.x, y: y + origin.y))
        }
        scrollBy(dx: 0, dy: dy)
        movingByPage = true
        // At the start of a wrapped line: the caret is drawn there, not at the end of the line before, which may be
        // off screen and would be scrolled to.
        setSelectedRange(
            NSRange(location: min(target, text.length), length: 0), affinity: .downstream, stillSelecting: false)
        movingByPage = false
        pageColumn = column
        showCaretLine()
        scrollRangeToVisible(selectedRange())
    }

    /// The caret's line wholly on screen, the text moved as little as that takes. A page lands the caret's line where
    /// the caret's was, which can be a point past the top; the system's own scrolling would center it, a jump back.
    private func showCaretLine() {
        guard let manager = layoutManager, let clip = enclosingScrollView?.contentView else { return }
        let text = string as NSString
        let location = min(selectedRange().location, text.length)
        var line: NSRect
        if location >= text.length, !manager.extraLineFragmentRect.isEmpty {
            line = manager.extraLineFragmentRect
        } else if text.length > 0 {
            let glyph = manager.glyphIndexForCharacter(at: min(location, text.length - 1))
            line = manager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        } else {
            return
        }
        line.origin.y += textContainerOrigin.y
        let shown = clip.bounds
        if line.minY < shown.minY {
            scrollBy(dx: 0, dy: line.minY - shown.minY)
        } else if line.maxY > shown.maxY {
            scrollBy(dx: 0, dy: min(line.maxY - shown.maxY, line.minY - shown.minY))
        }
    }

    /// The first character of the first line shown, even in part.
    var firstCharacterShown: Int {
        guard let manager = layoutManager, let container = textContainer, manager.numberOfGlyphs > 0 else { return 0 }
        var shown = visibleRect
        shown.origin.y -= textContainerOrigin.y
        shown.size.height = max(1, shown.height)
        let glyphs = manager.glyphRange(forBoundingRect: shown, in: container)
        return manager.characterIndexForGlyph(at: min(glyphs.location, manager.numberOfGlyphs - 1))
    }

    /// The line `location` is on at the top of what is shown; the first line with the space above it. The text is to
    /// be laid out as far as the line and a screen past it: laid out in parts, it places a line it hasn't reached by a
    /// guess.
    func scrollLineToTop(_ location: Int) {
        guard let manager = layoutManager, let clip = enclosingScrollView?.contentView else { return }
        let length = (string as NSString).length
        guard location > 0, length > 0 else {
            scrollToEdge(top: true)
            return
        }
        let line =
            location >= length && !manager.extraLineFragmentRect.isEmpty
            ? manager.extraLineFragmentRect
            : manager.lineFragmentRect(
                forGlyphAt: manager.glyphIndexForCharacter(at: min(location, length - 1)), effectiveRange: nil)
        guard line.minY > 0 else {
            scrollToEdge(top: true)
            return
        }
        scrollBy(dx: 0, dy: line.minY + textContainerOrigin.y - clip.bounds.origin.y)
    }

    func scroll(columns: CGFloat) {
        let width = (font.map { ("8" as NSString).size(withAttributes: [.font: $0]).width }) ?? 8
        scrollBy(dx: columns * width, dy: 0)
    }

    private func scrollToEdge(top: Bool) {
        scrollBy(dx: 0, dy: top ? -.greatestFiniteMagnitude / 4 : .greatestFiniteMagnitude / 4)
    }

    /// Moves what is shown within the text, its left edge kept beside the line numbers.
    private func scrollBy(dx: CGFloat, dy: CGFloat) {
        guard let scrollView = enclosingScrollView else { return }
        let clip = scrollView.contentView
        let inset = clip.contentInsets
        var origin = clip.bounds.origin
        let lowestX = -inset.left
        let lowestY = -inset.top
        origin.x = min(max(lowestX, origin.x + dx), max(lowestX, frame.width - clip.bounds.width + inset.right))
        origin.y = min(max(lowestY, origin.y + dy), max(lowestY, frame.height - clip.bounds.height + inset.bottom))
        clip.scroll(to: origin)
        scrollView.reflectScrolledClipView(clip)
    }
    var currentLineColor: NSColor = .clear {
        didSet { needsDisplay = true }
    }
    /// The theme's color of what is selected.
    var selectionColor: NSColor = .selectedTextBackgroundColor {
        didSet { showSelectionColor() }
    }
    /// The theme's color of a match found, which the match the find bar leaves selected is drawn in until the
    /// selection moves (`showFoundMatch`).
    var foundMatchColor: NSColor = .findHighlightColor {
        didSet { showSelectionColor() }
    }
    /// The match the find bar left selected, while it still is.
    private var foundMatch: NSRange?
    /// The selection the find bar moved to last, a match it found, until the selection is moved another way, the
    /// match is shown (`showFoundMatch`) or the text is another.
    private var selectedByFindBar: NSRange?

    /// The selection, if it is a match the find bar found, drawn in the theme's color of a match until it moves, so
    /// where the text was left shows; one made before, with nothing found since, keeps the color of a selection.
    func showFoundMatch() {
        let selection = selectedRange()
        foundMatch = selection.length > 0 && selection == selectedByFindBar ? selection : nil
        selectedByFindBar = nil
        showSelectionColor()
    }

    /// Another text: no match of the bar's is in it yet.
    override var string: String {
        didSet {
            selectedByFindBar = nil
            if foundMatch != nil {
                foundMatch = nil
                showSelectionColor()
            }
        }
    }

    /// Whether what moves the selection now is the find bar: it shows over this text, and the keyboard is in it or
    /// has just left it (Return in its field), not in the text.
    private var findBarMovesSelection: Bool {
        guard let scroll = enclosingScrollView, scroll.isFindBarVisible, let window else { return false }
        return window.firstResponder !== self
    }

    private func showSelectionColor() {
        selectedTextAttributes = [.backgroundColor: foundMatch == nil ? selectionColor : foundMatchColor]
        needsDisplay = true
    }

    override func cancelOperation(_ sender: Any?) {
        if onCancel?() == true { return }
        super.cancelOperation(sender)
    }

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became { onFocusChange() }
        return became
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned { onFocusChange() }
        return resigned
    }

    override func setSelectedRanges(
        _ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting flag: Bool
    ) {
        let before = selectedRange()
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: flag)
        if !movingByPage { pageColumn = nil }
        // Moved while the find bar shows and the keyboard isn't in the text: the bar went to a match (the text, clicked
        // or typed in, has the keyboard; the bar opening again sets the selection there was, unmoved). Moved another
        // way, the selection is no longer the bar's, even where it comes back to the same text.
        if selectedRange() != before { selectedByFindBar = findBarMovesSelection ? selectedRange() : nil }
        if let foundMatch, selectedRange() != foundMatch {
            self.foundMatch = nil
            showSelectionColor()
        }
        needsDisplay = true
    }

    /// The caret's line under the text, while editing, and the line of a selection within one line.
    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        guard isEditable, let manager = layoutManager, let container = textContainer,
            currentLineColor.alphaComponent > 0
        else { return }
        let text = string as NSString
        let selection = selectedRange()
        let location = min(selection.location, text.length)
        let line = text.lineRange(for: NSRange(location: location, length: 0))
        guard selection.length == 0 || NSMaxRange(selection) <= text.length && text.lineRange(for: selection) == line
        else { return }
        let glyphs = manager.glyphRange(forCharacterRange: line, actualCharacterRange: nil)
        var bounds = manager.boundingRect(forGlyphRange: glyphs, in: container)
        if line.length == 0 || location == text.length && text.length > 0 && text.character(at: text.length - 1) == 10 {
            bounds = manager.extraLineFragmentRect
            if bounds.isEmpty, glyphs.length == 0, text.length == 0 {
                bounds.size.height = font?.boundingRectForFont.height ?? 16
            }
        }
        bounds.origin.x = 0
        bounds.size.width = self.bounds.width
        bounds.origin.y += textContainerOrigin.y
        currentLineColor.setFill()
        bounds.intersection(rect).fill()
    }
}

/// The line numbers beside the text, from the coloring's line starts.
final class LineNumberRuler: NSRulerView {
    weak var coloring: SyntaxColoring?
    var textColor: NSColor = .secondaryLabelColor
    var backgroundColor: NSColor = .clear
    var font: NSFont = ThemeFonts.mono(11)

    init(textView: NSTextView) {
        super.init(scrollView: textView.enclosingScrollView, orientation: .verticalRuler)
        clientView = textView
        ruleThickness = 40
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    func linesChanged() {
        let count = coloring?.lineStarts.count ?? 1
        let digits = max(3, String(count).count)
        let width = ceil(("8" as NSString).size(withAttributes: [.font: font]).width * CGFloat(digits)) + 20
        if abs(ruleThickness - width) > 0.5 {
            ruleThickness = width
            scrollView?.tile()
        }
        needsDisplay = true
    }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        backgroundColor.setFill()
        bounds.fill()
        guard let textView = clientView as? NSTextView, let manager = textView.layoutManager,
            let container = textView.textContainer, let coloring
        else { return }
        let text = textView.string as NSString
        let visible = textView.visibleRect
        let glyphs = manager.glyphRange(forBoundingRect: visible, in: container)
        let characters = manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: textColor]
        let offset = convert(NSPoint.zero, from: textView).y + textView.textContainerOrigin.y
        let length = text.length
        var line = coloring.line(at: characters.location)
        while line < coloring.lineStarts.count {
            let start = coloring.lineStarts[line]
            if start > NSMaxRange(characters) && start > characters.location { break }
            let glyph: Int
            var lineRect: NSRect
            if start >= length {
                // The empty last line after a final line break.
                guard start == length, length > 0 else { break }
                lineRect = manager.extraLineFragmentRect
                guard !lineRect.isEmpty else { break }
            } else {
                glyph = manager.glyphIndexForCharacter(at: start)
                lineRect = manager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            }
            let label = "\(line + 1)" as NSString
            let size = label.size(withAttributes: attributes)
            let y = lineRect.minY + offset + (lineRect.height - size.height) / 2
            label.draw(at: NSPoint(x: ruleThickness - size.width - 10, y: y), withAttributes: attributes)
            line += 1
        }
    }
}
