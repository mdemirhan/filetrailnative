// The Previews view's options in the status bar, one pull-down
import AppKit
import FTFoundation

/// The status bar's options of the Previews view, left of its size slider: one small pull-down with the symbol of the
/// layout shown, whose menu has the layout, the captions (what and where) and how sidecars show, each under its heading
/// and checked, as the toolbar's view menu lists them (`PreviewOptionGroup`), and dimmed where it dims them: Sidecar
/// Files over search results alone, whether or not the folder has sidecars (the owner, 2026-11-30). The owner,
/// 2026-11-30: one button where three took room the path needs, as what each chose shows already (the pictures'
/// layout and captions, and the status text's "with sidecars" while they fold).
final class PreviewOptionsButton: NSView {
    let button = NSPopUpButton(frame: .zero, pullsDown: true)
    /// A layout or captions chosen.
    var onLook: (PreviewLook) -> Void = { _ in }
    /// A way of showing sidecars chosen.
    var onSidecarMode: (SidecarMode) -> Void = { _ in }

    var look = PreviewLook.defaults {
        didSet { if look != oldValue { show() } }
    }
    /// How the pane shows sidecars.
    var sidecarMode = SidecarMode.files {
        didSet { if sidecarMode != oldValue { show() } }
    }
    /// Whether Sidecar Files can be chosen: not over search results, which show sidecars as files.
    var sidecarsOffered = true {
        didSet { if sidecarsOffered != oldValue { show() } }
    }

    static let layoutSymbols: [PreviewsLayout: String] = [.grid: "square.grid.2x2", .rows: "rectangle.grid.1x2"]

    override init(frame: NSRect) {
        super.init(frame: frame)
        button.controlSize = .small
        button.isBordered = false
        button.toolTip = "View Options"
        button.setAccessibilityIdentifier("statusBar.previewOptions")
        addSubview(button)
        show()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    /// The width the button takes.
    var fittingWidth: CGFloat { ceil(button.intrinsicContentSize.width) }

    override func layout() {
        super.layout()
        let size = button.intrinsicContentSize
        button.frame = NSRect(
            x: 0, y: ((bounds.height - size.height) / 2).rounded(), width: fittingWidth, height: size.height)
    }

    /// Whether `command` is what the pane shows now: choosing it would change nothing.
    private func isChosen(_ command: AppCommand) -> Bool {
        if let mode = SidecarMode.allCases.first(where: { $0.command == command }) { return mode == sidecarMode }
        var next = look
        PreviewLook.apply(command, to: &next)
        return next == look
    }

    private func show() {
        let menu = NSMenu()
        menu.autoenablesItems = false
        // A pull-down shows its first item as its title: the symbol of the layout shown.
        let title = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        title.image = NSImage(
            systemSymbolName: Self.layoutSymbols[look.layout] ?? "", accessibilityDescription: "View Options")
        menu.addItem(title)
        for (index, group) in PreviewOptionGroup.all.enumerated() {
            if index > 0 { menu.addItem(.separator()) }
            if let heading = group.heading { menu.addItem(.sectionHeader(title: heading)) }
            for choice in group.choices {
                let item = NSMenuItem(title: choice.title, action: #selector(chosen(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = choice.command.rawValue
                item.state = isChosen(choice.command) ? .on : .off
                item.isEnabled = isEnabled(choice.command)
                menu.addItem(item)
            }
        }
        button.menu = menu
        button.setAccessibilityValue(look.summary)
        needsLayout = true
    }

    /// Where nothing shows, there is no place to choose; search results don't fold.
    private func isEnabled(_ command: AppCommand) -> Bool {
        if PreviewCaptionPlace.allCases.contains(where: { $0.command == command }) { return look.caption != .none }
        if SidecarMode.allCases.contains(where: { $0.command == command }) { return sidecarsOffered }
        return true
    }

    /// `command`, one of the menu's: the look or the sidecars' mode it gives, if that changes anything.
    func choose(_ command: AppCommand) {
        guard isEnabled(command), !isChosen(command) else { return }
        if let mode = SidecarMode.allCases.first(where: { $0.command == command }) {
            onSidecarMode(mode)
            return
        }
        var next = look
        PreviewLook.apply(command, to: &next)
        onLook(next)
    }

    @objc private func chosen(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let command = AppCommand(rawValue: raw) else { return }
        choose(command)
    }
}
