// One explorer window, whose tabs are the windows of one NSWindowTabGroup
import AppKit
import FTFileSystem
import FTFoundation

/// One explorer window. Each of its tabs is a window of its own, all in one native tab group; what is kept per window
/// (panels, widths, Reopen Closed Tab) they share through `session`.
@MainActor
final class ExplorerTabGroup: ExplorerWindowLike {
    let windowID: Int
    /// The id it is kept under between launches.
    let recordID: String
    var events = ExplorerWindowEvents()
    let session: TabGroupSession
    /// In the order of the tab bar.
    private(set) var tabs: [MainWindowController] = []
    private(set) var isDestroyed = false
    /// Shown once: from then on its tabs are in a native tab group, and the tab bar says which one is in front.
    private(set) var isMaterialized = false
    /// Its tabs are being put into the tab bar, or closed together.
    private(set) var isArranging = false
    private var closingAll = false
    private var pendingZoom = false
    /// Tabs on their way to a window of their own: each leaves once the window has opened.
    private var moving: Set<ObjectIdentifier> = []
    /// Where the window goes back to out of full screen or zoomed.
    private var normalFrame: NSRect
    private var lastSelected: MainWindowController?
    private weak var host: ExplorerWindows?
    private var observations: [NSKeyValueObservation] = []

    init(windowID: Int, recordID: String, session: TabGroupSession, frame: NSRect, host: ExplorerWindows) {
        self.windowID = windowID
        self.recordID = recordID
        self.session = session
        self.normalFrame = frame
        self.host = host
        session.onPanelsChanged = { [weak self] panels in
            guard let self else { return }
            for tab in tabs { tab.showPanels(panels) }
            saveSession()
            reportMenuStates()
        }
    }

    /// The tabs it opens with, the one at `active` in front.
    func start(with initial: [MainWindowController], active: Int) {
        tabs = initial
        lastSelected = initial.indices.contains(active) ? initial[active] : initial.first
        lastShown = lastSelected
        for tab in initial {
            tab.group = self
            tab.showPanels(session.panels)
        }
        refreshTitles()
    }

    /// The tabs of a window the system made of tabs dragged out of others; it is on screen already.
    func start(adopting adopted: [MainWindowController]) {
        isMaterialized = true
        start(with: adopted, active: 0)
        if let frame = selected?.window?.frame { normalFrame = frame }
        observeNativeGroup()
        saveSession()
    }

    /// The tab in front.
    var selected: MainWindowController? {
        if isMaterialized, let native = tabs.first?.window?.tabGroup?.selectedWindow,
            let tab = tabs.first(where: { $0.window === native })
        {
            return tab
        }
        return lastSelected.flatMap { tab in tabs.contains { $0 === tab } ? tab : nil } ?? tabs.first
    }

    /// A sheet, a dialog or an alert owns the window: the tabs don't change under it. One drawn in the window (the
    /// Rename sheet, the Go To box, an alert, the copy and paste dialogs) covers the tab strip too. A name being edited
    /// in its row counts.
    var isBlocked: Bool {
        NSApp.modalWindow != nil || tabs.contains(where: Self.holdsTheTabs)
    }

    private static func holdsTheTabs(_ tab: MainWindowController) -> Bool {
        tab.window?.attachedSheet != nil || tab.isDialogOpen || CopyPasteDialogs.isOpen(in: tab.window)
            || tab.content.inlineRename != nil
    }

    /// The tab on screen, while something open on it keeps the tabs from changing. Something open on
    /// a tab at the back holds nothing: that tab has to stay within reach.
    private var holdingTab: MainWindowController? {
        guard !closingAll, !isArranging, !isDestroyed, let tab = lastSelected, tabs.contains(where: { $0 === tab }),
            Self.holdsTheTabs(tab)
        else { return nil }
        return tab
    }

    /// The tab bar takes no press: not on a tab, its close button or the new tab button.
    var holdsTabBar: Bool { holdingTab != nil }

    /// `tab` may not come to the front, whichever way it is asked to (the Window menu's list asks its window).
    func refusesFront(_ tab: MainWindowController) -> Bool {
        holdingTab.map { $0 !== tab } ?? false
    }

