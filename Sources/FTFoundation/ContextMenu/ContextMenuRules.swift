import Foundation

/// What a context menu is for, and what the window knows around it.
public struct ContextMenuSubject: Equatable, Sendable {
    public var surface: ContextMenuSurface
    public var scope: ContextMenuScope
    /// The right-clicked items (the selection they belong to), or the one folder of a tree row.
    public var paths: [String]
    /// The row's folder for the sidebar surfaces; the first right-clicked path for the file list.
    public var targetPath: String?
    /// The listing rows at `paths` (rows missing from the listing are left out).
    public var entries: [CommandEntry]
    /// The name of the disk a favorite or location is, when it can be ejected; nil for any other folder.
    public var ejectableDiskName: String?
    /// The row is a place under Locations, which has the favorites' menu: one that is a favorite too has its own row
    /// for Change Icon….
    public var isLocation: Bool

    public init(
        surface: ContextMenuSurface, scope: ContextMenuScope = .selection, paths: [String] = [],
        targetPath: String? = nil, entries: [CommandEntry] = [], ejectableDiskName: String? = nil,
        isLocation: Bool = false
    ) {
        self.ejectableDiskName = ejectableDiskName
        self.isLocation = isLocation
        self.surface = surface
        self.scope = scope
        self.paths = paths
        self.targetPath = targetPath
        self.entries = entries
    }
}

/// The window's state the rules look at.
public struct ContextMenuWorld: Equatable, Sendable {
    public var homePath: String
    public var currentPath: String
    public var isSearchMode: Bool
    /// The paths that are favorites.
    public var favoritePaths: [String]
    /// The Trash has nothing to empty (nil: it can't be told).
    public var trashIsEmpty: Bool?
    /// A file operation is running (`isWriteOperationLocked`).
    public var writeLocked: Bool
    /// What is on the clipboard can be pasted at the destination.
    public var canPaste: Bool
    /// Where Paste would go for an item's menu (`pasteDestinationPath`), nil when nowhere.
    public var hasPasteDestination: Bool
    /// The tab shows two panes: the Other Pane submenu shows.
    public var showsTwoPanes: Bool
    /// What Paste as File would write from the system's clipboard; nil for nothing.
    public var pasteAsFileKind: PasteAsFileKind?
    /// The items on the app's clipboard, cut ones and copied ones, for the Adds and the items about them.
    public var clipboardCutPaths: [String]
    public var clipboardCopiedPaths: [String]

    public init(
        homePath: String, currentPath: String = "", isSearchMode: Bool = false, favoritePaths: [String] = [],
        trashIsEmpty: Bool? = nil, writeLocked: Bool = false, canPaste: Bool = false, hasPasteDestination: Bool = false,
        showsTwoPanes: Bool = false, pasteAsFileKind: PasteAsFileKind? = nil, clipboardCutPaths: [String] = [],
        clipboardCopiedPaths: [String] = []
    ) {
        self.clipboardCutPaths = clipboardCutPaths
        self.clipboardCopiedPaths = clipboardCopiedPaths
        self.homePath = homePath
        self.currentPath = currentPath
        self.isSearchMode = isSearchMode
        self.favoritePaths = favoritePaths
        self.trashIsEmpty = trashIsEmpty
        self.writeLocked = writeLocked
        self.canPaste = canPaste
        self.hasPasteDestination = hasPasteDestination
        self.showsTwoPanes = showsTwoPanes
        self.pasteAsFileKind = pasteAsFileKind
    }
}

public enum ContextMenuRules {
    /// What a running file operation blocks, in every tab: anything that would start another. Copy, Cut and Copy Path
    /// only fill a clipboard, so they stay available.
    public static let writeLockedActions: [ContextMenuActionID] = [
        .paste, .pasteAsFile, .pasteAsFileIntoFolder, .move, .rename, .duplicate, .makeAlias, .convertImages,
        .newFolder,
        .newFolderWithSelection, .newFile, .saveAsTemplate, .trash, .deleteImmediately, .emptyTrash, .compress,
        .extract, .extractTo, .tags,
    ]

