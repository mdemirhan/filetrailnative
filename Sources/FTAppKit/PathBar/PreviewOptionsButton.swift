// The Previews view's options in the status bar, one pull-down
import AppKit
import FTFoundation

/// The status bar's options of a preview view, left of its size slider: one small pull-down, whose menu has the view's
/// captions (what and where), its background and how it shows sidecars, each under its heading and checked, as the toolbar's view menu
/// lists them (`PreviewOptionGroup`), and dimmed where it dims them: Sidecar Files over search results alone. Each preview
/// view has its own (the owner, 2026-11-30), and the button shows those of the view on screen. One button where three
/// took room the path needs (the owner, 2026-11-30), as what each chose shows already (the captions on the pictures,
/// and the status text's "with sidecars" while they fold). The Viewer view has it too, with its own Background and
/// Sidecar Files and no captions (the owner, 2026-12-05).
final class PreviewOptionsButton: NSView {
    let button = NSPopUpButton(frame: .zero, pullsDown: true)
    /// Captions chosen.
    var onLook: (PreviewLook) -> Void = { _ in }
    /// A way of showing sidecars chosen.
    var onSidecarMode: (SidecarMode) -> Void = { _ in }

    var look = PreviewLooks.defaults.grid {
        didSet { if look != oldValue { show() } }
    }
    /// How the pane shows sidecars.
    var sidecarMode = SidecarMode.files {
        didSet { if sidecarMode != oldValue { show() } }
    }
    /// Whether it is the Viewer view's: Background and Sidecar Files, `look` holding its background.
    var isViewer = false {
        didSet { if isViewer != oldValue { show() } }
    }

    private var groups: [PreviewOptionGroup] { isViewer ? PreviewOptionGroup.viewer : PreviewOptionGroup.all }

    static let symbol = "text.below.photo"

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
        // A pull-down shows its first item as its title: the captions' symbol.
        let title = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        title.image = NSImage(
            systemSymbolName: Self.symbol, accessibilityDescription: "View Options")
        menu.addItem(title)
        for (index, group) in groups.enumerated() {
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
        button.setAccessibilityValue(isViewer ? look.background.title : look.captionsSummary)
        needsLayout = true
    }

    /// Where nothing shows, there is no place to choose.
    private func isEnabled(_ command: AppCommand) -> Bool {
        if PreviewCaptionPlace.allCases.contains(where: { $0.command == command }) { return look.caption != .none }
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
