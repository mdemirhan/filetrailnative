// A view's own options as Folder View Options and Tab View Options list them: one row a view, opened to its lines
import AppKit
import FTFoundation

/// One view's own options in a list of every view's (Folder View Options, Tab View Options): a checkbox titled with
/// the view's name, a dot while it is changed and not saved, and at the row's end a summary of its options and a
/// chevron. Closed, the summary says what it keeps; open, the lines under it have a control for each option. A click
/// anywhere on the row but the checkbox opens or closes it, as the chevron does.
@MainActor
final class ViewOptionsRow: NSView {
    let setting: FolderViewSetting
    let checkbox: ClosureButton
    private let header: ViewOptionsHeader
    private let summary = NSTextField(labelWithString: "")
    private let chevron: NSButton
    private let titleStack: NSStackView
    private var mark: NSView?
    private let lines: NSStackView
    private(set) var isOpen = false
    /// The row opened or closed by a click: the list decides what is open.
    var onOpen: (Bool) -> Void = { _ in }

    /// `title` the view's name; `lines` its options' rows, shown while it is open; `id` names its parts for tests
    /// and the accessibility tree (`<id>.keep`, `<id>.open`, `<id>.summary`).
    init(
        _ setting: FolderViewSetting, title: String, lines: [NSView], id: String, height: Double,
        keep: @escaping (Bool) -> Void
    ) {
        self.setting = setting
        checkbox = ClosureButton(checkboxWithTitle: title) { box in keep(box.state == .on) }
        checkbox.setAccessibilityIdentifier("\(id).keep")
        chevron = NSButton(
            image: NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil) ?? NSImage(),
            target: nil, action: nil)
        titleStack = NSStackView(views: [checkbox])
        header = ViewOptionsHeader(frame: .zero)
        self.lines = NSStackView(views: lines)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        setAccessibilityElement(false)

        chevron.isBordered = false
        chevron.bezelStyle = .regularSquare
        chevron.imagePosition = .imageOnly
        chevron.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
        chevron.contentTintColor = .secondaryLabelColor
        chevron.target = self
        chevron.action = #selector(chevronClicked)
        chevron.setAccessibilityIdentifier("\(id).open")
        chevron.setAccessibilityLabel("Show \(title) options")
        chevron.translatesAutoresizingMaskIntoConstraints = false
        chevron.widthAnchor.constraint(equalToConstant: 18).isActive = true

        summary.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        summary.textColor = .secondaryLabelColor
        summary.lineBreakMode = .byTruncatingTail
        summary.alignment = .right
        summary.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        summary.setContentHuggingPriority(.defaultLow, for: .horizontal)
        summary.setAccessibilityIdentifier("\(id).summary")

        titleStack.orientation = .horizontal
        titleStack.alignment = .centerY
        titleStack.spacing = 5
        checkbox.setContentCompressionResistancePriority(.required, for: .horizontal)

        header.translatesAutoresizingMaskIntoConstraints = false
        header.passesThrough = [checkbox, chevron]
        header.clicked = { [weak self] in self?.toggle() }
        for view in [titleStack, summary, chevron] {
            view.translatesAutoresizingMaskIntoConstraints = false
            header.addSubview(view)
            view.centerYAnchor.constraint(equalTo: header.centerYAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            header.heightAnchor.constraint(equalToConstant: height),
            titleStack.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            summary.leadingAnchor.constraint(greaterThanOrEqualTo: titleStack.trailingAnchor, constant: 12),
            summary.trailingAnchor.constraint(equalTo: chevron.leadingAnchor, constant: -4),
            chevron.trailingAnchor.constraint(equalTo: header.trailingAnchor),
        ])

        self.lines.orientation = .vertical
        self.lines.alignment = .leading
        self.lines.spacing = 0
        self.lines.edgeInsets = NSEdgeInsets(top: 0, left: 0, bottom: 6, right: 0)
        self.lines.isHidden = true
        self.lines.translatesAutoresizingMaskIntoConstraints = false
        for line in lines {
            line.translatesAutoresizingMaskIntoConstraints = false
            line.widthAnchor.constraint(equalTo: self.lines.widthAnchor).isActive = true
        }

