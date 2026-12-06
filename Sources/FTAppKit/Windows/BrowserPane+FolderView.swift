// A pane and the folder's view it shows (View ▸ Folder View)
import AppKit
import FTFoundation

/// What a pane carried as it came into a folder: its view, order, Folders First and sizes; and what it has changed
/// since, in that folder, of the columns and sizes every folder without its own shares.
struct PaneSettingsOnArrival {
    var viewMode: ExplorerViewMode
    var sortBy: SortByPreference
    var sortDirection: SortDirectionPreference
    var foldersFirst: Bool
    var groupBy: GroupByPreference
    var groupReversed: Bool
    var viewSizes: PaneViewSizes?
    var shared = SharedSettingChanges()
    /// The pane is changing the app's columns or sizes itself, now: the change it hears of meanwhile is its own.
    var isChangingShared = false

    @MainActor
    init(_ pane: BrowserPane) {
        viewMode = pane.viewMode
        sortBy = pane.sortBy
        sortDirection = pane.sortDirection
        foldersFirst = pane.foldersFirst
        groupBy = pane.groupBy
        groupReversed = pane.groupReversed
        viewSizes = pane.viewSizes
    }
}

/// The columns and sizes every folder without its own shares (the app's), as one pane changed them in the folder it
/// shows: each as it was before the pane's first change of it there, and as the pane last left it. Only these go back
/// once the folder keeps the setting, and only where they are still as the pane left them, so a column shown or a size
/// set from another tab or window meanwhile stays. One changed elsewhere is forgotten as the pane hears of it
/// (`forgetWhatChangedElsewhere`), so it stays as well when it was set back to what the pane had left.
struct SharedSettingChanges: Equatable {
    struct Change<Value: Equatable>: Equatable {
        var before: Value
        var after: Value
    }

    var columns: [OptionalDetailColumnKey: Change<Bool>] = [:]
    var columnOrder: Change<[OptionalDetailColumnKey]>?
    var columnWidths: [DetailColumnKey: Change<Int>] = [:]
    var iconSize: Change<Int>?
    var compactListWidth: Change<Int>?
    /// Each preview view's size, captions and background, and sidecars.
    var previewSizes: [PreviewsLayout: Change<Int>] = [:]
    /// The captions and the background of each preview view's look apart, as they are kept apart.
    var previewCaptions: [PreviewsLayout: Change<PreviewCaptions>] = [:]
    var previewBackgrounds: [PreviewsLayout: Change<PictureBackground>] = [:]
    var previewSidecars: [PreviewsLayout: Change<SidecarMode>] = [:]
    /// The Viewer's own background and sidecar choice.
    var viewerBackground: Change<PictureBackground>?
    var viewerSidecars: Change<SidecarMode>?
    /// Read or Edit, the picture tools and the RAW options, the app's as chosen last.
    var viewerEditing: Change<Bool>?
    var pictureTools: Change<PictureToolsShown>?
    var pointerTool: Change<PointerTool>?
    var rawFiles: Change<RawFilesOptions>?

    /// The value before the first change stays; one changed back to it is no change.
    private static func noted<Value: Equatable>(_ change: Change<Value>?, _ before: Value, _ after: Value)
        -> Change<Value>?
    {
        guard before != after else { return change }
        let first = change?.before ?? before
        return first == after ? nil : Change(before: first, after: after)
    }

    /// The pane changed the app's settings from `before` to `after`.
    mutating func note(from before: AppPreferences, to after: AppPreferences) {
        for key in OptionalDetailColumnKey.allCases {
            columns[key] = Self.noted(columns[key], before.detailColumns[key], after.detailColumns[key])
        }
        columnOrder = Self.noted(columnOrder, before.detailColumnOrder, after.detailColumnOrder)
        for key in DetailColumnKey.allCases {
            columnWidths[key] = Self.noted(
                columnWidths[key], before.detailColumnWidths[key], after.detailColumnWidths[key])
        }
        iconSize = Self.noted(iconSize, before.iconSize, after.iconSize)
        compactListWidth = Self.noted(compactListWidth, before.compactListWidth, after.compactListWidth)
        for layout in PreviewsLayout.allCases {
            previewSizes[layout] = Self.noted(
                previewSizes[layout], before.previewPointSizes[layout], after.previewPointSizes[layout])
            previewCaptions[layout] = Self.noted(
                previewCaptions[layout], PreviewCaptions(before.previewLooks[layout]),
                PreviewCaptions(after.previewLooks[layout]))
            previewBackgrounds[layout] = Self.noted(
                previewBackgrounds[layout], before.previewLooks[layout].background,
                after.previewLooks[layout].background)
            previewSidecars[layout] = Self.noted(
                previewSidecars[layout], before.previewSidecars[layout], after.previewSidecars[layout])
        }
        viewerBackground = Self.noted(viewerBackground, before.viewerBackground, after.viewerBackground)
        viewerSidecars = Self.noted(viewerSidecars, before.viewerSidecars, after.viewerSidecars)
        viewerEditing = Self.noted(
            viewerEditing, before.textViewerSettings.opensForEditing, after.textViewerSettings.opensForEditing)
        // The tools apart from the pointer tool, each with a line of its own.
        pictureTools = Self.noted(
            pictureTools, before.textViewerSettings.pictureTools.with(pointer: .none),
            after.textViewerSettings.pictureTools.with(pointer: .none))
        pointerTool = Self.noted(
            pointerTool, before.textViewerSettings.pictureTools.pointer, after.textViewerSettings.pictureTools.pointer)
        rawFiles = Self.noted(rawFiles, before.textViewerSettings.rawFiles, after.textViewerSettings.rawFiles)
    }