    /// `tab` came to the front by a way the system doesn't ask about: the tab that holds the tabs goes back there.
    private func sendBack(from tab: MainWindowController) -> Bool {
        guard let holdingTab, holdingTab !== tab else { return false }
        select(holdingTab)
        return true
    }

    /// Whether a press at `location` (window coordinates) lands on the system's tab bar: a tab, its close button or the
    /// new tab button.
    static func isTabBarPress(at location: NSPoint, in window: NSWindow) -> Bool {
        guard let frameView = window.contentView?.superview else { return false }
        var view = frameView.hitTest(frameView.superview?.convert(location, from: nil) ?? location)
        while let current = view {
            if isTabBarView(current) { return true }
            view = current.superview
        }
        return false
    }

    /// AppKit's tab bar and its parts, by class (`NSTabBar`, `NSTabButton`, `NSTabBarNewTabButton`): they have no public
    /// type.
    static func isTabBarView(_ view: NSView) -> Bool {
        let name = String(describing: type(of: view))
        return name.hasPrefix("NSTabBar") || name.hasPrefix("NSTabButton")
    }

    // MARK: ExplorerWindowLike

    var isVisible: Bool { selected?.window?.isVisible ?? false }
    var isMinimized: Bool { selected?.window?.isMiniaturized ?? false }
    var isMaximized: Bool { isMaterialized ? selected?.window?.isZoomed ?? false : pendingZoom }
    var isFullScreen: Bool { selected?.window?.styleMask.contains(.fullScreen) ?? false }
    var sheetParent: NSWindow? { selected?.window }

    var normalBounds: WindowBounds {
        guard let window = selected?.window, isMaterialized, !isMaximized, !isFullScreen else {
            return ScreenGeometry.bounds(of: normalFrame)
        }
        return ScreenGeometry.bounds(of: window.frame)
    }

    func show() {
        guard host?.presentsWindows != false else { return }
        if !materialize(makeKey: true) { selected?.window?.makeKeyAndOrderFront(nil) }
    }

    func showInactive() {
        guard host?.presentsWindows != false else { return }
        if !materialize(makeKey: false) { selected?.window?.orderFront(nil) }
    }

    func focus() {
        guard host?.presentsWindows != false else { return }
        if !materialize(makeKey: true) { selected?.window?.makeKeyAndOrderFront(nil) }
    }

    func restore() {
        selected?.window?.deminiaturize(nil)
    }

    func maximize() {
        guard isMaterialized, let window = selected?.window else {
            pendingZoom = true
            return
        }
        if !window.isZoomed { window.zoom(nil) }
    }

    /// Zooms the window while it is still hidden, before its folder is read: the folder is laid out at the maximized
    /// size, where it was laid out at the normal size and then again once the window was zoomed as it was shown
    /// (100 to 150 ms more at launch in a folder of thousands at the smallest sizes). Zooming through AppKit keeps the
    /// normal frame for the green button and Un-maximize. A window on screen already is zoomed as `maximize` does.
    func maximizeBeforeShowing() {
        guard !isMaterialized else {
            maximize()
            return
        }
        guard let window = selected?.window else { return }
        pendingZoom = true
        window.setFrame(normalFrame, display: false)
        if !window.isZoomed { window.zoom(nil) }
    }

    func close() {
        guard !isDestroyed, events.shouldClose() else { return }
        closingAll = true
        isArranging = true
        for tab in tabs { tab.window?.close() }
        finishClosing()
    }

    func openRequestsWaiting() {
        host?.openRequestsWaiting(in: self)
    }