    /// What the menus leave out in the Trash: nothing is pasted, made, duplicated, converted, compressed or extracted
    /// there, and what is in it is in the Trash already (Delete Immediately is offered instead). Extract To takes an
    /// archive's items elsewhere.
    public static let trashHiddenActions: [ContextMenuActionID] = [
        .paste, .newFolder, .newFolderWithSelection, .newFile, .saveAsTemplate, .duplicate, .makeAlias,
        .convertImages, .trash, .compress, .extract,
    ]

    /// Background-menu actions that act on the folder on screen rather than on a selection.
    public static let backgroundFolderActions: [ContextMenuActionID] = [
        .showInfo, .calculateSize, .copyPath, .terminal, .showInFinder,
    ]

    private static func trashPath(_ world: ContextMenuWorld) -> String {
        FavoriteLabel.trashPath(homePath: world.homePath)
    }

    private static func isFavorite(_ path: String, _ world: ContextMenuWorld) -> Bool {
        world.favoritePaths.contains { JSString.equals($0, path) }
    }

    /// Nil hides the item.
    public static func favoriteToggleLabel(_ subject: ContextMenuSubject, _ world: ContextMenuWorld) -> String? {
        if world.isSearchMode { return nil }
        if subject.scope != .selection || subject.paths.count != 1 { return nil }
        guard let target = subject.targetPath, !target.isEmpty else { return nil }
        let remove = "Remove from Favorites"
        let add = "Add to Favorites"
        // The Trash is always under Locations: a Trash favorite can be taken out, and none put in.
        if JSString.equals(target, trashPath(world)) {
            return isFavorite(target, world) ? remove : nil
        }
        if subject.surface == .favorite {
            return isFavorite(target, world) ? remove : add
        }
        if subject.surface != .content && subject.surface != .treeFolder { return nil }
        if subject.surface == .content, !(subject.entries.first?.kind.isDirectoryLike ?? false) { return nil }
        return isFavorite(target, world) ? remove : add
    }

    /// For the labels that depend on the items.
    public static func options(
        _ subject: ContextMenuSubject, _ world: ContextMenuWorld, textEditorName: String?, ejectLabel: String? = nil
    ) -> ContextMenuOptions {
        ContextMenuOptions(
            favoriteToggleLabel: favoriteToggleLabel(subject, world), textEditorName: textEditorName,
            targetsFolder: !subject.entries.isEmpty && subject.entries.allSatisfy { $0.kind.opensAsFolder },
            // Several items are renamed in the Rename sheet, as Finder's Rename does.
            renameLabel: subject.entries.count > 1 ? "Rename \(FormatLocale.count(subject.entries.count)) Items…" : nil,
            ejectLabel: subject.ejectableDiskName.map { "Eject \(MenuName.quoted($0))" } ?? ejectLabel,
            pasteAsFileLabel: PasteAsFile.menuTitle(world.pasteAsFileKind),
            pasteAsFileIntoFolderLabel: PasteAsFile.intoFolderMenuTitle(world.pasteAsFileKind),
            copyContentsLabel: CopyContents.menuTitle(copyContentsGuess(subject)),
            compressLabel: ArchiveNames.compressTitle(
                count: subject.paths.count, firstName: subject.paths.first.map(NodePath.basename)),
            convertImagesLabel: ConvertImagesText.menuTitle(count: subject.entries.count),
            clipboardModeOfItems: clipboardMode(of: subject, world))
    }

    /// What the right-clicked items are on the clipboard for, when every one is on it with the same intent.
    public static func clipboardMode(of subject: ContextMenuSubject, _ world: ContextMenuWorld) -> ClipboardMode? {
        guard subject.scope == .selection, !subject.paths.isEmpty else { return nil }
        let cut = Set(world.clipboardCutPaths.map(ExactKey.init))
        let copied = Set(world.clipboardCopiedPaths.map(ExactKey.init))
        let keys = subject.paths.map(ExactKey.init)
        if keys.allSatisfy(cut.contains) { return .cut }
        if keys.allSatisfy(copied.contains) { return .copy }
        return nil
    }

    /// Whether any right-clicked item is on the clipboard.
    static func anyOnClipboard(_ subject: ContextMenuSubject, _ world: ContextMenuWorld) -> Bool {
        let on = Set((world.clipboardCutPaths + world.clipboardCopiedPaths).map(ExactKey.init))
        return subject.paths.contains { on.contains(ExactKey($0)) }
    }