    /// `now` with the columns the pane changed as they were before, where they are still as it left them.
    func columnsPutBack(in now: AppPreferences) -> AppPreferences {
        var next = now
        for (key, change) in columns where now.detailColumns[key] == change.after {
            next.detailColumns[key] = change.before
        }
        if let columnOrder, now.detailColumnOrder == columnOrder.after { next.detailColumnOrder = columnOrder.before }
        for (key, change) in columnWidths where now.detailColumnWidths[key] == change.after {
            next.detailColumnWidths[key] = change.before
        }
        return next
    }

    /// `now` with the Icons view's or the Compact List's size as it was before the pane changed it, where it is still
    /// as the pane left it.
    func sizePutBack(_ size: ViewSizeKind, in now: AppPreferences) -> AppPreferences {
        var next = now
        switch size {
        case .icons:
            if let iconSize, now.iconSize == iconSize.after { next.iconSize = iconSize.before }
        case .compactList:
            if let compactListWidth, now.compactListWidth == compactListWidth.after {
                next.compactListWidth = compactListWidth.before
            }
        case .previewGrid, .previewRows:
            guard let layout = size.previewsLayout else { break }
            return previewPutBack(.size, of: layout, in: now)
        }
        return next
    }

    /// `now` with `part` of `layout`'s options as it was before the pane changed it, where it is still as the pane
    /// left it. The captions and the background are told apart in the look the pane changed.
    func previewPutBack(_ part: PreviewViewKeeps.Part, of layout: PreviewsLayout, in now: AppPreferences)
        -> AppPreferences
    {
        var next = now
        switch part {
        case .size:
            if let change = previewSizes[layout], now.previewPointSizes[layout] == change.after {
                next.previewPointSizes[layout] = change.before
            }
        case .captions:
            if let change = previewCaptions[layout], PreviewCaptions(now.previewLooks[layout]) == change.after {
                next.previewLooks[layout].caption = change.before.caption
                next.previewLooks[layout].captionPlace = change.before.place
            }
        case .background:
            if let change = previewBackgrounds[layout], now.previewLooks[layout].background == change.after {
                next.previewLooks[layout].background = change.before
            }
        case .sidecars:
            if let change = previewSidecars[layout], now.previewSidecars[layout] == change.after {
                next.previewSidecars[layout] = change.before
            }
        }
        return next
    }

    /// `now` with `part` of the Viewer's options as it was before the pane changed it, where it is still as the pane
    /// left it.
    func viewerPutBack(_ part: ViewerKeeps.Part, in now: AppPreferences) -> AppPreferences {
        var next = now
        switch part {
        case .background:
            if let viewerBackground, now.viewerBackground == viewerBackground.after {
                next.viewerBackground = viewerBackground.before
            }
        case .sidecars:
            if let viewerSidecars, now.viewerSidecars == viewerSidecars.after {
                next.viewerSidecars = viewerSidecars.before
            }
        case .editing:
            if let viewerEditing, now.textViewerSettings.opensForEditing == viewerEditing.after {
                next.textViewerSettings.opensForEditing = viewerEditing.before
            }
        case .pictureTools:
            let tools = now.textViewerSettings.pictureTools
            if let pictureTools, tools.with(pointer: .none) == pictureTools.after {
                next.textViewerSettings.pictureTools = pictureTools.before.with(pointer: tools.pointer)
            }
        case .pointerTool:
            if let pointerTool, now.textViewerSettings.pictureTools.pointer == pointerTool.after {
                next.textViewerSettings.pictureTools.pointer = pointerTool.before
            }
        case .rawFiles:
            if let rawFiles, now.textViewerSettings.rawFiles == rawFiles.after {
                next.textViewerSettings.rawFiles = rawFiles.before
            }
        }
        return next
    }