    /// Puts the tabs into one native tab group and shows it, the first time. False when it was shown already.
    private func materialize(makeKey: Bool) -> Bool {
        guard !isMaterialized, !isDestroyed, let active = selected, let activeWindow = active.window else {
            return false
        }
        isMaterialized = true
        isArranging = true
        defer { isArranging = false }
        // A window zoomed before it was shown keeps its zoomed frame; the others take the normal one, and the tab
        // group takes the frame of the window in front.
        let zoomedAlready = pendingZoom && activeWindow.isZoomed
        for tab in tabs where !(zoomedAlready && tab === active) { tab.window?.setFrame(normalFrame, display: false) }
        if makeKey { activeWindow.makeKeyAndOrderFront(nil) } else { activeWindow.orderFront(nil) }
        let index = tabs.firstIndex { $0 === active } ?? 0
        var anchor = activeWindow
        for tab in tabs[..<index].reversed() {
            guard let window = tab.window else { continue }
            anchor.addTabbedWindow(window, ordered: .below)
            anchor = window
        }
        anchor = activeWindow
        for tab in tabs[(index + 1)...] {
            guard let window = tab.window else { continue }
            anchor.addTabbedWindow(window, ordered: .above)
            anchor = window
        }
        if tabs.count > 1 { activeWindow.tabGroup?.selectedWindow = activeWindow }
        if pendingZoom {
            pendingZoom = false
            if !activeWindow.isZoomed { activeWindow.zoom(nil) }
        }
        observeNativeGroup()
        refreshTitles()
        return true
    }

    // MARK: Closing

    /// The window's close button, Close Window, and ⌘W on its last tab: each closes the whole explorer window, so the
    /// question before stopping a copy is asked and its place is recorded.
    func closeAsCloseButton() {
        host?.controller.closeWindow(of: windowID)
    }

    /// `closeTab` (⌘W): the tab on screen hands over to the tab on its right, or its left when it was last. The last
    /// tab closes the window.
    func closeTab(_ tab: MainWindowController) {
        guard !isBlocked, tabs.contains(where: { $0 === tab }) else { return }
        // A file with edits is asked about first; the tab closes once it is saved or dropped.
        if tab.hasUnsavedViewer {
            Task { [weak self, weak tab] in
                guard let tab, await tab.confirmLeavingViewers() else { return }
                self?.closeTab(tab)
            }
            return
        }
        guard tabs.count > 1 else {
            closeAsCloseButton()
            return
        }
        prepareToClose(tab, remember: true)
        tab.window?.close()
    }

    /// A tab closed from the tab bar.
    func shouldCloseTab(_ tab: MainWindowController) -> Bool {
        if closingAll || isDestroyed { return true }
        guard tabs.count > 1 else {
            closeAsCloseButton()
            return false
        }
        guard !isBlocked else { return false }
        if tab.hasUnsavedViewer {
            closeTab(tab)
            return false
        }
        prepareToClose(tab, remember: true)
        return true
    }

    private func prepareToClose(_ tab: MainWindowController, remember: Bool) {
        if remember {
            session.rememberClosedTab(
                tab.closedSnapshot, at: tabs.firstIndex { $0 === tab }, tab: ObjectIdentifier(tab))
        }
        if selected === tab,
            let next = ExplorerTabs.tabAfterClose(tabs.map(ObjectIdentifier.init), closing: ObjectIdentifier(tab)),
            let nextTab = tabs.first(where: { ObjectIdentifier($0) == next })
        {
            select(nextTab)
        }
    }

    func tabWillClose(_ tab: MainWindowController) {
        guard !closingAll, let index = tabs.firstIndex(where: { $0 === tab }) else { return }
        tabs.remove(at: index)
        session.tabLeft(ObjectIdentifier(tab), at: index)
        tab.group = nil
        host?.tabGone(tab)
        keepAliveUntilClosed([tab])
        if tabs.isEmpty {
            // Closed by the system without asking (Close All).
            if !isDestroyed { finishClosing() }
        } else {
            tabsChanged()
        }
    }

    private func finishClosing() {
        isDestroyed = true
        for tab in tabs {
            tab.group = nil
            host?.tabGone(tab)
        }
        keepAliveUntilClosed(tabs)
        tabs = []
        observations = []
        isArranging = false
        events.closed()
        host?.groupClosed(self)
    }

    // A tab is let go of from inside its own window's close: it stays until that is over.
    private func keepAliveUntilClosed(_ closed: [MainWindowController]) {
        guard !closed.isEmpty else { return }
        DispatchQueue.main.async { withExtendedLifetime(closed) {} }
    }

    /// Its tabs went to other windows (dragged onto their tab bars): it closes as a merged window.
    func finishAbsorbed() {
        guard !isDestroyed else { return }
        tabs = []
        finishClosing()
    }

