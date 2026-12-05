// Checks the menu visibility rules case by case, and the item list's compaction
import Testing

@testable import FTFoundation

struct ContextMenuRulesTests {
    static let home = "/Users/me"
    static let trash = "/Users/me/.Trash"

    func world(
        current: String = "/Users/me/Documents", search: Bool = false, favorites: [String] = [],
        trashEmpty: Bool? = nil,
        locked: Bool = false, canPaste: Bool = false, pasteDestination: Bool = false
    ) -> ContextMenuWorld {
        ContextMenuWorld(
            homePath: Self.home, currentPath: current, isSearchMode: search, favoritePaths: favorites,
            trashIsEmpty: trashEmpty, writeLocked: locked, canPaste: canPaste, hasPasteDestination: pasteDestination)
    }

    func subject(
        _ surface: ContextMenuSurface, _ entries: [(String, EntryKind)], scope: ContextMenuScope = .selection
    ) -> ContextMenuSubject {
        ContextMenuSubject(
            surface: surface, scope: scope, paths: entries.map(\.0), targetPath: entries.first?.0,
            entries: entries.map { CommandEntry(path: $0.0, kind: $0.1) })
    }

    func hidden(_ subject: ContextMenuSubject, _ world: ContextMenuWorld) -> Set<ContextMenuActionID> {
        ContextMenuRules.hiddenActions(subject, world)
    }

    func labels(_ subject: ContextMenuSubject, _ world: ContextMenuWorld, editor: String? = nil) -> [String] {
        let options = ContextMenuRules.options(subject, world, textEditorName: editor)
        return ContextMenuItems.visibleItems(
            surface: subject.surface, options: options, hidden: hidden(subject, world)
        ).compactMap(\.label)
    }

    @Test func aTextFileShowsEditAndNothingElseDoes() {
        let file = subject(.content, [("/a/b.txt", .file)])
        #expect(!hidden(file, world()).contains(.edit))
        #expect(hidden(subject(.content, [("/a/Folder", .directory)]), world()).contains(.edit))
        #expect(hidden(subject(.content, [("/a/x.app", .bundle)]), world()).contains(.edit))
        #expect(hidden(subject(.content, [("/a/b.txt", .file), ("/a/c", .directory)]), world()).contains(.edit))
        #expect(!hidden(subject(.content, [("/a/b.txt", .file), ("/a/c.md", .symlinkFile)]), world()).contains(.edit))
    }

    @Test func showPackageContentsIsForBundlesAndCalculateSizeForFolders() {
        let file = hidden(subject(.content, [("/a/b.txt", .file)]), world())
        #expect(file.contains(.showPackageContents) && file.contains(.calculateSize))
        let bundle = hidden(subject(.content, [("/a/x.app", .bundle)]), world())
        #expect(!bundle.contains(.showPackageContents) && !bundle.contains(.calculateSize))
        // Several items with a folder among them: the sizes are asked for the folders.
        let mixed = hidden(subject(.content, [("/a/b.txt", .file), ("/a/c", .directory)]), world())
        #expect(!mixed.contains(.calculateSize) && mixed.contains(.showPackageContents))
        // An alias of a folder is not measured.
        #expect(hidden(subject(.content, [("/a/l", .symlinkDirectory)]), world()).contains(.calculateSize))
    }

    @Test func pasteAndNewFolderAreForOneFolderAndOpenInANewTabToo() {
        let folder = subject(.content, [("/a/Folder", .directory)])
        let withDestination = hidden(folder, world(pasteDestination: true))
        #expect(!withDestination.contains(.paste) && !withDestination.contains(.newFolder))
        #expect(!withDestination.contains(.openInNewTab) && !withDestination.contains(.openInNewWindow))
        // One that is itself on the clipboard has no destination.
        #expect(hidden(folder, world(pasteDestination: false)).contains(.paste))
        let file = hidden(subject(.content, [("/a/b.txt", .file)]), world(pasteDestination: true))
        #expect(file.contains(.paste) && file.contains(.newFolder))
        #expect(file.contains(.openInNewTab) && file.contains(.openInNewWindow))
        let two = hidden(
            subject(.content, [("/a/F", .directory), ("/a/G", .directory)]), world(pasteDestination: true))
        #expect(two.contains(.paste) && two.contains(.newFolder) && two.contains(.openInNewTab))
    }