    /// What isn't as the pane left it any more was changed elsewhere since, and is no longer the pane's to put back:
    /// not even once it is set as the pane had left it again (a column hidden in another tab, then shown there).
    mutating func forgetWhatChangedElsewhere(now: AppPreferences) {
        columns = columns.filter { now.detailColumns[$0.key] == $0.value.after }
        if let columnOrder, now.detailColumnOrder != columnOrder.after { self.columnOrder = nil }
        columnWidths = columnWidths.filter { now.detailColumnWidths[$0.key] == $0.value.after }
        if let iconSize, now.iconSize != iconSize.after { self.iconSize = nil }
        if let compactListWidth, now.compactListWidth != compactListWidth.after { self.compactListWidth = nil }
        previewSizes = previewSizes.filter { now.previewPointSizes[$0.key] == $0.value.after }
        previewCaptions = previewCaptions.filter { PreviewCaptions(now.previewLooks[$0.key]) == $0.value.after }
        previewBackgrounds = previewBackgrounds.filter { now.previewLooks[$0.key].background == $0.value.after }
        previewSidecars = previewSidecars.filter { now.previewSidecars[$0.key] == $0.value.after }
        if let viewerBackground, now.viewerBackground != viewerBackground.after { self.viewerBackground = nil }
        if let viewerSidecars, now.viewerSidecars != viewerSidecars.after { self.viewerSidecars = nil }
        if let viewerEditing, now.textViewerSettings.opensForEditing != viewerEditing.after {
            self.viewerEditing = nil
        }
        if let pictureTools, now.textViewerSettings.pictureTools.with(pointer: .none) != pictureTools.after {
            self.pictureTools = nil
        }
        if let pointerTool, now.textViewerSettings.pictureTools.pointer != pointerTool.after { self.pointerTool = nil }
        if let rawFiles, now.textViewerSettings.rawFiles != rawFiles.after { self.rawFiles = nil }
    }

    mutating func forgetColumns() {
        columns = [:]
        columnOrder = nil
        columnWidths = [:]
    }

    mutating func forgetSize(_ size: ViewSizeKind) {
        switch size {
        case .icons: iconSize = nil
        case .compactList: compactListWidth = nil
        case .previewGrid, .previewRows:
            if let layout = size.previewsLayout { forget(.size, of: layout) }
        }
    }

    /// `part` of `layout`'s options is no longer the pane's to put back.
    mutating func forget(_ part: PreviewViewKeeps.Part, of layout: PreviewsLayout) {
        switch part {
        case .size: previewSizes[layout] = nil
        case .captions: previewCaptions[layout] = nil
        case .background: previewBackgrounds[layout] = nil
        case .sidecars: previewSidecars[layout] = nil
        }
    }

    mutating func forget(_ part: ViewerKeeps.Part) {
        switch part {
        case .background: viewerBackground = nil
        case .sidecars: viewerSidecars = nil
        case .editing: viewerEditing = nil
        case .pictureTools: pictureTools = nil
        case .pointerTool: pointerTool = nil
        case .rawFiles: rawFiles = nil
        }
    }
}

extension BrowserPane {
    var folderViews: SharedFolderViews { tab.services.folderViews }

    /// The folder's view as the status bar and the menus show it; nil with no view, or while search results show.
    var shownFolderView: FolderViewOnScreen? {
        guard searchStore?.showsResults != true, !folderLetGo else { return nil }
        return folderView
    }

    /// The view the folder at `path` uses, found by the path as it is: a look in memory, with no call to the disk.
    func folderViewUse(for path: String) -> FolderViewUse? {
        tab?.services.folderViews.use(for: path)
    }

    // MARK: Showing it

    /// The content shows the folder's view over what the pane carries: the view, the order, the columns and sizes.
    func showFolderView() {
        content.setView(
            sortBy: shownSortBy, direction: shownSortDirection, foldersFirst: shownFoldersFirst,
            includeHidden: includeHidden, groupBy: shownGroupBy, groupReversed: shownGroupReversed)
        refreshColumns()
        if searchStore?.showsResults != true { showShownMode() }
        folderViewChanged()
    }

    /// The content shows the pane's view. One taking away a Viewer view whose file has edits not saved asks about
    /// them first, the Viewer view staying meanwhile; Cancel keeps it as the pane's view, as if chosen again.
    private func showShownMode() {
        // The folder's own view is the Viewer view (kept by it, or come with it): a look over it is no look any more.
        if viewerIsPassing, carriedMode == .viewer { viewerIsPassing = false }
        // A folder's own view bringing the Viewer view: the view it closes to is the one Esc goes back to, where the
        // folder's view keeps one, else the view it was in.
        if shownMode == .viewer, content.mode != .viewer {
            viewBeforeViewer = folderViewShown(.view)?.viewerClosesTo ?? content.mode
        }
        guard content.mode == .viewer, shownMode != .viewer, let tab else { return content.setMode(shownMode) }
        let now = tab.viewerViewMayGo(
            in: self,
            leave: { [weak self] in
                guard let self, self.searchStore?.showsResults != true, self.content.mode == .viewer else { return }
                self.content.setMode(self.shownMode)
                self.folderViewChanged()
            },
            stay: { [weak self] in
                // Cancel keeps the Viewer view as a passing look over the view now underneath, nothing written.
                guard let self, self.searchStore?.showsResults != true, self.shownMode != .viewer else { return }
                self.viewBeforeViewer = self.carriedMode
                self.viewerIsPassing = true
                self.folderViewChanged()
            })
        if now { content.setMode(shownMode) }
    }