    // MARK: Opening tabs

    /// How many tabs make `hasRoomForTab` say no and `addTabs` stop (test seam: a window at the limit without building
    /// its 25 tabs).
    var tabLimit = AppPreferenceLimits.openTabsLimit

    /// `hasRoomForTab`: a window holds no more tabs than it can save, and Merge All Windows can hand over; a notice
    /// says why no tab opened.
    private func hasRoomForTab() -> Bool {
        if tabs.count < tabLimit { return true }
        host?.tellTabLimit(in: selected?.window)
        return false
    }

    private var tabFrame: NSRect { selected?.window?.frame ?? normalFrame }

    /// `openNewTab` (⌘T): a tab on the folder on screen, with a history of its own and the view of the tab it came
    /// from, right after it.
    func openNewTab(from tab: MainWindowController) {
        guard !isBlocked, hasRoomForTab() else { return }
        let snapshot = ExplorerTabs.newTab(from: tab.snapshot)
        let opened = MainWindowController(snapshot: snapshot, frame: tabFrame)
        insert(opened, after: tab, select: true)
        opened.applyNewTabView()
    }

    /// `path` in a new tab after `tab`, with that tab's view and tree. `openedItem`: it opens for an
    /// item from another app.
    func openTab(path: String, from tab: MainWindowController, openedItem: OpenedItem? = nil) {
        guard !isBlocked, !path.isEmpty, hasRoomForTab() else { return }
        var startup = tab.startupTab
        startup.path = path
        startup.favoritePath = nil
        let opened = MainWindowController(tab: startup, frame: tabFrame)
        opened.startSidebar(like: tab)
        opened.opensAsArrival = true
        // `focusContent`, `selectPath`: an item from another app gives the list the keyboard.
        if openedItem == nil { opened.startingPane = tab.snapshot.focusedPane }
        if let openedItem { opened.showOpenedItem(openedItem) }
        insert(opened, after: tab, select: true)
    }

    /// `reopenClosedTab` (⇧⌘T): the tab closed last, back where it was in the row (at the end when fewer tabs are left)
    /// and as it was: its folders, history, selection, filters and scroll. A pane closed in it before isn't kept, so ⌘\
    /// in it opens a copy of the active pane.
    func reopenClosedTab(from tab: MainWindowController) {
        guard !session.closedTabs.isEmpty, !isBlocked, hasRoomForTab(), let closed = session.takeClosedTab() else {
            return
        }
        let reopened = MainWindowController(snapshot: closed.snapshot, frame: tabFrame)
        if let index = closed.index {
            insert(reopened, at: min(index, tabs.count), select: true)
        } else {
            insert(reopened, after: tab, select: true)
        }
    }

    /// `duplicateTab` (Duplicate Tab, in the File menu): a copy of `tab` right after it and in front, on the same
    /// folder with the same tree, history and view. Its search is not copied.
    func duplicateTab(_ tab: MainWindowController) {
        guard tabs.contains(where: { $0 === tab }), !isBlocked, hasRoomForTab() else { return }
        insert(MainWindowController(snapshot: tab.snapshot, frame: tabFrame), after: tab, select: true)
    }

    /// Merge All Windows: the other windows' tabs join this window's, after them, waiting unread until they are
    /// shown. No more are kept than a window may hold; one whose folder is gone is left out, or joins with its second
    /// pane alone when that pane's folder is there.
    func addTabs(_ added: [OpenTabPreference]) {
        let room = max(0, tabLimit - tabs.count)
        let home = DiskPath.home.string
        let startups = added.prefix(room).map { StartupTabs.startupTab($0, homePath: home) }
        let kept = StartupTabs.waitingTabs(startups, homePath: home) { ScreenGeometry.keepsWaitingTabs($0) }
        for startup in kept {
            guard let startup, let last = tabs.last else { continue }
            insert(MainWindowController(tab: startup, frame: tabFrame, loadNow: false), after: last, select: false)
        }
    }

    private func insert(_ tab: MainWindowController, after anchor: MainWindowController, select selectIt: Bool) {
        insert(tab, at: tabs.firstIndex { $0 === anchor }.map { $0 + 1 } ?? tabs.count, select: selectIt)
    }

