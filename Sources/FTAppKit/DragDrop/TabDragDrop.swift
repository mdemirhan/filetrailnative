// A tab's drags out (the system file drag, its images and its end, the items other apps took away) and the drags over
// it (the targets, move or copy by the disks and the keys, the highlights, springing folders, the tree's hover expand,
// the drop). AppKit's dragging callbacks say when a drag came, left and ended; `draggingSequenceNumber` tells one drag
// from the next.
import AppKit
import FTFileSystem
import FTFoundation
import FTOperations

@MainActor
final class TabDragDrop {
    /// The drag of the app's own items going on, from the window it started in.
    struct OwnDrag {
        let session: DragSession
        let windowNumber: Int
        /// The tab it came from.
        weak var tab: MainWindowController?
        /// The pane of that tab it came from.
        weak var pane: BrowserPane? = nil
        /// What it put on the pasteboard: its items, then the sidecars folded into them that go wholly with them
        /// (`sidecarsOut`), which another app takes as items; empty for its items alone.
        var sidecarsOnPasteboard: [String] = []
    }

    /// Where a drop goes, as the drag-overs and the drop work it out.
    struct Target: Equatable {
        var surface: DropTargetSurface
        var path: String
        var supportsMove: Bool
        var isSelected = false
        /// The tree selects the target after the drop (a folder of the tree or a favorite, not a location).
        var selectsInTree = false
        /// The list of the tab's other pane, not the one the app's own drag came from.
        var isAnotherList = false
    }

    /// The app's own drag, while it lasts (one at a time).
    static var ownDrag: OwnDrag?
    /// Operations started by a drop from another app: told quietly when they land in the folder on screen.
    static var externalDropOperations: Set<String> = []
    /// Drops from another app waiting in the review: they join `externalDropOperations` when they start.
    static var externalDropAnalyses: Set<String> = []
    /// What the drop asks the disks (injectable for tests).
    static var readDiskIds: @Sendable ([String]) -> [Int64?] = { SystemActions.diskIds(paths: $0) }
    /// Brings the window forward for a question or a result about a drop from another app or another window, when it
    /// isn't in front (injectable for tests).
    static var bringForward: (NSWindow?) -> Void = { window in
        guard needsBringingForward(appActive: NSApp.isActive, windowIsKey: window?.isKeyWindow == true) else { return }
        Task { _ = await FileDrag.bringToFront(window) }
    }
    static func needsBringingForward(appActive: Bool, windowIsKey: Bool) -> Bool { !(appActive && windowIsKey) }
    /// The modifier keys held now.
    static var modifiers: () -> NSEvent.ModifierFlags = { NSEvent.modifierFlags }
    /// Whether a drag is still held anywhere over the window (injectable for tests). Only the list, the grid and the
    /// sidebar hear drag-overs from AppKit, so this looks at the pointer and the button.
    static var dragIsHeldOver: (NSWindow?) -> Bool = { window in
        guard let window, window.isVisible else { return false }
        return NSEvent.pressedMouseButtons & 1 != 0 && window.frame.contains(NSEvent.mouseLocation)
    }

    /// Whether a drag that was over the window just now was let go there: the button is up, with the pointer still over
    /// it (injectable for tests).
    static var dragWasLetGoOver: (NSWindow?) -> Bool = { window in
        guard let window, window.isVisible else { return false }
        return NSEvent.pressedMouseButtons & 1 == 0 && window.frame.contains(NSEvent.mouseLocation)
    }

    /// Another app's drag is taken to be gone when its drag-overs stop this long.
    private static let externalDragGoneMs = 400.0
    /// How long a drop with no keys held waits for the disks (settable for tests).
    static var diskAnswerWaitMs = DragTimings.diskAnswerWaitMs

    /// The timers of the drag-overs, the tree's hover expand and the looks for items dragged away (a test's own clock
    /// in tests).
    var timers: any TimerScheduling = TaskTimerScheduler()
    /// The time of a drag-over, in milliseconds, for the spring's hold (a test's own clock in tests).
    var now: () -> Double = { Date().timeIntervalSince1970 * 1000 }

    private(set) weak var tab: MainWindowController?
    private var external: (sequence: Int, session: DragSession?)?
    private var spring = SpringHold()
    /// Where the tab was before the drag's first spring in it, and whether a folder opened.
    /// Where a drag that sprang left the tab, from the first folder it asked for. `arrived`: one is on screen, so the
    /// background takes the drag's drop.
    private var springStart: (sequence: Int, place: MainWindowController.TabPlace, arrived: Bool, pane: BrowserPane)?
    /// The pane whose list the drag is over now; the active pane when none has said.
    weak var paneUnderDrag: BrowserPane?
    private var listPane: BrowserPane? { paneUnderDrag ?? tab?.activePane }
    /// Spring reads not back yet (`opening`): a drag can end with one on its way.
    private(set) var springsOpening = 0
    private var externalGone: TimerToken?
    private var quiet: TimerToken?
    private var hoverExpand: (path: String, timer: TimerToken)?
    private var refusedDropToastSequence: Int?
    /// What the disks have said about one drag's folders: asked again for each drag.
    private var disks: (session: DragSession, answers: DiskAnswers)?

