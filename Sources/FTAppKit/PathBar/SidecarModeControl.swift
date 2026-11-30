// How sidecar files show, in the status bar
import AppKit
import FTFoundation

/// The status bar's choice of how a folder's sidecar files show: a pull-down, as the Previews view's layout and
/// captions beside it are (the owner, 2026-11-30: menus, where a button pressed on a click was odd to use), with a
/// picture and what it carries stacked behind it, in the accent colour while they fold into their pictures, as the
/// toolbar's filter is while it filters.
final class SidecarModeControl: NSView {
    let button = NSPopUpButton(frame: .zero, pullsDown: true)
    /// A mode chosen.
    var onChange: (SidecarMode) -> Void = { _ in }

    var mode = SidecarMode.files {
        didSet { if mode != oldValue { show() } }
    }

    static let symbol = "photo.stack"

    override init(frame: NSRect) {
        super.init(frame: frame)
        button.controlSize = .small
        button.isBordered = false
        button.setAccessibilityIdentifier("statusBar.sidecars")
        addSubview(button)
        show()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    /// The width the button takes.
    var fittingWidth: CGFloat { ceil(button.intrinsicContentSize.width) }

    /// Whether the sidecars fold, as the button shows it.
    var isFolded: Bool { button.contentTintColor == .controlAccentColor }

    override func layout() {
        super.layout()
        let size = button.intrinsicContentSize
        button.frame = NSRect(
            x: 0, y: ((bounds.height - size.height) / 2).rounded(), width: ceil(size.width), height: size.height)
    }

    private func show() {
        let menu = PreviewLookControls.pullDownMenu(
            symbol: Self.symbol, description: "Sidecar Files", heading: "Sidecar Files")
        for choice in SidecarMode.allCases {
            let item = NSMenuItem(title: choice.title, action: #selector(chosen(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = choice.rawValue
            item.state = mode == choice ? .on : .off
            menu.addItem(item)
        }
        button.menu = menu
        button.contentTintColor = mode == .fold ? .controlAccentColor : nil
        button.toolTip = mode.tooltip
        button.setAccessibilityValue(mode == .fold ? "Folded into pictures" : "Shown as files")
        needsLayout = true
    }

    /// A mode chosen from the menu.
    func choose(_ next: SidecarMode) {
        guard next != mode else { return }
        onChange(next)
    }

    @objc private func chosen(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let next = SidecarMode(rawValue: raw) else { return }
        choose(next)
    }
}
