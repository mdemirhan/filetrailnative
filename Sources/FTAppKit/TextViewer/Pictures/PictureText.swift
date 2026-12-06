// Live Text: the text in the picture shown, found on the Mac by VisionKit, to select and copy, and its dates,
// addresses, numbers and links to click
import AppKit
import FTFoundation
import ImageIO
@preconcurrency import VisionKit

/// Finds the text in a picture with VisionKit's analyzer, one for the app as Apple advises: text and the dates,
/// addresses, numbers and links in it, never Visual Look Up, whose results come from Apple's servers (File Trail makes
/// no network connections).
@MainActor
enum PictureTextReader {
    /// Whether this Mac reads text in pictures: where it doesn't, Live Text isn't offered.
    static let isSupported = ImageAnalyzer.isSupported

    private static let analyzer = ImageAnalyzer()

    /// The longest side the analyzer takes: a picture larger is analyzed from a copy this size.
    nonisolated static let largestSide = 8192

    /// The text in `image`, upright, as it shows turned `quarters` quarter turns right: the overlay then places it on
    /// the picture turned so. Nil where the analyzer fails.
    static func analyze(_ image: CGImage, quarters: Int) async -> ImageAnalysis? {
        // Drawn at the screen's size, a picture is analyzed as it is; only one larger than VisionKit takes is made
        // smaller first, off the main thread.
        let fitted =
            max(image.width, image.height) > largestSide ? await PictureWork.run { fittedForAnalysis(image) } : image
        guard !Task.isCancelled else { return nil }
        let configuration = ImageAnalyzer.Configuration([.text])
        return try? await analyzer.analyze(fitted, orientation: orientation(quarters), configuration: configuration)
    }

    /// How the picture drawn upright is turned to show `quarters` quarter turns right, clockwise on screen.
    nonisolated static func orientation(_ quarters: Int) -> CGImagePropertyOrientation {
        switch ((quarters % 4) + 4) % 4 {
        case 1: .right
        case 2: .down
        case 3: .left
        default: .up
        }
    }

    /// `image`, or a copy of it no larger on its longest side than the analyzer takes.
    nonisolated static func fittedForAnalysis(_ image: CGImage) -> CGImage {
        let longest = max(image.width, image.height)
        guard longest > largestSide else { return image }
        let scale = CGFloat(largestSide) / CGFloat(longest)
        let width = max(1, Int((CGFloat(image.width) * scale).rounded(.down)))
        let height = max(1, Int((CGFloat(image.height) * scale).rounded(.down)))
        guard
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return image }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage() ?? image
    }
}

/// The text found in a picture over it: VisionKit's overlay, the one Preview and Photos use, with each line outlined
/// and the dates, addresses, numbers and links underlined, following the picture's zoom, place and turn. A press over
/// text selects it, and one over a date, an address, a number or a link gives its actions; a press anywhere else goes
/// to the picture, to zoom it or move it as without Live Text. No corner buttons float over the picture.
///
/// The overlay is made the first time text shows, so a panel whose picture never shows any (Live Text off, Compare's
/// and several shown's) holds none of VisionKit's views.
final class PictureTextView: NSView {
    private var overlay: ImageAnalysisOverlayView?
    private let relay = Relay()
    /// The picture this shows the text of, whose place it follows.
    weak var picture: ViewerImageView?

    override init(frame: NSRect) {
        super.init(frame: frame)
        relay.view = self
        isHidden = true
        // The overlay reaches past this view where the picture is off its middle: what it draws there isn't seen.
        clipsToBounds = true
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    isolated deinit {
        if overlay?.analysis != nil { Self.showing -= 1 }
    }

    // Flipped, as the panel it is in and the picture's shares are.
    override var isFlipped: Bool { true }

    /// The overlay, made the first time it is needed.
    private func madeOverlay() -> ImageAnalysisOverlayView {
        if let overlay { return overlay }
        let made = ImageAnalysisOverlayView(relay)
        made.preferredInteractionTypes = [.textSelection, .dataDetectors]
        made.frame = overlayFrame
        addSubview(made)
        overlay = made
        return made
    }

    // Sized again (the window or the pane resized): the overlay is placed again, as it no longer resizes with this view.
    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        placeOverlay()
    }

