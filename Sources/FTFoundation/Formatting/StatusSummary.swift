import Foundation

/// The size of the selected search results, which their status line says as text.
/// Nil (an absent `StatusSize?`) while it is neither known nor being calculated.
public enum StatusSize: Equatable, Sendable {
    case ready(sizeBytes: Int64)
    case calculating
    /// Waiting for another measurement to end first.
    case waiting
}

public enum StatusSummary {
    /// The selection's size once every size in it is known; while a folder in it is being
    /// calculated, that it is.
    public static func selectionSize(_ selection: SelectionSize) -> StatusSize? {
        if let total = selection.totalBytes {
            return .ready(sizeBytes: total)
        }
        if case .calculating(_, let waiting) = selection.folderSizeEntry {
            return waiting ? .waiting : .calculating
        }
        return nil
    }

    public static func sizeText(_ size: StatusSize?) -> String? {
        switch size {
        case nil: nil
        case .ready(let sizeBytes): SizeText.size(sizeBytes)
        case .calculating: "Calculating…"
        case .waiting: "Waiting…"
        }
    }

    /// The status bar's count, which replaces Finder's separate status bar: the items, or how many of them are
    /// selected. `shownCount` is how many of the items the list shows, when typing has narrowed it. `withSidecars`: how
    /// many of the items are pictures with their sidecars folded into them, said after the count while nothing is
    /// selected ("7 items · 6 with sidecars"). The size comes after it (`folderSlot`, `selectionSlot`).
    public static func content(
        itemCount: Int, shownCount: Int? = nil, selectedCount: Int, withSidecars: Int = 0
    ) -> String {
        var parts = [
            selectedCount == 0
                ? ListFilter.formatItemCount(shown: shownCount ?? itemCount, total: itemCount)
                : "\(FormatLocale.count(selectedCount)) of \(FormatLocale.count(itemCount)) selected"
        ]
        if selectedCount == 0, withSidecars > 0 { parts.append(SidecarNames.statusCount(withSidecars)) }
        return parts.joined(separator: " · ")
    }

    /// The size of the folder on screen, with nothing selected. `offersCalculate`: whether the status bar may measure
    /// it, which it doesn't for a disk's top folder (a walk of the whole disk).
    public static func folderSlot(_ entry: FolderSizeEntry, offersCalculate: Bool) -> StatusSizeSlot? {
        switch entry {
        case .ready(let sizeBytes, _, _, _): .size(sizeBytes: sizeBytes, canRefresh: offersCalculate)
        case .calculating(_, let waiting): .calculating(waiting: waiting)
        case .idle: offersCalculate ? .calculate(failure: nil) : nil
        case .error(let message): offersCalculate ? .calculate(failure: message) : nil
        }
    }

    /// The size of the selection: known once every item's is, with the folders in it measured again by its refresh;
    /// Calculate size while a folder in it isn't measured. Nothing while only a file's size is still unknown.
    public static func selectionSlot(_ selection: SelectionSize, offersCalculate: Bool) -> StatusSizeSlot? {
        if let total = selection.totalBytes {
            return .size(sizeBytes: total, canRefresh: offersCalculate && !selection.folderPaths.isEmpty)
        }
        switch selection.folderSizeEntry {
        case .calculating(_, let waiting)?: return .calculating(waiting: waiting)
        case .idle?, .error?: return offersCalculate ? .calculate(failure: nil) : nil
        case .ready?, nil: return nil
        }
    }

    /// One line of search status: the result count, and the selection with its size when known. While a search with
    /// conditions that read items runs, how many it has looked at. That folders couldn't be read isn't said, as Finder
    /// doesn't say it.
    public static func search(
        isSearching: Bool, shown: Int, totalCount: Int, selectedCount: Int, selectionSize: StatusSize? = nil,
        itemsRead: Int = 0
    ) -> String {
        let noun = totalCount == 1 ? "result" : "results"
        let total = FormatLocale.count(totalCount)
        let count = shown == totalCount ? "\(total) \(noun)" : "\(FormatLocale.count(shown)) of \(total) \(noun)"
        var parts = [isSearching ? "Searching… \(count)" : count]
        if isSearching && itemsRead > 0 {
            parts.append("\(FormatLocale.count(itemsRead)) \(itemsRead == 1 ? "item" : "items") checked")
        }
        if selectedCount > 0 {
            parts.append("\(FormatLocale.count(selectedCount)) selected")
            if let text = sizeText(selectionSize) {
                parts.append(text)
            }
        }
        return parts.joined(separator: " · ")
    }
}

/// What the status bar shows after its count, in the size's place.
public enum StatusSizeSlot: Equatable, Sendable {
    /// The size; `canRefresh` where a folder in it was measured, which its refresh button measures again.
    case size(sizeBytes: Int64, canRefresh: Bool)
    /// A folder in it isn't measured: Calculate size, with why its last measurement failed as the tooltip.
    case calculate(failure: String?)
    /// A folder in it is being measured, or `waiting` for another measurement to end first: with Stop.
    case calculating(waiting: Bool)

    /// What it says as text: the size, "Calculating…" or "Waiting…"; nil for Calculate size, which is a link.
    public var text: String? {
        switch self {
        case .size(let sizeBytes, _): SizeText.size(sizeBytes)
        case .calculate: nil
        case .calculating(let waiting): waiting ? "Waiting…" : "Calculating…"
        }
    }
}