    init(tab: MainWindowController) {
        self.tab = tab
    }

    /// A window is blocked for drags: a write runs (here or in another window), a sheet, a dialog drawn in the window
    /// or a copy and paste dialog is open, or the toolbar is being customized.
    var isBlocked: Bool {
        guard let tab else { return true }
        return tab.isWriteLocked || tab.window?.attachedSheet != nil || tab.isDialogOpen
            || CopyPasteDialogs.isOpen(in: tab.window) || tab.isCustomizingToolbar
    }

    // MARK: Drag out

    /// A press on an item moved far enough: a system drag of the items it carries starts.
    /// While a write runs it doesn't, and a toast says why; the gesture is taken either way.
    func beginDrag(_ entries: [DirectoryEntry], event: NSEvent, from view: NSView) -> Bool {
        guard let tab, let window = tab.window, !entries.isEmpty else { return false }
        if let refusal = busyRefusal(drop: false) {
            _ = NotificationOverlay.push(.info, title: refusal, in: window)
            return true
        }
        guard !isBlocked, let session = makeSession(entries) else { return false }
        let paths = session.sourceItems.map(\.path)
        // Another app takes what the pasteboard names: the sidecars the pane folds into the pictures go there too.
        let sidecars = Self.sidecarsOut(of: paths, foldedIn: tab.activePane)
        var images: [FileDragImage] = []
        var source = view
        if let placed = tab.activePane.content.dragPlacements(for: paths) {
            source = placed.view
            images = FileDragImages.measure(paths, placements: placed.placements)
        }
        let directories = Self.dragDirectories(session.sourceItems) + sidecars.map { _ in false }
        // The pictures the view on screen holds: the Icons view's or the Previews view's.
        let store = (tab.activePane.content.pane as? IconViewController)?.thumbnailStore ?? IconThumbnails.store
        let thumbnails = Self.dragThumbnails(paths, images: images) {
            store.loadedPicture(forPath: $0)?.image
        }
        Self.ownDrag = OwnDrag(
            session: session, windowNumber: window.windowNumber, tab: tab, pane: tab.activePane,
            sidecarsOnPasteboard: sidecars)
        tab.holdFolderChanges(.drag, true)
        // The sidecars go along unseen, after the items, as the items past the first few do.
        let carried = paths + sidecars
        let started = FileDrag.start(
            from: source, event: event, paths: carried, directories: directories, images: images,
            thumbnails: thumbnails
        ) { [weak self] operation, over in
            self?.ownDragEnded(paths: carried, operation: operation, over: over)
        }
        if !started {
            Self.ownDrag = nil
            tab.holdFolderChanges(.drag, false)
        }
        return started
    }

    /// Which dragged items go on the pasteboard as folders: folders as the disk has them, a link to one and an app
    /// or package among them.
    static func dragDirectories(_ items: [DragItem]) -> [Bool] {
        items.map { $0.kind == .directory || $0.kind == .symlinkDirectory || $0.kind == .bundle }
    }

    /// The Quick Look pictures the dragged items show (Icons view), by their place among `paths`; the others are
    /// drawn with their file icons.
    static func dragThumbnails(
        _ paths: [String], images: [FileDragImage], loaded: (String) -> NSImage?
    ) -> [Int: NSImage] {
        var thumbnails: [Int: NSImage] = [:]
        for image in images where image.thumbnail && paths.indices.contains(image.index) {
            if let picture = loaded(paths[image.index]) { thumbnails[image.index] = picture }
        }
        return thumbnails
    }

    /// The session of a drag of `entries` from the list: the search results' own surface, or the folder's.
    private func makeSession(_ entries: [DirectoryEntry]) -> DragSession? {
        guard let tab, let lead = entries.first else { return nil }
        var kinds: [PathBox: FTFoundation.EntryKind] = [:]
        for entry in entries { kinds[PathBox(entry.path)] = entry.kind.rules }
        return DragRules.session(
            sourceSurface: tab.searchRootPath != nil ? .search : .content, draggedPath: lead.path,
            selectedPathsInViewOrder: entries.map(\.path), kindOf: { kinds[PathBox($0)] })
    }

    /// The app's own drag ended. Dropped elsewhere with a move or a delete (the Dock's Trash), the
    /// items another app took are looked for; a drag that ended without a drop in this tab (one on
    /// another window included) brings the tab back from the folders it sprang into. A drop here has
    /// let go of where the tab was already.
    func ownDragEnded(paths: [String], operation: FileDragEnd, over: FileDragEndedOver) {
        Self.ownDrag = nil
        tab?.holdFolderChanges(.drag, false)
        clearTargets()
        restoreSprings()
        disks = nil
        if Self.looksForDraggedAway(operation, over: over) {
            checkDraggedAway(paths, intoTrash: operation == .delete, after: DragTimings.draggedAwayChecksMs)
        }
    }

