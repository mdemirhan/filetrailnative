// The Previews view: any size from 64 to 512 points, Grid and Rows, captions under and over, kept as the pane's, the
// background behind the pictures, and each pane its own
import AppKit
import FTFileSystem
import FTFoundation
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct PreviewsTests {
        @Test func viewAsPreviewsShowsAGridAtTheDefaultSizeWithNamesUnder() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, probe) = try await harness.openGrid(.viewAsPreviewGrid, files: 12)
            let previews = try #require(probe.pane as? PreviewsViewController)
            #expect(tab.viewState.viewMode == .previewGrid)
            #expect(tab.menuState.viewMode == .previewGrid)
            #expect(previews.metrics.size == 160 && previews.metrics.layout == .grid)
            #expect(previews.metrics.caption == .name && previews.metrics.captionPlace == .under)
            #expect(previews.thumbnailStore === PreviewThumbnails.store)
            #expect(previews.thumbnailPixelSize >= 256)
            #expect(probe.previewItems.count > 0 && probe.iconItems.isEmpty)
            #expect(tab.explorerToolbar.button(.viewMenu)?.iconName == .previewGrid)
            #expect(ApplicationMenu.sizeTitle(.increaseSize, viewMode: .previewGrid) == "Make Previews Bigger")
            await harness.close()
        }

        // In Grid, Make Bigger, Make Smaller, Default Size and the slider set any size from 64 to 512 in steps of 8,
        // which is the pane's and the app's, apart from the icons'. The size shows left of the layout and captions'
        // controls while it changes, never over them.
        @Test func theSizeGoesFrom64To512InStepsOf8AndIsSaved() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, probe) = try await harness.openGrid(.viewAsPreviewGrid, files: 12)
            let previews = try #require(probe.pane as? PreviewsViewController)
            let bar = tab.content.contentShell.pathBarRow
            tab.perform(.viewAsPreviewGrid)
            #expect(bar.showsSizeSlider && bar.sizeSlider.minValue == 64 && bar.sizeSlider.maxValue == 512)
            #expect(bar.sizeSlider.doubleValue == 160 && bar.sizeSlider.numberOfTickMarks == 0)
            #expect(tab.menuState.disabledCommands.filter { ViewSize.Change($0) != nil } == [.resetSize])
            tab.perform(.increaseSize)
            probe.layout()
            #expect(previews.metrics.size == 168)
            #expect(tab.preferences.previewPointSizes.grid == 168)
            // Rows keep their own.
            #expect(tab.preferences.previewPointSizes.rows == AppPreferenceLimits.previewSizeDefault(.rows))
            #expect(bar.sizeLabel.stringValue == "168 pt")
            bar.layoutSubtreeIfNeeded()
            #expect(!bar.sizeLabel.isHidden && !bar.previewOptions.isHidden)
            #expect(bar.sizeLabel.frame.maxX <= bar.previewOptions.frame.minX)
            #expect(bar.previewOptions.frame.maxX <= bar.sizeSlider.frame.minX)
            // The slider: a size between steps goes to the nearest.
            tab.content.previewSizeChanged(301, save: true)
            probe.layout()
            #expect(previews.metrics.size == 304 && tab.preferences.previewPointSizes.grid == 304)
            for _ in 0..<40 { tab.perform(.increaseSize) }
            #expect(previews.metrics.size == 512 && tab.menuState.disabledCommands.contains(.increaseSize))
            for _ in 0..<80 { tab.perform(.decreaseSize) }
            #expect(previews.metrics.size == 64 && tab.menuState.disabledCommands.contains(.decreaseSize))
            tab.perform(.resetSize)
            #expect(tab.preferences.previewPointSizes.grid == 160)
            // The icons keep their own size.
            #expect(tab.preferences.iconSize == AppPreferenceLimits.iconSizeDefault)
            // A pinch follows the fingers, and keeps the size once it ends.
            tab.content.previewSizePinched(to: 250, done: false)
            #expect(previews.metrics.size == 248 && tab.preferences.previewPointSizes.grid == 160)
            tab.content.previewSizePinched(to: 250, done: true)
            #expect(tab.preferences.previewPointSizes.grid == 248)
            #expect(tab.preferences.previewPointSizes.rows == AppPreferenceLimits.previewSizeDefault(.rows))
            await harness.close()
        }

        // View ▸ Switch Preview Grid and Rows and View ▸ Captions choose the view and the captions, checked in the menu,
        // kept as the pane's and the app's; where the captions go is dimmed while they show nothing, and all of them in
        // the other views.
        @Test func layoutAndCaptionsAreChosenFromTheMenuAndKept() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, probe) = try await harness.openGrid(.viewAsPreviewGrid, files: 12)
            let previews = try #require(probe.pane as? PreviewsViewController)
            func checked(_ command: AppCommand) -> Bool? {
                ApplicationMenu.itemStates(tab.menuState, window: .init(explorerFocused: true))
                    .first { $0.id == command.rawValue }?.checked
            }
            #expect(checked(.viewAsPreviewGrid) == true && checked(.previewCaptionName) == true)
            tab.perform(.viewAsPreviewRows)
            probe.layout()
            #expect(previews.metrics.layout == .rows && tab.content.mode == .previewRows)
            // Preview Rows starts with no captions; Grid's are its own.
            #expect(previews.metrics.caption == PreviewCaption.none)
            #expect(checked(.viewAsPreviewRows) == true && checked(.viewAsPreviewGrid) == false)
            tab.perform(.viewAsPreviewGrid)
            tab.perform(.previewCaptionDetails)
            tab.perform(.previewCaptionsOver)
            probe.layout()
            let look = PreviewLook(caption: .details, captionPlace: .over)
            #expect(previews.metrics.layout == .grid && previews.metrics.caption == .details)
            #expect(previews.metrics.captionPlace == .over)
            #expect(tab.preferences.previewLooks.grid == look)
            #expect(tab.preferences.previewLooks.rows == PreviewLooks.defaults.rows)
            #expect(checked(.viewAsPreviewGrid) == true && checked(.viewAsPreviewRows) == false)
            #expect(checked(.previewCaptionsOver) == true)
            // The status bar shows the same.
            let bar = tab.content.contentShell.pathBarRow
            #expect(bar.previewLook == look && !bar.previewOptions.isHidden)
            // Its menu checks the same.
            #expect(bar.previewOptions.checkedTitles == ["Details", "On Top", "Window", "Show as Files"])

            tab.perform(.previewCaptionNone)
            #expect(tab.menuState.disabledCommands.contains(.previewCaptionsUnder))
            #expect(tab.menuState.disabledCommands.contains(.previewCaptionsOver))
            #expect(!tab.menuState.disabledCommands.contains(.viewAsPreviewRows))

            tab.perform(.viewAsIcons)
            #expect(bar.previewLook == nil && bar.previewOptions.isHidden)
            for command in [AppCommand.togglePreviewLayout, .previewCaptionName, .previewCaptionsUnder] {
                #expect(tab.menuState.disabledCommands.contains(command))
            }
            // The background is a preview view's, or the Viewer's: dimmed in the other views too.
            #expect(tab.menuState.disabledCommands.contains(.pictureBackgroundBlack))
            await harness.close()
        }

        // The status bar's options set the view's captions as the menu does.
        @Test func theStatusBarSetsTheCaptions() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, probe) = try await harness.openGrid(.viewAsPreviewGrid, files: 6)
            let previews = try #require(probe.pane as? PreviewsViewController)
            let options = tab.content.contentShell.pathBarRow.previewOptions
            try options.choose("Details")
            #expect(previews.metrics.caption == .details)
            func onTop() -> NSMenuItem? { options.button.menu?.items.first { $0.title == "On Top" } }
            #expect(onTop()?.isEnabled == true)
            try options.choose("None")
            #expect(previews.metrics.caption == .none)
            #expect(onTop()?.isEnabled == false)
            // No sidecars in this folder: Sidecar Files is listed, and can be chosen, as in the toolbar's view menu.
            #expect(options.headings == ["Captions", "Background", "Sidecar Files"])
            #expect(options.button.menu?.items.first { $0.title == "Fold into Pictures" }?.isEnabled == true)
            try options.choose("Fold into Pictures")
            #expect(tab.content.columnState.previewSidecars == PreviewSidecars(grid: .fold, rows: .files))
            #expect(tab.content.mode == .previewGrid && tab.preferences.previewLooks.grid.caption == .none)
            await harness.close()
        }

        // A caption below is right under what is drawn in both layouts; On Top leaves the caption of what isn't a
        // picture (these are documents) below it, inside its place, with no fade.
        @Test func captionsAreUnderThePictureInBothLayoutsAndOverItsFoot() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, probe) = try await harness.openGrid(.viewAsPreviewGrid, files: 6)
            for layout in [AppCommand.viewAsPreviewGrid, .viewAsPreviewRows] {
                tab.perform(layout)
                tab.perform(.previewCaptionName)
                tab.perform(.previewCaptionsUnder)
                probe.layout()
                for item in probe.previewItems.values {
                    item.view.layoutSubtreeIfNeeded()
                    #expect(!item.caption.isHidden && item.fade.isHidden)
                    #expect(item.caption.frame.minY >= item.pictureFrame.maxY)
                    #expect(item.caption.frame.minY - item.pictureFrame.maxY <= PreviewPlaces.captionGap + 1)
                }
                tab.perform(.previewCaptionsOver)
                probe.layout()
                for item in probe.previewItems.values {
                    item.view.layoutSubtreeIfNeeded()
                    #expect(!item.caption.isHidden && item.fade.isHidden)
                    let drawn = item.iconView.isHidden ? item.pictureFrame : item.iconView.frame
                    #expect(item.caption.frame.minY >= drawn.maxY)
                    #expect(item.caption.frame.maxY <= item.view.bounds.maxY + 1)
                }
            }
            tab.perform(.previewCaptionNone)
            probe.layout()
            #expect(probe.previewItems.values.allSatisfy { $0.caption.isHidden && $0.fade.isHidden })
            await harness.close()
        }

        // The pane's size, layout and captions are kept with its tab: a pane opened from it shows them, another pane
        // keeps its own, and they come back with a saved tab.
        @Test func eachPaneKeepsItsOwnSizeLayoutAndCaptions() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _) = try await harness.openGrid(.viewAsPreviewGrid, files: 6)
            tab.perform(.viewAsPreviewGrid)
            tab.perform(.increaseSize)
            let left = tab.panes[0]
            let right = tab.openSecondPane()
            #expect(await waitUntil { right.loaded && right.hasShownFolder && !right.isNavigating })
            harness.layout(tab)
            // Opened from the left pane, it takes its size and look.
            #expect(right.content.mode == .previewGrid && right.content.previewSize == 168)
            tab.focusPane(right)
            tab.perform(.previewCaptionDetails)
            #expect(right.content.previewLook.caption == .details && left.content.previewLook.caption == .name)
            #expect(left.viewSizes?.previewLooks.grid.caption ?? .name == .name)
            #expect(right.viewSizes?.previewLooks.grid == PreviewLook(caption: .details, captionPlace: .under))
            // Each preview view's own: Rows' are as they were.
            tab.perform(.viewAsPreviewRows)
            #expect(right.content.mode == .previewRows && right.content.previewLook == PreviewLooks.defaults.rows)
            // The app's are the ones set last.
            #expect(tab.preferences.previewLooks.grid.caption == .details)
            await harness.close()
        }

        // Grid and Rows each have their own size: the slider, Make Bigger, Make Smaller, Default Size, a pinch and the
        // size shown act on the layout shown, and switching layout brings back the other's last size, nothing
        // converted. Both are the pane's and the app's, each layout's as set last.
        @Test func eachLayoutKeepsItsOwnSize() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, probe) = try await harness.openGrid(.viewAsPreviewGrid, files: 12)
            let previews = try #require(probe.pane as? PreviewsViewController)
            let bar = tab.content.contentShell.pathBarRow
            let pane = tab.activePane
            tab.perform(.viewAsPreviewGrid)
            tab.content.previewSizeChanged(200, save: true)
            probe.layout()
            #expect(previews.metrics.size == 200)
            tab.perform(.viewAsPreviewRows)
            probe.layout()
            // Rows were never set: they are as they first are, the slider and the size shown with them.
            #expect(previews.metrics.layout == .rows && previews.metrics.size == 192)
            #expect(bar.sizeSlider.doubleValue == 192 && tab.content.previewSize == 192)
            #expect(tab.menuState.disabledCommands.contains(.resetSize))
            tab.content.previewSizeChanged(320, save: true)
            probe.layout()
            #expect(previews.metrics.size == 320 && bar.sizeValue == 320)
            tab.perform(.viewAsPreviewGrid)
            probe.layout()
            #expect(previews.metrics.size == 200 && bar.sizeSlider.doubleValue == 200 && bar.sizeValue == 200)
            tab.perform(.viewAsPreviewRows)
            probe.layout()
            #expect(previews.metrics.size == 320)
            // The pane's own, and the app's.
            #expect(pane.viewSizes?.previewSizes.grid == 200)
            #expect(pane.viewSizes?.previewSizes.rows == 320)
            #expect(tab.preferences.previewPointSizes.grid == 200)
            #expect(tab.preferences.previewPointSizes.rows == 320)
            // Make Bigger in Rows goes by the pictures a row holds and changes Rows' size alone; Default Size in Grid
            // gives Grid 160 and leaves Rows'.
            tab.perform(.increaseSize)
            probe.layout()
            let rows = previews.metrics.size
            #expect(rows > 320 && tab.preferences.previewPointSizes.rows == Int(rows))
            #expect(tab.preferences.previewPointSizes.grid == 200)
            tab.perform(.viewAsPreviewGrid)
            tab.perform(.resetSize)
            probe.layout()
            #expect(previews.metrics.size == 160 && tab.preferences.previewPointSizes.grid == 160)
            #expect(tab.preferences.previewPointSizes.rows == Int(rows))
            // A pinch sets the layout shown.
            tab.content.previewSizePinched(to: 240, done: true)
            #expect(tab.preferences.previewPointSizes.grid == 240)
            #expect(tab.preferences.previewPointSizes.rows == Int(rows))
            await harness.close()
        }

        // A pane opened from another takes both its layouts' sizes; each pane keeps its own after, and the app's for
        // each layout are those set last in any pane.
        @Test func eachPaneKeepsBothLayoutsSizes() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _) = try await harness.openGrid(.viewAsPreviewGrid, files: 6)
            tab.perform(.viewAsPreviewGrid)
            tab.content.previewSizeChanged(200, save: true)
            tab.perform(.viewAsPreviewRows)
            tab.content.previewSizeChanged(320, save: true)
            tab.perform(.viewAsPreviewGrid)
            let left = tab.panes[0]
            let right = tab.openSecondPane()
            #expect(await waitUntil { right.loaded && right.hasShownFolder && !right.isNavigating })
            harness.layout(tab)
            #expect(right.content.previewSize == 200)
            #expect(right.viewSizes?.previewSizes.rows == 320)
            tab.focusPane(right)
            tab.perform(.viewAsPreviewRows)
            #expect(right.content.previewSize == 320)
            right.content.previewSizeChanged(400, save: true)
            // The left pane's Rows stay; the app's Rows follow the last change, its Grid the left pane's.
            #expect(left.viewSizes?.previewSizes.rows == 320 && left.content.previewSize == 200)
            #expect(right.viewSizes?.previewSizes.rows == 400)
            #expect(right.viewSizes?.previewSizes.grid == 200)
            #expect(tab.preferences.previewPointSizes.rows == 400)
            #expect(tab.preferences.previewPointSizes.grid == 200)
            // The tab saved, and its second pane, keep both.
            let saved = tab.openTab
            #expect(saved.viewSizes?.previewSizes.grid == 200)
            #expect(saved.viewSizes?.previewSizes.rows == 320)
            #expect(saved.secondPane?.viewSizes?.previewSizes.rows == 400)
            // Duplicate Tab takes both panes' sizes of both layouts.
            let group = try #require(tab.group)
            group.duplicateTab(tab)
            #expect(await waitUntil { group.tabs.count == 2 })
            let copy = try #require(group.tabs.first { $0 !== tab })
            copy.servicesOverride = tab.servicesOverride
            #expect(await waitUntil { copy.panes.count == 2 && copy.panes.allSatisfy { $0.viewSizes != nil } })
            #expect(copy.panes[0].viewSizes?.previewSizes == left.viewSizes?.previewSizes)
            #expect(copy.panes[1].viewSizes?.previewSizes == right.viewSizes?.previewSizes)
            await harness.close()
        }

        // A folder's view that keeps both preview views' keeps each one's: a change in the folder is the shown view's, of
        // the folder's view, unsaved until Save; the other's stays as saved, and the pane's own as they were.
        @Test func aFoldersViewKeepsEachLayoutsSize() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _) = try await harness.openGrid(.viewAsPreviewGrid, files: 6)
            let pane = tab.activePane
            tab.perform(.viewAsPreviewGrid)
            pane.setFolderViewKeeps(
                FolderViewSetting.options(of: .previewGrid) + FolderViewSetting.options(of: .previewRows), true)
            pane.updateFolderView()
            tab.content.previewSizeChanged(240, save: true)
            #expect(pane.shownFolderView?.unsaved == [.previewGridSize])
            tab.perform(.viewAsPreviewRows)
            tab.content.previewSizeChanged(400, save: true)
            let shown = try #require(pane.shownFolderView?.shown.sizes)
            #expect(shown.previewGrid?.size == 240 && shown.previewRows?.size == 400)
            #expect(pane.shownFolderView?.unsaved == [.previewGridSize, .previewRowsSize])
            #expect(pane.shownFolderView?.saved.sizes.previewGrid?.size == 160)
            #expect(pane.shownFolderView?.saved.sizes.previewRows?.size == 192)
            // The pane's own and the app's are as they were.
            #expect((pane.viewSizes?.previewSizes ?? tab.preferences.previewPointSizes) == .defaults)
            #expect(tab.preferences.previewPointSizes == .defaults)
            pane.updateFolderView()
            #expect(pane.shownFolderView?.saved.sizes.previewRows?.size == 400)
            #expect(pane.shownFolderView?.saved.sizes.previewGrid?.size == 240)
            tab.perform(.viewAsPreviewGrid)
            #expect(tab.content.previewSize == 240)
            await harness.close()
        }

        // A folder's view that keeps a preview view's captions keeps them apart from its size: a change in that folder is
        // a change of its view, the captions' alone, unsaved until Save, and the pane's own stay as they were.
        @Test func aFoldersViewKeepsTheLayoutAndCaptionsWithTheSize() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _) = try await harness.openGrid(.viewAsPreviewGrid, files: 6)
            let pane = tab.activePane
            pane.setFolderViewKeeps(.previewGridCaptions, true)
            pane.updateFolderView()
            tab.perform(.previewCaptionDetails)
            #expect(pane.shownFolderView?.unsaved == [.previewGridCaptions])
            #expect(pane.shownFolderView?.shown.sizes.previewGrid?.captions?.caption == .details)
            #expect(pane.shownFolderView?.shown.sizes.previewGrid?.size == nil)
            #expect(tab.content.previewLook.caption == .details)
            // The pane's own captions are as they were.
            #expect((pane.viewSizes?.previewLooks ?? tab.preferences.previewLooks).grid.caption == .name)
            pane.updateFolderView()
            #expect(pane.shownFolderView?.hasUnsavedChanges == false)
            #expect(pane.shownFolderView?.saved.sizes.previewGrid?.captions?.caption == .details)
            await harness.close()
        }

        // View ▸ Background Behind Pictures: each preview view's own, kept by the pane with its captions; the pane
        // draws it behind the pictures, and writes the captions and the group titles light over grey and black.
        @Test func theBackgroundBehindPicturesIsEachViewsAndLightensTheCaptions() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, probe) = try await harness.openGrid(.viewAsPreviewGrid, files: 6)
            let previews = try #require(probe.pane as? PreviewsViewController)
            #expect(previews.root.layer?.backgroundColor == nil)
            tab.perform(.pictureBackgroundNeutralGrey)
            probe.layout()
            #expect(tab.content.previewLook.background == .neutralGrey)
            #expect(tab.preferences.previewLooks.grid.background == .neutralGrey)
            #expect(tab.preferences.previewLooks.rows.background == .window)
            let grey = try #require(previews.root.layer?.backgroundColor.flatMap(NSColor.init(cgColor:)))
            let srgb = try #require(grey.usingColorSpace(.sRGB))
            #expect(abs(srgb.redComponent - 118.0 / 255) < 0.01 && srgb.redComponent == srgb.blueComponent)
            let item = try #require(probe.previewItems.values.first)
            #expect(item.caption.textColor?.usingColorSpace(.sRGB)?.whiteComponentLevel ?? 0 > 0.9)
            #expect(previews.itemsBackground == .neutralGrey)
            // Over 18% grey the details aren't dimmed, where any dimming reads badly; over black they are.
            #expect(item.caption.detailsColor.alphaComponent == 1)
            tab.perform(.pictureBackgroundBlack)
            #expect(
                previews.root.layer?.backgroundColor.flatMap(NSColor.init(cgColor:))?.usingColorSpace(.sRGB)?
                    .redComponent == 0)
            probe.layout()
            let onBlack = try #require(probe.previewItems.values.first)
            #expect(onBlack.caption.detailsColor.alphaComponent == 0.78)
            // Preview Rows has its own, the window's; back in Grid, black again.
            tab.perform(.viewAsPreviewRows)
            #expect(previews.root.layer?.backgroundColor == nil && previews.itemsBackground == .window)
            #expect(tab.content.previewLook.background == .window && tab.menuState.pictureBackground == .window)
            tab.perform(.viewAsPreviewGrid)
            #expect(
                previews.root.layer?.backgroundColor.flatMap(NSColor.init(cgColor:))?.usingColorSpace(.sRGB)?
                    .redComponent == 0)
            tab.perform(.pictureBackgroundWindow)
            #expect(previews.root.layer?.backgroundColor == nil && previews.itemsBackground == .window)
            await harness.close()
        }

        // What the pane says in place of items, an empty folder's line, is written on the background behind the
        // pictures: light over grey and black, not dimmed over grey, and in the theme's colors in the other views.
        @Test func theMessagesAreWrittenOnTheBackground() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _) = try await harness.openGrid(.viewAsPreviewGrid, files: 0)
            let state = tab.content.container.stateView
            #expect(await waitUntil { if case .empty = state.kind { true } else { false } })
            func lineColor() throws -> NSColor {
                let line = try #require(identified("content.state.empty", in: state).first as? ThemedText)
                return try #require(line.textColor?.usingColorSpace(.sRGB))
            }
            let themed = try lineColor()
            #expect(themed == NSColor(tab.content.theme.palette.textSecondary).usingColorSpace(.sRGB))
            tab.perform(.pictureBackgroundNeutralGrey)
            #expect(state.background == .neutralGrey)
            let onGrey = try lineColor()
            #expect(onGrey.redComponent == 1 && onGrey.alphaComponent == 1)
            tab.perform(.pictureBackgroundBlack)
            let onBlack = try lineColor()
            #expect(onBlack.redComponent == 1 && onBlack.alphaComponent == 0.78)
            // Preview Rows has the window's; the List draws no background, though the pane keeps Grid's black.
            tab.perform(.viewAsPreviewRows)
            #expect(state.background == .window)
            #expect(try lineColor() == themed)
            tab.perform(.viewAsPreviewGrid)
            #expect(state.background == .black)
            tab.perform(.viewAsList)
            #expect(tab.content.pictureBackground == .black)
            #expect(state.background == .window)
            #expect(try lineColor() == themed)
            await harness.close()
        }

        // The message's button (Search Subfolders, Open Privacy Settings) is drawn in the dark look over grey and
        // black, and in the window's own look over the window's color.
        @Test func theMessagesButtonIsDarkOverGreyAndBlack() throws {
            let state = ContentStateView(frame: NSRect(x: 0, y: 0, width: 600, height: 400))
            state.onSearchSubfolders = {}
            func look() throws -> NSAppearance.Name? {
                let push = try #require(identified("content.state.button", in: state).first as? NSButton)
                return push.appearance?.name
            }
            let now = AppearanceModel.shared.theme
            for kind in [ContentStateKind.noMatches(query: "x"), .fullDiskAccess] {
                state.show(kind, theme: now, over: .window)
                #expect(try look() == nil)
                state.setBackground(.neutralGrey)
                #expect(try look() == .darkAqua)
                state.setBackground(.black)
                #expect(try look() == .darkAqua)
            }
        }

        // A card's title (Loading) and its border are light over grey and black too, the title not dimmed over grey;
        // and a state written again for another background takes the theme of now, not the one it was first shown in.
        @Test func aCardIsWrittenOnTheBackgroundInTheThemeOfNow() throws {
            let state = ContentStateView(frame: NSRect(x: 0, y: 0, width: 600, height: 400))
            func titleColor() throws -> NSColor {
                let title = try #require(identified("content.state.title", in: state).first as? ThemedText)
                return try #require(title.textColor?.usingColorSpace(.sRGB))
            }
            let now = AppearanceModel.shared.theme
            state.show(.loading, theme: now)
            #expect(try titleColor() == NSColor(now.palette.textPrimary).usingColorSpace(.sRGB))
            state.setBackground(.neutralGrey)
            #expect(try titleColor().redComponent == 1 && titleColor().alphaComponent == 1)
            state.setBackground(.black)
            let onBlack = try titleColor()
            #expect(onBlack.redComponent == 1 && onBlack.alphaComponent == 0.96)
            state.setBackground(.window)
            #expect(try titleColor() == NSColor(now.palette.textPrimary).usingColorSpace(.sRGB))

            let other = Theme(appearance: now.appearance == .dark ? .light : .dark, accentHex: now.accentHex)
            state.onSearchSubfolders = {}
            state.show(.noMatches(query: "x"), theme: other)
            state.setBackground(.black)
            let button = try #require(identified("content.state.button", in: state).first as? SystemButton)
            #expect(button.theme == now)
        }

        // ↑ and ↓ go to the item of the row above or below nearest across, and a page key by as many rows as fit.
        @Test func theArrowKeysGoByTheRows() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, probe) = try await harness.openGrid(.viewAsPreviewGrid, files: 40)
            let previews = try #require(probe.pane as? PreviewsViewController)
            let paths = tab.content.entries.map(\.path)
            tab.content.select(paths: [paths[0]])
            probe.key("ArrowDown")
            let row = previews.places.rows[1].items
            #expect(tab.content.selection.paths == [paths[row.lowerBound]])
            probe.key("ArrowRight")
            #expect(tab.content.selection.paths == [paths[row.lowerBound + 1]])
            probe.key("ArrowUp")
            #expect(
                previews.places.row(ofItem: try #require(tab.content.position(of: tab.content.selection.leadPath))) == 0
            )
            probe.key("PageDown")
            let lead = try #require(tab.content.position(of: tab.content.selection.leadPath))
            #expect((previews.places.row(ofItem: lead) ?? 0) > 1)
            #expect(previews.isWhollyInView(index: lead))
            await harness.close()
        }

        // In Rows each Make Bigger takes a picture or so out of every full row, and Make Smaller puts them back: no
        // step goes by without a change, as steps of 8 points did while the rows still held as many.
        @Test func rowsStepByThePicturesTheyHold() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, probe) = try await harness.openGrid(.viewAsPreviewGrid, files: 80)
            let previews = try #require(probe.pane as? PreviewsViewController)
            tab.perform(.viewAsPreviewRows)
            probe.layout()
            #expect(previews.metrics.layout == .rows)
            // How many a full row holds on average.
            func perRow() -> Double {
                let full = previews.places.rows.dropLast()
                return full.isEmpty ? 0 : Double(full.reduce(0) { $0 + $1.items.count }) / Double(full.count)
            }
            for _ in 0..<12 { tab.perform(.decreaseSize) }
            probe.layout()
            var counts = [perRow()]
            // Until no step holds fewer: the next would be past the largest size.
            while previews.metrics.size < 512, counts.count < 40 {
                let size = previews.metrics.size
                tab.perform(.increaseSize)
                probe.layout()
                guard previews.metrics.size != size else { break }
                counts.append(perRow())
            }
            #expect(counts.count > 5)
            // Fewer at every step, and never more than two or so fewer at once.
            for (before, after) in zip(counts, counts.dropFirst()) where after > 1 {
                #expect(after < before && before - after <= 2.5, "\(counts)")
            }
            #expect(Int(previews.metrics.size) % 8 == 0)
            await harness.close()
        }

        /// A trackpad's magnify event, made and never posted: `magnification` is how far the fingers moved since the
        /// last one. The gesture's fields are what macOS writes in such an event (its type, the zoom, the phase).
        private func magnify(_ phase: NSEvent.Phase, by magnification: Double) throws -> NSEvent {
            let event = try #require(CGEvent(source: nil))
            event.type = try #require(CGEventType(rawValue: 29))
            event.setIntegerValueField(try #require(CGEventField(rawValue: 110)), value: 8)
            event.setDoubleValueField(try #require(CGEventField(rawValue: 113)), value: magnification)
            let written: Int64 = phase == .began ? 1 : phase == .changed ? 2 : 4
            event.setIntegerValueField(try #require(CGEventField(rawValue: 132)), value: written)
            let made = try #require(NSEvent(cgEvent: event))
            #expect(made.type == .magnify && made.phase == phase)
            return made
        }

        // A pinch adds up its events, each the fingers' move since the last: five small spreads make the previews half
        // as big again, not a tenth. Past the largest size, fingers turned back answer at once, and the size is kept
        // once the pinch ends.
        @Test func aPinchAddsUpItsMoves() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, probe) = try await harness.openGrid(.viewAsPreviewGrid, files: 12)
            let previews = try #require(probe.pane as? PreviewsViewController)
            tab.perform(.viewAsPreviewGrid)
            #expect(previews.metrics.size == 160)
            _ = previews.magnify(try magnify(.began, by: 0))
            for _ in 0..<5 { _ = previews.magnify(try magnify(.changed, by: 0.1)) }
            #expect(previews.metrics.size == 240)
            _ = previews.magnify(try magnify(.changed, by: -0.2))
            #expect(previews.metrics.size == 208)
            for _ in 0..<20 { _ = previews.magnify(try magnify(.changed, by: 0.5)) }
            #expect(previews.metrics.size == 512)
            _ = previews.magnify(try magnify(.changed, by: -0.1))
            #expect(previews.metrics.size == 496)
            #expect(tab.preferences.previewPointSizes.grid == 160)
            _ = previews.magnify(try magnify(.ended, by: 0))
            #expect(tab.preferences.previewPointSizes.grid == 496)
            #expect(tab.preferences.previewPointSizes.rows == 192)
            await harness.close()
        }

        @Test func eachPaneShowsItsOwnView() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _) = try await harness.openGrid(.viewAsPreviewGrid, files: 6)
            let right = tab.openSecondPane()
            #expect(await waitUntil { right.loaded && right.hasShownFolder && !right.isNavigating })
            harness.layout(tab)
            #expect(tab.panes[0].content.pane is PreviewsViewController)
            #expect(right.viewMode == .previewGrid)
            tab.focusPane(right)
            tab.perform(.viewAsDetails)
            #expect(right.content.pane is ListViewController)
            #expect(tab.panes[0].content.pane is PreviewsViewController)
            await harness.close()
        }
    }
}

extension NSColor {
    /// The color's brightness in sRGB, for a test.
    fileprivate var whiteComponentLevel: CGFloat { (redComponent + greenComponent + blueComponent) / 3 }
}