    /// Puts `tab` at `index` in the row: after the tab before it, or before the first.
    private func insert(_ tab: MainWindowController, at index: Int, select selectIt: Bool) {
        tab.group = self
        tab.showPanels(session.panels)
        tab.giveKeyboardToStartingPane()
        let index = max(0, min(index, tabs.count))
        let neighbor = index > 0 ? tabs[index - 1] : tabs.first
        tabs.insert(tab, at: index)
        if isMaterialized, let anchorWindow = neighbor?.window, let window = tab.window {
            isArranging = true
            anchorWindow.addTabbedWindow(window, ordered: index > 0 ? .above : .below)
            isArranging = false
        }
        if selectIt { select(tab) }
        tabsChanged()
    }

    /// Brings `tab` to the front of the tab bar.
    func select(_ tab: MainWindowController) {
        guard !refusesFront(tab) else { return }
        lastSelected = tab
        if isMaterialized { tab.window?.makeKeyAndOrderFront(nil) }
        tabCameToFront(tab)
    }

    private var writeWasLocked = false
    /// The tab last on screen, whichever way the tab bar, a command or a closed tab changed it.
    private weak var lastShown: MainWindowController?

    /// A tab is shown: a tab that has its folder reads it again, since it may have changed meanwhile.
    private func tabCameToFront(_ tab: MainWindowController) {
        guard lastShown !== tab else { return }
        lastShown?.wentToTheBack(for: tab)
        lastShown = tab
        tab.cameBack()
    }

    /// A file operation that ends, in this window or another, may have changed what the tabs at the back show. Their
    /// folder is read again when they are shown anyway; this makes that read cover the tree.
    func noteWriteLock(_ locked: Bool) {
        if writeWasLocked, !locked {
            for tab in tabs where tab !== selected { tab.treeOutOfDate = true }
        }
        writeWasLocked = locked
    }

    /// `openDiskImage`, for a disk image opened in this window.
    func openDiskImage(_ path: String) {
        host?.openDiskImage(path, in: self)
    }

    /// Show Next Tab and Show Previous Tab: step through the row, wrapping around.
    func selectAdjacentTab(from tab: MainWindowController, _ direction: ExplorerTabs.Direction) {
        guard !isBlocked else { return }
        let ids = tabs.map(ObjectIdentifier.init)
        guard let next = ExplorerTabs.adjacentTab(ids, active: ObjectIdentifier(tab), direction),
            let target = tabs.first(where: { ObjectIdentifier($0) == next })
        else { return }
        select(target)
    }

    // MARK: Tabs that follow the disk

    /// A folder renamed or moved, by this window or another (`followMovedItems`): the tabs in the background showing it,
    /// or a folder inside it, go along to its new place, history, tree root and all; the tab on screen reads it there.
    func followMovedItems(_ moves: [PathMove]) {
        guard !moves.isEmpty, !isDestroyed else { return }
        let front = selected
        for tab in tabs {
            tab.viewersFollow(moves)
            if tab === front {
                tab.followOnScreen(moves)
                continue
            }
            tab.followTreeMoves(moves)
            let snapshot = tab.snapshot
            let followed = ExplorerTabs.followMovedItems(snapshot, moves)
            if followed != snapshot { tab.takePlace(followed) }
        }
    }

    /// The startup disk was renamed: each tab says its new name, and so do the tab bar and the Window menu.
    func startupDiskNameChanged() {
        guard !isDestroyed else { return }
        for tab in tabs { tab.startupDiskNameChanged() }
        refreshTitles()
    }

