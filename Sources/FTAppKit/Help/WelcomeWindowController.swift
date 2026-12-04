import AppKit
import FTFoundation

/// The window of the first launch: what File Trail is, four things to try with the keys they have, and the way to the
/// guide on the web (`HelpSite`). 500 wide and as high as what it shows, not resizable. Open the Guide (Return) opens
/// the guide and closes it; Close or Esc closes it. It is shown once: the app opens it only while the favorites haven't
/// been set up yet, which the first window does at once.
@MainActor
public final class WelcomeWindowController: PageWindowController {
    public static let contentWidth: CGFloat = 500

    public let welcomeView: WelcomeView

    public init(shortcuts: ShortcutDisplay, openGuide: @escaping () -> Void, model: AppearanceModel = .shared) {
        welcomeView = WelcomeView(shortcuts: shortcuts, theme: model.theme)
        super.init(
            spec: PageWindowSpec(
                title: WelcomeText.windowTitle, size: welcomeView.frame.size, resizable: false, minimizable: false),
            model: model)
        welcomeView.onOpenGuide = { [weak self] in
            openGuide()
            self?.close()
        }
        welcomeView.onClose = { [weak self] in self?.close() }
        (window as? PageWindow)?.closesOnEscape = true
        window?.contentView = welcomeView
        window?.initialFirstResponder = welcomeView
        window?.setContentSize(welcomeView.frame.size)
        themeChanged(model.theme)
    }

    public required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}

/// The window's content: the icon and the greeting, a row for each thing to try, the buttons and the footer.
@MainActor
public final class WelcomeView: ThemedView {
    private let icon = NSImageView()
    private let title: ThemedText
    private let subtitle: ThemedText
    private var symbols: [NSImageView] = []
    private var itemTitles: [ThemedText] = []
    private var itemDetails: [ThemedText] = []
    public let guideButton: SystemButton
    public let closeButton: SystemButton
    private let footer: ThemedText
    var onOpenGuide: () -> Void = {}
    var onClose: () -> Void = {}

    // 28 in from each side and 20 above the bottom; the title strip is 40 tall, under the traffic lights.
    private static let sidePadding: CGFloat = 28
    private static let bottomPadding: CGFloat = 20
    private static let titleStrip: CGFloat = 40
    private static let iconSize: CGFloat = 56
    /// The symbol's column, and the gap before an item's text.
    private static let symbolSize: CGFloat = 22
    private static let symbolGap: CGFloat = 14
    private static let itemGap: CGFloat = 14

    private static let titleStyle = TextStyle(
        font: ThemeFonts.sans(DesignTokens.typeScale.title1, .semibold), color: { $0.palette.textPrimary },
        lineHeight: 1.25)
    private static let subtitleStyle = TextStyle(
        font: ThemeFonts.sans(DesignTokens.typeScale.body), color: { $0.palette.textSecondary }, lineHeight: 1.35)
    private static let itemTitleStyle = TextStyle(
        font: ThemeFonts.sans(DesignTokens.typeScale.body, .semibold), color: { $0.palette.textPrimary })
    private static let itemDetailStyle = TextStyle(
        font: ThemeFonts.sans(DesignTokens.typeScale.callout), color: { $0.palette.textSecondary }, lineHeight: 1.35)
    private static let footerStyle = TextStyle(
        font: ThemeFonts.sans(DesignTokens.typeScale.small), color: { $0.palette.textSecondary })

    init(shortcuts: ShortcutDisplay, theme: Theme) {
        title = ThemedText(WelcomeText.title, style: Self.titleStyle)
        subtitle = ThemedText(WelcomeText.subtitle, style: Self.subtitleStyle, wrapping: true)
        guideButton = SystemButton(title: WelcomeText.openGuide, theme: theme)
        closeButton = SystemButton(title: WelcomeText.close, theme: theme)
        footer = ThemedText(WelcomeText.footer, style: Self.footerStyle)
        super.init(frame: NSRect(x: 0, y: 0, width: WelcomeWindowController.contentWidth, height: 400), theme: theme)
        fill = { $0.palette.bgBase }

        icon.image = NSApp.applicationIconImage
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.setAccessibilityElement(false)
        title.setAccessibilityIdentifier("welcome.title")
        subtitle.setAccessibilityIdentifier("welcome.subtitle")
        footer.setAccessibilityIdentifier("welcome.footer")
        for subview in [icon, title, subtitle, footer] { addSubview(subview) }

        for item in WelcomeText.items {
            let symbol = NSImageView()
            symbol.image = NSImage(systemSymbolName: item.symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 17, weight: .regular))
            symbol.imageScaling = .scaleProportionallyDown
            symbol.setAccessibilityElement(false)
            let itemTitle = ThemedText(item.title, style: Self.itemTitleStyle)
            let detail = ThemedText(WelcomeText.detail(item, shortcuts), style: Self.itemDetailStyle, wrapping: true)
            itemTitle.setAccessibilityIdentifier("welcome.item.title")
            detail.setAccessibilityIdentifier("welcome.item.detail")
            symbols.append(symbol)
            itemTitles.append(itemTitle)
            itemDetails.append(detail)
            for subview in [symbol, itemTitle, detail] { addSubview(subview) }
        }