    /// What the status bar's symbol and the menus show of the folder's view changed.
    func folderViewChanged() {
        syncViewerSettings()
        let bar = content.contentShell.pathBarRow
        if searchStore?.showsResults == true || folderLetGo {
            bar.folderViewMark = nil
            // No folder is on screen to customize: Folder View Options, open on this pane, closes with its symbol,
            // as its Keep boxes would go on changing a view that isn't shown.
            if let tab, tab.folderViewPopover?.pane === self { tab.closeFolderViewPopover() }
        } else if let view = folderView {
            bar.folderViewMark = PathBarRowView.FolderViewMark(
                whose: view.isDraft ? .noView : view.use.own ? .own : .above, changed: view.hasUnsavedChanges,
                tooltip: FolderViewText.tooltip(view))
        } else {
            // Always there, so Folder View Options opens from it, and anything opened from the menu comes from it.
            bar.folderViewMark = PathBarRowView.FolderViewMark(
                whose: .noView, changed: false, tooltip: "No view of its own \u{00B7} Folder View Options")
        }
        // Folder View Options, open on this pane, shows the change: most aren't saved, so nothing else tells it.
        if let popover = tab?.folderViewPopover, popover.pane === self { popover.refresh() }
        tab?.paneChanged(.view, in: self)
    }

    /// The folders' views changed (saved here or in another window, or a folder moved): the folder on screen shows the
    /// view it now uses, keeping what is changed of it and not saved yet.
    func refreshFolderView() {
        guard loaded, !folderLetGo else { return }
        let use = folderViewUse(for: folderPath)
        // A folder with no view, given one on screen that waits for Save: while it still has none to use, the change
        // was some other folder's, and what waits here stays.
        if use == nil, let draft = folderView, draft.isDraft, draft.hasUnsavedChanges { return }
        let next = use.map { folderView?.taking($0) ?? FolderViewOnScreen($0) }
        guard next != folderView else { return }
        let before = shownOrder
        folderView = next
        showFolderView()
        // Another order is a new read of the folder.
        if before != shownOrder { viewChanged() }
    }

    // MARK: What is on screen

    /// The folder's view as on screen where it decides `setting` (`PaneViewResolution`): it keeps the setting. Nil
    /// where the pane's own setting shows.
    func folderViewShown(_ setting: FolderViewSetting) -> FolderViewKeeps? {
        PaneViewResolution.folderViewDecides(setting, onScreen: folderView) ? folderView?.shown : nil
    }

    /// The preferences with the pane's sizes and the folder's view laid over them: what the List and the sizes show.
    func shownPreferences(_ preferences: AppPreferences) -> AppPreferences {
        var shown = viewSizes?.applied(to: preferences) ?? preferences
        if let columns = folderViewShown(.columns)?.columns {
            shown.detailColumns = columns.visibility
            shown.detailColumnOrder = columns.order
            shown.detailColumnWidths = columns.widths
        }
        // Each view's size and options the folder's view decides, each part of a preview view's on its own: what it
        // keeps (`PaneViewResolution.folderViewDecides`).
        if let view = folderView { shown = view.shown.sizes.applied(to: shown) }
        // The Viewer's own look over the folder, each part it keeps; search results have the pane's.
        if let look = folderViewer {
            if let background = look.background { shown.viewerBackground = background }
            if let sidecars = look.sidecars { shown.viewerSidecars = sidecars }
        }
        return shown
    }

    /// What the folder's view keeps of the Viewer, as on screen, each part only where kept; nil where it keeps none,
    /// or while search results show, which have the pane's.
    var folderViewer: ViewerKeeps? {
        searchStore?.showsResults == true ? nil : folderView?.shown.viewer
    }

    /// Every setting as on screen now, each view's size among them.
    var shownKeeps: FolderViewKeeps {
        let preferences = shownPreferences(tab.preferences)
        // A passing look at the Viewer view is no view of the folder's: Remember View, Keep and a tab view saved meanwhile
        // keep the view under it (the owner, 2026-12-05: a passing look saves nothing).
        return FolderViewKeeps(
            view: keptMode, viewerClosesTo: viewAfterViewer, groupBy: shownGroupBy,
            groupReversed: shownGroupReversed, sort: FolderViewSort(by: shownSortBy, direction: shownSortDirection),
            foldersFirst: shownFoldersFirst,
            columns: FolderViewColumns(
                visibility: preferences.detailColumns, order: preferences.detailColumnOrder,
                widths: preferences.detailColumnWidths),
            sizes: ViewSizesKeeps(
                FolderViewSizes(
                    iconSize: preferences.iconSize, compactListWidth: preferences.compactListWidth,
                    previewSizes: preferences.previewPointSizes, previewLooks: preferences.previewLooks,
                    previewSidecars: preferences.previewSidecars)),
            viewer: ViewerKeeps(
                background: preferences.viewerBackground, sidecars: preferences.viewerSidecars,
                editing: viewerDefaults.editing, pictureTools: viewerSettings(tab.preferences).pictureTools,
                pointerTool: viewerSettings(tab.preferences).pictureTools.pointer,
                rawFiles: viewerSettings(tab.preferences).rawFiles))
    }