    /// Disks were unmounted: the tabs showing one close, as Finder's do, and Reopen
    /// Closed Tab doesn't offer them; when they are all the window's tabs, the window closes. A tab with two panes
    /// closes when both are on such a disk; with one of them elsewhere it stays, and the pane on the disk goes Home. A
    /// tab whose tree alone is rooted on such a disk stays too, and its tree goes Home; so does a tab with a file edited
    /// in a viewer and not saved, its panes going Home.
    /// While the tabs can't change (a sheet or an alert is open), the tabs in the background go Home instead, and the
    /// tab on screen opens Home. `volumeRoot` says which disk a path is on.
    func disksUnmounted(_ unmounted: Set<String>, homePath: String, volumeRoot: (String) -> String) {
        guard !unmounted.isEmpty, !isDestroyed else { return }
        func isGone(_ path: String) -> Bool { !path.isEmpty && unmounted.contains(volumeRoot(path)) }
        func panesGone(_ tab: MainWindowController) -> Int { tab.panes.filter { isGone($0.shownFolderPath) }.count }
        let touched = tabs.filter { panesGone($0) > 0 || isGone($0.treeRootPath) }
        guard !touched.isEmpty else { return }
        let front = selected
        // Nothing of these is left: every pane is on a disk that went. One whose tree alone was rooted there stays,
        // its pane showing a folder elsewhere, and the tree starts again at Home; so does one with a file edited in a
        // viewer and not saved, its panes going Home and the edits kept on screen.
        let gone = isBlocked ? [] : touched.filter { panesGone($0) == $0.panes.count && !$0.hasUnsavedViewer }
        if !gone.isEmpty, gone.count == tabs.count {
            closeAsCloseButton()
            return
        }
        for tab in touched where !gone.contains(where: { $0 === tab }) {
            if tab === front {
                tab.leaveUnmountedDisks(homePath: homePath, isGone: isGone)
                continue
            }
            let snapshot = tab.snapshot
            let left = ExplorerTabs.leaveUnmountedDisks(
                snapshot, unmounted: unmounted, homePath: homePath, volumeRoot: volumeRoot)
            if left != snapshot { tab.takePlace(left) }
        }
        for tab in gone where tab !== front {
            prepareToClose(tab, remember: false)
            tab.window?.close()
        }
        if let front, gone.contains(where: { $0 === front }) {
            prepareToClose(front, remember: false)
            front.window?.close()
        }
    }

    // MARK: Windows

    /// New Window (⌘N) on the folder on screen, or Open in New Window on `path`, with this tab's view and tree root.
    /// `openedItem`: what the new window's tab does once it has read its folder (an item selected in it).
    func openNewWindow(from tab: MainWindowController, path: String?, openedItem: OpenedItem? = nil) {
        // A new window has one pane: the active one's.
        var preference = tab.activePaneTab
        // The window opens on the folder, as a new tab does: not on the file a Viewer view shows.
        preference.viewer = nil
        if let path {
            preference.path = path
            preference.favoritePath = nil
        }
        guard preference.path?.isEmpty == false, let host else { return }
        // New Window, not a folder opened in one: its tab is a new tab.
        let newTab = path == nil && openedItem == nil
        guard host.controller.openWindowFrom(windowID, tabs: [preference], activeTabIndex: 0, newTab: newTab) else {
            return
        }
        guard let openedItem, let opened = host.newestGroup, opened !== self else { return }
        opened.selected?.showOpenedItem(openedItem)
    }

    /// `moveTabToNewWindow`: the tab leaves for a window of its own, its folder, tree and view along; its history
    /// and search don't. A tab already moving isn't moved again, and the last tab left stays.
    func moveTabToNewWindow(_ tab: MainWindowController) {
        let key = ObjectIdentifier(tab)
        guard !moving.contains(key), !isBlocked, tabs.count - moving.count >= 2, let host else { return }
        // The new window reads its files anew: a file with edits is asked about first, as closing the tab asks.
        if tab.hasUnsavedViewer {
            Task { [weak self, weak tab] in
                guard let tab, await tab.confirmLeavingViewers() else { return }
                self?.moveTabToNewWindow(tab)
            }
            return
        }
        moving.insert(key)
        let opened = host.controller.openWindowFrom(windowID, tabs: [tab.openTab], activeTabIndex: 0)
        moving.remove(key)
        if opened, tabs.count > 1, tabs.contains(where: { $0 === tab }) {
            prepareToClose(tab, remember: false)
            tab.window?.close()
        }
    }

