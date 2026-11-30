// The tags of the file a viewer shows, after its name in the bar
import AppKit
import FTFileSystem
import FTFoundation

/// The file's tags after its name in the viewer's bar: the dots of its colored tags, as a row of the list draws them,
/// then every tag's name ("Red, Keep"), in the bar's secondary color; the names cut short at the end where there is no
/// room, all of them in the tooltip. Hidden for a file with none. The pointer goes through to the bar.
final class ViewerTagsView: NSView {
    private let dots = TagDotsView()
    private let label = FlushTextField(labelWithString: "")
    /// The most the tags take, so a file with many leaves its name the room.
    static let widest: CGFloat = 220

    var tags: (colors: [FinderTagColor], names: [String]) = ([], []) {
        didSet {
            guard tags != oldValue else { return }
            dots.colors = tags.colors
            label.stringValue = tags.names.joined(separator: ", ")
            toolTip = tags.names.isEmpty ? nil : "Tags: \(label.stringValue)"
            setAccessibilityValue(label.stringValue)
            needsLayout = true
        }
    }

    /// What the names say.
    var text: String { label.stringValue }

    var textColor: NSColor? {
        get { label.textColor }
        set { label.textColor = newValue }
    }

    init() {
        super.init(frame: .zero)
        label.font = ThemeFonts.sans(DesignTokens.typeScale.callout)
        label.lineBreakMode = .byTruncatingTail
        addSubview(dots)
        addSubview(label)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel("Tags")
        setAccessibilityIdentifier("textViewer.tags")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// The width the dots and every name take, at most `widest`.
    var fittingWidth: CGFloat {
        let dotsWidth = tags.colors.isEmpty ? 0 : dots.dotsWidth + TagDotsView.gap
        return min(Self.widest, ceil(dotsWidth + label.fittingSize.width))
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: fittingWidth, height: label.intrinsicContentSize.height)
    }

    override func layout() {
        super.layout()
        var x: CGFloat = 0
        if !tags.colors.isEmpty {
            dots.frame = NSRect(
                x: 0, y: ((bounds.height - TagDotsView.diameter) / 2).rounded(), width: dots.dotsWidth,
                height: TagDotsView.diameter)
            x = dots.dotsWidth + TagDotsView.gap
        }
        let height = label.intrinsicContentSize.height
        label.frame = NSRect(
            x: x, y: ((bounds.height - height) / 2).rounded(), width: max(0, bounds.width - x), height: height)
    }
}