    /// Whether a drag that ended this way may have left its items with another app: one dropped elsewhere with a move or
    /// a delete.
    static func looksForDraggedAway(_ operation: FileDragEnd, over: FileDragEndedOver) -> Bool {
        over == .elsewhere && (operation == .move || operation == .delete)
    }

    /// Asks the disk which dragged items are gone, after each wait in turn; gone ones are told at
    /// once and not asked about again. Each drag is followed on its own, however many end meanwhile, until the tab goes.
    func checkDraggedAway(_ paths: [String], intoTrash: Bool, after waits: [Double]) {
        guard let wait = waits.first, !paths.isEmpty else { return }
        _ = timers.schedule(after: wait / 1000) { [weak self] in
            guard let self else { return }
            let found = FileDrag.findDraggedAway(paths, intoTrash: intoTrash)
            if !found.gone.isEmpty { self.draggedAway(found.gone, cleared: found.cleared, intoTrash: intoTrash) }
            let gone = Set(found.gone.map(PathBox.init))
            let remaining = paths.filter { !gone.contains(PathBox($0)) }
            self.checkDraggedAway(remaining, intoTrash: intoTrash, after: Array(waits.dropFirst()))
        }
    }

    /// Items dragged away to another app: the clipboard lets go of the items, each on its own, naming the cut ones
    /// in a notification, every window forgets their sizes and reads what they left again, and the search results
    /// on screen that listed them let go of them.
    func draggedAway(_ gone: [String], cleared: [String], intoTrash: Bool) {
        guard let tab else { return }
        let clipboard = tab.services.clipboard
        let before = clipboard.contents
        let followed = ClipboardRules.followThroughRemoval(before, gone)
        clipboard.followKept { ClipboardRules.followThroughRemoval($0, gone) }
        if followed != before {
            clipboard.set(followed, follows: before.capturedAt, from: tab.windowID)
            tab.clipboardChanged()
            CutItemsLeftNotice.show(from: before, to: followed, in: tab.window)
        }
        let tabs = (NSApp.delegate as? AppDelegate)?.explorerWindows?.allTabs ?? [tab]
        for each in tabs {
            // Before a size order puts what left at the end: its place is kept for the arrow keys.
            each.content.keepOrderBeforeRemoval()
            each.folderSizes.forgetChangedSizes(cleared, intoTrash: intoTrash)
            each.reload(changedPaths: cleared)
        }
        let shown = tab.group?.selected ?? tab
        for pane in shown.panes { pane.searchStore?.applyWrite(SearchAfterWrite(draggedAway: gone)) }
    }

    // MARK: Drags over the tab

    /// The drag `info` carries: the app's own from this window, or one from another app (another window of the app
    /// included), its files read from its pasteboard once per drag. Nil for a drag of no files.
    func session(for info: any NSDraggingInfo) -> DragSession? {
        if let own = Self.ownDrag, info.draggingSource is FileDragSource, own.windowNumber == tab?.window?.windowNumber
        {
            external = nil
            return own.session
        }
        let sequence = info.draggingSequenceNumber
        if let external, external.sequence == sequence { return external.session }
        let read = DragPasteboard.draggedIn(DragPasteboard.read(info.draggingPasteboard))
        let made = externalSession(read.items.map { DragItem(path: $0.path, kind: $0.kind.rules) })
        external = (sequence, made)
        return made
    }

    private func externalSession(_ items: [DragItem]) -> DragSession? {
        guard let lead = items.first else { return nil }
        return DragSession(sourceSurface: .external, sourceItems: items, leadPath: lead.path, leadKind: lead.kind)
    }

    /// Whether the source offers a move: a drag from within the app always does, one from another app when its
    /// operation mask allows a move.
    private func offersMove(_ info: any NSDraggingInfo, _ session: DragSession) -> Bool {
        session.sourceSurface != .external || !info.draggingSourceOperationMask.intersection([.move, .generic]).isEmpty
    }

    /// The decision for a drop of `session` on `target`: the operation, or why not.
    func decide(
        _ session: DragSession?, target: Target?, offersMove: Bool, modifiers: NSEvent.ModifierFlags,
        answers: DiskAnswers? = nil
    ) -> (operation: DropOperation, refusal: DropRefusal?) {
        let option = modifiers.contains(.option)
        let command = modifiers.contains(.command)
        guard let session, let target else {
            return (
                .move,
                DragRules.validate(
                    session: session, blocked: isBlocked, targetSurface: .content, targetPath: nil,
                    targetSupportsMove: false)
            )
        }
        let same = onSameDisk(session, target.path, answers: answers)
        let operation = DragRules.allowedBySource(
            DragRules.operation(
                session.facts, targetPath: target.path, option: option, command: command, onSameDisk: same),
            offersMove: offersMove)
        let refusal = DragRules.validate(
            session: session, blocked: isBlocked, targetSurface: target.surface, targetPath: target.path,
            targetSupportsMove: target.supportsMove, targetIsSelected: target.isSelected, operation: operation)
        return (operation, refusal)
    }