    /// Merge All Windows, once the window has shown its first folder.
    func mergeAllWindows(into tab: MainWindowController) {
        guard !isBlocked, tab.loaded, let host else { return }
        addTabs(host.controller.mergeInto(windowID, tabCount: min(tabs.count, AppPreferenceLimits.openTabsLimit)))
        // A window left where it is for a file edited and not saved: a beep says something wasn't merged.
        if MainWindowController.tabsWithUnsavedFiles(in: nil).contains(where: { $0.group !== self }) { NSSound.beep() }
    }

    /// What it says when Merge All Windows asks for its tabs: busy while something is open in it, a file is edited in
    /// a viewer and not saved (the tabs are made anew and read their files from disk), or with more tabs than can be
    /// handed over.
    var mergeAnswer: WindowTabsAnswer {
        let busy =
            isBlocked || tabs.contains(where: \.hasUnsavedViewer) || tabs.count > AppPreferenceLimits.openTabsLimit
        return WindowTabsAnswer(tabs: tabs.map(\.openTab), busy: busy)
    }

    // MARK: What the tabs tell it

    /// A tab's window became key. False when the tab gave way to the one that holds the tabs.
    func acceptsKey(_ tab: MainWindowController) -> Bool {
        !sendBack(from: tab)
    }

    func tabBecameKey(_ tab: MainWindowController) {
        let changed = lastSelected !== tab
        lastSelected = tab
        tabCameToFront(tab)
        events.focus()
        host?.tabFocused(tab)
        if changed { saveSession() }
        host?.scheduleReconcile()
    }

    /// The tab went to another folder, or shows it another way.
    func tabChanged(_ tab: MainWindowController) {
        refreshTitles()
        saveSession()
        host?.tabNavigated(tab)
    }

    /// Where Un-maximize takes `window` when AppKit would take it elsewhere: the group's normal frame. A tab of a window
    /// brought back maximized was given the zoomed frame as it joined the tab group, never zoomed by AppKit, which
    /// then had no frame to go back to and used one of its own. Nil when AppKit's is the normal frame, or the window
    /// isn't zoomed (zooming in) or is in full screen.
    func unzoomFrame(for window: NSWindow, toward proposed: NSRect) -> NSRect? {
        guard window.isZoomed, !window.styleMask.contains(.fullScreen), proposed != normalFrame else { return nil }
        return normalFrame
    }

    /// A zoom in or out on its way, and where it goes: the frames the window is drawn at on the way there are neither
    /// zoomed nor normal, and none of them is the normal frame to come back to. Let go of on arrival, or after a
    /// second in case the window ends elsewhere (a screen too small for it).
    private var zoom: (target: NSRect, since: TimeInterval)?

    /// The window is about to zoom to `frame`, or back from it: the frame it has now is the normal one when zooming in.
    func willZoom(_ window: NSWindow, to frame: NSRect) {
        if !window.isZoomed, !window.styleMask.contains(.fullScreen) { normalFrame = window.frame }
        zoom = (frame, ProcessInfo.processInfo.systemUptime)
    }

    func tabBoundsChanged(_ tab: MainWindowController) {
        guard tab === selected, let window = tab.window, isMaterialized, !isArranging else { return }
        if let zoom {
            if window.frame == zoom.target || ProcessInfo.processInfo.systemUptime - zoom.since > 1 { self.zoom = nil }
        } else if !window.isZoomed, !window.styleMask.contains(.fullScreen) {
            normalFrame = window.frame
        }
        events.boundsChanged()
    }

    func tabVisibilityChanged(_ tab: MainWindowController) {
        guard tab === selected else { return }
        events.visibilityChanged()
    }

    /// The tab bar now holds `native`, in its order (tabs dragged in, out or along by the system).
    func replaceTabs(_ native: [MainWindowController]) {
        guard !isDestroyed, native.map(ObjectIdentifier.init) != tabs.map(ObjectIdentifier.init) else { return }
        tabs = native
        for tab in native where tab.group !== self {
            tab.group = self
            tab.showPanels(session.panels)
        }
        observeNativeGroup()
        tabsChanged()
    }

    // The menu hears only of the tab in front: any other tab reports when it comes to the front.
    private func tabsChanged() {
        refreshTitles()
        saveSession()
        if let selected { host?.tabNavigated(selected) }
    }

    /// What the menu shows of every tab changed.
    func reportMenuStates() {
        for tab in tabs { host?.reportMenuState(tab) }
    }

