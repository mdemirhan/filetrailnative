// The card the viewer shows for a file whose content it doesn't show
import AppKit
import FTFoundation

/// A file the viewer doesn't show the content of (`ViewerContent`): centered on the stage, its own icon, large, its
/// name, its kind and size, its date modified, the line its kind has (an app's version, where a link leads, a web
/// link's address), and one button, which runs the command it names. As Quick Look draws a file it can't preview: the
/// system's fonts, the details in the secondary color, light and dark, on the background behind pictures.
final class ViewerCardView: NSView {
    /// The button was pressed.
    var onAction: () -> Void = {}
    /// The background behind pictures, which the card is drawn on.
    var background = PictureBackground.window {
        didSet { if background != oldValue { applyBackground() } }
    }

    /// A drag of files over the folder the card is of, and what a drop would do: a ring and a wash inside the card's
    /// edge, as the Icons view marks a folder taking a drop; nil for none.
    var dropState: DropTargetState? {
        didSet { if dropState != oldValue { showDrop() } }
    }
    private let dropRing = CALayer()

    private func showDrop() {
        guard let dropState else {
            dropRing.isHidden = true
            return
        }
        let look = DropHighlight.iconLook(dropState, theme: AppearanceModel.shared.theme)
        dropRing.isHidden = false
        dropRing.borderWidth = look.edgeWidth * 2
        dropRing.borderColor = NSColor(look.edge).cgColor
        dropRing.backgroundColor = NSColor(look.fill).withAlphaComponent(0.35).cgColor
        dropRing.cornerRadius = 12
        needsLayout = true
    }

    private let icon = NSImageView()
    private let nameLabel = FlushTextField(labelWithString: "")
    private let detailsLabel = FlushTextField(labelWithString: "")
    private let dateLabel = FlushTextField(labelWithString: "")
    private let extraLabel = FlushTextField(labelWithString: "")
    let button = NSButton(title: "", target: nil, action: nil)

    static let iconSide = 128.0

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        dropRing.isHidden = true
        layer?.addSublayer(dropRing)
        setAccessibilityIdentifier("textViewer.card")
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.setAccessibilityIdentifier("textViewer.card.icon")
        nameLabel.font = .systemFont(ofSize: NSFont.systemFontSize(for: .large) + 4, weight: .semibold)
        nameLabel.textColor = .labelColor
        nameLabel.setAccessibilityIdentifier("textViewer.card.name")
        for (label, id) in [
            (detailsLabel, "details"), (dateLabel, "date"), (extraLabel, "extra"),
        ] {
            label.font = .systemFont(ofSize: NSFont.systemFontSize)
            label.textColor = .secondaryLabelColor
            label.setAccessibilityIdentifier("textViewer.card.\(id)")
        }
        for label in [nameLabel, detailsLabel, dateLabel, extraLabel] {
            label.alignment = .center
            label.lineBreakMode = .byTruncatingMiddle
            label.maximumNumberOfLines = 1
            label.cell?.truncatesLastVisibleLine = true
        }
        button.bezelStyle = .push
        button.controlSize = .large
        button.target = self
        button.action = #selector(pressed)
        button.setAccessibilityIdentifier("textViewer.card.button")
        for view in [icon, nameLabel, detailsLabel, dateLabel, extraLabel, button] { addSubview(view) }
        applyBackground()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    @objc private func pressed() { onAction() }

    /// What the card says now, for the tests: its name, details, date, line and button.
    var shownText: (name: String, details: String, date: String, extra: String?, button: String) {
        (
            nameLabel.stringValue, detailsLabel.stringValue, dateLabel.stringValue,
            extraLabel.isHidden ? nil : extraLabel.stringValue, button.title
        )
    }

    /// Shows the file called `name`. `facts` are nil until they are read: the name shows first, the rest as they come.
    /// `unavailable`: why the button can't run now, which dims it and says so in its tooltip.
    func show(name: String, facts: ViewerCardFacts?, unavailable: String?) {
        nameLabel.stringValue = name
        icon.image = facts?.icon
        let details = [facts?.kind, facts?.size.map { SizeText.size($0) }].compactMap { $0 }
        detailsLabel.stringValue = details.joined(separator: " · ")
        dateLabel.stringValue = facts?.modified.map { "Modified \(DateText.shared.dateTime($0))" } ?? ""
        extraLabel.stringValue = facts?.extra ?? ""
        extraLabel.isHidden = facts?.extra == nil
        extraLabel.toolTip = facts?.extra
        button.title = facts?.buttonTitle ?? ""
        button.isHidden = facts == nil
        setAvailability(unavailable)
        needsLayout = true
    }

    /// The button can run now, or not and why.
    func setAvailability(_ unavailable: String?) {
        button.isEnabled = unavailable == nil
        button.toolTip = unavailable
    }

    private func applyBackground() {
        // Grey and black take light text, as the system's dark look has it; over grey none of it is dimmed
        // (`PictureBackground.lightTextAlpha`), the details told from the name by size and weight alone.
        appearance = background.wantsLightText ? NSAppearance(named: .darkAqua) : nil
        let full = background == .neutralGrey
        nameLabel.textColor = full ? .white : .labelColor
        for label in [detailsLabel, dateLabel, extraLabel] { label.textColor = full ? .white : .secondaryLabelColor }
        // The window's own color is resolved in the card's look, light or dark, not in whatever look is current.
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = (background.color ?? .windowBackgroundColor).cgColor
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyBackground()
    }

    override func layout() {
        super.layout()
        dropRing.frame = bounds.insetBy(dx: 8, dy: 8)
        let width = min(Double(bounds.width) - 40, 480)
        let x = (Double(bounds.width) - width) / 2
        let lineHeight = 18.0
        let nameHeight = 24.0
        let lines = [detailsLabel, dateLabel, extraLabel].filter { !$0.isHidden && !$0.stringValue.isEmpty }
        let buttonHeight = button.isHidden ? 0 : 32.0
        let iconSide = min(Self.iconSide, max(32, Double(bounds.height) - 160))
        let total =
            iconSide + 16 + nameHeight + 6 + Double(lines.count) * (lineHeight + 2) + (button.isHidden ? 0 : 18)
            + buttonHeight
        var y = max(12, ((Double(bounds.height) - total) / 2).rounded())
        icon.frame = NSRect(x: (Double(bounds.width) - iconSide) / 2, y: y, width: iconSide, height: iconSide)
        y += iconSide + 16
        nameLabel.frame = NSRect(x: x, y: y, width: width, height: nameHeight)
        y += nameHeight + 6
        for label in [detailsLabel, dateLabel, extraLabel] {
            guard lines.contains(label) else {
                label.frame = .zero
                continue
            }
            label.frame = NSRect(x: x, y: y, width: width, height: lineHeight)
            y += lineHeight + 2
        }
        y += 18
        let buttonWidth = max(96, Double(ceil(button.fittingSize.width)))
        button.frame = NSRect(
            x: ((Double(bounds.width) - buttonWidth) / 2).rounded(), y: y, width: buttonWidth, height: buttonHeight)
    }
}