    /// The cursor for a decision, as the source allows it.
    private func dragOperation(
        _ decision: (operation: DropOperation, refusal: DropRefusal?), _ info: any NSDraggingInfo
    )
        -> NSDragOperation
    {
        guard decision.refusal == nil else { return [] }
        let mask = info.draggingSourceOperationMask
        if decision.operation == .copy { return mask.contains(.copy) ? .copy : mask.intersection([.generic, .move]) }
        if mask.contains(.move) { return .move }
        return mask.contains(.generic) ? .generic : .copy
    }

    // MARK: The content pane

    /// The target of a drag over the content pane: a folder row (real folders take drops; an alias shows invalid),
    /// search results' included, or the folder on screen, which takes a drag from another app, and the app's own once
    /// it has sprung into it.
    func contentTarget(_ session: DragSession, entry: DirectoryEntry?) -> Target? {
        guard let pane = listPane else { return nil }
        let home = DiskPath.home.string
        let anotherList = fromTheOtherPane(session, into: pane)
        if let entry {
            let real = entry.kind == .directory && !entry.isSymlink
            return Target(
                surface: .content, path: entry.path,
                supportsMove: real && !Paths.isInsideTrash(entry.path, homePath: home),
                isSelected: session.facts.sourcePaths.contains { samePath($0, entry.path) }, isAnotherList: anotherList)
        }
        // Search results have no background to drop on.
        guard pane.searchRootPath == nil else { return nil }
        let folder = pane.shownFolderPath
        guard !folder.isEmpty, session.sourceSurface == .external || springOpenedHere(session, in: pane) || anotherList
        else { return nil }
        return Target(
            surface: .content, path: folder, supportsMove: !Paths.isInsideTrash(folder, homePath: home),
            isAnotherList: anotherList)
    }

    /// The app's own drag came from the tab's other pane: that pane's list takes it on its background too.
    private func fromTheOtherPane(_ session: DragSession, into pane: BrowserPane) -> Bool {
        guard let own = Self.ownDrag, own.session === session, own.tab === tab, let source = own.pane else {
            return false
        }
        return source !== pane
    }

    private func springOpenedHere(_ session: DragSession, in pane: BrowserPane) -> Bool {
        guard let start = springStart, start.pane === pane, let own = Self.ownDrag, own.session === session else {
            return false
        }
        return start.arrived
    }

    /// A drag-over of the content pane, at the entry under it (nil: a file or empty space).
    func contentDragUpdated(_ info: any NSDraggingInfo, entry: DirectoryEntry?) -> NSDragOperation {
        guard let pane = listPane else { return [] }
        noteDragOver()
        clearTreeTarget()
        // The other pane's list lets go of what it showed for the drag.
        for other in tab?.panes ?? [] where other !== pane { other.content.setDropTarget(nil, nil, background: nil) }
        let content = pane.content
        let session = session(for: info)
        guard let session else {
            content.setDropTarget(nil, nil, background: nil)
            return []
        }
        let target = contentTarget(session, entry: entry)
        let decision = decide(
            session, target: target, offersMove: offersMove(info, session), modifiers: Self.modifiers())
        let state: DropTargetState? = target.map { _ in decision.refusal == nil ? .valid : .invalid }
        if let entry, let target {
            let point = info.draggingLocation
            let step = spring.over(
                entry.path,
                canSpring: canSpring(session, into: entry, target: target, refusal: decision.refusal),
                at: (Double(point.x), Double(point.y)), now: now())
            switch step {
            case .idle: content.setDropTarget(entry.path, state, background: nil)
            case .warning: content.setDropTarget(entry.path, .springing, background: nil)
            case .open(let path):
                content.setDropTarget(nil, nil, background: nil)
                springOpen(path, sequence: info.draggingSequenceNumber)
            }
        } else {
            spring.reset()
            content.setDropTarget(nil, nil, background: target == nil ? nil : state)
        }
        return dragOperation(decision, info)
    }

    /// Whether a drag resting on the folder `entry` opens it: one that takes the drop and isn't the folder on screen,
    /// and never while the tab shows search results, whatever the drag came from, nor while the pane's Viewer has edits
    /// not saved, which going there would ask about in the middle of the drag.
    func canSpring(_ session: DragSession, into entry: DirectoryEntry, target: Target, refusal: DropRefusal?) -> Bool {
        guard let pane = listPane, pane.searchRootPath == nil, pane.viewer?.isDirty != true else { return false }
        return refusal == nil && target.supportsMove && !isBlocked && !samePath(entry.path, pane.folderPath)
            && session.sourceSurface != .search
    }

    /// Opens the folder a drag rests on in the tab, noting first where the tab was.
    func springOpen(_ path: String, sequence: Int) {
        guard let tab, let pane = listPane else { return }
        if springStart?.sequence != sequence {
            springStart = (sequence, pane.place, false, pane)
        }
        springsOpening += 1
        Task { [weak self] in
            // A drag that ended before this began has already sent the tab back.
            if self?.springStart?.sequence == sequence {
                let opened = await pane.navigate(to: path, cause: .command)
                withExtendedLifetime(tab) {}
                if opened, self?.springStart?.sequence == sequence { self?.springStart?.arrived = true }
            }
            self?.springsOpening -= 1
        }
    }

