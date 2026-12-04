import AppKit
import FTFoundation

/// The Size value of the Info panel, always one line. A measured folder shows its size and the recalculate button, its
/// counts having a row of their own; until then the shared cell offers Calculate, or the stop ring. Measured again, the
/// same item keeps its size, and after `InfoMetrics.calculatingDelay` the stop ring takes the refresh button's place,
/// as the status bar does (the owner, 2026-12-03: the line kept still).
final class InfoPanelSizeView: NSView {
    private let cell: FolderSizeCellView
    /// Selectable as every other value of the panel is.
    private let sizeLine = SelectableTextField.label("")
    private let refresh: InfoIconButton
    private let stop: SizeStopRing
    private var isMeasured = false
    /// The item's last measurement while it is measured again, as the panel's model keeps it.
    private var measuredBefore: FolderSizeEntry?
    /// Measured again: the stop ring shows once the measurement has run a moment.
    private let measuringShown = DelayedFlag()
    private var isMeasuringAgain = false

    var onCalculate: () -> Void {
        get { cell.onCalculate }
        set { cell.onCalculate = newValue }
    }
    var onRecalculate: () -> Void = {}
    /// The size as it reads, once measured; a dash before.
    var shownText: String {
        sizeLine.isHidden || sizeLine.stringValue.isEmpty ? InfoPanelModel.pending : sizeLine.stringValue
    }
    var onCancel: () -> Void {
        get { cell.onCancel }
        set {
            cell.onCancel = newValue
            stop.onClick = newValue
        }
    }
    /// Told when the natural size changes, so the owner lays the view out again.
    var onSizeChange: (() -> Void)?

    init(identifier: String) {
        cell = FolderSizeCellView(identifier: identifier)
        refresh = InfoIconButton(
            glyph: .refresh, iconSize: FolderSizeCellView.refreshSize, cornerRadius: 0,
            identifier: identifier + ".refresh", label: "Recalculate folder size")
        stop = SizeStopRing(diameter: SizeStopRing.arrowDiameter, identifier: identifier + ".measuringAgain")
        super.init(frame: .zero)
        sizeLine.lineBreakMode = .byTruncatingTail
        sizeLine.alignment = .right
        sizeLine.font = ThemeFonts.sans(DesignTokens.typeScale.callout)
        sizeLine.setAccessibilityIdentifier(identifier + ".size")
        refresh.tooltip = "Calculate Size Again"
        refresh.normalColor = { $0.palette.textDim }
        refresh.hoverColor = { $0.accent.solid }
        refresh.onClick = { [weak self] in self?.onRecalculate() }
        cell.onSizeChange = { [weak self] in self?.onSizeChange?() }
        measuringShown.onChange = { [weak self] in self?.showControl() }
        for view in [cell, sizeLine, refresh, stop] as [NSView] { addSubview(view) }
        showMeasured(false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    /// What a size is of: an item, by its path, or the items of a selection, each path by its bytes (two spellings
    /// of one name are two items).
    enum Subject: Equatable {
        case item(DiskPath)
        case selection([DiskPath])
    }

    /// What the size shown is of; nil before any, and once the panel shows something without a size.
    private var subject: Subject?

    /// The size of `subject`; `measuredBefore`, the item's last measurement while it is measured again, which the
    /// panel's model keeps for the same item (a selection's isn't kept), stays shown with the stop ring after it once
    /// the measurement has run a moment. Of another subject, the value starts from the new one's own state, with
    /// nothing of the last one's.
    func update(_ entry: FolderSizeEntry, measuredBefore: FolderSizeEntry? = nil, of subject: Subject) {
        let isNew = subject != self.subject
        self.subject = subject
        guard entry != cell.entry || measuredBefore != self.measuredBefore || isNew else { return }
        self.measuredBefore = measuredBefore
        var measuringAgain = false
        if case .calculating(_, let waiting) = entry, case .ready? = measuredBefore {
            measuringAgain = true
            stop.isWaiting = waiting
        }
        isMeasuringAgain = measuringAgain
        measuringShown.update(active: measuringAgain, delay: InfoMetrics.calculatingDelay)
        if case .ready(let size, let disk, let files, let folders)? = FolderSizeEntry.shown(
            entry, measuredBefore: measuredBefore)
        {
            sizeLine.stringValue =
                InfoPanelModel.folderSizeLines(sizeBytes: size, diskBytes: disk, fileCount: files, folderCount: folders)
                .top
            // The exact bytes, which the line has no room for.
            sizeLine.toolTip = InfoText.sizeWithDisk(size, disk)
            showMeasured(true)
        } else {
            sizeLine.toolTip = nil
            showMeasured(false)
        }
        needsLayout = true
        applyColors()
        // Last: the cell tells the owner its size changed, and the owner then lays out what was set above.
        cell.update(entry, newItem: isNew)
    }

    /// The panel shows something without a size: the next size shown is of a new item.
    func forgetItem() {
        subject = nil
    }

    private func showMeasured(_ measured: Bool) {
        isMeasured = measured
        cell.isHidden = measured
        sizeLine.isHidden = !measured
        showControl()
    }

    /// The refresh button, or the stop ring while measured again once the moment has passed: one in the other's place.
    private func showControl() {
        let ring = isMeasured && isMeasuringAgain && measuringShown.value
        refresh.isHidden = !isMeasured || ring
        stop.isHidden = !ring
    }

    /// The width the value takes now: its height is always the row's one line.
    var naturalWidth: Double {
        guard isMeasured else { return cell.naturalSize.width }
        return textExtent(sizeLine.stringValue, sizeLine.font) + FolderSizeCellView.gap + FolderSizeCellView.stopSide
    }

    private func applyColors() {
        sizeLine.textColor = NSColor(infoTheme.palette.textPrimary)
    }

    override func layout() {
        super.layout()
        applyColors()
        cell.frame = bounds
        // The refresh button and the stop ring share one box at the end, so the size stays where it is.
        let box = FolderSizeCellView.stopSide
        let side = FolderSizeCellView.refreshSize
        refresh.frame = NSRect(
            x: bounds.width - box + (box - side) / 2, y: (bounds.height - side) / 2, width: side, height: side)
        stop.frame = NSRect(x: bounds.width - box, y: (bounds.height - box) / 2, width: box, height: box)
        let textWidth = max(0, bounds.width - box - FolderSizeCellView.gap)
        let shown = min(textWidth, textExtent(sizeLine.stringValue, sizeLine.font))
        let height = lineBox(sizeLine.font)
        sizeLine.place(NSRect(x: textWidth - shown, y: (bounds.height - height) / 2, width: shown, height: height))
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    /// Only the controls take clicks: for the first moments of a calculation the value shows nothing.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === self ? nil : hit
    }
}
