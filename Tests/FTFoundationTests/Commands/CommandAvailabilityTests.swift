import FTTestSupport
import Foundation
import Testing

@testable import FTFoundation

struct CommandAvailabilityTests {
    typealias Context = CommandAvailabilityContext

    static func file(_ path: String) -> CommandEntry { CommandEntry(path: path, kind: .file) }
    static func directory(_ path: String) -> CommandEntry { CommandEntry(path: path, kind: .directory) }

    static func shortcutContext(
        focusedPane: FocusedPane? = .content, mainView: MainView = .explorer, copyPasteModalOpen: Bool = false,
        selectedTreeTargetKind: SelectedTreeTargetKind? = nil
    ) -> ShortcutContext {
        ShortcutContext(
            copyPasteModalOpen: copyPasteModalOpen, focusedPane: focusedPane, mainView: mainView,
            selectedTreeTargetKind: selectedTreeTargetKind)
    }

    /// One file selected in /Users/demo, an empty clipboard.
    static func context(
        _ configure: (inout Context) -> Void = { _ in }
    ) -> Context {
        let entries = [file("/Users/demo/file.txt"), file("/Users/demo/notes.md")]
        var context = Context(
            shortcutContext: shortcutContext(), currentPath: "/Users/demo",
            selectedPathsInViewOrder: ["/Users/demo/file.txt"], activeContentEntries: entries,
            hasSelectedEntry: true, selectedTreeTargetPath: nil, clipboardHasItems: false,
            pasteDestinationPath: "/Users/demo", isSearchMode: false, openItemLimit: 5, writeOperationLocked: false)
        configure(&context)
        return context
    }

    static func run(_ command: AppCommand, _ context: Context) -> Bool {
        CommandAvailability.canRun(command, context)
    }

    @Test func disablesSelectionCommandsWithoutAContentSelection() {
        let context = Self.context {
            $0.selectedPathsInViewOrder = []
            $0.hasSelectedEntry = false
        }
        for command in [
            AppCommand.openSelection, .editSelection, .copySelection, .cutSelection, .moveSelection,
            .renameSelection, .duplicateSelection, .trashSelection, .copyPath,
        ] {
            #expect(!Self.run(command, context), "\(command)")
        }
    }