    /// A drag that sprang into folders ended without a drop in the app: the tab goes back where it was, overtaking a
    /// read still on its way.
    private func restoreSprings() {
        guard let start = springStart, let tab else { return }
        springStart = nil
        let pane = start.pane
        guard
            springsOpening > 0 || !samePath(pane.folderPath, start.place.path)
                || pane.navigationHistory != start.place.history
        else { return }
        Task {
            await pane.comeBack(to: start.place)
            withExtendedLifetime(tab) {}
        }
    }

    /// Drag-overs of another app's drag stopped. Held over a part of the window that hears
    /// none (the path bar, the toolbar, the Info panel), it is still there; otherwise it left the window, was let go or
    /// was cancelled. AppKit tells no destination of that; one that was dropped here has let go of where the tab was
    /// already.
    private func settleExternalDrag() {
        let sprung = springStart != nil && external?.sequence == springStart?.sequence
        if Self.dragIsHeldOver(tab?.window) {
            if sprung || (isBlocked && external?.session != nil) { armExternalGone() }
            return
        }
        tellDropRefusedIfLetGo()
        if sprung { restoreSprings() }
    }

    /// The drag was let go over the content pane.
    func contentPerformDrop(_ info: any NSDraggingInfo, entry: DirectoryEntry?) -> Bool {
        let session = session(for: info)
        let target = session.flatMap { contentTarget($0, entry: entry) }
        // The pane that takes a drop becomes the active one: what arrives is selected there, and the keys act on it.
        if target != nil, let tab, let pane = listPane {
            tab.activate(pane)
            pane.content.focusList()
        }
        return drop(info, session: session, target: target)
    }

    // MARK: The sidebar

    /// The target of a drag over a sidebar row: a folder of the tree (not an alias), a favorite or a location (not
    /// the Trash); nothing inside the Trash.
    func sidebarTarget(_ row: SidebarRowState?) -> Target? {
        guard let row, let path = row.item.path, row.item.kind != .favoritesRoot, row.item.kind != .locationsRoot
        else { return nil }
        let home = DiskPath.home.string
        let trash = Paths.isInsideTrash(path, homePath: home)
        switch row.item.kind {
        case .filesystem:
            return Target(
                surface: .tree, path: path, supportsMove: !row.item.isSymlink && !trash, selectsInTree: true)
        case .favorite:
            return Target(surface: .favorite, path: path, supportsMove: !trash, selectsInTree: true)
        default:
            return Target(surface: .favorite, path: path, supportsMove: !trash)
        }
    }

    func sidebarDragUpdated(_ info: any NSDraggingInfo, row: SidebarRowState?) -> NSDragOperation {
        guard let tab else { return [] }
        noteDragOver()
        let session = session(for: info)
        let target = sidebarTarget(row)
        guard let session, let target, let path = row?.item.path else {
            tab.sidebarController.dropStates = [:]
            cancelHoverExpand()
            return []
        }
        let decision = decide(
            session, target: target, offersMove: offersMove(info, session), modifiers: Self.modifiers())
        tab.sidebarController.dropStates = [DiskPath(path): decision.refusal == nil ? .valid : .invalid]
        if let row, decision.refusal == nil, row.subview == .tree, row.item.kind == .filesystem, row.item.canExpand,
            !row.item.expanded, !row.item.loading, !row.item.isSymlink
        {
            hoverExpand(path)
        } else {
            cancelHoverExpand()
        }
        return dragOperation(decision, info)
    }

    func sidebarPerformDrop(_ info: any NSDraggingInfo, row: SidebarRowState) -> Bool {
        drop(info, session: session(for: info), target: sidebarTarget(row))
    }

    /// A folder of the tree held under a valid drag for 700 ms expands; another row starts the wait again.
    private func hoverExpand(_ path: String) {
        if let hoverExpand, samePath(hoverExpand.path, path) { return }
        cancelHoverExpand()
        let timer = timers.schedule(after: DragTimings.treeHoverExpandMs / 1000) { [weak self] in
            guard let self, let tab = self.tab else { return }
            self.hoverExpand = nil
            tab.sidebarController.model.toggle(path)
        }
        hoverExpand = (path, timer)
    }

    private func cancelHoverExpand() {
        hoverExpand?.timer.cancel()
        hoverExpand = nil
    }

    // MARK: Leaving and dropping

    /// Drag-overs keep coming while a drag is over the tab; 300 ms without one, it has left (or ended), and the
    /// targets show nothing.
    private func noteDragOver() {
        quiet?.cancel()
        quiet = timers.schedule(after: DragTimings.dropTargetsQuietMs / 1000) { [weak self] in self?.clearTargets() }
        armExternalGone()
    }

