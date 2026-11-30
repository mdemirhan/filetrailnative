// How sidecar files show, in the status bar
import AppKit
import FTFoundation

/// The status bar's choice of how a folder's sidecar files show: as files, or folded into their pictures. Two segments
/// with the system's symbols, small as the Previews view's layout segments beside it are.
final class SidecarModeControl: NSView {
    let segments = NSSegmentedControl()
    /// A mode chosen.
    var onChange: (SidecarMode) -> Void = { _ in }

    var mode = SidecarMode.files {
        didSet { if mode != oldValue { show() } }
    }

    /// The symbols of the modes: files side by side, and a picture with what it carries stacked behind it.
    static let symbols: [SidecarMode: String] = [.files: "doc.on.doc", .fold: "photo.stack"]

    override init(frame: NSRect) {
        super.init(frame: frame)
        segments.segmentCount = SidecarMode.allCases.count
        segments.controlSize = .small
        segments.trackingMode = .selectOne
        segments.segmentStyle = .automatic
        for (index, mode) in SidecarMode.allCases.enumerated() {
            let image = NSImage(systemSymbolName: Self.symbols[mode] ?? "", accessibilityDescription: mode.tooltip)
            segments.setImage(image, forSegment: index)
            segments.setImageScaling(.scaleProportionallyDown, forSegment: index)
            segments.setToolTip(mode.tooltip, forSegment: index)
        }
        segments.target = self
        segments.action = #selector(chosen(_:))
        segments.setAccessibilityIdentifier("statusBar.sidecars")
        addSubview(segments)
        show()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    /// The width the segments take.
    var fittingWidth: CGFloat { ceil(segments.intrinsicContentSize.width) }

    override func layout() {
        super.layout()
        let size = segments.intrinsicContentSize
        segments.frame = NSRect(
            x: 0, y: ((bounds.height - size.height) / 2).rounded(), width: ceil(size.width), height: size.height)
    }

    private func show() {
        segments.selectedSegment = SidecarMode.allCases.firstIndex(of: mode) ?? 0
    }

    @objc private func chosen(_ sender: NSSegmentedControl) {
        guard SidecarMode.allCases.indices.contains(sender.selectedSegment) else { return }
        let next = SidecarMode.allCases[sender.selectedSegment]
        // The control shows what the pane keeps, which follows the choice.
        show()
        onChange(next)
    }
}