        let column = NSStackView(views: [header, self.lines])
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = 0
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        NSLayoutConstraint.activate([
            column.leadingAnchor.constraint(equalTo: leadingAnchor),
            column.trailingAnchor.constraint(equalTo: trailingAnchor),
            column.topAnchor.constraint(equalTo: topAnchor),
            column.bottomAnchor.constraint(equalTo: bottomAnchor),
            header.widthAnchor.constraint(equalTo: column.widthAnchor),
            self.lines.widthAnchor.constraint(equalTo: column.widthAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Shows whether it is kept, open or closed, its summary while closed (`summary`: what it keeps; `notKept`: what
    /// stands in for that while it isn't kept), and the dot while it is changed (`changed`, the dot's tooltip). Nothing
    /// is changed that is as it was.
    func show(kept: Bool, open: Bool, summary text: String, notKept: String, changed: String? = nil) {
        let state: NSControl.StateValue = kept ? .on : .off
        if checkbox.state != state { checkbox.state = state }
        let shown = kept ? text : notKept
        if summary.stringValue != shown { summary.stringValue = shown }
        summary.toolTip = kept && !text.isEmpty ? text : nil
        let color: NSColor = kept ? .secondaryLabelColor : .tertiaryLabelColor
        if summary.textColor != color { summary.textColor = color }
        if summary.isHidden != open { summary.isHidden = open }
        if lines.isHidden == open { lines.isHidden = !open }
        if isOpen != open {
            isOpen = open
            chevron.image = NSImage(
                systemSymbolName: open ? "chevron.down" : "chevron.right", accessibilityDescription: nil)
            chevron.setAccessibilityLabel(
                "\(open ? "Hide" : "Show") \(checkbox.title) options")
        }
        if let changed {
            if let mark {
                mark.toolTip = changed
            } else {
                let dot = ViewOptionsControls.changedMark(changed)
                titleStack.addArrangedSubview(dot)
                mark = dot
            }
        } else if let mark {
            mark.removeFromSuperview()
            self.mark = nil
        }
    }

    #if DEBUG
        /// Whether the row shows the dot of a change not saved, as a test reads it.
        var showsChangedMark: Bool { mark != nil }
        /// The summary shown while the row is closed, as a test reads it.
        var summaryForTesting: String { summary.stringValue }
    #endif

    @objc private func chevronClicked() { toggle() }

    private func toggle() { onOpen(!isOpen) }
}

/// A view-options row's header: a click on it, but on the controls that take their own, opens or closes the row. The
/// click is a gesture's, so the summary and the dot keep their tooltips.
@MainActor
private final class ViewOptionsHeader: NSView, NSGestureRecognizerDelegate {
    var passesThrough: [NSView] = []
    var clicked: () -> Void = {}

    override init(frame: NSRect) {
        super.init(frame: frame)
        let click = NSClickGestureRecognizer(target: self, action: #selector(rowClicked))
        click.delegate = self
        addGestureRecognizer(click)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    @objc private func rowClicked() { clicked() }

    /// The checkbox and the chevron take their own clicks.
    func gestureRecognizer(_ gestureRecognizer: NSGestureRecognizer, shouldAttemptToRecognizeWith event: NSEvent)
        -> Bool
    {
        let point = convert(event.locationInWindow, from: nil)
        return !passesThrough.contains { $0.frame.contains($0.superview.map { convert(point, to: $0) } ?? point) }
    }
}

/// What Folder View Options and Tab View Options make alike.
@MainActor
enum ViewOptionsControls {
    /// The views the Viewer can close to, in the menus' order: every view but the Viewer.
    static let viewsAfterViewer = ExplorerViewMode.menuOrder.filter { $0 != .viewer }

    /// A small dot by a setting's name while it is changed and not saved; its tooltip says what is saved.
    static func changedMark(_ tooltip: String) -> NSView {
        let dot = NSImageView(
            image: NSImage(systemSymbolName: "circle.fill", accessibilityDescription: "Not saved") ?? NSImage())
        dot.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 6, weight: .regular)
        dot.contentTintColor = .systemOrange
        dot.toolTip = tooltip
        return dot
    }

    /// The toolbar's symbol for each view, on `popup`'s items, which are `modes` in order.
    static func dress(_ popup: NSPopUpButton, _ modes: [ExplorerViewMode]) {
        for (index, mode) in modes.enumerated() {
            popup.item(at: index)?.image = NSImage(
                systemSymbolName: symbol(of: mode), accessibilityDescription: nil)
        }
    }

    /// The toolbar's symbol for a view.
    static func symbol(of mode: ExplorerViewMode) -> String {
        switch mode {
        case .icons: CommandIcon.icons.symbolName
        case .details: CommandIcon.details.symbolName
        case .list: CommandIcon.list.symbolName
        case .previewGrid: CommandIcon.previewGrid.symbolName
        case .previewRows: CommandIcon.previewRows.symbolName
        case .viewer: CommandIcon.viewer.symbolName
        }
    }

    /// The picture tools in one pull-down, as the Picture menu ticks them: its title names those shown (`show`), and
    /// a tool chosen is given to `toggle`, to turn on or off.
    static func pictureToolsPullDown(
        width: Double, id: String, _ toggle: @escaping (WritableKeyPath<PictureToolsShown, Bool>) -> Void
    ) -> ClosurePopUp {
        let tools = PictureToolsShown.rows
        let pullDown = ClosurePopUp(pullDownTitle: "", items: tools.map(\.title)) { index in
            guard tools.indices.contains(index) else { return }
            toggle(tools[index].tool)
        }
        pullDown.setAccessibilityIdentifier(id)
        pullDown.setAccessibilityLabel("Picture Tools")
        pullDown.translatesAutoresizingMaskIntoConstraints = false
        pullDown.widthAnchor.constraint(equalToConstant: width).isActive = true
        return pullDown
    }

    /// `pullDown`, made by `pictureToolsPullDown`, shows `shown`: its title, its tooltip and its items' ticks.
    static func show(_ shown: PictureToolsShown, in pullDown: NSPopUpButton) {
        let tools = PictureToolsShown.rows
        let on = tools.filter { shown[keyPath: $0.tool] }.map(\.title)
        let title = on.isEmpty ? "None" : on.count == tools.count ? "All" : on.joined(separator: ", ")
        if pullDown.item(at: 0)?.title != title { pullDown.item(at: 0)?.title = title }
        for (index, tool) in tools.enumerated() {
            let state: NSControl.StateValue = shown[keyPath: tool.tool] ? .on : .off
            if pullDown.item(at: index + 1)?.state != state { pullDown.item(at: index + 1)?.state = state }
        }
        pullDown.toolTip = on.isEmpty ? "No picture tools shown" : on.joined(separator: ", ")
    }

    /// The "Each View's Options" checkbox over the views' rows: on with every view's kept, off with none, mixed with
    /// some.
    static func allViewsBox(id: String, _ toggled: @escaping () -> Void) -> ClosureButton {
        let box = ClosureButton(checkboxWithTitle: "Each View\u{2019}s Options") { _ in toggled() }
        box.allowsMixedState = true
        // Titled as the sheets and popovers title their groups.
        box.attributedTitle = NSAttributedString(
            string: box.title,
            attributes: [
                .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold),
                .foregroundColor: NSColor.secondaryLabelColor,
            ])
        box.setAccessibilityIdentifier(id)
        return box
    }

    /// The "Each View's Options" checkbox's state for `kept` of the six.
    static func allViewsState(kept: Int) -> NSControl.StateValue {
        kept == 0 ? .off : kept == FolderViewSetting.eachView.count ? .on : .mixed
    }
}

/// The View row of Folder View Options and Starts In of Tab View Options: the checkbox, titled with the setting, over
/// the view's pop-up; and beside it, where the view is the Viewer, "Closes To" over the view it closes to. Two short
/// columns, so the row is no wider than the others.
@MainActor
final class ViewChoiceRow: NSView {
    /// `indent` puts the pop-ups under the checkbox's title; `gap` is between the two columns.
    init(title: NSView, view: NSView, closesTitle: NSView, closesTo: NSView, indent: Double, gap: Double) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        for part in [title, view, closesTitle, closesTo] {
            part.translatesAutoresizingMaskIntoConstraints = false
            addSubview(part)
        }
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: leadingAnchor),
            title.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            view.leadingAnchor.constraint(equalTo: leadingAnchor, constant: indent),
            view.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 5),
            view.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            closesTo.leadingAnchor.constraint(equalTo: view.trailingAnchor, constant: gap),
            closesTo.topAnchor.constraint(equalTo: view.topAnchor),
            closesTo.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            // Its title starts where the pop-up's face does, as the View's checkbox title is over its pop-up.
            closesTitle.leadingAnchor.constraint(equalTo: closesTo.leadingAnchor, constant: 3),
            closesTitle.firstBaselineAnchor.constraint(equalTo: title.firstBaselineAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}