    private func armExternalGone() {
        externalGone?.cancel()
        externalGone = timers.schedule(after: Self.externalDragGoneMs / 1000) { [weak self] in
            self?.settleExternalDrag()
        }
    }

    /// AppKit asks for no drop whose last answer was none: it says the drag left, when the button comes up too.
    func dragExited() {
        clearTargets()
        tellDropRefusedIfLetGo()
    }

    /// A drag from another app was let go over the window while a write holds it: a view hears nothing more of a drop
    /// it refused, so the refusal is told now. Not for a drag that only passes over.
    private func tellDropRefusedIfLetGo() {
        guard let external, external.session != nil, isBlocked, Self.dragWasLetGoOver(tab?.window) else { return }
        tellDropRefused(sequence: external.sequence)
    }

    /// `tellDropRefused`: why the drop isn't taken, once for each drag.
    private func tellDropRefused(sequence: Int) {
        guard refusedDropToastSequence != sequence, let refusal = busyRefusal(drop: true) else { return }
        refusedDropToastSequence = sequence
        _ = NotificationOverlay.push(.info, title: refusal, in: tab?.window)
    }

    func clearTargets() {
        quiet?.cancel()
        quiet = nil
        spring.reset()
        for pane in tab?.panes ?? [] { pane.content.setDropTarget(nil, nil, background: nil) }
        clearTreeTarget()
    }

    /// `clearTreeTarget`: the sidebar's folder the drag was over shows nothing, and doesn't open. The sidebar says
    /// nothing when a drag moves on from it to the list or the grid, whose drag-overs would keep off the quiet time.
    private func clearTreeTarget() {
        cancelHoverExpand()
        if tab?.sidebarController.dropStates.isEmpty == false { tab?.sidebarController.dropStates = [:] }
    }

    /// Why a drag doesn't start, or a drop from another app isn't taken, while an operation runs; nil when none
    /// runs.
    func busyRefusal(drop: Bool) -> String? {
        guard let tab, let group = tab.group, let operations = AppWriteOperations.current else { return nil }
        let session = operations.session(for: group)
        if let card = session.card {
            return ClipboardTexts.dragRefusedWhileBusy(
                action: card.action, currentSourcePath: card.currentSourcePath, drop: drop)
        }
        if let foreign = session.foreign {
            return ClipboardTexts.dragRefusedWhileBusy(
                action: foreign.action, currentSourcePath: foreign.currentSourcePath, drop: drop)
        }
        return nil
    }

    /// A drop: checked again, then a copy or a move through the paste's flow. Without ⌥ or ⌘, a drop whose disks
    /// haven't answered waits up to 1.5 s for them, and is refused if they still haven't.
    func drop(_ info: any NSDraggingInfo, session: DragSession?, target: Target?) -> Bool {
        let offers = session.map { offersMove(info, $0) } ?? true
        return drop(
            session: session, target: target, offersMove: offers, modifiers: Self.modifiers(),
            sequence: info.draggingSequenceNumber)
    }

    @discardableResult
    func drop(
        session: DragSession?, target: Target?, offersMove: Bool, modifiers: NSEvent.ModifierFlags, sequence: Int
    ) -> Bool {
        clearTargets()
        guard tab != nil else { return false }
        // The drag ends with its drop: the drop keeps its own hold on what the disks have said, and are still to say.
        let answers = session.map(diskAnswers)
        disks = nil
        let decision = decide(
            session, target: target, offersMove: offersMove, modifiers: modifiers, answers: answers)
        if decision.refusal == .blocked, session?.sourceSurface == .external { tellDropRefused(sequence: sequence) }
        guard let read = session, let target, decision.refusal == nil else { return false }
        if springStart?.sequence == sequence { springStart = nil }
        // A drag taken here is over, and its own write's card is no refusal of it.
        if external?.sequence == sequence {
            external = nil
            externalGone?.cancel()
            externalGone = nil
        }
        // Asked now: the app's own drag is over once dropped. Its sidecars are those the pane it came from folds, not
        // what a pane of this window would say, which may show the folder otherwise, or search results.
        let onPasteboard = Self.ownDrag?.sidecarsOnPasteboard ?? []
        let fromApp = Self.carriesSidecars(read, own: Self.ownDrag?.session, onPasteboard: onPasteboard)
        let session = fromApp ? Self.draggedItems(read, onPasteboard: onPasteboard) : read
        let sidecars =
            fromApp
            ? Self.ownDrag?.pane.map { Self.draggedSidecars(of: session.facts.sourcePaths, foldedIn: $0) } : nil
        let waitsForDisks =
            !modifiers.contains(.option) && !modifiers.contains(.command)
            && onSameDisk(session, target.path, answers: answers) == nil
        Task { [weak self] in
            guard let self else { return }
            var operation = decision.operation
            if waitsForDisks {
                guard let answered = await self.waitForDisks(session, target.path, answers: answers) else {
                    self.couldNotDrop(external: session.sourceSurface == .external)
                    return
                }
                operation = DragRules.allowedBySource(answered ? .move : .copy, offersMove: offersMove)
                // A move into the items' own folder is dropped silently.
                guard
                    DragRules.validate(
                        session: session, blocked: self.isBlocked, targetSurface: target.surface,
                        targetPath: target.path, targetSupportsMove: target.supportsMove,
                        targetIsSelected: target.isSelected, operation: operation) == nil
                else { return }
            }
            await self.start(
                session, target: target, operation: operation, carriesSidecars: fromApp, sidecars: sidecars)
        }
        return true
    }

