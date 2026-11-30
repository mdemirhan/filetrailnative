// Settings → Files → Opening Files: what a double-click and Return do, in the file views and in Previews
import AppKit
import FTFoundation

/// A small grid in a card: the views' columns at the top (Icons, List, Compact List; Previews), a row for
/// "Double-click a file" and one for "Return", each with a pop-up under each column, and a line under them.
final class SettingsOpeningGrid: ThemedView, SettingsBlock {
    /// The pop-ups by row and column.
    let doubleClick: [OpeningViews: SettingsPopup]
    let returnKey: [OpeningViews: SettingsPopup]
    private let headers: [OpeningViews: ThemedText]
    private let rowTitles: [ThemedText]
    let note: ThemedText

    static let doubleClickTitle = "Double-click a file"
    static let returnTitle = "Return"
    /// Under the grid: what neither choice changes.
    static let noteText = "Apps, folders, installers, disk images and scripts always open."

    static let doubleClickOptions: [SettingsPopup.Option] = [
        .init(value: DoubleClickAction.open.rawValue, title: "Open with its app"),
        .init(value: DoubleClickAction.viewer.rawValue, title: "Show in Viewer"),
    ]
    static let returnOptions: [SettingsPopup.Option] = [
        .init(value: ReturnKeyAction.rename.rawValue, title: "Rename"),
        .init(value: ReturnKeyAction.viewer.rawValue, title: "Show in Viewer"),
    ]

    private static let headerHeight: CGFloat = 22
    private static let columnGap: CGFloat = 12

    init(preferences: AppPreferences, theme: Theme) {
        var doubleClick: [OpeningViews: SettingsPopup] = [:]
        var returnKey: [OpeningViews: SettingsPopup] = [:]
        var headers: [OpeningViews: ThemedText] = [:]
        for views in OpeningViews.allCases {
            doubleClick[views] = SettingsPopup(
                label: "\(Self.doubleClickTitle), \(views.title)", options: Self.doubleClickOptions,
                value: preferences.doubleClickAction(in: views).rawValue, theme: theme)
            returnKey[views] = SettingsPopup(
                label: "\(Self.returnTitle), \(views.title)", options: Self.returnOptions,
                value: preferences.returnKeyAction(in: views).rawValue, theme: theme)
            var style = SettingsStyle.description
            style.alignment = .center
            headers[views] = ThemedText(views.title, style: style)
        }
        self.doubleClick = doubleClick
        self.returnKey = returnKey
        self.headers = headers
        rowTitles = [Self.doubleClickTitle, Self.returnTitle].map {
            ThemedText($0, style: SettingsStyle.body, wrapping: true)
        }
        note = ThemedText(Self.noteText, style: SettingsStyle.description, wrapping: true)
        super.init(theme: theme)
        setAccessibilityIdentifier("settings.openingGrid")
        note.setAccessibilityIdentifier("settings.row.description")
        for title in rowTitles { title.setAccessibilityIdentifier("settings.row.title") }
        for view in Array(headers.values) + rowTitles + [note] { addSubview(view) }
        for popup in Array(doubleClick.values) + Array(returnKey.values) { addSubview(popup) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    /// Shows `preferences`' choices.
    func update(_ preferences: AppPreferences) {
        for views in OpeningViews.allCases {
            doubleClick[views]?.update(
                options: Self.doubleClickOptions, value: preferences.doubleClickAction(in: views).rawValue)
            returnKey[views]?.update(
                options: Self.returnOptions, value: preferences.returnKeyAction(in: views).rawValue)
        }
    }

    func arrange(width: CGFloat) -> CGFloat {
        let popups = Array(doubleClick.values) + Array(returnKey.values)
        let column = max(
            popups.map(\.preferredSize.width).max() ?? 0, headers.values.map(\.naturalWidth).max() ?? 0)
        let columns = OpeningViews.allCases
        func columnX(_ index: Int) -> CGFloat {
            width - CGFloat(columns.count - index) * column - CGFloat(columns.count - 1 - index) * Self.columnGap
        }
        let titleWidth = max(0, columnX(0) - SettingsMetrics.rowGap)
        var y = SettingsMetrics.rowPadding
        for (index, views) in columns.enumerated() {
            headers[views]?.frame = NSRect(x: columnX(index), y: y, width: column, height: Self.headerHeight)
        }
        y += Self.headerHeight
        for (row, popupsInRow) in [doubleClick, returnKey].enumerated() {
            let height = SettingsMetrics.rowMinHeight
            let titleHeight = ceil(rowTitles[row].height(forWidth: titleWidth))
            rowTitles[row].frame = NSRect(
                x: 0, y: y + ((height - titleHeight) / 2).rounded(), width: titleWidth, height: titleHeight)
            for (index, views) in columns.enumerated() {
                guard let popup = popupsInRow[views] else { continue }
                let size = popup.preferredSize
                popup.frame = NSRect(
                    x: columnX(index), y: y + ((height - size.height) / 2).rounded(), width: column,
                    height: size.height)
            }
            y += height
        }
        let noteHeight = ceil(note.height(forWidth: width))
        note.frame = NSRect(x: 0, y: y, width: width, height: noteHeight)
        return y + noteHeight + SettingsMetrics.rowPadding + 2
    }
}
