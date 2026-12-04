// Tag keys: Tag Key 1 to 5 put the tag Settings gave them on the selected items, or on the file a viewer shows, and
// never take it off; Remove All Tags takes every tag off them the same way
import AppKit
import FTFileSystem
import FTFoundation
import FTOperations

extension MainWindowController {
    /// The key of a tag key, or the tag key chosen in the command palette: its tag goes on the selected items in the
    /// active pane's list, or on the file the viewer with the keyboard shows, added to those without it, as one Undo.
    /// The next item shown is selected after it when Settings says so, and whatever it says when the bar's filters come
    /// to hide what was tagged. Nothing to act on, or no tag, beeps; another operation running is said, as for every
    /// change of tags. True when `command` is a tag key.
    @discardableResult
    func pressTagKey(_ command: ShortcutCommandID) -> Bool {
        guard TagKeys.slot(of: command) != nil else { return false }
        guard let saved = TagKeys.tag(of: command, in: preferences.tagKeysInUse(colorNames: tagColorNames())) else {
            NSSound.beep()
            return true
        }
        changeTagsByKey(.add(FinderTag(name: saved.name, color: FinderTagColor(rawValue: saved.color))))
        return true
    }

    /// File ▸ Remove All Tags, its key or the palette: every tag comes off the selected items, or off the file the
    /// viewer with the keyboard shows, as a tag key changes them: one Undo, and the next file shown after it when the
    /// viewer's setting says so.
    func removeAllTagsByKey() {
        changeTagsByKey(.removeAll)
    }

    /// A tag key's change, or Remove All Tags: written on what the key acts on (`tagKeyTarget`), behind this window's
    /// last one. Nothing to act on beeps; another operation running is said, as for every change of tags.
    private func changeTagsByKey(_ change: TagsChange) {
        guard let target = tagKeyTarget() else {
            NSSound.beep()
            return
        }
        // A press while this window's last tag key is still being written waits behind it, as the choices made in
        // Tags… do; another operation running is said now.
        if tagKeyWriting == nil, let actions = writeActions, actions.refuseWhileBusy(.operation(.changeTags)) {
            return
        }
        // The viewer's own setting (its ⋯ menu): a list keeps its selection, as a key that changes tags elsewhere does.
        let movesOn = preferences.selectNextAfterTagKey && target.inViewer
        if movesOn { showNext(after: target, orBefore: false) }
        let previous = tagKeyWriting
        let coordinator = contextMenus
        let write = Task { @MainActor [weak self] in
            await previous?.value
            let run = await coordinator.writeTagKey(change, paths: target.paths)
            guard let self, let run, !movesOn else { return }
            self.leaveWhatTheFiltersHide(run, target: target)
        }
        tagKeyWriting = write
        Task { @MainActor [weak self] in
            await write.value
            if self?.tagKeyWriting == write { self?.tagKeyWriting = nil }
        }
    }

    /// What a tag key acts on, and where the selection goes after it.
    struct TagKeyTarget {
        /// The items tagged.
        var paths: [String]
        /// The pane whose list shows them: the active pane, or the one a viewer beside it follows.
        weak var pane: BrowserPane?
        /// The viewer that shows the file in place of its folder, which steps to the next file.
        weak var viewer: TextViewerController?
        /// The item after the last one tagged in the list as it showed them, and the one before the first.
        var after: String?
        var before: String?
        /// The key was pressed in a viewer, in place or beside the list: the next file is shown when the viewer's
        /// setting says so.
        var inViewer = false
    }

    /// The file the viewer with the keyboard shows (Compare's candidate while it compares); otherwise the items
    /// selected in the active pane's list, where Tags… could act on them (a folder's items or search results, not the
    /// Trash's). Nil for nothing to tag.
    /// Whether a tag key would act now: the palette's Add Tag entries are on then.
    var tagKeyCanRun: Bool { tagKeyTarget() != nil }

