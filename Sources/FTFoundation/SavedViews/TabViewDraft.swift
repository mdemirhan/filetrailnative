import Foundation

/// Tab View Options as it is being filled in: what each row shows and whether it is kept. Every value starts at what
/// the tab shows now; a saved tab view being edited shows what it keeps over that. `keeps` is what Save saves.
public struct TabViewDraft: Equatable, Sendable {
    /// The Divider row's choices.
    public enum Divider: Equatable, Sendable {
        case even
        /// The share the tab has now.
        case shareNow
        /// The left pane's width now.
        case widthNow
        /// What the tab view being edited keeps.
        case saved
        /// A share typed in.
        case custom
    }

    /// One pane's rows: its folder; the view it starts in, with the view the Viewer closes to where it starts in the
    /// Viewer; the settings of every view; each view's own options, the Viewer's among them; and its search results'
    /// view.
    public struct Pane: Equatable, Sendable {
        public var keepsFolder: Bool
        public var folder: String?
        /// Every setting set: the value each row shows. Its view is the one Starts In shows, the Viewer where the pane
        /// opens it, with the view it closes to; its sizes are every view's; its Viewer's are its look, Read or Edit
        /// and picture tools.
        public var values: FolderViewKeeps
        /// The Viewer's Follow as its row shows it, kept with the rest of the Viewer's.
        public var follows: Bool
        /// The settings kept: each view's own options one each, the Viewer's all together.
        public var kept: Set<FolderViewSetting>
        /// How the pane shows search results, as it does now or as the tab view being edited keeps it; kept whole
        /// where checked.
        public var keepsSearchResults: Bool
        public var searchResults: SearchResultsKeeps
        /// The pane's filter bar, as it is now or as the tab view being edited keeps it; kept whole where checked.
        public var keepsFilters: Bool
        public var filters: PaneFilters

        public init(state: PaneState, keeps: PaneKeeps?) {
            keepsFolder = keeps?.folder != nil
            folder = keeps?.folder ?? state.folder
            let view = keeps?.view ?? FolderViewKeeps()
            var values = state.settings
            for setting in view.kept { values.take(setting, from: view) }
            // Every view's size, as the pane has them, with those kept over them.
            values.sizes = (keeps?.sizes ?? ViewSizesKeeps()).applied(
                to: values.sizes.applied(to: ViewSizesKeeps(FolderViewSizes.defaults)))
            var kept = Set(view.kept)
            kept.formUnion((keeps?.sizes?.kept ?? []).map(FolderViewSetting.init))
            // Opening the Viewer is starting in it, over the view it closes to: the view kept, or the one the pane has.
            if keeps?.opensViewer == true {
                let under = values.view == .viewer ? values.viewerClosesTo : values.view
                values.setView(.viewer, closingTo: under)
                kept.insert(.view)
            }
            // The Viewer's on one row: its look, and the pane's own Read or Edit, picture tools, RAW files and Follow.
            var viewer = values.viewer ?? ViewerKeeps()
            viewer.editing = keeps?.viewerEditing ?? state.viewerDefaults.editing
            viewer.pictureTools = keeps?.pictureTools ?? state.pictureTools
            viewer.rawFiles = keeps?.rawFiles ?? state.rawFiles
            values.viewer = viewer
            follows = keeps?.viewerFollows ?? state.viewerDefaults.follows
            if keeps?.viewerFollows != nil || keeps?.viewerEditing != nil || keeps?.pictureTools != nil
                || keeps?.rawFiles != nil
            {
                kept.insert(.viewer)
            }
            self.values = values
            self.kept = kept
            keepsSearchResults = keeps?.searchResults != nil
            searchResults = keeps?.searchResults ?? state.searchResults
            keepsFilters = keeps?.filters != nil
            filters = keeps?.filters ?? state.filters
        }

        /// What it keeps: the folder where checked, each setting checked with its value, each view's size where
        /// checked, the Viewer's all together where checked. Starting in the Viewer opens it over the view it closes
        /// to.
        public var keeps: PaneKeeps {
            var view = FolderViewKeeps()
            var sizes = ViewSizesKeeps()
            for setting in kept {
                if let size = setting.size {
                    sizes.take(size, from: values.sizes)
                } else if setting != .viewer {
                    view.take(setting, from: values)
                }
            }
            let opensViewer = kept.contains(.view) && values.view == .viewer
            if opensViewer { view.setView(values.viewerClosesTo ?? FolderViewKeeps.viewerClosesToFirst) }
            let keepsViewer = kept.contains(.viewer)
            // Its look in the view; Read or Edit, the picture tools, RAW files and Follow are rows of the pane.
            view.viewer = keepsViewer ? values.viewer?.look : nil
            return PaneKeeps(
                folder: keepsFolder ? folder : nil, view: view, sizes: sizes.isEmpty ? nil : sizes,
                opensViewer: opensViewer, viewerFollows: keepsViewer ? follows : nil,
                viewerEditing: keepsViewer ? values.viewer?.editing : nil,
                searchResults: keepsSearchResults ? searchResults : nil, filters: keepsFilters ? filters : nil,
                pictureTools: keepsViewer ? values.viewer?.pictureTools : nil,
                rawFiles: keepsViewer ? values.viewer?.rawFiles : nil)
        }