    @Test func whileAWriteRunsTheMenuLeavesOutWhatWouldStartAnotherButPasteIsOnlyDimmed() {
        let folder = subject(.content, [("/a/Folder", .directory)])
        let locked = hidden(folder, world(locked: true, pasteDestination: true))
        for action in [
            ContextMenuActionID.move, .rename, .duplicate, .newFolder, .trash, .deleteImmediately, .emptyTrash,
        ] {
            #expect(locked.contains(action), "\(action)")
        }
        #expect(!locked.contains(.paste))
        #expect(ContextMenuRules.disabledActions(world(locked: true, canPaste: true)) == [.paste])
        #expect(ContextMenuRules.disabledActions(world(canPaste: true)).isEmpty)
        #expect(ContextMenuRules.disabledActions(world(canPaste: false)) == [.paste])
        // Copy, Cut and Copy Path only fill a clipboard.
        #expect(!locked.contains(.copy) && !locked.contains(.cut) && !locked.contains(.copyPath))
    }

    @Test func theTrashHidesPasteNewFolderDuplicateAndTrash() {
        let inTrash = subject(.trash, [(Self.trash + "/old.txt", .file)])
        let result = hidden(inTrash, world(current: Self.trash))
        for action in [ContextMenuActionID.paste, .newFolder, .duplicate, .trash] { #expect(result.contains(action)) }
        #expect(!result.contains(.deleteImmediately))
        #expect(
            labels(inTrash, world(current: Self.trash)).contains("Delete Immediately…")
                && !labels(inTrash, world(current: Self.trash)).contains("Move to Trash"))
    }

