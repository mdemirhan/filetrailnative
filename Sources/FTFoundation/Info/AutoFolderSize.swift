import Foundation

public enum AutoFolderSize {
    /// How long a folder stays selected, or in the Info panel, before it is measured.
    public static let delayMilliseconds = 500.0

    /// The folder the Info panel measures by itself: the item Get Info put in it (`showInfoPath`, once the panel shows
    /// it as `infoItem`), else the one item selected, else, with nothing selected, the folder on screen
    /// (`shownFolder`), however it was opened. It is measured when it is the home folder, a folder in it, or a bundle
    /// anywhere.
    public static func path(
        infoPanelOpen: Bool, selectedPaths: [String],
        selected: (path: String, kind: EntryKind)?, shownFolder: (path: String, kind: EntryKind)? = nil,
        showInfoPath: String? = nil, infoItem: (path: String, kind: EntryKind)? = nil, homePath: String
    ) -> String? {
        guard infoPanelOpen else { return nil }
        let item: (path: String, kind: EntryKind)?
        if let showInfoPath {
            item = infoItem?.path == showInfoPath ? infoItem : nil
        } else if selectedPaths.isEmpty {
            item = shownFolder
        } else {
            item = selectedPaths.count == 1 && selected?.path == selectedPaths[0] ? selected : nil
        }
        guard let item, isMeasured(item, homePath: homePath) else { return nil }
        return item.path
    }

    /// The folders the Info panel measures by itself, one after another: what `path` names, or,
    /// with several items selected and nothing from Get Info in the panel, those of `selection` (the selected items
    /// shown, in the list's order) measured by the same rules, the home folder, folders in it and bundles anywhere.
    public static func paths(
        infoPanelOpen: Bool, selectedPaths: [String],
        selected: (path: String, kind: EntryKind)?, selection: [(path: String, kind: EntryKind)] = [],
        shownFolder: (path: String, kind: EntryKind)? = nil, showInfoPath: String? = nil,
        infoItem: (path: String, kind: EntryKind)? = nil, homePath: String
    ) -> [String] {
        guard infoPanelOpen else { return [] }
        if selectedPaths.count > 1, showInfoPath == nil {
            return selection.filter { isMeasured($0, homePath: homePath) }.map(\.path)
        }
        let one = path(
            infoPanelOpen: infoPanelOpen, selectedPaths: selectedPaths, selected: selected,
            shownFolder: shownFolder, showInfoPath: showInfoPath, infoItem: infoItem, homePath: homePath)
        return one.map { [$0] } ?? []
    }

    /// Whether the app measures `item` by itself: a bundle anywhere, else a folder that is the home folder or in it.
    private static func isMeasured(_ item: (path: String, kind: EntryKind), homePath: String) -> Bool {
        guard item.kind.isFolderSizeEligible else { return false }
        if item.kind == .bundle { return true }
        var home = homePath
        while home.hasSuffix("/") { home.removeLast() }
        guard !home.isEmpty else { return false }
        return item.path == home || item.path.hasPrefix(home + "/")
    }
}