        /// Keep `setting` or not.
        public mutating func keep(_ setting: FolderViewSetting, _ on: Bool) {
            if on { kept.insert(setting) } else { kept.remove(setting) }
        }

        /// A value chosen in a row: it is kept from then on, as choosing in Folder View Options keeps it.
        public mutating func set(_ setting: FolderViewSetting, _ change: (inout FolderViewKeeps) -> Void) {
            change(&values)
            kept.insert(setting)
        }

        /// The Icons view's or the Compact List's size chosen: kept from then on.
        public mutating func set(_ size: ViewSizeKind, _ value: Int) {
            switch size {
            case .icons: values.sizes.iconSize = value
            case .compactList: values.sizes.compactListWidth = value
            case .previewGrid, .previewRows:
                if let layout = size.previewsLayout { return set(previewSize: value, of: layout) }
            }
            kept.insert(FolderViewSetting(size))
        }

        /// A preview view's captions and background chosen: kept from then on, with its size.
        public mutating func set(previewLook look: PreviewLook, of layout: PreviewsLayout) {
            changePreview(layout) { $0.look = look }
        }

        /// A preview view's size: kept from then on.
        public mutating func set(previewSize value: Int, of layout: PreviewsLayout) {
            changePreview(layout) { $0.size = value }
        }

        /// How a preview view shows sidecars: kept from then on, with its size.
        public mutating func set(sidecars mode: SidecarMode, of layout: PreviewsLayout) {
            changePreview(layout) { $0.sidecars = mode }
        }

        /// The Viewer's Follow chosen: kept from then on, with the rest of the Viewer's.
        public mutating func set(follows: Bool) {
            self.follows = follows
            kept.insert(.viewer)
        }

        private mutating func changePreview(_ layout: PreviewsLayout, _ change: (inout PreviewViewKeeps) -> Void) {
            let size = ViewSizeKind.previews(layout)
            var preview =
                values.sizes[layout]
                ?? PreviewViewKeeps(size: size.defaultValue, look: PreviewLooks.defaults[layout])
            change(&preview)
            values.sizes[layout] = preview
            kept.insert(FolderViewSetting(size))
        }
    }

    /// The pane groups the sheet shows: left and right with two panes kept, the one pane with one, the active pane
    /// with panes not kept.
    public enum PaneGroup: Equatable, Sendable {
        case left, right, onePane, activePane

        public var title: String {
            switch self {
            case .left: "Left Pane"
            case .right: "Right Pane"
            case .onePane: "The Pane"
            case .activePane: "The Active Pane"
            }
        }
    }

    public var name: String
    /// The tab view being edited; nil for a new one.
    public var editingID: String?

    public var keepsPanes: Bool
    public var panes: Int
    /// With one pane kept: the second pane the tab keeps closed is forgotten.
    public var forgetsSecondPane: Bool
    public var keepsDivider: Bool
    public var divider: Divider
    /// The left pane's share typed in, within what a drag of the divider allows.
    public var customShare: Double {
        didSet { customShare = PaneSplit.clamp(customShare) }
    }
    public var keepsHidden: Bool
    public var hidden: Bool
    public var left: Pane
    public var right: Pane
    /// The pane with one pane kept, or the active one with panes not kept.
    public var active: Pane

    /// What the tab has now, for the "as now" choices.
    public let shareNow: Double
    public let widthNow: Double
    /// The divider the tab view being edited keeps.
    public let savedDivider: TabViewKeeps.Divider?
    /// The folders each pane shows now, with which pane: offered first in each Folder row.
    public let foldersNow: [(path: String, pane: String)]

