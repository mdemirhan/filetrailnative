import Foundation

/// The size the status bar shows: the selection's, or the folder on screen's with nothing selected.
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

    public static func folderSize(_ entry: FolderSizeEntry) -> StatusSize? {
        switch entry {
        case .ready(let sizeBytes, _, _, _): .ready(sizeBytes: sizeBytes)
        case .calculating(_, let waiting): waiting ? .waiting : .calculating
        case .idle, .error: nil
        }
    }

    public static func sizeText(_ size: StatusSize?) -> String? {
        switch size {
        case nil: nil
        case .ready(let sizeBytes): SizeText.size(sizeBytes)
        case .calculating: "Calculating…"
        case .waiting: "Waiting…"
        }
    }

    /// The path bar's right-hand summary replaces Finder's separate status bar: item or selection
    /// count, and the size of the selection, or of the folder on screen with nothing selected, when
    /// it is known. `shownCount` is how many of the items the list shows, when typing has narrowed it.
    /// `withSidecars`: how many of the items are pictures with their sidecars folded into them, said after the count
    /// while nothing is selected ("7 items · 6 with sidecars").
    public static func content(
        itemCount: Int, shownCount: Int? = nil, selectedCount: Int, size: StatusSize?, withSidecars: Int = 0
    ) -> String {
        var parts = [
            selectedCount == 0
                ? ListFilter.formatItemCount(shown: shownCount ?? itemCount, total: itemCount)
                : "\(FormatLocale.count(selectedCount)) of \(FormatLocale.count(itemCount)) selected"
        ]
        if selectedCount == 0, withSidecars > 0 { parts.append(SidecarNames.statusCount(withSidecars)) }
        if let text = sizeText(size) {
            parts.append(text)
        }
        return parts.joined(separator: " · ")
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