    /// Where the overlay goes in this view: the smallest box about the middle of the picture as drawn that covers this
    /// view, all of this view without a picture drawn. VisionKit draws a selection as though the picture were in the
    /// middle of the overlay, wherever its contents rect puts it, so off the middle (the picture moved while zoomed,
    /// or zoomed at a point) the selection was drawn off the text selected, by more the further off: about its middle,
    /// its contents rect is always in the middle and the selection is drawn on the text.
    var overlayFrame: NSRect {
        guard let picture else { return bounds }
        let drawn = convert(picture.pictureRect, from: picture)
        guard drawn.width > 0, drawn.height > 0 else { return bounds }
        let half = NSSize(
            width: max(drawn.midX - bounds.minX, bounds.maxX - drawn.midX, 0),
            height: max(drawn.midY - bounds.minY, bounds.maxY - drawn.midY, 0))
        return NSRect(
            x: drawn.midX - half.width, y: drawn.midY - half.height, width: 2 * half.width, height: 2 * half.height)
    }

    /// The overlay put where `overlayFrame` says, and told to place the text again. Moved or sized, it is laid out at
    /// once: VisionKit's views in it follow its size by constraints, and until laid out they would take a press at the
    /// size before, as the window lays out only before it next draws.
    private func placeOverlay() {
        guard let overlay else { return }
        let frame = overlayFrame
        if overlay.frame != frame {
            overlay.frame = frame
            overlay.layoutSubtreeIfNeeded()
        }
        overlay.setContentsRectNeedsUpdate()
    }

    /// How many text views show text now, across the app: none, and a window's events need no look for it.
    @MainActor private static var showing = 0

    /// The analysis shown, nil for none: its lines outlined, its items underlined. Another one clears the selection.
    var analysis: ImageAnalysis? {
        get { overlay?.analysis }
        set {
            guard newValue !== overlay?.analysis else { return }
            if (overlay?.analysis == nil) != (newValue == nil) { Self.showing += newValue == nil ? -1 : 1 }
            // The keyboard, in the text a press selected, goes back to the picture before that text goes: hidden or
            // replaced with the keyboard in it, the keyboard would leave the viewer.
            giveBackKeyboard()
            let overlay = newValue == nil ? overlay : madeOverlay()
            // Shown before the overlay is given the analysis: given it hidden, it makes its bar of quick actions as it
            // shows and tells its delegate nothing, so the bar stayed.
            if newValue != nil { isHidden = false }
            overlay?.analysis = newValue
            overlay?.selectableItemsHighlighted = newValue != nil
            placeOverlay()
            if newValue == nil {
                isHidden = true
            } else {
                // And once this turn is over, should the overlay make the bar later than it says.
                DispatchQueue.main.async { [weak self] in self?.hideFloatingControls() }
            }
        }
    }

    /// The keyboard, where it is in the overlay, back to the picture.
    private func giveBackKeyboard() {
        guard let window, let picture, let responder = window.firstResponder as? NSView,
            responder.isDescendant(of: self)
        else { return }
        window.makeFirstResponder(picture.keyboardView)
    }

    /// The overlay's quick actions (the links, numbers, addresses and dates found, as buttons along its foot) and its
    /// Live Text button, hidden: nothing floats over a picture as a bar of buttons. The overlay builds them for each
    /// analysis it is given and shows them as it does, telling its delegate: hidden then, in that call, so they never
    /// draw. Hidden before they are built, they show anyway.
    fileprivate func hideFloatingControls() {
        overlay?.setSupplementaryInterfaceHidden(true, animated: false)
    }

    /// The picture moved, zoomed, turned or was laid out: the text found follows it.
    func pictureMoved() {
        guard analysis != nil else { return }
        placeOverlay()
    }

    /// Whether text in the picture is selected.
    var hasSelection: Bool { analysis != nil && overlay?.hasActiveTextSelection == true }

    /// The text selected, as plain text; empty with none.
    var selectedText: String { hasSelection ? overlay?.selectedText ?? "" : "" }

    /// Every line found, in reading order.
    var text: String { analysis?.transcript ?? "" }

    /// The selection is cleared; true if there was one.
    @discardableResult
    func clearSelection() -> Bool {
        guard hasSelection else { return false }
        overlay?.resetSelection()
        return true
    }

    /// Where Copy puts the text selected, with the keyboard in the text: the picture's own.
    @objc func copy(_ sender: Any?) {
        guard hasSelection, let picture else { return NSSound.beep() }
        picture.pasteboard.clearContents()
        picture.pasteboard.setString(selectedText, forType: .string)
    }