    /// Whether the folder's view keeps `setting`, so a change of it is a change of the view, unsaved until Update.
    func folderViewKeeps(_ setting: FolderViewSetting) -> Bool {
        searchStore?.showsResults != true && folderView?.shown.keeps(setting) == true
    }

    /// A change of a kept setting, on screen only.
    func changeShownFolderView(_ change: (inout FolderViewKeeps) -> Void) {
        guard var view = folderView else { return }
        change(&view.shown)
        folderView = view
        refreshColumns()
        folderViewChanged()
    }

    /// A change in Folder View Options, on screen until Save, as any change is: in a folder with no view, a view
    /// not saved yet, let go of again once nothing is changed.
    private func changeOnScreen(_ change: (inout FolderViewOnScreen) -> Void) {
        let path = folderPath
        var view = folderView ?? .draft(FolderView(path: path, keeps: FolderViewKeeps()))
        let before = shownOrder
        change(&view)
        // Covering the folders inside with nothing kept, where they would look no different, is no change: it goes
        // off with the last setting unchecked.
        if view.shown.isEmpty, viewStoppedForSubfolders == nil { view.shownSubfolders = false }
        folderView = view.isDraft && !view.hasUnsavedChanges ? nil : view
        showFolderView()
        if before != shownOrder { viewChanged() }
    }

    /// The view from a folder above that the folders inside this one would stop using if this folder covered them
    /// while keeping nothing: the nearest covering view above, when it keeps something. Nil where covering them with
    /// nothing kept would change nothing, as they show the pane's settings already.
    var viewStoppedForSubfolders: FolderView? {
        guard let above = folderViews.views.covering(folderPath), !above.keeps.isEmpty else { return nil }
        return above
    }

    /// Whether Apply to Subfolders can be turned on: there is something to apply, or a view from above to stop.
    var canApplyToSubfolders: Bool {
        folderView?.shown.isEmpty == false || viewStoppedForSubfolders != nil
    }

    // MARK: Saving it

    /// A new view for this folder, as `change` makes it from the one it has (or an empty one), saved at once.
    private func saveOwnView(refresh: Bool = true, _ change: (inout FolderView) -> Void) {
        let path = folderPath
        let before = folderViews.views.own(path)?.keeps ?? FolderViewKeeps()
        var view =
            folderViews.views.own(path)
            ?? FolderView(
                path: path,
                // A folder using a view from above starts from a copy of it, as on screen.
                keeps: folderView?.shown ?? FolderViewKeeps())
        change(&view)
        folderViews.update(from: tab.windowID) { views in
            if view.isEmpty { views.remove(path) } else { views.set(view) }
        }
        // A setting the pane carried until now, and the folder keeps from now: what was changed of it here belongs
        // to the folder, and the pane goes back to what it had as it came in.
        restoreArrivalSettings(view.keeps.kept.filter { !before.keeps($0) })
        if refresh { refreshFolderView() }
    }

    /// A change the pane makes to the columns or sizes every folder without its own shares (the app's): noted, so
    /// it can go back if the folder on screen comes to keep that setting.
    func changeSharedSettings(_ change: (inout EditedPreferences) -> Void) {
        guard let tab else { return }
        guard settingsOnArrival != nil else {
            tab.updatePreferences(change)
            return
        }
        let before = tab.preferences
        settingsOnArrival?.isChangingShared = true
        tab.updatePreferences(change)
        settingsOnArrival?.isChangingShared = false
        settingsOnArrival?.shared.note(from: before, to: tab.preferences)
    }

    /// The app's settings changed, here or in another pane, tab or window. What this pane noted of a column or a size
    /// that was changed elsewhere since is forgotten, so a later Remember or Save here leaves it as it was set there.
    func sharedSettingsChanged() {
        guard let arrival = settingsOnArrival, !arrival.isChangingShared, arrival.shared != SharedSettingChanges(),
            let tab
        else { return }
        settingsOnArrival?.shared.forgetWhatChangedElsewhere(now: tab.preferences)
    }