    @Test func theFavoriteToggleReadsAddOrRemoveAndIsLeftOutWhereItDoesNotApply() {
        let folder = subject(.content, [("/a/Folder", .directory)])
        #expect(ContextMenuRules.favoriteToggleLabel(folder, world()) == "Add to Favorites")
        #expect(
            ContextMenuRules.favoriteToggleLabel(folder, world(favorites: ["/a/Folder"])) == "Remove from Favorites")
        // A file, several items, search results and the background have none.
        #expect(ContextMenuRules.favoriteToggleLabel(subject(.content, [("/a/b.txt", .file)]), world()) == nil)
        #expect(
            ContextMenuRules.favoriteToggleLabel(
                subject(.content, [("/a/F", .directory), ("/a/G", .directory)]), world()) == nil)
        #expect(ContextMenuRules.favoriteToggleLabel(folder, world(search: true)) == nil)
        #expect(ContextMenuRules.favoriteToggleLabel(subject(.background, [], scope: .background), world()) == nil)
        // The Trash is always under Locations: a Trash favorite can be taken out, and none put in.
        let trash = subject(.favorite, [(Self.trash, .directory)])
        #expect(ContextMenuRules.favoriteToggleLabel(trash, world()) == nil)
        #expect(ContextMenuRules.favoriteToggleLabel(trash, world(favorites: [Self.trash])) == "Remove from Favorites")
        // A favorite row offers to remove it.
        let favorite = subject(.favorite, [("/a/Folder", .directory)])
        #expect(
            ContextMenuRules.favoriteToggleLabel(favorite, world(favorites: ["/a/Folder"])) == "Remove from Favorites")
        #expect(ContextMenuRules.favoriteToggleLabel(favorite, world()) == "Add to Favorites")
        // A search result never does.
        #expect(
            hidden(subject(.search, [("/a/Folder", .directory)]), world(search: true)).contains(.toggleFavorite))
    }

    @Test func severalItemsAreRenamedInTheSheet() {
        let many = subject(.content, (0..<1_204).map { ("/a/f\($0).txt", EntryKind.file) })
        #expect(ContextMenuRules.options(many, world(), textEditorName: nil).renameLabel == "Rename 1,204 Items…")
        let one = subject(.content, [("/a/f.txt", .file)])
        #expect(ContextMenuRules.options(one, world(), textEditorName: nil).renameLabel == nil)
        #expect(ContextMenuRules.options(one, world(), textEditorName: nil).targetsFolder == false)
        #expect(
            ContextMenuRules.options(subject(.content, [("/a/F", .directory)]), world(), textEditorName: nil)
                .targetsFolder)
        #expect(
            ContextMenuRules.options(subject(.background, [], scope: .background), world(), textEditorName: nil)
                .targetsFolder == false)
    }

    @Test func theMenuOfAFileHasItsGroupsAndNothingThatDoesNotApply() {
        let menu = labels(subject(.content, [("/a/b.txt", .file)]), world(), editor: "TextEdit")
        #expect(
            menu == [
                "Open", "Open With", "Open in Viewer", "Open in Other Pane", "Quick Look", "Edit in TextEdit",
                "Get Info",
                "Cut", "Copy",
                "Copy Path",
                "Copy Text", "Rename", "Duplicate", "Make Alias", "Move to…",
                "Compress \u{201C}b.txt\u{201D}",
                // Under the row of tag colors, which the menu adds.
                "Tags…",
                // What hands the file to something else, leaving it as it is.
                "Share…", "Save as Template", "Open in Terminal", "Show in Finder", "Move to Trash",
            ])
        let folder = labels(
            subject(.content, [("/a/F", .directory)]), world(favorites: ["/a/F"], pasteDestination: true))
        #expect(
            folder == [
                "Open", "Open With", "Open in New Tab", "Open in New Window", "Open in Other Pane", "Quick Look",
                "Get Info",
                "Calculate Size", "Cut", "Copy", "Paste into Folder", "Copy Path", "Rename", "Duplicate",
                "Make Alias", "Move to…",
                "New Folder", "Compress \u{201C}F\u{201D}", "Tags…", "Share…", "Remove from Favorites",
                "Open in Terminal",
                "Show in Finder",
                "Move to Trash",
            ])
    }

    /// Show Original is for one symbolic link or alias, of the list, of search results or of the Trash, after Quick Look;
    /// Make Alias is where Duplicate is, and not in the Trash.
    @Test func showOriginalIsForOneLinkAndMakeAliasWhereDuplicateIs() {
        let link = labels(subject(.content, [("/a/b alias", .alias)]), world())
        // An alias is shown in the Viewer, its own pane's or the other's, as a card that goes to its original.
        #expect(
            link.prefix(6) == [
                "Open", "Open With", "Open in Viewer", "Open in Other Pane", "Quick Look", "Show Original",
            ])
        let linkToFile = labels(subject(.content, [("/a/b link", .symlinkFile)]), world(), editor: "TextEdit")
        #expect(linkToFile.contains("Show Original"))
        #expect(linkToFile.contains("Make Alias"))
        let found = subject(.search, [("/a/b alias", .alias)])
        #expect(!hidden(found, world(search: true)).contains(.showOriginal))
        #expect(hidden(subject(.content, [("/a/b.txt", .file)]), world()).contains(.showOriginal))
        let two = subject(.content, [("/a/b alias", .alias), ("/a/c alias", .alias)])
        #expect(hidden(two, world()).contains(.showOriginal))
        let inTrash = subject(.trash, [("\(Self.trash)/b.txt", .file)])
        #expect(hidden(inTrash, world(current: Self.trash)).contains(.makeAlias))
        let apart = subject(.search, [("/a/b.txt", .file), ("/c/d.txt", .file)])
        #expect(hidden(apart, world(search: true)).contains(.makeAlias))
        #expect(hidden(subject(.content, [("/a/b.txt", .file)]), world(locked: true)).contains(.makeAlias))
    }

    /// An alias of a folder opens as a folder (Open in New Tab, New Window, Other Pane) but is a file: nothing is pasted
    /// or made in it, and it isn't a favorite.
    @Test func anAliasOfAFolderOpensAsOneButHoldsNothing() {
        let alias = subject(.content, [("/a/F alias", .aliasDirectory)])
        let shown = hidden(alias, world(pasteDestination: true))
        for action: ContextMenuActionID in [.openInNewTab, .openInNewWindow, .openInOtherPane, .showOriginal] {
            #expect(!shown.contains(action), "\(action)")
        }
        for action: ContextMenuActionID in [.paste, .newFolder, .toggleFavorite] {
            #expect(shown.contains(action), "\(action)")
        }
        #expect(ContextMenuRules.options(alias, world(), textEditorName: nil).targetsFolder)
    }

    /// Share… is for items of the list and of search results, one or several, files or folders, and never for what
    /// is in the Trash; it only reads, so a running operation leaves it in.
    @Test func shareIsForItemsOutsideTheTrash() {
        let items = subject(.content, [("/a/b.txt", .file), ("/a/F", .directory)])
        #expect(!hidden(items, world()).contains(.share))
        #expect(!hidden(items, world(locked: true)).contains(.share))
        #expect(!hidden(subject(.search, [("/a/b.txt", .file)]), world(search: true)).contains(.share))
        #expect(hidden(subject(.trash, [("\(Self.trash)/b.txt", .file)]), world(current: Self.trash)).contains(.share))
        let found = subject(.search, [("/a/b.txt", .file), ("\(Self.trash)/c.txt", .file)])
        #expect(hidden(found, world(search: true)).contains(.share))
        #expect(hidden(subject(.background, [], scope: .background), world()).contains(.share))
    }

    /// What makes new files from the items has a group of its own, after Rename's.
    @Test func compressExtractAndConvertImagesAreAGroupOfTheirOwn() {
        func groups(_ subject: ContextMenuSubject) -> [[String]] {
            let options = ContextMenuRules.options(subject, world(), textEditorName: nil)
            return ContextMenuItems.visibleItems(
                surface: subject.surface, options: options, hidden: hidden(subject, world())
            ).split { $0.actionID == nil }.map { $0.compactMap(\.label) }
        }
        let archive = groups(subject(.content, [("/a/Photos.zip", .file)]))
        #expect(archive.contains(["Rename", "Duplicate", "Make Alias", "Move to…"]))
        #expect(archive.contains(["Share…", "Save as Template", "Open in Terminal", "Show in Finder"]))
        #expect(archive.contains(["Compress \u{201C}Photos.zip\u{201D}", "Extract", "Extract To…"]))
        let image = groups(subject(.content, [("/a/p.png", .file)]))
        #expect(image.contains(["Compress \u{201C}p.png\u{201D}", "Convert Image…"]))
    }

    /// Save as Template is for files New File would list: not a folder, and not a name that starts with a dot, alone
    /// or among others, in a folder or in search results. A dot further on in the name is no matter.
    @Test func saveAsTemplateIsLeftOutForAFolderAndForANameThatStartsWithADot() {
        func leftOut(_ surface: ContextMenuSurface, _ entries: [(String, EntryKind)]) -> Bool {
            hidden(subject(surface, entries), world(search: surface == .search)).contains(.saveAsTemplate)
        }
        for surface in [ContextMenuSurface.content, .search] {
            #expect(!leftOut(surface, [("/a/b.txt", .file)]))
            #expect(!leftOut(surface, [("/a/b.txt", .file), ("/a/.config/c.md", .symlinkFile)]))
            #expect(leftOut(surface, [("/a/.gitignore", .file)]))
            #expect(leftOut(surface, [("/a/b.txt", .file), ("/a/.env", .symlinkFile)]))
            #expect(leftOut(surface, [("/a/F", .directory)]))
            #expect(leftOut(surface, [("/a/b.txt", .file), ("/a/F", .directory)]))
        }
    }

    /// A folder of the tree or the favorites has one thing to do in the other pane, so no submenu for it; with one
    /// pane it opens the second.
    @Test func aTreeFolderOpensInTheOtherPaneFromItsOwnItem() {
        for surface in [ContextMenuSurface.treeFolder, .favorite] {
            let folder = subject(surface, [("/a/F", .directory)])
            var two = world()
            two.showsTwoPanes = true
            for each in [world(), two] {
                let menu = labels(folder, each)
                #expect(menu.contains("Open in Other Pane") && !menu.contains("Other Pane"))
                #expect(menu.firstIndex(of: "Open in Other Pane") == menu.firstIndex(of: "Open in New Window")! + 1)
            }
        }
    }

    /// A list's items have the Other Pane submenu with two panes (Open, Copy and Move), and with one, Open in Other
    /// Pane, which opens the second: for one folder, or one file to show there in the viewer.
    @Test func aListsItemsOpenInTheOtherPaneWithOneOrTwoPanes() {
        for surface in [ContextMenuSurface.content, .search] {
            let one = world(search: surface == .search)
            var both = one
            both.showsTwoPanes = true
            for entries in [[("/a/F", EntryKind.directory)], [("/a/b.txt", .file)]] {
                let single = labels(subject(surface, entries), one)
                #expect(single.contains("Open in Other Pane") && !single.contains("Other Pane"))
                let menu = labels(subject(surface, entries), both)
                #expect(menu.contains("Other Pane") && !menu.contains("Open in Other Pane"))
            }
            // Several items have nothing to open there.
            let several = labels(subject(surface, [("/a/F", .directory), ("/a/b.txt", .file)]), one)
            #expect(!several.contains("Open in Other Pane"))
        }
    }

    @Test func archivesAloneOfferExtractAndExtractTo() {
        let archive = labels(subject(.content, [("/a/Photos.zip", .file)]), world())
        #expect(archive.contains("Extract") && archive.contains("Extract To…"))
        #expect(archive.contains("Compress \u{201C}Photos.zip\u{201D}"))
        let mixed = labels(subject(.content, [("/a/Photos.zip", .file), ("/a/b.txt", .file)]), world())
        #expect(!mixed.contains("Extract") && !mixed.contains("Extract To…"))
        #expect(mixed.contains("Compress 2 Items"))
        // A folder named like an archive isn't one.
        let folder = labels(subject(.content, [("/a/Old.zip", .directory)]), world())
        #expect(!folder.contains("Extract"))
        // Nothing is made in the Trash; Extract To takes an archive's items elsewhere.
        let trashed = labels(subject(.trash, [("\(Self.home)/.Trash/Photos.zip", .file)]), world())
        #expect(!trashed.contains("Extract") && trashed.contains("Extract To…"))
        #expect(!trashed.contains { $0.hasPrefix("Compress") })
    }

    @Test func searchResultsStartWithRevealInFolderAndLeaveOutNewFolderAndFavorites() {
        let result = subject(.search, [("/a/b.txt", .file)])
        let menu = labels(result, world(search: true), editor: "TextEdit")
        #expect(menu.first == "Reveal in Folder")
        #expect(!menu.contains("New Folder") && !menu.contains("Add to Favorites"))
        #expect(menu.contains("Duplicate"))
        // Results from several folders have no one folder for a duplicate.
        let scattered = ContextMenuSubject(
            surface: .search, paths: ["/a/b.txt", "/c/d.txt"], targetPath: "/a/b.txt",
            entries: [CommandEntry(path: "/a/b.txt", kind: .file), CommandEntry(path: "/c/d.txt", kind: .file)])
        #expect(hidden(scattered, world(search: true)).contains(.duplicate))
        #expect(ContextMenuRules.duplicateFolder(of: ["/a/b.txt", "/a/c.txt"]) == "/a")
        #expect(ContextMenuRules.duplicateFolder(of: ["/a/b.txt", "/c/d.txt"]) == nil)
        #expect(ContextMenuRules.duplicateFolder(of: ["/b.txt"]) == "/")
    }

    @Test func aTreeFolderStartsWithNewFolderAndOffersDeleteImmediatelyOnlyInTheTrash() {
        let folder = subject(.treeFolder, [("/a/Folder", .directory)])
        let menu = labels(folder, world(pasteDestination: true))
        #expect(menu.first == "New Folder")
        #expect(menu.contains("Use as Tree Root") && menu.contains("Move to Trash"))
        #expect(!menu.contains("Delete Immediately…"))
        // In the Trash: deleted for good, not trashed, pasted into or made.
        let inTrash = subject(.treeFolder, [(Self.trash + "/old", .directory)])
        let result = hidden(inTrash, world())
        for action in [ContextMenuActionID.paste, .newFolder, .duplicate, .trash] { #expect(result.contains(action)) }
        #expect(!result.contains(.deleteImmediately))
        // The Trash itself is only emptied, and stays where it is.
        let theTrash = hidden(subject(.treeFolder, [(Self.trash, .directory)]), world())
        for action in [ContextMenuActionID.deleteImmediately, .cut, .move, .rename] {
            #expect(theTrash.contains(action))
        }
        // With something on the clipboard, it isn't added to the items to move either; it can be added to copy.
        var holding = world()
        holding.clipboardCopiedPaths = ["/Users/me/Documents/a.txt"]
        let added = hidden(subject(.treeFolder, [(Self.trash, .directory)]), holding)
        #expect(added.contains(.addToCut) && !added.contains(.addToCopied))
    }

    // Another disk's Trash folders, its ".Trashes" and each user's Trash in it, are kept as the home Trash is; what is
    // in them can still be deleted for good.
    @Test func aTreeFolderThatIsAnotherDisksTrashIsKeptAsTheHomeTrashIs() {
        for trash in ["/Volumes/Disk/.Trashes", "/Volumes/Disk/.Trashes/501"] {
            let theTrash = hidden(subject(.treeFolder, [(trash, .directory)]), world())
            for action in [ContextMenuActionID.deleteImmediately, .cut, .move, .rename] {
                #expect(theTrash.contains(action))
            }
        }
        let inIt = hidden(subject(.treeFolder, [("/Volumes/Disk/.Trashes/501/old", .directory)]), world())
        #expect(!inIt.contains(.deleteImmediately) && !inIt.contains(.rename))
    }

    @Test func aFavoriteOrLocationOffersEmptyTrashOnlyForTheTrash() {
        let place = subject(.favorite, [("/a/Folder", .directory)])
        let result = hidden(place, world())
        #expect(result.contains(.emptyTrash))
        #expect(!result.contains(.newFolder) && !result.contains(.paste))
        let trash = subject(.favorite, [(Self.trash, .directory)])
        let trashResult = hidden(trash, world(trashEmpty: false))
        #expect(!trashResult.contains(.emptyTrash))
        #expect(trashResult.contains(.paste) && trashResult.contains(.newFolder))
        // Nothing in the Trash to empty.
        #expect(hidden(trash, world(trashEmpty: true)).contains(.emptyTrash))
        #expect(!hidden(trash, world(trashEmpty: nil)).contains(.emptyTrash))
    }

    @Test func ejectNamesTheDiskAndIsLeftOutForAnythingElse() {
        let plain = subject(.favorite, [("/a/Folder", .directory)])
        #expect(hidden(plain, world()).contains(.eject))
        #expect(!labels(plain, world()).contains { $0.hasPrefix("Eject") })
        var disk = subject(.favorite, [("/Volumes/Backup", .directory)])
        disk.ejectableDiskName = "Backup"
        #expect(!hidden(disk, world()).contains(.eject))
        let menu = labels(disk, world())
        #expect(menu.first == "New Folder")
        // After the ways to open it.
        let eject = menu.firstIndex(of: "Eject “Backup”")
        #expect(eject != nil && eject == menu.firstIndex(of: "Reveal in Tree").map { $0 + 2 })
    }

    @Test func theBackgroundMenuHasNewFolderViewAsSortByAndEmptyTrashOnlyInTheTrash() {
        let background = subject(.background, [], scope: .background)
        let menu = labels(background, world(pasteDestination: true))
        #expect(
            menu == [
                "New Folder", "New File", "Get Info", "Calculate Size", "Paste", "Copy Path", "View As", "Group By",
                "Sort By", "Folder View", "Open in Terminal", "Show in Finder",
            ])
        let inTrash = hidden(background, world(current: Self.trash + "/old"))
        #expect(
            inTrash.contains(.paste) && inTrash.contains(.newFolder) && inTrash.contains(.newFile)
                && !inTrash.contains(.emptyTrash))
    }

    // Change Icon… is on a favorite's row alone: not on a place under Locations that is also a favorite, nor on a
    // favorite's row once it is no longer one.
    @Test func changeIconIsOnAFavoritesRowAlone() {
        let path = "/Users/me/Projects"
        let row = ContextMenuSubject(surface: .favorite, paths: [path], targetPath: path)
        let place = ContextMenuSubject(surface: .favorite, paths: [path], targetPath: path, isLocation: true)
        #expect(!hidden(row, world(favorites: [path])).contains(.changeIcon))
        #expect(hidden(row, world()).contains(.changeIcon))
        #expect(hidden(place, world(favorites: [path])).contains(.changeIcon))
        // A folder of the tree has no Change Icon… at all.
        #expect(
            !ContextMenuItems.items(surface: .treeFolder, options: ContextMenuOptions()).contains { item in
                if case .action(let id, _, _, _, _) = item { return id == .changeIcon }
                return false
            })
    }

    @Test func separatorsThatWouldStandFirstLastOrTwiceInARowAreDropped() {
        let items = ContextMenuItems.visibleItems(
            surface: .favorite, hidden: [.newFolder, .eject, .emptyTrash, .toggleFavorite, .paste, .copyPath])
        for (index, item) in items.enumerated() {
            if case .separator = item {
                #expect(index > 0 && index < items.count - 1)
                if case .separator = items[index + 1] { Issue.record("two separators in a row") }
            }
        }
        if case .separator = items.first { Issue.record("a separator first") }
        if case .separator = items.last { Issue.record("a separator last") }
        #expect(ContextMenuItems.visibleItems(surface: .background, hidden: Set(ContextMenuActionID.allCases)).isEmpty)
    }

    // The file a pane shows has the list's items for what is done to the file itself: Open first, Copy Image for a
    // picture, the tags, and nothing that would put a copy in the Trash or the file there again for one shown from the
    // Trash.
    @Test func theFileShownHasTheListsItemsForTheFileItself() {
        let picture = subject(.viewer, [("/Users/me/Pictures/a.jpg", .file)])
        #expect(
            labels(picture, world()) == [
                "Open", "Open With", "Reveal in Folder", "Copy", "Copy Image", "Copy Path", "Tags…", "Rename",
                "Duplicate",
                "Move to Trash", "Rotate Left", "Rotate Right", "Share…", "Get Info",
            ])
        #expect(labels(subject(.viewer, [("/a/b.txt", .file)]), world()).contains("Copy Text"))
        #expect(!labels(subject(.viewer, [("/a/b.pdf", .file)]), world()).contains { $0.hasPrefix("Copy C") })
        let trashed = hidden(subject(.viewer, [(Self.trash + "/a.jpg", .file)]), world())
        #expect(trashed.isSuperset(of: [.trash, .duplicate, .tags, .share]))
        #expect(!trashed.contains(.rename) && !trashed.contains(.copy))
        // While a file operation runs, nothing that would start another.
        let busy = hidden(picture, world(locked: true))
        #expect(busy.isSuperset(of: [.rename, .duplicate, .trash, .tags]))
        #expect(!busy.contains(.copy) && !busy.contains(.rotateLeft) && !busy.contains(.copyContents))
    }

    @Test func pasteGoesIntoTheFolderTheMenuIsFor() {
        let folder = subject(.content, [("/a/Folder", .directory)])
        #expect(ContextMenuRules.pasteDestination(folder, world(), clipboardSourcePaths: []) == "/a/Folder")
        // An item pasted into itself, a file, and search results: nowhere.
        #expect(ContextMenuRules.pasteDestination(folder, world(), clipboardSourcePaths: ["/a/Folder"]) == nil)
        #expect(
            ContextMenuRules.pasteDestination(
                subject(.content, [("/a/b.txt", .file)]), world(), clipboardSourcePaths: []) == nil)
        #expect(ContextMenuRules.pasteDestination(folder, world(search: true), clipboardSourcePaths: []) == nil)
        // The background pastes into the folder on screen, the sidebar into its row, and nothing into the Trash.
        let background = subject(.background, [], scope: .background)
        #expect(
            ContextMenuRules.pasteDestination(background, world(), clipboardSourcePaths: []) == "/Users/me/Documents")
        #expect(
            ContextMenuRules.pasteDestination(background, world(current: Self.trash), clipboardSourcePaths: []) == nil)
        let tree = subject(.treeFolder, [("/a/Tree", .directory)])
        #expect(ContextMenuRules.pasteDestination(tree, world(), clipboardSourcePaths: ["/a/Tree"]) == "/a/Tree")
    }

    /// A folder's menu has its own Paste as File, under Paste into Folder, which writes into that folder: for one
    /// folder of the list, a tree row or a favorite, with an image or text on the system's clipboard; never in search
    /// results or the Trash, nor while a write runs.
    @Test func pasteAsFileIntoFolderWritesIntoTheFolderTheMenuIsFor() {
        func withImage(
            current: String = "/Users/me/Documents", search: Bool = false, locked: Bool = false,
            kind: PasteAsFileKind? = .image
        ) -> ContextMenuWorld {
            var world = world(current: current, search: search, locked: locked, pasteDestination: true)
            world.pasteAsFileKind = kind
            return world
        }
        let folder = subject(.content, [("/a/Folder", .directory)])
        #expect(ContextMenuRules.pasteAsFileDestination(folder, withImage()) == "/a/Folder")
        let menu = labels(folder, withImage())
        let paste = menu.firstIndex(of: "Paste into Folder")
        #expect(paste != nil && menu[paste! + 1] == "Paste Image as File into Folder")
        // The background's own stays for the folder on screen, and only there.
        #expect(!menu.contains("Paste Image as File"))
        #expect(
            ContextMenuRules.options(folder, withImage(kind: .text), textEditorName: nil).pasteAsFileIntoFolderLabel
                == "Paste Text as File into Folder")
        // Nothing to write, a file, two folders, an alias of a folder, search results, a write running: left out.
        #expect(hidden(folder, withImage(kind: nil)).contains(.pasteAsFileIntoFolder))
        for other in [
            subject(.content, [("/a/b.txt", .file)]), subject(.content, [("/a/F", .directory), ("/a/G", .directory)]),
            subject(.content, [("/a/F alias", .aliasDirectory)]), subject(.content, [("/a/App.app", .bundle)]),
            subject(.search, [("/a/Folder", .directory)]),
        ] {
            #expect(hidden(other, withImage()).contains(.pasteAsFileIntoFolder), "\(other.paths)")
        }
        #expect(hidden(folder, withImage(search: true)).contains(.pasteAsFileIntoFolder))
        #expect(hidden(folder, withImage(locked: true)).contains(.pasteAsFileIntoFolder))
        // A tree row and a favorite write into their folder, the folder on screen too; the Trash's are left out.
        let tree = subject(.treeFolder, [("/a/Tree", .directory)])
        #expect(ContextMenuRules.pasteAsFileDestination(tree, withImage()) == "/a/Tree")
        #expect(labels(tree, withImage()).contains("Paste Image as File into Folder"))
        let favorite = subject(.favorite, [("/Users/me/Documents", .directory)])
        #expect(ContextMenuRules.pasteAsFileDestination(favorite, withImage()) == "/Users/me/Documents")
        #expect(hidden(subject(.favorite, [(Self.trash, .directory)]), withImage()).contains(.pasteAsFileIntoFolder))
        #expect(
            hidden(subject(.treeFolder, [(Self.trash + "/Old", .directory)]), withImage()).contains(
                .pasteAsFileIntoFolder))
        let inTrash = subject(.trash, [(Self.trash + "/Old", .directory)])
        #expect(hidden(inTrash, withImage(current: Self.trash)).contains(.pasteAsFileIntoFolder))
        // The background has no folder of its own to write into.
        #expect(
            hidden(subject(.background, [], scope: .background), withImage()).contains(.pasteAsFileIntoFolder))
    }

    @Test func theShortcutsAreCountedWithGroupedDigits() {
        #expect(FormatLocale.count(1_204) == "1,204")
        #expect(FormatLocale.count(7) == "7")
        #expect(FormatLocale.count(1234) == "1,234")
        #expect(FormatLocale.count(1_234_567) == "1,234,567")
    }
}