    /// Select All: every line found is selected, as a drag over all of them would; false with no text shown.
    @discardableResult
    func selectAllText() -> Bool {
        guard let overlay, analysis != nil else { return false }
        let text = overlay.text
        guard !text.isEmpty else { return false }
        overlay.selectedRanges = [text.startIndex..<text.endIndex]
        return hasSelection
    }

    /// Selects the whole of each line in `lines` of the text found, by their numbers from 0: a test seam, as a drag
    /// would.
    func selectLines(_ lines: [Int]) {
        guard let overlay, analysis != nil else { return }
        let text = overlay.text
        var ranges: [Range<String.Index>] = []
        var start = text.startIndex
        var number = 0
        while start < text.endIndex {
            let end = text[start...].firstIndex(of: "\n") ?? text.endIndex
            if lines.contains(number) { ranges.append(start..<end) }
            number += 1
            start = end < text.endIndex ? text.index(after: end) : text.endIndex
        }
        overlay.selectedRanges = ranges
    }

    /// Where the picture is drawn, as shares of the overlay from its top left, past its edges where the picture is
    /// zoomed past them: the overlay places the text found there. In the middle of the overlay, as `overlayFrame` puts
    /// it.
    var contentsRect: CGRect {
        let frame = overlay?.frame ?? overlayFrame
        guard let picture, frame.width > 0, frame.height > 0 else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        let drawn = convert(picture.pictureRect, from: picture)
        guard drawn.width > 0, drawn.height > 0 else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        // The overlay's shares run down from its top, as this view's points do.
        return CGRect(
            x: (drawn.minX - frame.minX) / frame.width, y: (drawn.minY - frame.minY) / frame.height,
            width: drawn.width / frame.width, height: drawn.height / frame.height)
    }

    /// Whether a press at `point`, in this view, is the overlay's: over text, a date, an address, a number or a link.
    func takesPress(at point: NSPoint) -> Bool {
        guard let overlay, analysis != nil, !isHiddenOrHasHiddenAncestor, bounds.contains(point) else { return false }
        // VisionKit takes the point from the overlay's top left, as UIKit measures, though the overlay itself runs up
        // from its foot as AppKit's views do: given in the overlay's own points, a press on a line asked of the line
        // mirrored about the middle.
        let local = overlay.convert(point, from: self)
        let fromTop = CGPoint(x: local.x, y: overlay.isFlipped ? local.y : overlay.bounds.height - local.y)
        return overlay.hasInteractiveItem(at: fromTop) || overlay.hasText(at: fromTop)
    }

    /// Only the text and the items found take the pointer: a press anywhere else goes to the picture under it.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, takesPress(at: convert(point, from: superview)) else { return nil }
        return super.hitTest(point)
    }

    // A scroll or a pinch over text is the picture's: the overlay, beside the picture's scroll view rather than in
    // it, would otherwise pass them up past it, and the picture wouldn't move or zoom under the pointer.
    override func scrollWheel(with event: NSEvent) {
        guard let picture else { return super.scrollWheel(with: event) }
        picture.scrollWheel(with: event)
    }

    override func magnify(with event: NSEvent) {
        guard let picture else { return super.magnify(with: event) }
        picture.magnify(with: event)
    }

    override func smartMagnify(with event: NSEvent) {
        guard let picture else { return super.smartMagnify(with: event) }
        picture.smartMagnify(with: event)
    }

    /// Whether `event`, a force click's pressure or a Look Up gesture (a force click, three fingers tapped), is over
    /// text Live Text found in `window`: kept from the overlay, whose Look Up may ask Apple's servers.
    static func takesLookUp(_ event: NSEvent, in window: NSWindow) -> Bool {
        guard showing > 0, event.type == .pressure || event.type == .quickLook,
            let hit = window.contentView?.superview?.hitTest(event.locationInWindow)
        else { return false }
        var view: NSView? = hit
        while let each = view {
            if each is PictureTextView { return true }
            view = each.superview
        }
        return false
    }

    // MARK: The overlay's delegate

    /// The overlay's delegate, kept apart from the view so its calls name what they answer.
    @MainActor
    private final class Relay: NSObject, ImageAnalysisOverlayViewDelegate {
        weak var view: PictureTextView?

        func contentsRect(for overlayView: ImageAnalysisOverlayView) -> CGRect {
            view?.contentsRect ?? CGRect(x: 0, y: 0, width: 1, height: 1)
        }

        // The keys stay the viewer's: the arrows step and glide, T and Esc are its own; ⌘C reaches the picture.
        func overlayView(_ overlayView: ImageAnalysisOverlayView, shouldHandleKeyDownEvent event: NSEvent) -> Bool {
            false
        }

        // Shown by the overlay on its own, for each analysis it is given: hidden at once.
        func overlayView(_ overlayView: ImageAnalysisOverlayView, liveTextButtonDidChangeToVisible visible: Bool) {
            if visible { view?.hideFloatingControls() }
        }

        /// The overlay's menu without what may reach the network (`PictureTextMenu`).
        func overlayView(
            _ overlayView: ImageAnalysisOverlayView, updatedMenuFor menu: NSMenu, for event: NSEvent,
            at point: CGPoint
        ) -> NSMenu {
            PictureTextMenu.withoutNetwork(menu)
        }

        func overlayView(_ overlayView: ImageAnalysisOverlayView, needsUpdate menu: NSMenu) {
            _ = PictureTextMenu.withoutNetwork(menu)
        }

        // A click on a date, an address, a number or a link may open its menu another way than a right-click: kept
        // to what is done on the Mac as it opens too.
        func overlayView(_ overlayView: ImageAnalysisOverlayView, willOpen menu: NSMenu) {
            _ = PictureTextMenu.withoutNetwork(menu)
            #if DEBUG
                PictureTextMenu.opened(menu)
            #endif
        }
    }
}