    private func tagKeyTarget() -> TagKeyTarget? {
        // The Viewer view: what its commands act on, the selection, or Compare's candidate or Survey's active picture.
        // One file tagged moves on to the next when the viewer's setting says so. The folder tree with the keyboard
        // tags nothing there, as in the other views.
        if let viewer = viewerInView {
            guard focusedPane != .tree else { return nil }
            // Whatever has the keyboard in it, its text being edited too, where a function key types nothing: what
            // its commands act on, none of it in the Trash.
            let paths = selectedPaths
            guard !paths.isEmpty, !paths.contains(where: { Paths.isInsideTrash($0, homePath: trashHomePath) }) else {
                return nil
            }
            let neighbors = Self.neighbors(of: paths, in: viewerStrip(of: activePane).files)
            return TagKeyTarget(
                paths: paths, pane: activePane, viewer: viewer, after: neighbors.after, before: neighbors.before,
                inViewer: paths.count == 1)
        }
        if let pane = panes.first(where: { $0.viewer?.hasKeyboard == true }), let viewer = pane.viewer {
            guard let path = viewer.targetPath, !Paths.isInsideTrash(path, homePath: trashHomePath) else { return nil }
            // The viewer beside follows the other pane's list: the next item there is selected, and shown.
            let followed = panes.first { $0 !== pane }
            let neighbors = Self.neighbors(of: [path], in: followed?.content.entries.map(\.path) ?? [])
            return TagKeyTarget(
                paths: [path], pane: followed, viewer: nil, after: neighbors.after, before: neighbors.before,
                inViewer: true)
        }
        // A file shown beside the list whose viewer hasn't the keyboard (the path bar has it): never the selection of
        // the pane it covers.
        guard besideViewer == nil, selectionAllows(.editTags) else { return nil }
        let paths = content.selection.paths
        let neighbors = Self.neighbors(of: paths, in: content.entries.map(\.path))
        return TagKeyTarget(paths: paths, pane: activePane, after: neighbors.after, before: neighbors.before)
    }

    /// The item after the last of `paths` in `shown`, and the one before the first.
    private static func neighbors(of paths: [String], in shown: [String]) -> (after: String?, before: String?) {
        let tagged = Set(paths.map(DiskPath.init))
        let selected = shown.indices.filter { tagged.contains(DiskPath(shown[$0])) }
        let after = TagKeys.nextIndex(selected: selected, count: shown.count, orBefore: false)
        let either = TagKeys.nextIndex(selected: selected, count: shown.count, orBefore: true)
        return (after.map { shown[$0] }, either == after ? nil : either.map { shown[$0] })
    }

    /// Shows the item after what was tagged: selected in the list, or in the viewer in place of the folder. With
    /// nothing after it and `orBefore`, the item before it, for what the filters are to hide. False when there was none
    /// to show.
    @discardableResult
    private func showNext(after target: TagKeyTarget, orBefore: Bool) -> Bool {
        guard let pane = target.pane else { return false }
        // In Survey the next of its pictures becomes active, whatever the list shows after it; the file under it
        // doesn't step.
        if let viewer = target.viewer, viewer.isSurveying {
            return pane.viewer === viewer && viewer.activateNextInSurvey()
        }
        guard let next = target.after ?? (orBefore ? target.before : nil) else { return false }
        if let viewer = target.viewer {
            // The Viewer view steps on, as → does; Compare's candidate through the pictures, past the select.
            guard viewerOfView(in: pane) === viewer else { return false }
            return stepFile(by: target.after != nil ? 1 : -1, beeps: false)
        } else if pane.content.position(of: next) != nil {
            pane.content.select(paths: [next])
            return true
        }
        return false
    }

    /// After a tag key that didn't move on: when the bar's filters are to hide what it tagged, the next item is shown
    /// in its place, as long as what was tagged is still what the list selects or the viewer shows.
    private func leaveWhatTheFiltersHide(_ run: TagsWriteRun, target: TagKeyTarget) {
        guard let pane = target.pane,
            run.items.contains(where: { pane.content.filtersHide($0.path, withTags: $0.after.map(\.name)) })
        else { return }
        let tagged = Set(target.paths.map(DiskPath.init))
        if let viewer = target.viewer {
            guard pane.viewer === viewer, let path = viewer.targetPath, tagged.contains(DiskPath(path)) else { return }
        } else {
            guard Set(pane.content.selection.paths.map(DiskPath.init)) == tagged else { return }
        }
        // Nothing shown after or before it (every item tagged, or the last one left): the list lets go of what the
        // filters hide, so ⌘⌫, a drag or another key never acts on items out of sight.
        if !showNext(after: target, orBefore: true), target.viewer == nil {
            pane.content.select(paths: [])
        }
    }

    /// Settings → Shortcuts, at its Tags group: the line that ends the Tags menus opens it.
    func openTagKeySettings() {
        if let openTagKeySettingsHandler {
            openTagKeySettingsHandler()
        } else {
            (NSApp.delegate as? AppDelegate)?.pageWindows?.openSettings(tab: .shortcuts, shortcutGroup: .tags)
        }
    }
}