    /// Whether a drop takes the sidecars the pane it came from folds into its pictures: the app's own drag does, from
    /// this window or another (`own`, the drag the app is making, with the same items, and on the pasteboard the
    /// sidecars it put there after them); one from another app (Finder) is the items it names.
    static func carriesSidecars(_ session: DragSession, own: DragSession?, onPasteboard: [String] = []) -> Bool {
        guard session.sourceSurface == .external else { return true }
        guard let own else { return false }
        let mine = own.facts.sourcePaths + onPasteboard
        let dropped = session.facts.sourcePaths
        return mine.count == dropped.count && zip(mine, dropped).allSatisfy { DiskPath($0) == DiskPath($1) }
    }

    /// The app's own drag as another window of it reads it from the pasteboard: its items, without the sidecars put
    /// after them for other apps (`onPasteboard`), which the drop takes from the pane they came from, as a drop on its
    /// own window does, so none is taken twice and a shared one a picture left behind keeps is copied.
    static func draggedItems(_ session: DragSession, onPasteboard: [String]) -> DragSession {
        guard session.sourceSurface == .external, !onPasteboard.isEmpty, session.sourceItems.count > onPasteboard.count
        else { return session }
        let items = Array(session.sourceItems.dropLast(onPasteboard.count))
        return DragSession(
            sourceSurface: session.sourceSurface, sourceItems: items, leadPath: session.leadPath,
            leadKind: session.leadKind)
    }

    /// The sidecars a drag out of the app puts on the pasteboard after its items: those the pane it comes from folds
    /// into the pictures among `paths` (`sidecars(of:foldedIn:)`) that go wholly with them. One a picture left behind
    /// shares stays off it: another app can only move or copy what it is given, and moved, the picture left would lose
    /// it.
    static func sidecarsOut(of paths: [String], foldedIn pane: BrowserPane) -> [String] {
        let dragged = draggedSidecars(of: paths, foldedIn: pane)
        return dragged.carried.filter { dragged.movedWhole.contains(DiskPath($0)) }
    }

    /// The sidecars the pane a drag came from folds into the pictures among `paths`: from search results as their own
    /// choice folds them, whatever folders they are in; from a folder those of its own items; none from a pane that
    /// shows them as files or shows another folder.
    static func sidecars(of paths: [String], foldedIn pane: BrowserPane) -> [String] {
        let content = pane.content
        guard content.foldsSidecars else { return [] }
        if pane.showsSearchResults { return content.sidecarsCarried(with: paths, onlyWhenAllGo: false).map(\.path) }
        let shown = paths.filter { NameKeys.pathsMatchIgnoringEncoding(NodePath.dirname($0), content.folderPath) }
        guard !shown.isEmpty else { return [] }
        return content.sidecarsCarried(with: shown, onlyWhenAllGo: false).map(\.path)
    }

    /// The sidecars a drag's pictures take from the pane it came from (`sidecars(of:foldedIn:)`), and those of them
    /// that go wholly with the pictures dragged: a move copies the others, which a picture left behind shares.
    struct DraggedSidecars: Equatable {
        var carried: [String]
        var movedWhole: Set<DiskPath>
    }

    static func draggedSidecars(of paths: [String], foldedIn pane: BrowserPane) -> DraggedSidecars {
        let carried = sidecars(of: paths, foldedIn: pane)
        guard !carried.isEmpty else { return DraggedSidecars(carried: [], movedWhole: []) }
        // Search results' pictures are in folders of their own; a folder's are its items.
        let shown =
            pane.showsSearchResults
            ? paths
            : paths.filter { NameKeys.pathsMatchIgnoringEncoding(NodePath.dirname($0), pane.content.folderPath) }
        let whole = pane.content.sidecarsCarried(with: shown, onlyWhenAllGo: true).map { DiskPath($0.path) }
        return DraggedSidecars(carried: carried, movedWhole: Set(whole))
    }