    /// The pane's own `settings` as they were when it came into the folder on screen; for the columns and sizes,
    /// what the pane changed here of every folder's (the app's) too, as a change here went to them. What was changed
    /// of them elsewhere meanwhile, in another tab or window, is not the pane's to put back.
    func restoreArrivalSettings(_ settings: [FolderViewSetting]) {
        guard let arrival = settingsOnArrival, let tab, !settings.isEmpty else { return }
        for setting in settings {
            switch setting {
            case .view:
                viewMode = arrival.viewMode
            case .sort:
                sortBy = arrival.sortBy
                sortDirection = arrival.sortDirection
            case .foldersFirst:
                foldersFirst = arrival.foldersFirst
            case .groupBy:
                groupBy = arrival.groupBy
                groupReversed = arrival.groupReversed
            case .icons, .compactList:
                guard let size = setting.size else { break }
                if let sizes = arrival.viewSizes {
                    setViewSize { own in
                        if size == .icons {
                            own.iconSize = sizes.iconSize
                        } else {
                            own.compactListWidth = sizes.compactListWidth
                        }
                    }
                }
                let now = tab.preferences
                let back = arrival.shared.sizePutBack(size, in: now)
                if back != now {
                    tab.updatePreferences {
                        if back.iconSize != now.iconSize { $0.iconSize = back.iconSize }
                        if back.compactListWidth != now.compactListWidth {
                            $0.compactListWidth = back.compactListWidth
                        }
                    }
                }
                settingsOnArrival?.shared.forgetSize(size)
            case .previewGridSize, .previewGridCaptions, .previewGridBackground, .previewGridSidecars,
                .previewRowsSize, .previewRowsCaptions, .previewRowsBackground, .previewRowsSidecars:
                guard let preview = setting.previewPart else { break }
                let (layout, part) = (preview.layout, preview.part)
                if let sizes = arrival.viewSizes {
                    setViewSize { own in
                        switch part {
                        case .size: own.previewSizes[layout] = sizes.previewSizes[layout]
                        case .captions:
                            own.previewLooks[layout].caption = sizes.previewLooks[layout].caption
                            own.previewLooks[layout].captionPlace = sizes.previewLooks[layout].captionPlace
                        case .background:
                            own.previewLooks[layout].background = sizes.previewLooks[layout].background
                        case .sidecars: own.previewSidecars[layout] = sizes.previewSidecars[layout]
                        }
                    }
                }
                let now = tab.preferences
                let back = arrival.shared.previewPutBack(part, of: layout, in: now)
                if back != now {
                    tab.updatePreferences {
                        if back.previewPointSizes != now.previewPointSizes {
                            $0.previewPointSizes = back.previewPointSizes
                        }
                        if back.previewLooks != now.previewLooks { $0.previewLooks = back.previewLooks }
                        if back.previewSidecars != now.previewSidecars { $0.previewSidecars = back.previewSidecars }
                    }
                }
                settingsOnArrival?.shared.forget(part, of: layout)
            case .viewerBackground, .viewerSidecars, .viewerEditing, .pictureTools, .pointerTool, .rawFiles:
                guard let part = setting.viewerPart else { break }
                if let sizes = arrival.viewSizes {
                    setViewSize {
                        switch part {
                        case .background: $0.viewerBackground = sizes.viewerBackground
                        case .sidecars: $0.viewerSidecars = sizes.viewerSidecars
                        case .editing: $0.viewerEditing = sizes.viewerEditing
                        case .pictureTools: $0.pictureTools = sizes.pictureTools.with(pointer: $0.pictureTools.pointer)
                        case .pointerTool: $0.pictureTools.pointer = sizes.pictureTools.pointer
                        case .rawFiles: $0.rawFiles = sizes.rawFiles
                        }
                    }
                }
                let now = tab.preferences
                let back = arrival.shared.viewerPutBack(part, in: now)
                if back != now {
                    tab.updatePreferences {
                        if back.viewerBackground != now.viewerBackground { $0.viewerBackground = back.viewerBackground }
                        if back.viewerSidecars != now.viewerSidecars { $0.viewerSidecars = back.viewerSidecars }
                        if back.textViewerSettings.opensForEditing != now.textViewerSettings.opensForEditing {
                            $0.textViewerSettings.opensForEditing = back.textViewerSettings.opensForEditing
                        }
                        if back.textViewerSettings.pictureTools != now.textViewerSettings.pictureTools {
                            $0.textViewerSettings.pictureTools = back.textViewerSettings.pictureTools
                        }
                        if back.textViewerSettings.rawFiles != now.textViewerSettings.rawFiles {
                            $0.textViewerSettings.rawFiles = back.textViewerSettings.rawFiles
                        }
                    }
                }
                settingsOnArrival?.shared.forget(part)
            case .columns:
                if let sizes = arrival.viewSizes {
                    setViewSize {
                        $0.detailColumns = sizes.detailColumns
                        $0.detailColumnOrder = sizes.detailColumnOrder
                        $0.detailColumnWidths = sizes.detailColumnWidths
                    }
                }
                let now = tab.preferences
                let back = arrival.shared.columnsPutBack(in: now)
                if back != now {
                    tab.updatePreferences {
                        if back.detailColumns != now.detailColumns { $0.detailColumns = back.detailColumns }
                        if back.detailColumnOrder != now.detailColumnOrder {
                            $0.detailColumnOrder = back.detailColumnOrder
                        }
                        if back.detailColumnWidths != now.detailColumnWidths {
                            $0.detailColumnWidths = back.detailColumnWidths
                        }
                    }
                }
                settingsOnArrival?.shared.forgetColumns()
            }
        }
        tab.group?.tabChanged(tab)
    }