    /// Window View 1 to 5, in a new window or in place of `tab`'s, by a key the menu doesn't listen for (a command's
    /// second key).
    func openWindowView(slot: Int, inPlaceOf tab: MainWindowController? = nil) {
        host?.openWindowView(slot: slot, inPlaceOf: tab)
    }

    /// A window view by its id, in a new window: the Views window's Open.
    func openWindowView(id: String) {
        host?.openWindowView(id: id)
    }

    /// Save Window View…, from `tab`.
    func saveWindowView(from tab: MainWindowController) {
        host?.saveWindowView(from: tab)
    }

    /// What the menu shows of `tab` changed.
    func reportMenuState(_ tab: MainWindowController) {
        host?.reportMenuState(tab)
    }

    private func observeNativeGroup() {
        observations = []
        guard isMaterialized, let native = selected?.window?.tabGroup else { return }
        observations = [
            native.observe(\.windows) { [weak self] _, _ in
                Task { @MainActor in self?.host?.scheduleReconcile() }
            },
            native.observe(\.selectedWindow) { [weak self] _, _ in
                Task { @MainActor in self?.nativeSelectionChanged() }
            },
        ]
    }

    private func nativeSelectionChanged() {
        guard !isDestroyed, !isArranging, let tab = selected, tab !== lastSelected, !sendBack(from: tab) else {
            return
        }
        lastSelected = tab
        tabCameToFront(tab)
        saveSession()
        host?.tabNavigated(tab)
    }

    /// The tab bar's labels and tooltips, and what the Window menu calls each tab's window: its label. The window title
    /// stays the folder's name, which the toolbar shows.
    func refreshTitles() {
        let descriptions = tabs.map(\.tabDescription)
        let labels = ExplorerTabs.disambiguate(
            zip(tabs, descriptions).map { TabLabel(label: $1.label, kind: $1.kind, path: $0.shownFolderPath) },
            homePath: tabs.first?.trashHomePath ?? "",
            startupDiskName: tabs.first?.services.startupDisk.name ?? VolumePaths.defaultStartupDiskName)
        for (index, tab) in tabs.enumerated() {
            guard let window = tab.window else { continue }
            let label = tab.twoPaneLabel ?? labels[index].label
            // Only what changed: this runs for every tab each time one opens, and the tab bar redoes itself for a set.
            if window.tab.title != label { window.tab.title = label }
            if window.tab.toolTip != descriptions[index].tooltip { window.tab.toolTip = descriptions[index].tooltip }
            (window as? ExplorerTabWindow)?.windowsMenuTitle = label.isEmpty ? "File Trail" : MenuName.shortened(label)
        }
    }

    /// What the window keeps between launches: its tabs, the one in front and how it shows its folder, and its
    /// panels.
    func saveSession() {
        guard !isDestroyed, let host, let active = selected else { return }
        // What a window opened later starts from: the pane that is active, not always the first. The view of search
        // results isn't the front pane's but the one set last in any pane, written as it is set.
        let front = active.activePaneTab
        // A window doesn't take more tabs than it keeps (one the system drops on a full window is sent back out); a
        // launch folder added to a full restored window is the one way past it, and the cut is there for it.
        let openTabs = Array(tabs.prefix(AppPreferenceLimits.openTabsLimit).map(\.openTab))
        let activeTabIndex = min(AppPreferenceLimits.openTabsLimit - 1, tabs.firstIndex { $0 === active } ?? 0)
        let panels = session.panels
        host.store.updateWindow(recordID) {
            panels.write(to: &$0)
            $0.openTabs = openTabs
            $0.activeTabIndex = activeTabIndex
            $0.lastVisitedPath = front.path
            $0.lastVisitedFavoritePath = front.favoritePath
            $0.treeRootPath = front.treeRootPath
            $0.viewMode = front.viewMode
            $0.sortBy = front.sortBy
            $0.sortDirection = front.sortDirection
            $0.includeHidden = front.includeHidden
            $0.foldersFirst = front.foldersFirst
            $0.favoritesExpanded = front.favoritesExpanded
            $0.locationsExpanded = front.locationsExpanded
        }
    }
}