    /// A copy or move to the target through the paste's flow, with the tree's target selected after it. The destination
    /// is checked first: only a real folder takes a drop, so a favorite that links to one refuses it (an accepted risk:
    /// the drop showed as taken). `sidecars`: those the pane the app's own drag came from folds into its pictures,
    /// taken with them (a move copies one a picture left behind shares); nil when that pane is gone, the window then
    /// asking its own panes (`carriesSidecars`).
    private func start(
        _ session: DragSession, target: Target, operation: DropOperation, carriesSidecars: Bool,
        sidecars: DraggedSidecars? = nil
    ) async {
        guard let tab, let actions = tab.writeActions else { return }
        let action: WriteOperationAction = operation == .copy ? .copyTo : .moveTo
        let outcome: CopyLikeOutcome
        if actions.refuseWhileBusy(.operation(action)) {
            outcome = .cancelled
        } else if let message = await Self.destinationRefusal(target.path, tab.services.directoryService) {
            actions.dialogs.showRefusal(.operation(action), message: message, in: tab.window)
            outcome = .blocked(message: message)
        } else {
            if target.selectsInTree { actions.session.pendingTreeSelectionPath = target.path }
            var mode: FTOperations.CopyPasteMode = operation == .copy ? .copy : .cut
            var sources = session.facts.sourcePaths
            var cutSources: [String]?
            if let sidecars {
                (mode, sources, cutSources) = WindowWriteActions.withCarriedSidecars(
                    mode: mode, sources: sources, cutSources: nil, carried: sidecars.carried,
                    movedWhole: sidecars.movedWhole, destination: target.path)
            }
            // Asked again: a write may have started here while the destination was looked at.
            outcome = await actions.copyLike(
                mode: mode, sources: sources, destination: target.path, action: action, cutSources: cutSources,
                initiator: .dragDrop, carriesSidecars: carriesSidecars && sidecars == nil)
            // A drop that didn't start leaves the tree nothing to select when the next write ends.
            switch outcome {
            case .blocked, .error, .cancelled:
                if target.selectsInTree { actions.session.pendingTreeSelectionPath = nil }
            case .queued, .review:
                break
            }
        }
        switch outcome {
        case .queued(let operationId):
            if session.sourceSurface == .external { Self.externalDropOperations.insert(operationId) }
        case .review(let report):
            if session.sourceSurface == .external { Self.externalDropAnalyses.insert(report.analysisId) }
            actions.reviewIfAsked(outcome, action: action)
            fallthrough
        default:
            // A question or an error about a drop from another app brings the window forward.
            if session.sourceSurface == .external { Self.bringForward(tab.window) }
        }
    }

    /// Why `path` can't take a drop (not a folder, or a link to one), or nil.
    static func destinationRefusal(_ path: String, _ service: DirectoryService) async -> String? {
        let item = await service.itemProperties(path: path)
        return item.kind != .directory || item.isSymlink ? "Destination must be an existing folder." : nil
    }

    // MARK: Disks

    /// What the disks have said about one drag's folders: `.some(nil)` for a path that can't be read.
    @MainActor
    final class DiskAnswers {
        fileprivate var ids: [PathBox: Int64?] = [:]
        fileprivate var asking: Set<PathBox> = []
    }

    /// The answers of `session`'s drag: a new drag starts with none, so each one asks the disks again.
    private func diskAnswers(_ session: DragSession) -> DiskAnswers {
        if let disks, disks.session === session { return disks.answers }
        let answers = DiskAnswers()
        disks = (session, answers)
        return answers
    }

    /// Whether the items and the target are on one disk, as far as the disks have answered for this drag; asks them
    /// otherwise.
    func onSameDisk(_ session: DragSession, _ target: String, answers: DiskAnswers? = nil) -> Bool? {
        let answers = answers ?? diskAnswers(session)
        let paths = session.facts.folderPaths + [target]
        let missing = paths.filter { answers.ids[PathBox($0)] == nil }
        if !missing.isEmpty { askDisks(missing, into: answers) }
        return DragRules.onSameDisk(sourceFolderPaths: session.facts.folderPaths, targetPath: target) {
            answers.ids[PathBox($0)]
        }
    }

    private func askDisks(_ paths: [String], into answers: DiskAnswers) {
        let asking = paths.filter { answers.asking.insert(PathBox($0)).inserted }
        guard !asking.isEmpty else { return }
        let read = Self.readDiskIds
        Task.detached {
            let ids = await BlockingWork.run { read(asking) }
            await MainActor.run {
                for (path, id) in zip(asking, ids) {
                    answers.ids[PathBox(path)] = .some(id)
                    answers.asking.remove(PathBox(path))
                }
            }
        }
    }

    /// Waits up to 1.5 s for the disks; nil when one didn't answer or can't be read.
    private func waitForDisks(_ session: DragSession, _ target: String, answers: DiskAnswers?) async -> Bool? {
        let deadline = Date().addingTimeInterval(Self.diskAnswerWaitMs / 1000)
        while Date() < deadline {
            if let same = onSameDisk(session, target, answers: answers) { return same }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        return onSameDisk(session, target, answers: answers)
    }

    /// `Couldn’t Drop`.
    private func couldNotDrop(external: Bool) {
        guard let tab else { return }
        tab.writeActions?.dialogs.show(
            "Couldn\u{2019}t Drop",
            "A disk didn\u{2019}t answer in time or couldn\u{2019}t be read, so File Trail couldn\u{2019}t tell whether to move or copy the items. Nothing was moved or copied.",
            tab.window)
        if external { Self.bringForward(tab.window) }
    }
}