    /// View ▸ Folder View ▸ Remember View for This Folder: the folder keeps every setting as it is on screen, each
    /// view's size among them, saved at once.
    func rememberFolderView() {
        let keeps = shownKeeps
        let subfolders = folderView?.shownSubfolders
        saveOwnView {
            $0.keeps = keeps
            if let subfolders { $0.subfolders = subfolders }
        }
        // What is on screen is what is saved now.
        if let use = folderViewUse(for: folderPath) { folderView = FolderViewOnScreen(use) }
        showFolderView()
    }

    /// Save (Update Folder View): what is changed on screen is saved as this folder's view. In a folder using a view
    /// from above, that gives it one of its own: the one it used, with the changes. A folder's own view left keeping
    /// nothing, and covering nothing, is removed.
    func updateFolderView() {
        // With no folder on screen there is none to save a view for: the one let go of keeps what it has saved.
        guard !folderLetGo, let view = folderView, view.hasUnsavedChanges else { return }
        let keeps = view.shown
        let subfolders = view.shownSubfolders
        saveOwnView(refresh: false) {
            $0.keeps = keeps
            $0.subfolders = subfolders
        }
        folderView = folderViewUse(for: folderPath).map(FolderViewOnScreen.init)
        showFolderView()
    }

    /// Revert: what is changed on screen goes back to what is saved; a view not saved yet goes.
    func revertFolderView() {
        guard !folderLetGo, folderView?.hasUnsavedChanges == true else { return }
        changeOnScreen { view in
            view.shown = view.saved
            view.shownSubfolders = view.savedSubfolders
        }
    }

    /// Reset Folder View: the folder's own view is removed; it uses the one above it, if one covers it, or the pane's.
    func resetFolderView() {
        guard !folderLetGo, folderViews.views.own(folderPath) != nil else { return }
        let before = shownOrder
        folderViews.update(from: tab.windowID) { $0.remove(folderPath) }
        folderView = folderViewUse(for: folderPath).map(FolderViewOnScreen.init)
        showFolderView()
        if before != shownOrder { viewChanged() }
    }

    /// Reset in Folder View Options: nothing kept and Apply to Subfolders off, on screen until Save, which removes the
    /// folder's customization. (View ▸ Folder View ▸ Reset Folder View removes it at once.)
    func clearFolderViewOnScreen() {
        guard folderView?.isOwnSaved == true else { return }
        changeOnScreen { view in
            view.shown = FolderViewKeeps()
            view.shownSubfolders = false
        }
    }

    /// A Keep box in Folder View Options: the setting is kept, with its value on screen, or not kept any more; on
    /// screen until Save.
    func setFolderViewKeeps(_ setting: FolderViewSetting, _ keeps: Bool) {
        let current = shownKeeps
        changeOnScreen { view in
            if keeps {
                view.shown.take(setting, from: current)
            } else {
                view.shown.forget(setting)
            }
        }
    }

    /// "Each View's Options" in Folder View Options: every view's own options kept, with their values on screen, or
    /// none; on screen until Save.
    func setFolderViewKeeps(_ settings: [FolderViewSetting], _ keeps: Bool) {
        let current = shownKeeps
        changeOnScreen { view in
            for setting in settings {
                // One kept already keeps its value: checking the box over them keeps the others.
                if !keeps {
                    view.shown.forget(setting)
                } else if !view.shown.keeps(setting) {
                    view.shown.take(setting, from: current)
                }
            }
        }
    }

    /// A value changed in Folder View Options: kept, with that value, on screen until Save.
    /// The value already on screen, chosen again, is no change: it doesn't start keeping the setting, and Save stays
    /// dimmed, as a setting changed back by hand is no change (a Keep box checked does keep it).
    func setFolderViewValue(_ setting: FolderViewSetting, _ change: (inout FolderViewKeeps) -> Void) {
        // A view chosen there over a passing look is the folder's: the look gives way to it, as any view's change comes
        // (`showShownMode`, which asks about edits not saved), also where it is the view under the look already.
        let endsLook = setting == .view && viewerIsPassing
        if endsLook { viewerIsPassing = false }
        let current = shownKeeps
        var keeps = current
        change(&keeps)
        guard keeps != current else {
            if endsLook { showFolderView() }
            return
        }
        changeOnScreen { $0.shown.take(setting, from: keeps) }
    }

    /// Apply to Subfolders, on screen until Save.
    func setFolderViewSubfolders(_ on: Bool) {
        changeOnScreen { $0.shownSubfolders = on }
    }
}

/// The words the folder view's symbol, popovers and menus use.
enum FolderViewText {
    /// The folder's last name, or the path for the disk.
    static func name(_ path: String) -> String {
        let name = (path as NSString).lastPathComponent
        return name.isEmpty || name == "/" ? path : name
    }