        // Return opens the guide, as the default button; Esc closes the window (`closesOnEscape`).
        guideButton.isDefault = true
        guideButton.keyEquivalent = "\r"
        guideButton.target = self
        guideButton.action = #selector(openGuide(_:))
        closeButton.target = self
        closeButton.action = #selector(close(_:))
        for button in [closeButton, guideButton] {
            button.setAccessibilityIdentifier("welcome.button")
            addSubview(button)
        }
        setAccessibilityIdentifier("welcome")
        setAccessibilityLabel(WelcomeText.windowTitle)

        setFrameSize(NSSize(width: WelcomeWindowController.contentWidth, height: fittingHeight()))
        applyTheme(theme)
    }

    public required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// The view itself takes the keyboard when the window opens, so no button shows a focus ring.
    public override var acceptsFirstResponder: Bool { true }

    public override func applyTheme(_ theme: Theme) {
        super.applyTheme(theme)
        let accent = ChromeColors.color(theme.accent.solid)
        for symbol in symbols { symbol.contentTintColor = accent }
    }

    // MARK: Layout

    private var contentWidth: CGFloat { bounds.width - 2 * Self.sidePadding }
    private var textLeft: CGFloat { Self.sidePadding + Self.symbolSize + Self.symbolGap }
    private var detailWidth: CGFloat { WelcomeWindowController.contentWidth - textLeft - Self.sidePadding }
    private var titleHeight: CGFloat { ceil(CGFloat(DesignTokens.typeScale.title1) * 1.25) }
    private var itemTitleHeight: CGFloat {
        ThemeFonts.normalLineHeight(ThemeFonts.sans(DesignTokens.typeScale.body, .semibold))
    }
    private var footerHeight: CGFloat { ThemeFonts.normalLineHeight(ThemeFonts.sans(DesignTokens.typeScale.small)) }
    private var subtitleWidth: CGFloat {
        WelcomeWindowController.contentWidth - 2 * Self.sidePadding - Self.iconSize - 16
    }

    /// The header's height: the icon, or the title and the subtitle beside it where they are taller.
    private var headerHeight: CGFloat {
        max(Self.iconSize, titleHeight + 4 + ceil(subtitle.height(forWidth: subtitleWidth)))
    }

    private func itemHeight(_ index: Int) -> CGFloat {
        itemTitleHeight + 2 + ceil(itemDetails[index].height(forWidth: detailWidth))
    }

    /// The height that holds everything with nothing left over: the window is this high.
    private func fittingHeight() -> CGFloat {
        let items =
            itemDetails.indices.reduce(CGFloat(0)) { $0 + itemHeight($1) }
            + CGFloat(max(0, itemDetails.count - 1)) * Self.itemGap
        return ceil(
            Self.titleStrip + headerHeight + 24 + items + 24 + CGFloat(SystemButton.height) + 18 + footerHeight
                + Self.bottomPadding)
    }

    public override func layout() {
        super.layout()
        let top = Self.titleStrip
        icon.frame = NSRect(x: Self.sidePadding, y: top, width: Self.iconSize, height: Self.iconSize)

        // The title and the subtitle, centered on the icon (or the icon on them, where they are taller).
        let textLeft = Self.sidePadding + Self.iconSize + 16
        let subtitleHeight = ceil(subtitle.height(forWidth: subtitleWidth))
        let blockHeight = titleHeight + 4 + subtitleHeight
        let blockTop = top + max(0, (headerHeight - blockHeight) / 2)
        icon.frame.origin.y = top + max(0, (headerHeight - Self.iconSize) / 2)
        title.frame = NSRect(x: textLeft, y: blockTop, width: subtitleWidth, height: titleHeight)
        subtitle.frame = NSRect(
            x: textLeft, y: blockTop + titleHeight + 4, width: subtitleWidth, height: subtitleHeight)

        // The things to try, a symbol beside each.
        var y = top + headerHeight + 24
        for index in itemDetails.indices {
            symbols[index].frame = NSRect(
                x: Self.sidePadding, y: y, width: Self.symbolSize, height: Self.symbolSize)
            itemTitles[index].frame = NSRect(x: self.textLeft, y: y, width: detailWidth, height: itemTitleHeight)
            let detailHeight = ceil(itemDetails[index].height(forWidth: detailWidth))
            itemDetails[index].frame = NSRect(
                x: self.textLeft, y: y + itemTitleHeight + 2, width: detailWidth, height: detailHeight)
            y += itemHeight(index) + Self.itemGap
        }
        y += 24 - Self.itemGap

        // The buttons at the right, the default one last, 8 apart.
        let buttonHeight = CGFloat(SystemButton.height)
        var x = bounds.width - Self.sidePadding
        for button in [guideButton, closeButton] {
            let width = button.preferredWidth
            x -= width
            button.frame = NSRect(x: x, y: y, width: width, height: buttonHeight)
            x -= 8
        }

        // The footer, centred at the bottom.
        let footerWidth = min(contentWidth, ceil(footer.naturalWidth))
        footer.frame = NSRect(
            x: floor((bounds.width - footerWidth) / 2), y: bounds.height - Self.bottomPadding - footerHeight,
            width: footerWidth, height: footerHeight)
    }

    // MARK: Actions

    /// The things to try as shown: each title and its line, with the keys filled in.
    public var items: [(title: String, detail: String)] {
        zip(itemTitles, itemDetails).map { ($0.stringValue, $1.stringValue) }
    }

    @objc func openGuide(_ sender: Any?) { onOpenGuide() }

    @objc func close(_ sender: Any?) { onClose() }
}