/// The overlay's menus, kept to what is done on the Mac.
enum PictureTextMenu {
    /// The words in an item's action or identifier that mark one that may reach the network from the app: Look Up and
    /// Translate (both `_rvMenuItemAction` on macOS 26, in any language; `showDefinitionFor:` besides), and Quick Look
    /// Link (`_openPreview`), which loads the page in the app. Open Link and Search With Google stay: the browser
    /// opens them, as a link opened from a file is.
    private static let asksServers = ["rvmenuitem", "lookup", "showdefinition", "translat", "openpreview"]
    /// How the English titles of Look Up and Translate begin, should their actions change: matched at a title's start
    /// only, as the rest quotes the text selected.
    private static let titlesAskingServers = ["look up", "translate", "quick look"]

    /// `menu` with its items, and its submenus' items, that may reach the network taken out, and the separators left
    /// at its ends or doubled tidied.
    @MainActor
    static func withoutNetwork(_ menu: NSMenu) -> NSMenu {
        takeOut(from: menu)
        return menu
    }

    @MainActor
    private static func takeOut(from menu: NSMenu) {
        for item in menu.items {
            if asksServers(item) {
                #if DEBUG
                    // The last few, as a hand check clears them before each menu it opens.
                    if removedLast.count >= 20 { removedLast.removeFirst() }
                    removedLast.append(
                        "\(item.title) {\(item.action.map(NSStringFromSelector) ?? "-") \(item.identifier?.rawValue ?? "-")}"
                    )
                #endif
                menu.removeItem(item)
            } else if let submenu = item.submenu {
                takeOut(from: submenu)
            }
        }
        tidySeparators(menu)
    }

    #if DEBUG
        /// The items taken out of the last menu, for a hand check's report.
        @MainActor static var removedLast: [String] = []
        /// The items of the last menu opened, and whether a hand check closes it as it opens, as its tracking loop
        /// would hold the run.
        @MainActor static var openedLast: [String] = []
        @MainActor static var closesOnOpen = false

        @MainActor static func opened(_ menu: NSMenu) {
            openedLast = menu.items.map { $0.isSeparatorItem ? "—" : $0.title }
            guard closesOnOpen else { return }
            DispatchQueue.main.async { menu.cancelTrackingWithoutAnimation() }
        }
    #endif

    /// Whether `item` may reach the network, by its action, its identifier or how its title begins.
    @MainActor
    static func asksServers(_ item: NSMenuItem) -> Bool {
        let names = [item.action.map(NSStringFromSelector), item.identifier?.rawValue].compactMap { $0?.lowercased() }
        if names.contains(where: { name in asksServers.contains { name.contains($0) } }) { return true }
        let title = item.title.lowercased()
        return titlesAskingServers.contains { title.hasPrefix($0) }
    }

    @MainActor
    private static func tidySeparators(_ menu: NSMenu) {
        var previousIsSeparator = true
        for item in menu.items {
            if item.isSeparatorItem, previousIsSeparator {
                menu.removeItem(item)
            } else {
                previousIsSeparator = item.isSeparatorItem
            }
        }
        if let last = menu.items.last, last.isSeparatorItem { menu.removeItem(last) }
    }
}