    public static func == (lhs: TabViewDraft, rhs: TabViewDraft) -> Bool {
        lhs.name == rhs.name && lhs.editingID == rhs.editingID && lhs.keepsPanes == rhs.keepsPanes
            && lhs.panes == rhs.panes && lhs.forgetsSecondPane == rhs.forgetsSecondPane
            && lhs.keepsDivider == rhs.keepsDivider && lhs.divider == rhs.divider
            && lhs.customShare == rhs.customShare && lhs.keepsHidden == rhs.keepsHidden && lhs.hidden == rhs.hidden
            && lhs.left == rhs.left && lhs.right == rhs.right && lhs.active == rhs.active
            && lhs.shareNow == rhs.shareNow && lhs.widthNow == rhs.widthNow && lhs.savedDivider == rhs.savedDivider
            && lhs.foldersNow.map(\.path) == rhs.foldersNow.map(\.path)
    }

    /// The sheet for `tab` as it is, `columnWidth` the room its panes share; for a new tab view, or for `editing`.
    public init(tab: TabState, columnWidth: Double, editing: TabView? = nil, name: String = "") {
        let keeps = editing?.keeps
        self.name = editing?.name ?? name
        editingID = editing?.id
        let activeState = tab.panes[min(max(0, tab.active), tab.panes.count - 1)]
        let leftState = tab.panes[0]
        let rightState = tab.panes.count > 1 ? tab.panes[1] : (tab.closedPane ?? activeState)
        if let keeps {
            keepsPanes = keeps.panes != nil
            panes = keeps.panes ?? tab.panes.count
            forgetsSecondPane = keeps.forgetsSecondPane == true
            left = Pane(state: leftState, keeps: keeps.left)
            right = Pane(state: rightState, keeps: keeps.right)
            active = Pane(state: activeState, keeps: keeps.pane)
            keepsHidden = keeps.includeHidden != nil
            hidden = keeps.includeHidden ?? tab.includeHidden
            keepsDivider = keeps.divider != nil
            switch keeps.divider {
            case .even?: divider = .even
            case .share?, .leftWidth?: divider = .saved
            case nil: divider = .shareNow
            }
            savedDivider = keeps.divider
        } else {
            // A new tab view keeps the panes and each pane's view to begin with; the rest is checked by hand.
            keepsPanes = true
            panes = tab.panes.count
            forgetsSecondPane = false
            // A pane in the Viewer starts in it, closing to the view under it, and keeps the Viewer's as it is now,
            // whether it follows the other pane too: a look, a Viewer that follows, and one chosen as the view alike.
            let viewOnly = { (state: PaneState) in
                let opens = state.viewer != nil || state.viewerInPlace || state.settings.view == .viewer
                return PaneKeeps(
                    view: FolderViewKeeps(view: state.settings.view, viewerClosesTo: state.settings.viewerClosesTo),
                    opensViewer: opens, viewerFollows: opens ? state.viewer?.follows == true : nil)
            }
            left = Pane(state: leftState, keeps: viewOnly(leftState))
            right = Pane(state: rightState, keeps: viewOnly(rightState))
            active = Pane(state: activeState, keeps: viewOnly(activeState))
            keepsHidden = false
            hidden = tab.includeHidden
            keepsDivider = false
            divider = .shareNow
            savedDivider = nil
        }
        let room = columnWidth - PaneSplit.dividerWidth
        shareNow = tab.panes.count == 2 ? tab.split : PaneSplit.even
        widthNow = max(1, (room * shareNow).rounded())
        customShare = shareNow
        if case .share(let share)? = keeps?.divider { customShare = share }
        var now: [(path: String, pane: String)] = []
        if tab.panes.count == 2 {
            if let path = tab.panes[0].folder { now.append((path, "the Left Pane Now")) }
            if let path = tab.panes[1].folder { now.append((path, "the Right Pane Now")) }
        } else if let path = tab.panes[0].folder {
            now.append((path, "the Pane Now"))
        }
        foldersNow = now
    }

    /// The pane groups shown, in order.
    public var paneGroups: [PaneGroup] {
        guard keepsPanes else { return [.activePane] }
        return panes == 2 ? [.left, .right] : [.onePane]
    }

    /// The rows of a pane group.
    public subscript(group: PaneGroup) -> Pane {
        get {
            switch group {
            case .left: left
            case .right: right
            case .onePane, .activePane: active
            }
        }
        set {
            switch group {
            case .left: left = newValue
            case .right: right = newValue
            case .onePane, .activePane: active = newValue
            }
        }
    }

    /// The divider as Save keeps it.
    public var dividerKept: TabViewKeeps.Divider {
        switch divider {
        case .even: .even
        case .shareNow: .share(shareNow)
        case .widthNow: .leftWidth(widthNow)
        case .saved: savedDivider ?? .share(shareNow)
        case .custom: .share(customShare)
        }
    }