    // View ▸ Compare: one picture selected alone, or two among those selected, as their extensions say, unless the
    // window says otherwise: of a file shown, as the viewer's C can act, or of one picture with no other in its folder.
    // One picture among other items has nothing to compare with, as Space and then C wouldn't. It doesn't wait while a
    // file shows.
    @Test func comparesAPictureSelectedOrAsTheWindowSays() {
        #expect(!Self.run(.compare, Self.context()))
        #expect(!Self.run(.compare, Self.context { $0.selectedPathsInViewOrder = [] }))
        #expect(Self.run(.compare, Self.context { $0.selectedPathsInViewOrder = ["/Users/demo/b.jpg"] }))
        #expect(
            !Self.run(
                .compare, Self.context { $0.selectedPathsInViewOrder = ["/Users/demo/a.txt", "/Users/demo/b.jpg"] }))
        #expect(
            Self.run(
                .compare,
                Self.context {
                    $0.selectedPathsInViewOrder = ["/Users/demo/a.txt", "/Users/demo/b.jpg", "/Users/demo/c.heic"]
                }))
        #expect(
            !Self.run(
                .compare,
                Self.context {
                    $0.selectedPathsInViewOrder = ["/Users/demo/b.jpg"]
                    $0.canCompare = false
                }))
        #expect(
            Self.run(
                .compare,
                Self.context {
                    $0.viewerViewShown = true
                    $0.canCompare = true
                }))
    }

    // The List's columns are chosen only in the List; Folder only for search results in it.
    @Test func dimsTheColumnsOutsideTheList() {
        let columns: [AppCommand] = [.showSizeColumn, .showKindColumn, .showTagsColumn, .showDateTakenColumn]
        for command in columns {
            #expect(Self.run(command, Self.context { $0.listColumnsShown = true }), "\(command)")
            #expect(!Self.run(command, Self.context { $0.listColumnsShown = false }), "\(command)")
        }
        let search = Self.context {
            $0.isSearchMode = true
            $0.listColumnsShown = false
        }
        #expect(!Self.run(.showFolderColumn, search))
        #expect(
            Self.run(
                .showFolderColumn,
                Self.context {
                    $0.isSearchMode = true
                    $0.listColumnsShown = true
                }))
    }

    // The Viewer view is a view of the folder: every view switches from it, ⌘6 included.
    @Test func theViewsSwitchFromTheViewerView() {
        let views: [AppCommand] = [
            .viewAsIcons, .viewAsList, .viewAsDetails, .viewAsPreviewGrid, .viewAsPreviewRows, .viewAsViewer,
        ]
        let inView = Self.context { $0.viewerViewShown = true }
        for command in views { #expect(Self.run(command, inView), "\(command)") }
    }

    @Test func requiresAReadyClipboardAndDestinationForPaste() {
        #expect(!Self.run(.pasteSelection, Self.context { $0.clipboardHasItems = false }))
        #expect(
            !Self.run(
                .pasteSelection,
                Self.context {
                    $0.clipboardHasItems = true
                    $0.pasteDestinationPath = nil
                }))
        #expect(Self.run(.pasteSelection, Self.context { $0.clipboardHasItems = true }))
    }

    @Test func copiesAndCutsTheTreesFolderFromTheTreeWhateverTheListHasSelected() {
        func treeContext(_ path: String?) -> Context {
            Self.context {
                $0.shortcutContext = Self.shortcutContext(
                    focusedPane: .tree, selectedTreeTargetKind: path == nil ? nil : .filesystemFolder)
                $0.selectedTreeTargetPath = path
                $0.selectedPathsInViewOrder = []
                $0.hasSelectedEntry = false
            }
        }
        for command in [AppCommand.copySelection, .cutSelection] {
            #expect(Self.run(command, treeContext("/Users/demo")))
            #expect(!Self.run(command, treeContext(nil)))
        }
    }

    @Test func showsAndClearsTheClipboardOnlyWhileItHoldsSomething() {
        let filled = Self.context { $0.clipboardHasItems = true }
        for command in [AppCommand.showClipboard, .clearClipboard] {
            #expect(!Self.run(command, Self.context()))
            #expect(Self.run(command, filled))
        }
    }

    @Test func requiresEditableFilesAndRespectsTheOpenItemLimitForEdit() {
        let textFile = Self.file("/Users/demo/file.txt")
        let folder = Self.directory("/Users/demo/Folder")
        #expect(
            Self.run(
                .editSelection,
                Self.context {
                    $0.selectedPathsInViewOrder = [textFile.path]
                    $0.activeContentEntries = [textFile]
                    $0.hasSelectedEntry = true
                }))
        #expect(
            !Self.run(
                .editSelection,
                Self.context {
                    $0.selectedPathsInViewOrder = [folder.path]
                    $0.activeContentEntries = [folder]
                    $0.hasSelectedEntry = true
                }))
        #expect(
            !Self.run(
                .editSelection,
                Self.context {
                    $0.selectedPathsInViewOrder = ["/Users/demo/file.txt", "/Users/demo/notes.md"]
                    $0.activeContentEntries = [textFile, Self.file("/Users/demo/notes.md")]
                    $0.hasSelectedEntry = true
                    $0.openItemLimit = 1
                }))
    }

    @Test func requiresASelectedItemAndRespectsTheOpenItemLimitForOpen() {
        #expect(
            !Self.run(
                .openSelection,
                Self.context {
                    $0.selectedPathsInViewOrder = []
                    $0.hasSelectedEntry = false
                }))
        #expect(
            !Self.run(
                .openSelection,
                Self.context {
                    $0.selectedPathsInViewOrder = ["/Users/demo/file.txt", "/Users/demo/notes.md"]
                    $0.openItemLimit = 1
                }))
    }

    @Test func allowsTreeSafeOpenTerminalAndCopyPathCommandsOnlyWithATreeTarget() {
        let withTarget = Self.context {
            $0.shortcutContext = Self.shortcutContext(focusedPane: .tree, selectedTreeTargetKind: .filesystemFolder)
            $0.selectedPathsInViewOrder = []
            $0.hasSelectedEntry = false
            $0.selectedTreeTargetPath = "/Users/demo/Folder"
        }
        #expect(Self.run(.openSelection, withTarget))
        #expect(Self.run(.openInTerminal, withTarget))
        #expect(Self.run(.copyPath, withTarget))

        let withoutTarget = Self.context {
            $0.shortcutContext = Self.shortcutContext(focusedPane: .tree, selectedTreeTargetKind: .filesystemFolder)
            $0.selectedPathsInViewOrder = []
            $0.hasSelectedEntry = false
            $0.selectedTreeTargetPath = nil
        }
        #expect(!Self.run(.openSelection, withoutTarget))
        #expect(!Self.run(.openInTerminal, withoutTarget))
        #expect(!Self.run(.copyPath, withoutTarget))
    }

    @Test func allowsOpenInTerminalFromContentWithNoSelectionWhenAFolderIsOpen() {
        #expect(
            Self.run(
                .openInTerminal,
                Self.context {
                    $0.selectedPathsInViewOrder = []
                    $0.hasSelectedEntry = false
                    $0.currentPath = "/Users/demo"
                }))
    }

    // Finding files, then moving, renaming, duplicating or trashing them, is a Finder flow.
    @Test func letsSearchResultsBeMovedRenamedDuplicatedAndTrashedButNotPastedInto() {
        let search = Self.context {
            $0.isSearchMode = true
            $0.selectedPathsInViewOrder = ["/Users/demo/file.txt"]
            $0.pasteDestinationPath = nil
        }
        #expect(Self.run(.moveSelection, search))
        #expect(Self.run(.renameSelection, search))
        #expect(Self.run(.duplicateSelection, search))
        #expect(Self.run(.trashSelection, search))
        #expect(!Self.run(.newFolder, search))
        #expect(!Self.run(.pasteSelection, search))
    }

    // A duplicate goes next to its original: results from two folders have no one folder.
    @Test func duplicatesSearchResultsOnlyWhenTheyShareAFolder() {
        let fromTwoFolders = Self.context {
            $0.isSearchMode = true
            $0.selectedPathsInViewOrder = ["/Users/demo/a.txt", "/Users/demo/Folder/b.txt"]
        }
        let fromOneFolder = Self.context {
            $0.isSearchMode = true
            $0.selectedPathsInViewOrder = ["/Users/demo/a.txt", "/Users/demo/b.txt"]
        }
        #expect(!Self.run(.duplicateSelection, fromTwoFolders))
        #expect(Self.run(.duplicateSelection, fromOneFolder))
        // Several results are renamed in the Rename sheet, each in its own folder.
        #expect(Self.run(.renameSelection, fromTwoFolders))
    }

    @Test func allowsNewFolderWheneverThereIsAFolderToMakeItIn() {
        #expect(
            Self.run(
                .newFolder,
                Self.context {
                    $0.selectedPathsInViewOrder = []
                    $0.hasSelectedEntry = false
                }))
        #expect(
            Self.run(
                .newFolder,
                Self.context {
                    $0.selectedPathsInViewOrder = ["/Users/demo/Folder"]
                    $0.activeContentEntries = [Self.directory("/Users/demo/Folder")]
                    $0.hasSelectedEntry = true
                }))
        // With files selected, or several items, the folder goes into the folder on screen.
        #expect(
            Self.run(
                .newFolder,
                Self.context { $0.selectedPathsInViewOrder = ["/Users/demo/file.txt", "/Users/demo/notes.md"] }))
        #expect(
            !Self.run(
                .newFolder,
                Self.context {
                    $0.currentPath = ""
                    $0.selectedPathsInViewOrder = ["/Users/demo/file.txt"]
                }))
    }

    // New Folder with Selection's folder is the one the selected items are in, spelled as their paths spell it: the
    // folder on screen may hold an accent decomposed where the disk, and so the rows, keep it composed.
    @Test func newFolderWithSelectionGoesBesideTheItemsHoweverTheFolderOnScreenSpellsAnAccent() {
        // As bytes: `String`'s own `==` takes the two spellings for one.
        func target(_ currentPath: String, _ selected: [String], searching: Bool = false) -> [UInt8]? {
            CommandAvailability.newFolderWithSelectionTarget(
                currentPath: currentPath, selectedPaths: selected, isSearchMode: searching, homePath: "/Users/demo"
            ).map { Array($0.utf8) }
        }
        func bytes(_ path: String) -> [UInt8] { Array(path.utf8) }
        let composed = "/Users/demo/caf\u{E9}"
        let decomposed = "/Users/demo/cafe\u{301}"
        #expect(target("/Users/demo", ["/Users/demo/a.txt", "/Users/demo/b.txt"]) == bytes("/Users/demo"))
        // The rows' spelling, whichever the folder on screen has.
        #expect(target(decomposed, [composed + "/a.txt", composed + "/b.txt"]) == bytes(composed))
        #expect(target(composed, [composed + "/a.txt"]) == bytes(composed))
        #expect(target(composed, [decomposed + "/a.txt"]) == bytes(decomposed))
        #expect(
            Self.run(
                .newFolderWithSelection,
                Self.context {
                    $0.currentPath = decomposed
                    $0.selectedPathsInViewOrder = [composed + "/a.txt", composed + "/b.txt"]
                }))
        // Items spelled two ways among themselves are not in one folder.
        #expect(target(decomposed, [composed + "/a.txt", decomposed + "/b.txt"]) == nil)
        // Case counts: a disk may keep the two apart.
        #expect(target("/Users/demo/Caf\u{E9}", [composed + "/a.txt"]) == nil)
        // An item of another folder, nothing selected, search results, the Trash, no folder on screen.
        #expect(target("/Users/demo", ["/Users/demo/a.txt", "/Users/demo/Folder/b.txt"]) == nil)
        #expect(target("/Users/demo", []) == nil)
        #expect(target("/Users/demo", ["/Users/demo/a.txt"], searching: true) == nil)
        #expect(target("/Users/demo/.Trash", ["/Users/demo/.Trash/a.txt"]) == nil)
        #expect(target("", ["/Users/demo/a.txt"]) == nil)
    }

    @Test func renamesOneSelectedItemInItsRowAndSeveralInTheRenameSheet() {
        #expect(Self.run(.renameSelection, Self.context { $0.selectedPathsInViewOrder = ["/Users/demo/file.txt"] }))
        #expect(
            Self.run(
                .renameSelection,
                Self.context { $0.selectedPathsInViewOrder = ["/Users/demo/file.txt", "/Users/demo/notes.md"] }))
        #expect(
            !Self.run(
                .renameSelection,
                Self.context {
                    $0.selectedPathsInViewOrder = []
                    $0.hasSelectedEntry = false
                }))
    }

    @Test func disablesWhatWouldStartAnotherOperationWhileAWriteOperationIsInFlight() {
        let context = Self.context {
            $0.writeOperationLocked = true
            $0.clipboardHasItems = true
        }
        #expect(!Self.run(.pasteSelection, context))
        #expect(!Self.run(.moveSelection, context))
        #expect(!Self.run(.newFolder, context))
        #expect(Self.run(.openSelection, context))
        // Filling the clipboard starts nothing, so it is not held back.
        #expect(Self.run(.copySelection, context))
        #expect(Self.run(.cutSelection, context))
        #expect(Self.run(.copyPath, context))
    }

    // A change of tags is a file operation: Tags… is off while another runs, on otherwise.
    @Test func tagsAreOffWhileAWriteOperationIsInFlight() {
        #expect(Self.run(.editTags, Self.select(Self.note)))
        #expect(!Self.run(.editTags, Self.select(Self.note) { $0.writeOperationLocked = true }))
    }

    @Test func stillRequiresContentFocusForContentOnlyActions() {
        #expect(!Self.run(.copySelection, Self.context { $0.shortcutContext = Self.shortcutContext(focusedPane: nil) }))
    }

    // MARK: Menu commands

    static let folder = directory("/Users/demo/Projects")
    static let note = file("/Users/demo/notes.md")
    static let entries = [folder, note]

    static func select(_ selected: CommandEntry..., configure: (inout Context) -> Void = { _ in }) -> Context {
        context {
            $0.activeContentEntries = entries
            $0.selectedPathsInViewOrder = selected.map(\.path)
            $0.hasSelectedEntry = !selected.isEmpty
            configure(&$0)
        }
    }

    static func treeFocused(_ path: String?, configure: (inout Context) -> Void = { _ in }) -> Context {
        context {
            $0.shortcutContext = shortcutContext(
                focusedPane: .tree, selectedTreeTargetKind: path == nil ? nil : .filesystemFolder)
            $0.activeContentEntries = entries
            $0.selectedPathsInViewOrder = []
            $0.hasSelectedEntry = false
            $0.selectedTreeTargetPath = path
            configure(&$0)
        }
    }

    static func target(_ context: Context) -> CommandAvailability.TargetContext {
        CommandAvailability.TargetContext(context)
    }

    @Test func opensOneSelectedFolderOrTheTreesFolderInANewTab() {
        let run = { (context: Context) in Self.run(.openSelectionInNewTab, context) }
        #expect(run(Self.select(Self.folder)))
        #expect(!run(Self.select(Self.note)))
        #expect(!run(Self.select(Self.folder, Self.note)))
        #expect(!run(Self.select()))
        #expect(run(Self.treeFocused("/Users")))
        #expect(!run(Self.treeFocused(nil)))
        #expect(CommandAvailability.newTabTargetPath(Self.target(Self.treeFocused("/Users"))) == "/Users")
    }

    @Test func needsASelectedItemForQuickLook() {
        #expect(Self.run(.quickLookSelection, Self.select(Self.note)))
        #expect(!Self.run(.quickLookSelection, Self.select()))
        #expect(!Self.run(.quickLookSelection, Self.treeFocused("/Users")))
    }

    @Test func addsTheSelectedFolderToTheFavoritesOrTheFolderOnScreenWithNothingSelected() {
        func favorite(_ context: Context) -> String? {
            CommandAvailability.favoriteTargetPath(Self.target(context))
        }
        #expect(favorite(Self.select(Self.folder)) == "/Users/demo/Projects")
        #expect(favorite(Self.select()) == "/Users/demo")
        #expect(favorite(Self.select(Self.note)) == nil)
        #expect(favorite(Self.select(Self.folder, Self.note)) == nil)
        #expect(favorite(Self.treeFocused("/Users")) == "/Users")
        // Search results are not a folder, and Trash is never added: it is always under Locations.
        #expect(favorite(Self.select { $0.isSearchMode = true }) == nil)
        #expect(
            favorite(Self.treeFocused("/Users/demo/.Trash") { $0.trashPath = "/Users/demo/.Trash" }) == nil)
        // A Trash favorite can be taken out from the File menu, as from its own menu.
        let trashFavorite = Self.treeFocused("/Users/demo/.Trash") {
            $0.trashPath = "/Users/demo/.Trash"
            $0.trashIsFavorite = true
        }
        #expect(favorite(trashFavorite) == "/Users/demo/.Trash")
        #expect(Self.run(.toggleFavorite, trashFavorite))
        #expect(Self.run(.toggleFavorite, Self.select(Self.folder)))
        #expect(!Self.run(.toggleFavorite, Self.select(Self.note)))
    }

    @Test func showsTheSelectionInFinderOrTheFolderOnScreenWithNothingSelected() {
        func paths(_ context: Context) -> [String] {
            CommandAvailability.showInFinderPaths(Self.target(context))
        }
        #expect(paths(Self.select(Self.folder, Self.note)) == ["/Users/demo/Projects", "/Users/demo/notes.md"])
        #expect(paths(Self.select()) == ["/Users/demo"])
        #expect(paths(Self.treeFocused("/Users")) == ["/Users"])
        #expect(Self.run(.showInFinder, Self.select()))
        #expect(!Self.run(.showInFinder, Self.select { $0.currentPath = "" }))
    }

    @Test func sizesTheSelectedFoldersOrTheFolderOnScreenWithNothingSelected() {
        func paths(_ context: Context) -> [String] {
            CommandAvailability.calculateSizePaths(Self.target(context))
        }
        #expect(paths(Self.select(Self.folder, Self.note)) == ["/Users/demo/Projects"])
        #expect(paths(Self.select()) == ["/Users/demo"])
        #expect(paths(Self.treeFocused("/Users")) == ["/Users"])
        // A location row (Home, a disk) in the tree shows its folder: that one is sized, never what is left selected
        // in the list.
        #expect(paths(Self.treeFocused(nil)) == ["/Users/demo"])
        let folder = Self.folder
        #expect(
            paths(
                Self.treeFocused(nil) {
                    $0.selectedPathsInViewOrder = [folder.path]
                    $0.hasSelectedEntry = true
                }) == ["/Users/demo"])
        #expect(Self.run(.calculateSize, Self.treeFocused(nil)))
        // Files alone have their size already; search results are no folder on screen.
        #expect(paths(Self.select(Self.note)) == [])
        #expect(paths(Self.select { $0.isSearchMode = true }) == [])
        #expect(Self.run(.calculateSize, Self.select(Self.folder)))
        #expect(!Self.run(.calculateSize, Self.select(Self.note)))
    }

    @Test func revealsASelectedSearchResultInItsFolderAndOnlyASearchResult() {
        #expect(Self.run(.revealInFolder, Self.select(Self.note) { $0.isSearchMode = true }))
        #expect(!Self.run(.revealInFolder, Self.select { $0.isSearchMode = true }))
        #expect(!Self.run(.revealInFolder, Self.select(Self.note)))
    }

    @Test func followsTheHistoryForBackAndForward() {
        #expect(!Self.run(.goBack, Self.select { $0.canGoBack = false }))
        #expect(Self.run(.goBack, Self.select { $0.canGoBack = true }))
        #expect(!Self.run(.goForward, Self.select { $0.canGoForward = false }))
        #expect(Self.run(.goForward, Self.select { $0.canGoForward = true }))
    }

    @Test func hasNoEnclosingFolderAtTheTopOfTheDisk() {
        #expect(Self.run(.goEnclosingFolder, Self.select()))
        #expect(!Self.run(.goEnclosingFolder, Self.select { $0.currentPath = "/" }))
        #expect(!Self.run(.goEnclosingFolder, Self.select { $0.currentPath = "" }))
    }

    // Search results sort by every field a folder does and by their folder, and have no Folders First.
    @Test func sortsSearchResultsByTheirFolderTooAndWithoutFoldersFirst() {
        let searching = Self.select { $0.isSearchMode = true }
        for command in [AppCommand.sortByName, .sortByModified, .sortBySize, .sortByKind] {
            #expect(Self.run(command, Self.select()), "\(command)")
            #expect(Self.run(command, searching), "\(command)")
        }
        #expect(!Self.run(.sortByFolder, Self.select()))
        #expect(Self.run(.sortByFolder, searching))
        #expect(Self.run(.toggleFoldersFirst, Self.select()))
        #expect(!Self.run(.toggleFoldersFirst, searching))
    }

    @Test func bringsBackTheLastResultsOnlyWhenThereAreSomeAndTheyAreNotOnScreen() {
        let withSearch = Self.select { $0.hasCachedSearch = true }
        #expect(Self.run(.showLastSearchResults, withSearch))
        #expect(!Self.run(.showLastSearchResults, Self.select { $0.hasCachedSearch = false }))
        #expect(
            !Self.run(
                .showLastSearchResults,
                Self.select {
                    $0.hasCachedSearch = true
                    $0.isSearchMode = true
                }))
    }

    @Test func needsASecondTabToMoveBetweenTabs() {
        #expect(!Self.run(.selectNextTab, Self.select { $0.tabCount = 1 }))
        #expect(Self.run(.selectPreviousTab, Self.select { $0.tabCount = 3 }))
    }

    @Test func opensHelpFromTheHelpPageTooButNotOverADialog() {
        let onHelp = Self.select { $0.shortcutContext = Self.shortcutContext(mainView: .help) }
        let overDialog = Self.select { $0.shortcutContext = Self.shortcutContext(copyPasteModalOpen: true) }
        #expect(Self.run(.openKeyboardShortcuts, onHelp))
        #expect(!Self.run(.goBack, onHelp))
        #expect(!Self.run(.openHelp, overDialog))
    }

    // ⌘A in a big folder once took seconds here: every command looked up every selected item by walking the whole
    // listing. The bound is far above the few milliseconds it takes now.
    @Test func buildsTheMenuStateForABigFolderWithEverythingSelectedWithoutAFreeze() {
        let entries = (0..<20_000).map { index in
            index % 10 == 0
                ? Self.directory("/Users/demo/big/folder-\(index)") : Self.file("/Users/demo/big/photo-\(index).jpg")
        }
        let context = Self.context {
            $0.currentPath = "/Users/demo/big"
            $0.activeContentEntries = entries
            $0.selectedPathsInViewOrder = entries.map(\.path)
            $0.hasSelectedEntry = !entries.isEmpty
            $0.homePath = "/Users/demo"
        }
        // CPU time of this thread, not wall time, so a busy machine does not fail it.
        let (state, elapsed) = CPUTime.measureThread {
            ApplicationMenuState.build(
                viewMode: .list, sortBy: .name, foldersFirst: true, hiddenFilesShown: false, folderTreeOpen: true,
                infoPanelOpen: false, favoriteIsSet: false, textEditing: false,
                canRun: { CommandAvailability.canRun($0, context) })
        }
        #expect(state.disabledCommands.contains(.editSelection))
        #expect(!state.disabledCommands.contains(.calculateSize))
        #expect(!state.disabledCommands.contains(.copySelection))
        #expect(elapsed < 1)
    }

    // While the Viewer view shows a file, the size commands zoom it as far as it zooms, whatever the folder's view allows, and
    // Zoom to Fit runs only then.
    @Test func theSizeCommandsZoomAFileThePaneShows() {
        let sizes: [AppCommand] = [.increaseSize, .decreaseSize, .resetSize]
        let folder = Self.context { $0.viewSizeSteps = .unavailable }
        #expect(sizes.allSatisfy { !Self.run($0, folder) })
        #expect(!Self.run(.zoomToFit, folder))
        let roomy = Self.context { $0.viewSizeSteps = ViewSize.Steps(bigger: true, smaller: true, reset: true) }
        #expect(sizes.allSatisfy { Self.run($0, roomy) })
        #expect(!Self.run(.zoomToFit, Self.context { $0.fileZoom = [.zoomToFit] }))

        let pdf = Self.context {
            $0.viewerViewShown = true
            $0.viewSizeSteps = .unavailable
            $0.fileZoom = [.increaseSize, .decreaseSize, .zoomToFit]
        }
        #expect(Self.run(.increaseSize, pdf) && Self.run(.decreaseSize, pdf) && Self.run(.zoomToFit, pdf))
        #expect(!Self.run(.resetSize, pdf))
        // Text, a picture: nothing zooms.
        let text = Self.context {
            $0.viewerViewShown = true
            $0.viewSizeSteps = ViewSize.Steps(bigger: true, smaller: true, reset: true)
        }
        #expect(sizes.allSatisfy { !Self.run($0, text) })
        #expect(!Self.run(.zoomToFit, text))
    }

    // Go to Page runs while the Viewer view shows a file of more than one page or slide.
    @Test func goToPageNeedsAFileOfPages() {
        #expect(!Self.run(.goToPage, Self.context { $0.filePageCount = 12 }))
        #expect(!Self.run(.goToPage, Self.context { $0.viewerViewShown = true }))
        #expect(
            !Self.run(
                .goToPage,
                Self.context {
                    $0.viewerViewShown = true
                    $0.filePageCount = 1
                }))
        #expect(
            Self.run(
                .goToPage,
                Self.context {
                    $0.viewerViewShown = true
                    $0.filePageCount = 2
                }))
    }

    // Select All is on in every view, and in the Viewer view while there is something in front to select: dimmed over a
    // movie, a card, or a picture whose text Live Text is still finding.
    @Test func selectAllInTheViewerFollowsWhatIsInFront() {
        #expect(Self.run(.editSelectAll, Self.context()))
        #expect(Self.run(.editSelectAll, Self.context { $0.viewerViewShown = true }))
        let something = Self.context {
            $0.viewerViewShown = true
            $0.viewerSelectsAll = true
        }
        #expect(Self.run(.editSelectAll, something))
        let nothing = Self.context {
            $0.viewerViewShown = true
            $0.viewerSelectsAll = false
        }
        #expect(!Self.run(.editSelectAll, nothing))
        // The other edit commands don't follow it.
        #expect(Self.run(.editCopy, nothing) == Self.run(.editCopy, something))
    }

    @Test func theTrashAndEjectRules() {
        let inTrash = Self.context {
            $0.homePath = "/Users/demo"
            $0.selectedPathsInViewOrder = ["/Users/demo/.Trash/old.txt"]
        }
        #expect(!Self.run(.trashSelection, inTrash))
        #expect(!Self.run(.duplicateSelection, inTrash))
        #expect(Self.run(.renameSelection, inTrash))
        #expect(Self.run(.trashSelection, Self.context { $0.homePath = "/Users/demo" }))
        // Delete Immediately is the other way round: only what is in the Trash, from the list, while no file operation
        // runs.
        #expect(Self.run(.deleteImmediately, inTrash))
        #expect(!Self.run(.deleteImmediately, Self.context { $0.homePath = "/Users/demo" }))
        var fromTree = inTrash
        fromTree.shortcutContext = Self.shortcutContext(focusedPane: .tree, selectedTreeTargetKind: .filesystemFolder)
        #expect(!Self.run(.deleteImmediately, fromTree))
        var locked = inTrash
        locked.writeOperationLocked = true
        #expect(!Self.run(.deleteImmediately, locked))
        #expect(
            !Self.run(
                .newFolder,
                Self.context {
                    $0.currentPath = "/Users/demo/.Trash"
                    $0.homePath = "/Users/demo"
                }))

        #expect(Self.run(.emptyTrash, Self.context()))
        #expect(Self.run(.emptyTrash, Self.context { $0.trashIsEmpty = false }))
        #expect(!Self.run(.emptyTrash, Self.context { $0.trashIsEmpty = true }))
        #expect(!Self.run(.ejectVolume, Self.context()))
        #expect(Self.run(.ejectVolume, Self.context { $0.ejectTargetPath = "/Volumes/Backup" }))
    }

    @Test func theGoPlacesNeedTheHomeFolderExceptTheDiskAndApplications() {
        #expect(Self.run(.goMacintoshHD, Self.context()))
        #expect(Self.run(.goApplications, Self.context()))
        #expect(!Self.run(.goDocuments, Self.context()))
        #expect(Self.run(.goDocuments, Self.context { $0.homePath = "/Users/demo" }))
        #expect(Self.run(.goTrash, Self.context { $0.homePath = "/Users/demo" }))
        #expect(!Self.run(.goTrash, Self.context { $0.homePath = "" }))
    }
}
