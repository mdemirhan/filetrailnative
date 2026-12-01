// A size chosen from a list or typed: the preview views' size in Folder View Options and Tab View Options
import AppKit
import FTFoundation

/// A size in points, chosen from its list or typed: AppKit's combo box, as the Fonts panel's size is. What is typed is
/// read as a number of points, with or without "pt" after it, and held to the sizes there are (`valid`); the field
/// then shows the size taken. A size is taken once the list closes on it, by a click or Return, or once the field is
/// left after typing (by Return, Tab or a click elsewhere); `typed` hears each size as it is typed, for a sheet whose
/// Return saves at once. `revert` drops what is typed.
@MainActor
final class SizeComboBox: NSComboBox, NSComboBoxDelegate {
    /// A size taken.
    var chosen: (Int) -> Void = { _ in }
    /// Each size as it is typed, held to the sizes there are.
    var typed: ((Int) -> Void)?
    /// The list is open: Return, Escape and Tab are its own.
    private(set) var isListOpen = false
    /// The size shown, as last taken or shown.
    private(set) var value = 0
    private var values: [Int] = []
    private let valid: (Double) -> Int
    /// The item the list is on, while it is open.
    private var listItem: Int?
    /// Set while what is typed is dropped, so leaving the field doesn't take it.
    private var reverting = false

    init(valid: @escaping (Double) -> Int) {
        self.valid = valid
        super.init(frame: .zero)
        completes = false
        numberOfVisibleItems = 12
        delegate = self
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// How a size reads, in the list and in the field.
    static func title(_ size: Int) -> String { "\(size) pt" }

    /// The points `text` says ("176", "176 pt", "176pt"); nil when it is no number.
    static func points(_ text: String) -> Double? {
        var text = text.trimmingCharacters(in: .whitespaces).lowercased()
        if text.hasSuffix("pt") { text = String(text.dropLast(2)).trimmingCharacters(in: .whitespaces) }
        guard let number = Double(text), number.isFinite else { return nil }
        return number
    }

    /// The list's sizes and the size shown. The field keeps what is typed while it is typed in.
    func show(_ values: [Int], value: Int) {
        if values != self.values {
            self.values = values
            removeAllItems()
            addItems(withObjectValues: values.map(Self.title))
        }
        self.value = value
        guard currentEditor() == nil else { return }
        let title = Self.title(value)
        if stringValue != title { stringValue = title }
    }

    /// Whether it is being typed in.
    var isEditing: Bool { currentEditor() != nil }

    /// Drops what is typed: the field shows the size it had, and nothing is taken.
    func revert() {
        reverting = true
        abortEditing()
        reverting = false
        stringValue = Self.title(value)
    }

    /// What is typed, taken: held to the sizes there are, and shown as taken. Something that is no number puts the
    /// size back.
    func take() {
        guard let points = Self.points(stringValue) else {
            stringValue = Self.title(value)
            return
        }
        let size = valid(points)
        stringValue = Self.title(size)
        guard size != value else { return }
        value = size
        chosen(size)
    }

    override func textDidChange(_ notification: Notification) {
        super.textDidChange(notification)
        guard let typed, let points = Self.points(stringValue) else { return }
        typed(valid(points))
    }

    override func textDidEndEditing(_ notification: Notification) {
        super.textDidEndEditing(notification)
        guard !reverting, !isListOpen else { return }
        take()
    }

    func comboBoxWillPopUp(_ notification: Notification) {
        isListOpen = true
        listItem = nil
    }

    func comboBoxSelectionDidChange(_ notification: Notification) {
        guard isListOpen else { return }
        listItem = indexOfSelectedItem >= 0 ? indexOfSelectedItem : nil
    }

    func comboBoxWillDismiss(_ notification: Notification) {
        listClosed(by: NSApp.currentEvent)
    }

    /// The list closes, by `event`: on the item it is on, unless Escape closed it on nothing chosen. The size is
    /// taken once the list has closed and the field shows it.
    func listClosed(by event: NSEvent?) {
        let cancelled = event.map { $0.type == .keyDown && KeyCode.isCancel($0) } ?? false
        let item = cancelled ? nil : listItem
        listItem = nil
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            isListOpen = false
            guard let item, values.indices.contains(item) else { return }
            let size = values[item]
            stringValue = Self.title(size)
            guard size != value else { return }
            value = size
            chosen(size)
        }
    }
}