    /// What Copy Contents would copy of the one file a menu is for; nil when it is for anything else.
    public static func copyContentsGuess(_ subject: ContextMenuSubject) -> CopyContentsGuess? {
        guard subject.scope == .selection, subject.paths.count == 1, subject.entries.count == 1,
            let entry = subject.entries.first, entry.kind.isEditableFile
        else { return nil }
        return CopyContents.guess(forName: NodePath.basename(entry.path))
    }

    /// The one folder the paths are in, nil when they are in several.
    public static func duplicateFolder(of paths: [String]) -> String? {
        var folders = Set<[UInt8]>()
        var first: String?
        for path in paths {
            let folder = CommandAvailability.parentDirectoryPath(path) ?? path
            if folders.insert(Array(folder.utf8)).inserted, first == nil { first = folder }
        }
        return folders.count == 1 ? first : nil
    }

    /// A right-click menu lists only what can be done to its items, there and then, as
    /// Apple asks of context menus and Finder does; anything else is left out rather than dimmed.
    public static func hiddenActions(_ subject: ContextMenuSubject, _ world: ContextMenuWorld) -> Set<
        ContextMenuActionID
    > {
        var hidden = Set<ContextMenuActionID>()
        let surface = subject.surface
        let entries = subject.entries
        let isItemListSurface = surface == .content || surface == .search || surface == .trash
        // With one pane there is no other pane to copy or move to, but Open in Other Pane opens the second; with two,
        // a list's items have the Other Pane submenu, whose Open is the same.
        if !world.showsTwoPanes {
            hidden.insert(.otherPane)
        } else if isItemListSurface {
            hidden.insert(.openInOtherPane)
        }
        // From a list, one folder opens there and one item the viewer shows (a file, an app, an alias) shows there in
        // the Viewer view.
        if isItemListSurface,
            !(entries.count == 1 && (entries[0].kind.opensAsFolder || entries[0].kind.isViewerFile))
        {
            hidden.insert(.openInOtherPane)
        }
        // Nothing in the Trash to empty.
        if world.trashIsEmpty == true { hidden.insert(.emptyTrash) }
        // One file operation at a time: while one runs, the others are left out.
        if world.writeLocked {
            for action in writeLockedActions where action != .paste { hidden.insert(action) }
        }
        if favoriteToggleLabel(subject, world) == nil { hidden.insert(.toggleFavorite) }
        // The Adds join what is on the clipboard, for items not all on it already (with an empty clipboard, Copy and
        // Cut do the same); the other intent is for items all on it with one, and Remove for any on it.
        let clipboardEmpty = world.clipboardCutPaths.isEmpty && world.clipboardCopiedPaths.isEmpty
        let allOnClipboard = clipboardMode(of: subject, world) != nil
        if clipboardEmpty || allOnClipboard || subject.scope != .selection || subject.paths.isEmpty {
            hidden.insert(.addToCopied)
            hidden.insert(.addToCut)
        }
        if !allOnClipboard { hidden.insert(.switchClipboardMode) }
        if subject.scope != .selection || !anyOnClipboard(subject, world) { hidden.insert(.removeFromClipboard) }
        // Paste as File is there only with an image or text to write.
        if world.pasteAsFileKind == nil { hidden.insert(.pasteAsFile) }
        // A folder's is there for one folder it can write into, as its Paste into Folder.
        if world.pasteAsFileKind == nil || pasteAsFileDestination(subject, world) == nil {
            hidden.insert(.pasteAsFileIntoFolder)
        }
        // Eject is for a disk that can be ejected.
        if subject.ejectableDiskName == nil { hidden.insert(.eject) }
        let isTreeSurface = surface == .treeFolder || surface == .favorite
        let isSingleFolder = entries.count == 1 && (entries.first?.kind.isDirectoryLike ?? false)
        // In the file list and search results a new tab opens on one folder, or on the folder an alias leads to.
        let opensOneFolder = entries.count == 1 && (entries.first?.kind.opensAsFolder ?? false)
        if !isTreeSurface && (surface == .trash || !opensOneFolder) {
            hidden.insert(.openInNewTab)
            hidden.insert(.openInNewWindow)
        }
        // An item's Paste goes into it, so it is there only for one folder it can paste into: not one that is itself
        // on the clipboard, nor one in search results, where nothing is pasted. The folder on screen has its own,
        // in the menu of the background.
        if (surface == .content || surface == .search) && (!isSingleFolder || !world.hasPasteDestination) {
            hidden.insert(.paste)
        }
        // Copy Contents is for one image or text file, or one whose kind isn't known.
        if !(copyContentsGuess(subject)?.isOffered ?? false) { hidden.insert(.copyContents) }
        // Share is for items, and not those in the Trash, which are only taken out or deleted for good.
        if subject.scope != .selection || subject.paths.isEmpty
            || subject.paths.contains(where: { Paths.isInsideTrash($0, homePath: world.homePath) })
        {
            hidden.insert(.share)
        }
        // Tags… is for the items of a folder or of search results, or the file a pane shows, as the row of colors above
        // it, not the Trash's.
        if subject.scope != .selection || subject.paths.isEmpty
            || !(surface == .content || surface == .search || surface == .viewer)
            || subject.paths.contains(where: { Paths.isInsideTrash($0, homePath: world.homePath) })
        {
            hidden.insert(.tags)
        }
        // Extract and Extract To are for archives, every item of the menu one.
        if entries.isEmpty || entries.count != subject.paths.count
            || !entries.allSatisfy(CommandAvailability.isArchive)
        {
            hidden.insert(.extract)
            hidden.insert(.extractTo)
        }
        // Convert Images is for images, every one of the items: with anything else among them, none is converted.
        if subject.scope != .selection || entries.count != subject.paths.count || !ImageConversion.canConvert(entries) {
            hidden.insert(.convertImages)
        }
        // Open in Viewer is for one item the viewer shows (a file, an app, an alias), of the list or of search results.
        if subject.scope != .selection || entries.count != 1 || subject.paths.count != 1
            || !entries[0].kind.isViewerFile
        {
            hidden.insert(.openInViewer)
        }
        // Show Original is for one symbolic link or alias, of the list or of search results.
        if subject.scope != .selection || entries.count != 1 || subject.paths.count != 1 || !entries[0].kind.isLink {
            hidden.insert(.showOriginal)
        }
        // Edit is for text files.
        if entries.isEmpty || entries.count != subject.paths.count || !entries.allSatisfy({ $0.kind.isEditableFile }) {
            hidden.insert(.edit)
        }
        if isItemListSurface {
            // "Show Package Contents" is for packages (.app, .framework and the like).
            if !entries.contains(where: { $0.kind == .bundle }) { hidden.insert(.showPackageContents) }
            // For folders and packages: one, or a selection with any among it (files have a size).
            if !entries.contains(where: { $0.kind.isFolderSizeEligible }) { hidden.insert(.calculateSize) }
        }
        let inTrash = { (path: String) in Paths.isInsideTrash(path, homePath: world.homePath) }
        switch surface {
        case .trash:
            // In the Trash things are only taken out or deleted for good: nothing is pasted, made or duplicated
            // there, and what is there is in the Trash already.
            hidden.formUnion(trashHiddenActions)
            return hidden
        case .favorite:
            // Change Icon… is a favorite's row's own: not a place's under Locations, nor a folder no longer a favorite.
            if subject.isLocation || !isFavorite(subject.targetPath ?? "", world) { hidden.insert(.changeIcon) }
            if !JSString.equals(subject.targetPath ?? "", trashPath(world)) {
                hidden.insert(.emptyTrash)
            } else {
                hidden.insert(.paste)
                hidden.insert(.newFolder)
            }
            return hidden
        case .background:
            // Under search results: how they are shown, and nothing of a folder, as there is no one folder behind
            // them.
            if world.isSearchMode {
                hidden.formUnion(Set(ContextMenuActionID.allCases).subtracting([.viewAs, .groupBy, .sortBy]))
                return hidden
            }
            // Nothing is pasted into or created in the Trash; it can be emptied from there.
            if inTrash(world.currentPath) {
                hidden.insert(.paste)
                hidden.insert(.pasteAsFile)
                hidden.insert(.newFolder)
                hidden.insert(.newFile)
            } else {
                hidden.insert(.emptyTrash)
            }
            return hidden
        case .treeFolder:
            // Everything goes to the Trash; only what is already in it can be deleted for good.
            guard let target = subject.targetPath, !target.isEmpty, inTrash(target) else {
                hidden.insert(.deleteImmediately)
                return hidden
            }
            hidden.formUnion(trashHiddenActions)
            // A Trash folder itself, the home folder's or another disk's: it isn't deleted, only emptied, and it stays
            // where it is, under its name (the write guard refuses too).
            if Paths.isTrashFolder(target, homePath: world.homePath) {
                hidden.formUnion([.deleteImmediately, .cut, .addToCut, .move, .rename])
            }
            return hidden
        case .search:
            hidden.insert(.toggleFavorite)
            // New Folder goes into the folder on screen, and search results show none.
            hidden.insert(.newFolder)
            // A duplicate goes next to its original, and a zip next to its items: several results from different
            // folders have no one folder for theirs.
            if duplicateFolder(of: subject.paths) == nil {
                hidden.insert(.duplicate)
                hidden.insert(.makeAlias)
                hidden.insert(.compress)
            }
        case .viewer:
            // A file shown from the Trash is only taken out of it or deleted for good, as in the Trash's list.
            if subject.paths.contains(where: inTrash) { hidden.formUnion(trashHiddenActions) }
            return hidden
        case .content:
            break
        }
        // An item's New Folder makes the folder inside it, as its Paste pastes there.
        if !isSingleFolder { hidden.insert(.newFolder) }
        // New File makes files from files only, and lists none whose name starts with a dot.
        if entries.isEmpty || !entries.allSatisfy(CommandAvailability.canBeTemplate) { hidden.insert(.saveAsTemplate) }
        // New Folder with Selection puts the items in a folder beside them: they are in the folder on screen.
        if CommandAvailability.newFolderWithSelectionTarget(
            currentPath: world.currentPath, selectedPaths: subject.paths, isSearchMode: world.isSearchMode,
            homePath: world.homePath) == nil
        {
            hidden.insert(.newFolderWithSelection)
        }
        return hidden
    }

