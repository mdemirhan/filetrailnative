// How sidecar files show, in the status bar
import AppKit
import FTFoundation

/// The status bar's choice of how a folder's sidecar files show: one button, a picture with what it carries stacked
/// behind it, pressed while they fold into their pictures and not while they show as files; a click turns it. Small,
/// as the Previews view's layout button beside it is (the owner, 2026-11-30: one button where two segments took twice
/// the room for one choice).
final class SidecarModeControl: NSView {
    let segments = NSSegmentedControl()
    /// A mode chosen.
    var onChange: (SidecarMode) -> Void = { _ in }

    var mode = SidecarMode.files {
        didSet { if mode != oldValue { show() } }
    }

    static let symbol = "photo.stack"

    override init(frame: NSRect) {
        super.init(frame: frame)
        segments.segmentCount = 1
        segments.controlSize = .small
        segments.trackingMode = .selectAny
        segments.segmentStyle = .automatic
        segments.setImage(
            NSImage(systemSymbolName: Self.symbol, accessibilityDescription: "Fold Sidecar Files"), forSegment: 0)
        segments.setImageScaling(.scaleProportionallyDown, forSegment: 0)
        segments.target = self
        segments.action = #selector(chosen(_:))
        segments.setAccessibilityIdentifier("statusBar.sidecars")
        addSubview(segments)
        show()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    /// The width the button takes.
    var fittingWidth: CGFloat { ceil(segments.intrinsicContentSize.width) }

    /// Whether the button is pressed: the sidecars fold.
    var isFolded: Bool { segments.isSelected(forSegment: 0) }

    override func layout() {
        super.layout()
        let size = segments.intrinsicContentSize
        segments.frame = NSRect(
            x: 0, y: ((bounds.height - size.height) / 2).rounded(), width: ceil(size.width), height: size.height)
    }

    private func show() {
        let folded = mode == .fold
        segments.setSelected(folded, forSegment: 0)
        segments.setToolTip(
            folded
                ? "Sidecar files folded into their pictures: click to show them as files"
                : "Sidecar files shown as files: click to fold them into their pictures", forSegment: 0)
        segments.setAccessibilityValue(folded ? "Folded into pictures" : "Shown as files")
    }

    /// A click: the other mode.
    func toggle() {
        let next: SidecarMode = mode == .fold ? .files : .fold
        // The button shows what the pane keeps, which follows the choice.
        show()
        onChange(next)
    }

    @objc private func chosen(_ sender: NSSegmentedControl) { toggle() }
}