    /// What Save saves.
    public var keeps: TabViewKeeps {
        let two = keepsPanes && panes == 2
        return TabViewKeeps(
            panes: keepsPanes ? panes : nil, forgetsSecondPane: keepsPanes && panes == 1 && forgetsSecondPane,
            divider: two && keepsDivider ? dividerKept : nil,
            includeHidden: keepsHidden ? hidden : nil, left: two ? left.keeps : nil, right: two ? right.keeps : nil,
            pane: two ? nil : active.keeps)
    }

    /// Reset: nothing kept, each value left as it shows.
    public mutating func reset() {
        keepsPanes = false
        forgetsSecondPane = false
        keepsDivider = false
        keepsHidden = false
        for group in [PaneGroup.left, .right, .activePane] {
            var pane = self[group]
            pane.keepsFolder = false
            pane.kept = []
            pane.keepsSearchResults = false
            pane.keepsFilters = false
            self[group] = pane
        }
    }
}

/// What the tab views and window views say of themselves.
public enum SavedViewText {
    /// What a tab view keeps, a part for each: "Two panes", "Divider 62% / 38%", "Left: List", "Left: opens
    /// Downloads"; "Folders from the tab" when it opens none.
    public static func parts(_ keeps: TabViewKeeps) -> [String] {
        var parts: [String] = []
        if let panes = keeps.panes { parts.append(panes == 2 ? "Two panes" : "One pane") }
        if keeps.forgetsSecondPane == true { parts.append("Second pane forgotten") }
        if let divider = keeps.divider { parts.append("Divider " + dividerText(divider)) }
        if let hidden = keeps.includeHidden { parts.append(hidden ? "Hidden files shown" : "Hidden files hidden") }
        parts += paneParts(keeps.left, "Left: ") + paneParts(keeps.right, "Right: ")
        parts += paneParts(keeps.pane, keeps.panes == nil ? "Active pane: " : "")
        if keeps.folders.isEmpty { parts.append("Folders from the tab") }
        return parts
    }

    /// A view's size as the list of tab views says it.
    public static func sizeName(_ size: ViewSizeKind) -> String {
        switch size {
        case .icons: "icon size"
        case .compactList: "column width"
        case .previewGrid: "Preview Grid's size, captions, background and sidecars"
        case .previewRows: "Preview Rows' size, captions, background and sidecars"
        }
    }

    /// A divider as the sheet and the list say it.
    public static func dividerText(_ divider: TabViewKeeps.Divider) -> String {
        switch divider {
        case .even: "even"
        case .share(let share):
            "\(Int((share * 100).rounded()))% / \(100 - Int((share * 100).rounded()))%"
        case .leftWidth(let width): "left pane \(Int(width)) pt"
        }
    }

    private static func paneParts(_ pane: PaneKeeps?, _ prefix: String) -> [String] {
        guard let pane else { return [] }
        var parts: [String] = []
        if let folder = pane.folder { parts.append(prefix + "opens \u{201C}\(NodePath.basename(folder))\u{201D}") }
        let view = pane.view
        if pane.opensViewer == true {
            parts.append(prefix + "Viewer" + (view.view.map { ", closing to \($0.menuName)" } ?? ""))
        } else if let mode = view.view {
            parts.append(prefix + mode.menuName)
        }
        if let follows = pane.viewerFollows {
            parts.append(prefix + (follows ? "viewer follows the other pane" : "viewer shows its own selection"))
        }
        if let editing = pane.viewerEditing { parts.append(prefix + (editing ? "edit" : "read")) }
        if let groupBy = view.groupBy {
            parts.append(prefix + (groupBy == .none ? "no groups" : "grouped by \(groupBy.title.lowercased())"))
        }
        if let sort = view.sort { parts.append(prefix + "by \(sort.by.title.lowercased())") }
        if let first = view.foldersFirst { parts.append(prefix + (first ? "folders first" : "folders mixed in")) }
        if view.columns != nil { parts.append(prefix + "columns") }
        for size in pane.sizes?.kept ?? [] { parts.append(prefix + sizeName(size)) }
        if view.viewer != nil { parts.append(prefix + "Viewer's background and sidecars") }
        if let results = pane.searchResults { parts.append(prefix + "search view: " + results.summary) }
        if let filters = pane.filters { parts.append(prefix + "filters " + filters.summary) }
        if let tools = pane.pictureTools { parts.append(prefix + "picture tools: " + tools.summary) }
        if let raw = pane.rawFiles { parts.append(prefix + "RAW files: " + raw.summary) }
        return parts
    }
}