    static func tooltip(_ view: FolderViewOnScreen) -> String {
        if view.isDraft { return "No view of its own \u{00B7} Unsaved changes" }
        let whose =
            view.use.own ? "This folder’s view" : "Folder view from “\(name(view.use.view.path))”"
        let keeps = view.saved.isEmpty ? " (keeps nothing)" : ""
        return whose + keeps + (view.hasUnsavedChanges ? " · Unsaved changes" : "")
    }

    /// A setting's value, as the tooltips of changed settings say what is saved: "Viewer, closes to Icons", "Date
    /// Modified, descending", "160 pt", "Name Below", "Neutral Grey". Empty where it isn't kept.
    static func value(_ setting: FolderViewSetting, of keeps: FolderViewKeeps) -> String {
        if let preview = setting.previewPart {
            guard let kept = keeps.sizes[preview.layout] else { return "" }
            switch preview.part {
            case .size: return kept.size.map { "\($0) pt" } ?? ""
            case .captions: return kept.captions.map(captions) ?? ""
            case .background: return kept.background?.title ?? ""
            case .sidecars: return kept.sidecars?.title ?? ""
            }
        }
        if let part = setting.viewerPart {
            guard let viewer = keeps.viewer else { return "" }
            switch part {
            case .background: return viewer.background?.title ?? ""
            case .sidecars: return viewer.sidecars?.title ?? ""
            case .editing: return viewer.editing.map { $0 ? "Edit" : "Read" } ?? ""
            case .pictureTools: return viewer.pictureTools.map(tools) ?? ""
            case .pointerTool: return viewer.pointerTool?.label ?? ""
            case .rawFiles: return viewer.rawFiles?.title ?? ""
            }
        }
        switch setting {
        case .view:
            guard let view = keeps.view else { return "" }
            guard view == .viewer, let closesTo = keeps.viewerClosesTo else { return view.menuName }
            return "Viewer, closes to \(closesTo.menuName)"
        case .groupBy:
            guard let groupBy = keeps.groupBy else { return "" }
            return keeps.groupReversed == true ? "\(groupBy.title), reversed" : groupBy.title
        case .sort:
            guard let sort = keeps.sort else { return "" }
            return "\(sort.by.title), \(sort.direction == .asc ? "ascending" : "descending")"
        case .foldersFirst:
            guard let foldersFirst = keeps.foldersFirst else { return "" }
            return foldersFirst ? "Before Files" : "Mixed with Files"
        case .columns:
            guard let columns = keeps.columns else { return "" }
            return columnNames(columns)
        case .icons:
            return keeps.sizes.iconSize.map { "\($0) pt" } ?? ""
        case .compactList:
            return keeps.sizes.compactListWidth.map { "\($0) pt" } ?? ""
        default:
            return ""
        }
    }

    /// The List's columns shown, in their order, Name first: "Name, Date Modified, Size, Kind".
    static func columnNames(_ columns: FolderViewColumns) -> String {
        DetailsColumns.visible(visibility: columns.visibility, order: columns.order).map(DetailsColumns.title)
            .joined(separator: ", ")
    }

    /// A preview view's captions: "Name Below", "None".
    static func captions(_ captions: PreviewCaptions) -> String {
        captions.caption == .none ? captions.caption.title : "\(captions.caption.title) \(captions.place.title)"
    }

    /// The Viewer's parts kept: "on Black · sidecars folded · Read · Filmstrip, Info · Zoom Tool · RAW Only · Edits",
    /// with Follow where a tab view keeps it (`follows`). Three picture tools or more are counted; the pointer tool is
    /// named where there is one.
    static func viewer(_ keeps: ViewerKeeps, follows: Bool? = nil) -> String {
        var parts: [String] = []
        if let background = keeps.background { parts.append("on \(background.title)") }
        if let sidecars = keeps.sidecars { parts.append(sidecars == .fold ? "sidecars folded" : "sidecars as files") }
        if let editing = keeps.editing { parts.append(editing ? "Edit" : "Read") }
        if let follows { parts.append(follows ? "follows" : "own selection") }
        if let shown = keeps.pictureTools { parts.append(tools(shown)) }
        if let pointer = keeps.pointerTool?.tool { parts.append(pointer.label) }
        if let raw = keeps.rawFiles { parts.append(raw.title) }
        return parts.joined(separator: " \u{00B7} ")
    }

    /// The picture tools shown: "Filmstrip, Info", "3 picture tools", "no picture tools".
    static func tools(_ shown: PictureToolsShown) -> String {
        let on = PictureToolsShown.rows.filter { shown[keyPath: $0.tool] }.map(\.title)
        return on.isEmpty ? "no picture tools" : on.count > 2 ? "\(on.count) picture tools" : on.joined(separator: ", ")
    }

    /// What is saved of a setting changed on screen, for the tooltip of its mark.
    static func saved(_ setting: FolderViewSetting, of view: FolderViewOnScreen) -> String {
        let saved = view.saved
        guard saved.keeps(setting) else { return "Saved: not kept" }
        let value = value(setting, of: saved)
        return view.shown.keeps(setting) ? "Saved: \(value)" : "Saved: kept, \(value)"
    }
}