    /// For an open menu: where Paste would go, nil when nowhere. A folder's own menu pastes into it, the background's
    /// into the folder on screen, an item's only when it is the one folder picked and not itself on the clipboard.
    /// Nothing is pasted into the Trash.
    public static func pasteDestination(
        _ subject: ContextMenuSubject, _ world: ContextMenuWorld, clipboardSourcePaths: [String]
    ) -> String? {
        if world.isSearchMode { return nil }
        let currentFolder = world.currentPath.isEmpty ? nil : world.currentPath
        let destination: String?
        if subject.surface == .treeFolder || subject.surface == .favorite {
            destination = subject.targetPath
        } else if subject.paths.isEmpty {
            // The background's menu pastes into the folder on screen.
            destination = currentFolder
        } else if subject.paths.count == 1, let entry = subject.entries.first, entry.kind.isDirectoryLike,
            !clipboardSourcePaths.contains(where: { JSString.equals($0, entry.path) })
        {
            destination = entry.path
        } else {
            destination = nil
        }
        guard let destination, !Paths.isInsideTrash(destination, homePath: world.homePath) else { return nil }
        return destination
    }

    /// For an open menu: the folder Paste as File into Folder writes into, nil when none. A folder's own menu writes
    /// into it: a tree row's or a favorite's, or the list's for the one folder picked (not an alias of one, nor a
    /// package, as Paste into Folder). Not in search results, where nothing is pasted, nor in the Trash. A folder on
    /// the app's clipboard is written into all the same: what goes in is not one of its items.
    public static func pasteAsFileDestination(_ subject: ContextMenuSubject, _ world: ContextMenuWorld) -> String? {
        if world.isSearchMode { return nil }
        let destination: String?
        switch subject.surface {
        case .treeFolder, .favorite:
            destination = subject.targetPath
        case .content:
            guard subject.scope == .selection, subject.paths.count == 1, subject.entries.count == 1,
                let entry = subject.entries.first, entry.kind.isDirectoryLike
            else { return nil }
            destination = entry.path
        case .search, .trash, .background, .viewer:
            destination = nil
        }
        guard let destination, !destination.isEmpty, !Paths.isInsideTrash(destination, homePath: world.homePath)
        else { return nil }
        return destination
    }

    /// Only Paste is ever dimmed, with nothing to paste or while a file operation
    /// runs.
    public static func disabledActions(_ world: ContextMenuWorld) -> Set<ContextMenuActionID> {
        !world.canPaste || world.writeLocked ? [.paste] : []
    }
}
