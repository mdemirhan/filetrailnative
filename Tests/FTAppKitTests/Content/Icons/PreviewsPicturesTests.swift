// The Previews view's pictures: shapes read ahead from the files, a drag-to-select that goes by where each picture is,
// the place kept at another size, the average color and the fade, the format's badge and the tags, the previews let
// go once no pane shows the view, and sharper ones on a sharper screen
import AppKit
import FTFileSystem
import FTFoundation
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct PreviewsPicturesTests {
        /// A picture of one color, `width` by `height` pixels, as PNG (or JPEG, by the name's extension).
        private func writePicture(
            _ url: URL, width: Int, height: Int, red: CGFloat = 0.2, green: CGFloat = 0.5, blue: CGFloat = 0.3
        ) throws {
            let context = try #require(
                CGContext(
                    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            context.setFillColor(CGColor(srgbRed: red, green: green, blue: blue, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            let image = try #require(context.makeImage())
            let type = url.pathExtension == "jpg" ? UTType.jpeg : UTType.png
            let destination = try #require(
                CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(destination, image, nil)
            #expect(CGImageDestinationFinalize(destination))
        }

        /// A window on a folder of pictures `width` by `height`, in the Previews view, each showing its preview: the
        /// first `shown` of them, when the others are out of view.
        private func openPictures(
            _ harness: ExplorerHarness, _ names: [String], width: Int, height: Int, shown: Int? = nil,
            layout: PreviewsLayout = .rows
        ) async throws -> (MainWindowController, GridProbe, PreviewsViewController) {
            let folder = try harness.makeFolder(named: "Pictures", files: 0)
            for name in names { try writePicture(folder.appendingPathComponent(name), width: width, height: height) }
            let tab = try await harness.open(folder.path)
            tab.perform(layout == .rows ? .viewAsPreviewRows : .viewAsPreviewGrid)
            // Names below, as these tests read where captions go; Preview Rows starts with none.
            tab.perform(.previewCaptionName)
            let probe = GridProbe(tab: tab)
            #expect(await waitUntil { tab.content.entries.count == names.count && probe.pane != nil })
            harness.layout(tab)
            probe.layout()
            let previews = try #require(probe.pane as? PreviewsViewController)
            #expect(
                await waitUntil {
                    probe.layout()
                    return names.prefix(shown ?? names.count).allSatisfy {
                        probe.previewItems[$0]?.picture.image != nil
                    }
                })
            probe.layout()
            return (tab, probe, previews)
        }

        private func path(_ tab: MainWindowController, _ name: String) throws -> String {
            try #require(tab.content.entries.first { $0.name == name }).path
        }

        // MARK: Shapes

        // In Rows each place takes its picture's shape, read from the file's header before its preview comes: a
        // panorama is three times as wide as it is high, an upright picture narrower than high.
        @Test func rowsTakeEachPicturesShapeFromItsFile() async throws {
            let harness = try ExplorerHarness.windowless()
            let folder = try harness.makeFolder(named: "Shapes", files: 0)
            try writePicture(folder.appendingPathComponent("a wide.png"), width: 1500, height: 500)
            try writePicture(folder.appendingPathComponent("b tall.png"), width: 400, height: 600)
            let tab = try await harness.open(folder.path)
            tab.perform(.viewAsPreviewGrid)
            tab.perform(.viewAsPreviewRows)
            let probe = GridProbe(tab: tab)
            #expect(await waitUntil { tab.content.entries.count == 2 && probe.pane != nil })
            harness.layout(tab)
            let previews = try #require(probe.pane as? PreviewsViewController)
            #expect(
                await waitUntil {
                    let places = previews.places
                    guard let wide = places.place(ofItem: 0), let tall = places.place(ofItem: 1) else { return false }
                    return abs(wide.width / places.rows[0].pictureHeight - 3) < 0.05
                        && abs(tall.width / places.rows[0].pictureHeight - 2.0 / 3) < 0.05
                })
            // Read once, kept for the app.
            let key = DiskPath(try path(tab, "a wide.png"))
            #expect(
                PreviewFactsCache.shared.facts(of: key, PreviewFactsCache.Stamp(tab.content.entries[0]))??.aspect == 3)
            await harness.close()
        }

        // MARK: Drag-to-select

        // In Grid a wide photo sits in the middle of its square: a box over it selects it, one in the empty space
        // above it selects nothing, and one on its caption under it selects it.
        @Test func aDragToSelectGoesByWhereEachPictureIs() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, probe, previews) = try await openPictures(harness, ["a.png", "b.png"], width: 900, height: 300)
            tab.perform(.viewAsPreviewGrid)
            probe.layout()
            let item = try #require(probe.previewItems["a.png"])
            item.view.layoutSubtreeIfNeeded()
            let grid = previews.collection
            let picture = item.picture.convert(item.picture.bounds, to: grid)
            let place = item.view.frame
            #expect(picture.width > picture.height * 2.5)
            #expect(picture.minY - place.minY > 20)

            func drag(from start: NSPoint, to end: NSPoint) -> [String] {
                previews.selectFromOutside([])
                probe.press(at: probe.point(in: grid, at: start), moves: [probe.point(in: grid, at: end)])
                return probe.selectedNames
            }
            #expect(
                drag(
                    from: NSPoint(x: picture.minX - 4, y: picture.midY),
                    to: NSPoint(x: picture.minX + 6, y: picture.midY + 8))
                    == ["a.png"])
            // Through the empty space above it, across the place's whole width.
            #expect(
                drag(
                    from: NSPoint(x: place.minX + 2, y: place.minY + 2), to: NSPoint(x: place.maxX, y: picture.minY - 2)
                )
                    == [])
            // On its caption, under the picture.
            let caption = item.caption.convert(item.caption.bounds, to: grid)
            #expect(
                drag(
                    from: NSPoint(x: caption.midX, y: caption.maxY + 1),
                    to: NSPoint(x: caption.midX + 4, y: caption.midY))
                    == ["a.png"])
            await harness.close()
        }

        // MARK: Keeping the place

        // Make Bigger and another layout keep the item at the top left where it is on screen.
        @Test func anotherSizeOrLayoutKeepsTheItemAtTheTop() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, probe) = try await harness.openGrid(.viewAsPreviewGrid, files: 80)
            let previews = try #require(probe.pane as? PreviewsViewController)
            let clip = previews.scroll.contentView
            let target = try #require(previews.places.rows.dropFirst(6).first)
            previews.scrollClamped(to: NSPoint(x: 0, y: target.top))
            probe.layout()
            let top = target.items.lowerBound
            func offset() -> Double {
                (previews.places.place(ofItem: top)?.y ?? 0) - Double(clip.bounds.origin.y)
            }
            #expect(abs(offset()) < 1)
            tab.perform(.increaseSize)
            probe.layout()
            #expect(abs(offset()) < 1)
            tab.perform(.viewAsPreviewGrid)
            probe.layout()
            #expect(abs(offset()) < 1)
            await harness.close()
        }

        // The selected file is in view when the pane switches to Previews from another view.
        @Test func theSelectedFileIsInViewWhenThePaneSwitchesToPreviews() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, probe) = try await harness.openGrid(.viewAsIcons, files: 80)
            tab.perform(.viewAsDetails)
            let chosen = tab.content.entries[70]
            tab.content.select(paths: [chosen.path])
            tab.perform(.viewAsPreviewGrid)
            harness.layout(tab)
            probe.layout()
            let previews = try #require(probe.pane as? PreviewsViewController)
            #expect(previews.isWhollyInView(index: 70))
            await harness.close()
        }

        // MARK: The previews kept

        // The panes are counted, and what they share is let go a little after the last one went, unless one came
        // back meanwhile.
        @Test func whatThePanesShareGoesALittleAfterTheLastPane() async {
            var drops = 0
            let panes = PreviewPanes { drops += 1 }
            panes.delay = 0.05
            panes.appeared()
            panes.appeared()
            panes.disappeared()
            #expect(panes.shown == 1 && !panes.isWaiting)
            panes.disappeared()
            #expect(panes.shown == 0 && panes.isWaiting && drops == 0)
            // Back before the wait is over: nothing is let go.
            panes.appeared()
            #expect(!panes.isWaiting)
            try? await Task.sleep(for: .milliseconds(150))
            #expect(drops == 0)
            panes.disappeared()
            #expect(await waitUntil { drops == 1 })
            #expect(!panes.isWaiting)
            try? await Task.sleep(for: .milliseconds(150))
            #expect(drops == 1)
        }

        // The last pane that shows the Previews view going to another view lets the previews go; their average colors
        // stay, so going back shows each place's color at once while the pictures come again.
        @Test func thePreviewsGoOnceNoPaneShowsThePreviewsViewAndTheirColorsStay() async throws {
            let panes = PreviewThumbnails.panes
            let delay = panes.delay
            defer { panes.delay = delay }
            let harness = try ExplorerHarness.windowless()
            // A pane an earlier test let go of is freed a moment after it: waited for, so only one kept for good counts.
            #expect(
                await waitUntil { panes.shown == 0 },
                "a pane of an earlier test still counts as showing the Previews view")
            let before = panes.shown
            let (tab, _, _) = try await openPictures(harness, ["a.png"], width: 300, height: 200)
            let picture = try path(tab, "a.png")
            #expect(panes.shown == before + 1)
            #expect(PreviewThumbnails.store.loadedPicture(forPath: picture) != nil)
            #expect(PreviewThumbnails.store.memoryUsed > 0)

            // To the Icons view and back before the wait is over: the previews stay.
            panes.delay = 30
            tab.perform(.viewAsIcons)
            #expect(await waitUntil { panes.shown == before })
            #expect(panes.isWaiting == (before == 0))
            tab.perform(.viewAsPreviewGrid)
            #expect(await waitUntil { panes.shown == before + 1 })
            #expect(!panes.isWaiting)
            #expect(PreviewThumbnails.store.loadedPicture(forPath: picture) != nil)

            // Away for good.
            panes.delay = 0.05
            tab.perform(.viewAsDetails)
            #expect(await waitUntil { panes.shown == before })
            if before == 0 {
                #expect(await waitUntil { PreviewThumbnails.store.count == 0 })
                #expect(PreviewThumbnails.store.memoryUsed == 0)
                #expect(!panes.isWaiting)
            }
            let color = try #require(PreviewThumbnails.store.averageColor(forPath: picture))
            #expect(abs(Int(color.green) - 128) <= 2 && abs(Int(color.red) - 51) <= 2)
            await harness.close()
        }

        // MARK: Waiting for the previews

        // The previews of the page below the one on screen are asked for ahead of need: scrolled to, they show in
        // their first frame.
        @Test func theNextPageIsAskedForAheadOfNeed() async throws {
            let harness = try ExplorerHarness.windowless()
            let names = (0..<60).map { String(format: "%02d.png", $0) }
            let (tab, probe, previews) = try await openPictures(harness, names, width: 300, height: 200, shown: 2)
            // Once the rows have settled: while they wait, the items on screen not shown yet are asked for too.
            #expect(await waitUntil { !previews.isSettling })
            let clip = previews.scroll.contentView.bounds
            let shown = previews.items(in: clip, viewport: clip.size)
            let paths = try names.map { try path(tab, $0) }
            let store = PreviewThumbnails.store
            #expect(await waitUntil { !previews.prefetchedPaths.isEmpty })
            let ahead = previews.prefetchedPaths
            #expect(ahead.allSatisfy { path in !shown.contains(paths.firstIndex(of: path) ?? -1) })
            #expect(ahead.allSatisfy { path in (paths.firstIndex(of: path) ?? 0) >= shown.upperBound })
            #expect(await waitUntil { ahead.allSatisfy { store.loadedPicture(forPath: $0) != nil } })

            previews.scrollClamped(to: NSPoint(x: 0, y: clip.maxY))
            probe.layout()
            for (name, item) in probe.previewItems where ahead.contains(try path(tab, name)) {
                #expect(item.picture.image != nil && !item.isWaitingForPicture)
            }
            await harness.close()
        }

        // Out of sight (its tab in the background), a pane reads nothing ahead: a settings change that reaches every
        // pane asks for no page of previews, and its folder read again reads no headers; once it shows again, both go on.
        @Test func aPaneOutOfSightReadsNothingAhead() async throws {
            let harness = try ExplorerHarness.windowless()
            let names = (0..<60).map { String(format: "%02d.png", $0) }
            let (tab, _, previews) = try await openPictures(harness, names, width: 300, height: 200, shown: 2)
            defer {
                tab.updatePreferences { $0.memoryForSpeed = .standard }
                PreviewThumbnails.apply(.standard)
            }
            #expect(await waitUntil { !previews.prefetchedPaths.isEmpty })
            #expect(await waitUntil { !previews.isReadingFacts })
            previews.viewDidDisappear()
            #expect(previews.prefetchedPaths.isEmpty && !previews.mayReadAhead)
            tab.updatePreferences { $0.memoryForSpeed = .more }
            PreviewFactsCache.shared.removeAll()
            previews.reload(scrollToTop: false)
            try await Task.sleep(for: .milliseconds(300))
            #expect(previews.prefetchedPaths.isEmpty)
            #expect(!previews.isReadingFacts && PreviewFactsCache.shared.count == 0)
            previews.viewDidAppear()
            #expect(await waitUntil { !previews.prefetchedPaths.isEmpty })
            #expect(await waitUntil { PreviewFactsCache.shared.count >= names.count })
            await harness.close()
        }

        // A preview not known yet is waited for with its place showing a faint fill, its average color once one was
        // kept, and the icon never; the picture fades in over it when it comes.
        @Test func aPreviewNotKnownYetShowsItsPlacesColorAndFadesIn() async throws {
            let wait = PreviewsViewController.iconWait
            let reduces = PreviewPictureView.reducesMotion
            defer {
                PreviewsViewController.iconWait = wait
                PreviewPictureView.reducesMotion = reduces
            }
            PreviewsViewController.iconWait = 30
            PreviewPictureView.reducesMotion = { false }
            let harness = try ExplorerHarness.windowless()
            let folder = try harness.makeFolder(named: "Pictures", files: 0)
            try writePicture(
                folder.appendingPathComponent("a.png"), width: 300, height: 200, red: 0.8, green: 0.1, blue: 0.1)
            let tab = try await harness.open(folder.path)
            tab.perform(.viewAsPreviewGrid)
            let probe = GridProbe(tab: tab)
            #expect(await waitUntil { tab.content.entries.count == 1 && probe.pane != nil })
            harness.layout(tab)
            probe.layout()
            let item = try #require(probe.previewItems["a.png"])
            if item.picture.image == nil {
                #expect(item.isWaitingForPicture && item.iconView.isHidden && item.picture.isHidden)
            }
            #expect(await waitUntil { item.picture.image != nil })
            #expect(!item.isWaitingForPicture && item.iconView.isHidden && !item.picture.isHidden)
            // Its color is kept, and a place that waits for the picture again shows it.
            let color = try #require(PreviewThumbnails.store.averageColor(forPath: tab.content.entries[0].path))
            #expect(color.red > 190 && color.green < 40)
            #expect(item.placeholderColor?.usingColorSpace(.sRGB).map { $0.redComponent > 0.7 } == true)
            await harness.close()
        }

        // Another answer for the file a place shows (its folder read again, its file checked again) takes the picture's
        // place without a fade: the previews on screen never blink to their colors.
        @Test func aSecondAnswerForTheSameFileDoesNotFadeAgain() async throws {
            let reduces = PreviewPictureView.reducesMotion
            defer { PreviewPictureView.reducesMotion = reduces }
            PreviewPictureView.reducesMotion = { false }
            let harness = try ExplorerHarness.windowless()
            let (tab, probe, previews) = try await openPictures(harness, ["a.png", "b.png"], width: 300, height: 200)
            let item = try #require(probe.previewItems["a.png"])
            let fades = item.picture.fades
            let path = try path(tab, "a.png")
            let store = PreviewThumbnails.store
            for _ in 0..<2 {
                store.markChanged(nil)
                previews.filesChanged(paths: nil)
                tab.perform(.refreshOrApplySearchSort)
                #expect(await waitUntil { store.isKept(path: path) && store.loadedPicture(forPath: path) != nil })
                try? await Task.sleep(for: .milliseconds(100))
                probe.layout()
            }
            #expect(item.picture.image != nil)
            #expect(item.picture.fades == fades)
            await harness.close()
        }

        // MARK: Folder changes

        // A file put in the folder goes in place: the folder isn't drawn again whole, the shapes known stay, and the
        // new file's shape is read and laid out.
        @Test func aFilePutInGoesInPlaceKeepingTheShapes() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _, previews) = try await openPictures(harness, ["a.png", "b.png"], width: 900, height: 300)
            #expect(
                await waitUntil {
                    abs(
                        (previews.places.place(ofItem: 0)?.width ?? 0)
                            / (previews.places.rows.first?.pictureHeight ?? 1) - 3) < 0.05
                })
            let redraws = tab.content.wholeRedraws
            let folder = URL(fileURLWithPath: tab.content.folderPath)
            try writePicture(folder.appendingPathComponent("c.png"), width: 200, height: 400)
            tab.perform(.refreshOrApplySearchSort)
            #expect(await waitUntil { tab.content.entries.count == 3 })
            #expect(tab.content.wholeRedraws == redraws)
            let places = previews.places
            let height = places.rows[0].pictureHeight
            #expect(abs((places.place(ofItem: 0)?.width ?? 0) / height - 3) < 0.05)
            #expect(
                await waitUntil {
                    let places = previews.places
                    return abs(
                        (places.place(ofItem: 2)?.width ?? 0) / places.rows[places.row(ofItem: 2) ?? 0].pictureHeight
                            - 0.5) < 0.05
                })
            await harness.close()
        }

        // MARK: A file that changes

        // A picture saved again in place in another shape, as a crop or a turn does, while the folder is on screen: its
        // header is read again and its place takes the new shape.
        @Test func aPictureSavedInAnotherShapeTakesItsNewShape() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, probe, previews) = try await openPictures(harness, ["a.png", "b.png"], width: 600, height: 200)
            func aspect() -> Double {
                let places = previews.places
                guard let place = places.place(ofItem: 0), let row = places.row(ofItem: 0) else { return 0 }
                return place.width / places.rows[row].pictureHeight
            }
            #expect(await waitUntil { abs(aspect() - 3) < 0.05 })
            let file = URL(fileURLWithPath: try path(tab, "a.png"))
            try writePicture(file, width: 200, height: 600, red: 0.8)
            tab.services.directoryService.cache.clear()
            harness.windows.folderChanged(
                windowID: tab.windowID, FolderChange(path: tab.folderPath, changedPaths: [file.path]))
            #expect(
                await waitUntil {
                    probe.layout()
                    return abs(aspect() - 1.0 / 3) < 0.05
                })
            await harness.close()
        }

        // The same, its new facts read already by another pane on the folder (the facts are kept for the app): the
        // pane takes them as they are known, its place the new shape, without reading the file again.
        @Test func aPictureChangedWhoseFactsAnotherPaneReadTakesThem() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, probe, previews) = try await openPictures(harness, ["a.png", "b.png"], width: 600, height: 200)
            defer { PreviewsViewController.readFactsForTests = nil }
            func aspect() -> Double {
                let places = previews.places
                guard let place = places.place(ofItem: 0), let row = places.row(ofItem: 0) else { return 0 }
                return place.width / places.rows[row].pictureHeight
            }
            #expect(await waitUntil { abs(aspect() - 3) < 0.05 })
            let file = URL(fileURLWithPath: try path(tab, "a.png"))
            try writePicture(file, width: 200, height: 600, red: 0.8)
            // As the folder read gives it now, and its facts as another pane read them.
            var entry = try #require(tab.content.entries.first { $0.name == "a.png" })
            var info = stat()
            #expect(lstat(file.path, &info) == 0)
            entry.modifiedMs = Int64(info.st_mtimespec.tv_sec) * 1000 + Int64(info.st_mtimespec.tv_nsec) / 1_000_000
            entry.sizeBytes = Int64(info.st_size)
            PreviewFactsCache.shared.keep(
                .facts(PreviewFacts(width: 200, height: 600)), of: DiskPath(file.path),
                stamp: PreviewFactsCache.Stamp(entry))
            // Read here, it would come out the old shape.
            PreviewsViewController.readFactsForTests = { _ in .facts(PreviewFacts(width: 600, height: 200)) }
            tab.services.directoryService.cache.clear()
            harness.windows.folderChanged(
                windowID: tab.windowID, FolderChange(path: tab.folderPath, changedPaths: [file.path]))
            #expect(
                await waitUntil {
                    probe.layout()
                    return abs(aspect() - 1.0 / 3) < 0.05
                })
            await harness.close()
        }

        // The same in a folder of several rows, its facts known already, whole or for now: a picture changed in place
        // is laid out with the rows after it, as one read here is, not in its own row alone. Narrower, its row is laid
        // out again taller, and the rows below it move down.
        @Test(arguments: [
            PreviewFacts.Found.facts(PreviewFacts(width: 200, height: 600)),
            .forNow(PreviewFacts(width: 200, height: 600)),
        ])
        func aPictureChangedWhoseFactsAreKnownMovesTheRowsAfterIt(_ known: PreviewFacts.Found) async throws {
            let harness = try ExplorerHarness.windowless()
            let names = (0..<12).map { String(format: "%02d.png", $0) }
            let (tab, probe, previews) = try await openPictures(harness, names, width: 600, height: 200, shown: 2)
            defer { PreviewsViewController.readFactsForTests = nil }
            #expect(previews.places.rows.count > 2)
            let secondTop = previews.places.rows[1].top
            func aspect() -> Double {
                let places = previews.places
                guard let place = places.place(ofItem: 0), let row = places.row(ofItem: 0) else { return 0 }
                return place.width / places.rows[row].pictureHeight
            }
            let file = URL(fileURLWithPath: try path(tab, "00.png"))
            try writePicture(file, width: 200, height: 600, red: 0.8)
            var entry = try #require(tab.content.entries.first { $0.name == "00.png" })
            var info = stat()
            #expect(lstat(file.path, &info) == 0)
            entry.modifiedMs = Int64(info.st_mtimespec.tv_sec) * 1000 + Int64(info.st_mtimespec.tv_nsec) / 1_000_000
            entry.sizeBytes = Int64(info.st_size)
            PreviewFactsCache.shared.keep(known, of: DiskPath(file.path), stamp: PreviewFactsCache.Stamp(entry))
            PreviewsViewController.readFactsForTests = { _ in known }
            tab.services.directoryService.cache.clear()
            harness.windows.folderChanged(
                windowID: tab.windowID, FolderChange(path: tab.folderPath, changedPaths: [file.path]))
            #expect(
                await waitUntil {
                    probe.layout()
                    return abs(aspect() - 1.0 / 3) < 0.05
                })
            // Taken in its own row alone, the row would keep its height and the rows below their places.
            #expect(previews.places.rows[1].top > secondTop + 1, "\(previews.places.rows.map(\.top)) \(secondTop)")
            await harness.close()
        }

        // A shape learned from a preview, of a file whose header says none, gives way to that of a new preview of
        // another shape, as a document edited has; one read from a picture's header stands whatever a preview shows.
        // Its row shows already, so it changes that row alone: wider, drawn whole in its square; narrower, its width.
        @Test func aShapeLearnedFromAPreviewFollowsANewPreview() async throws {
            let harness = try ExplorerHarness.windowless()
            let folder = try harness.makeFolder(named: "Learned", files: 0)
            try Data((0..<64).map { UInt8($0) }).write(to: folder.appendingPathComponent("a.bin"))
            try writePicture(folder.appendingPathComponent("b.png"), width: 600, height: 200)
            let tab = try await harness.open(folder.path)
            tab.perform(.viewAsPreviewGrid)
            tab.perform(.viewAsPreviewRows)
            let probe = GridProbe(tab: tab)
            #expect(await waitUntil { tab.content.entries.count == 2 && probe.pane != nil })
            harness.layout(tab)
            probe.layout()
            let previews = try #require(probe.pane as? PreviewsViewController)
            func aspect(_ index: Int) -> Double {
                let places = previews.places
                guard let place = places.place(ofItem: index), let row = places.row(ofItem: index) else { return 0 }
                return place.width / places.rows[row].pictureHeight
            }
            #expect(await waitUntil { abs(aspect(1) - 3) < 0.05 })
            let document = DiskPath(try path(tab, "a.bin"))
            // Shown already, in a square: wider, it is drawn whole inside its place, which doesn't move.
            let square = previews.places.place(ofItem: 0)
            previews.pictureShapeKnown(of: document, size: NSSize(width: 300, height: 200))
            #expect(await waitUntil { previews.places.aspect(ofItem: 0) == 1.5 })
            #expect(previews.places.place(ofItem: 0) == square)
            #expect(previews.places.picture(ofItem: 0) != previews.places.pictureRoom(ofItem: 0))
            // A rounding's worth changes nothing; another shape is taken: narrower, it takes its own width.
            previews.pictureShapeKnown(of: document, size: NSSize(width: 301, height: 200))
            previews.pictureShapeKnown(of: document, size: NSSize(width: 200, height: 300))
            #expect(await waitUntil { abs(aspect(0) - 2.0 / 3) < 0.05 })
            #expect(previews.places.place(ofItem: 0)?.y == square?.y)
            // The picture's header said 3:1: a preview of another shape doesn't move it.
            previews.pictureShapeKnown(of: DiskPath(try path(tab, "b.png")), size: NSSize(width: 200, height: 200))
            try await Task.sleep(for: .milliseconds(300))
            #expect(abs(aspect(1) - 3) < 0.05)
            await harness.close()
        }

        // MARK: Page keys

        // In Rows of mixed shapes, whose rows hold different numbers of pictures at heights of their own, a page key
        // goes a page of rows on and the view scrolls by how far that row really is: the picture selected keeps its
        // place on screen, down and back up.
        @Test func aPageKeyKeepsTheSelectionInPlaceInRowsOfMixedShapes() async throws {
            let harness = try ExplorerHarness.windowless()
            let folder = try harness.makeFolder(named: "Mixed", files: 0)
            let names = (0..<240).map { String(format: "%03d.png", $0) }
            for (index, name) in names.enumerated() {
                // Runs of wide pictures and of tall ones, of uneven lengths, so no two rows are alike.
                let wide = (index / (3 + index % 4)) % 2 == 0
                try writePicture(
                    folder.appendingPathComponent(name), width: wide ? 600 : 200, height: wide ? 200 : 400)
            }
            let tab = try await harness.open(folder.path)
            tab.perform(.viewAsPreviewGrid)
            tab.perform(.viewAsPreviewRows)
            // The shapes are laid out for rows of 160, where no row a page on is too high to show whole in its place.
            tab.content.previewSizeChanged(160, save: true)
            let probe = GridProbe(tab: tab)
            #expect(await waitUntil { tab.content.entries.count == names.count && probe.pane != nil })
            harness.layout(tab)
            probe.layout()
            let previews = try #require(probe.pane as? PreviewsViewController)
            #expect(
                await waitUntil {
                    probe.layout()
                    return !previews.hasUnplacedShapes && previews.places.rows.count > 20
                        && Set(previews.places.rows.dropLast().map(\.items.count)).count > 1
                })
            let rows = previews.places.rows
            #expect(Set(rows.dropLast().map { Int($0.pictureHeight) }).count > 1)
            let paths = tab.content.entries.map(\.path)
            func onScreen(_ index: Int) throws -> Double {
                let place = try #require(previews.places.place(ofItem: index))
                return place.y - Double(previews.scroll.contentView.bounds.origin.y)
            }
            func lead() throws -> Int { try #require(tab.content.position(of: tab.content.selection.leadPath)) }
            func top() -> Double { Double(previews.scroll.contentView.bounds.origin.y) }
            // An item of a row well down, that row at the top of the screen.
            let start = rows[10].items.lowerBound + 1
            tab.content.select(paths: [paths[start]])
            probe.layout()
            previews.scrollClamped(to: NSPoint(x: 0, y: rows[10].top - 4))
            probe.layout()
            // The first page lands on the last row that shows whole, the view still.
            let still = top()
            probe.key("PageDown")
            probe.layout()
            let landed = try lead()
            #expect((previews.places.row(ofItem: landed) ?? 0) > 11)
            #expect(top() == still && previews.isWhollyInView(index: landed))
            // The next goes a page of rows on, out of view, and the view follows it by as far as that row is.
            let before = try onScreen(landed)
            probe.key("PageDown")
            probe.layout()
            let down = try lead()
            #expect(top() > still)
            let after = try onScreen(down)
            #expect(abs(after - before) < 1, "\(after) against \(before)")
            // Up: the first page lands on the first row that shows whole, the next goes out of view above, and the
            // view follows it, the selection in the same place.
            probe.key("PageUp")
            probe.layout()
            let up = try lead()
            let upAt = try onScreen(up)
            let scrolled = top()
            probe.key("PageUp")
            probe.layout()
            let back = try lead()
            #expect((previews.places.row(ofItem: back) ?? .max) < (previews.places.row(ofItem: up) ?? 0))
            #expect(top() < scrolled)
            let backAt = try onScreen(back)
            #expect(abs(backAt - upAt) < 1, "\(backAt) against \(upAt)")
            #expect(previews.isWhollyInView(index: back))
            await harness.close()
        }

        // The window moved to a screen of another colour space: the previews kept, made in the old one, are let go
        // and made again, and every place, the first too, keeps the picture it drew until its new one comes, with no
        // icon between.
        @Test func aScreenOfAnotherColorSpaceKeepsThePicturesUntilTheNewOnes() async throws {
            let before = PicturePreviewRenderer.screenColorSpace
            defer { PicturePreviewRenderer.screenColorSpace = before }
            let harness = try ExplorerHarness.windowless()
            let names = ["a.png", "b.png", "c.png"]
            let (_, probe, previews) = try await openPictures(harness, names, width: 300, height: 200)
            // The pictures were made for another space than the one this window's screen has: no screen's is Adobe RGB.
            let adobe = try #require(CGColorSpace(name: CGColorSpace.adobeRGB1998))
            PicturePreviewRenderer.screenColorSpace = adobe
            previews.screenChanged()
            for name in names {
                let item = try #require(probe.previewItems[name])
                #expect(item.picture.image != nil && !item.picture.isHidden && item.iconView.isHidden, "\(name)")
            }
            #expect(!CFEqual(PicturePreviewRenderer.screenColorSpace, adobe))
            #expect(await waitUntil { names.allSatisfy { probe.previewItems[$0]?.picture.image != nil } })
            await harness.close()
        }

        // MARK: Shapes away from the screen

        // Shapes read for items far below the screen wait to be placed, and are placed once the wait is over; the
        // items in view are laid out at once, within the near shapes' wait (`nearShapesEvery`): their shapes come from
        // the files' headers, or from their pictures where those come first, as ImageIO gives such small ones.
        @Test func shapesFarFromTheScreenArePlacedLater() async throws {
            let wait = PreviewsViewController.farShapesWait
            defer { PreviewsViewController.farShapesWait = wait }
            PreviewsViewController.farShapesWait = 0.6
            let harness = try ExplorerHarness.windowless()
            let names = (0..<150).map { String(format: "%03d.png", $0) }
            let (_, _, previews) = try await openPictures(harness, names, width: 40, height: 20, shown: 2)
            let last = names.count - 1
            func isPlaced(_ index: Int) -> Bool {
                let places = previews.places
                guard let place = places.place(ofItem: index), let row = places.row(ofItem: index) else { return false }
                return abs(place.width / places.rows[row].pictureHeight - 2) < 0.05
            }
            // In view, placed; read but not yet placed far below, where the last row is still squares.
            #expect(await waitUntil { isPlaced(0) && (previews.hasUnplacedShapes || isPlaced(last)) })
            #expect(
                await waitUntil {
                    !previews.hasUnplacedShapes
                        && abs(
                            (previews.places.place(ofItem: last)?.width ?? 0)
                                / (previews.places.rows.last?.pictureHeight ?? 1) - 2) < 0.05
                })
            await harness.close()
        }

        // The picture fades in a tenth of a second when it comes after its place was shown; with Reduce Motion it
        // comes at once.
        @Test func thePictureFadesInUnlessMotionIsReduced() {
            let reduces = PreviewPictureView.reducesMotion
            defer { PreviewPictureView.reducesMotion = reduces }
            let view = PreviewPictureView()
            let image = NSImage(size: NSSize(width: 4, height: 4))
            PreviewPictureView.reducesMotion = { false }
            view.show(image, fills: true, fadesIn: true)
            #expect(view.isFadingIn)
            // A sharper picture of the same file lets the fade go on; whether it fills changes nothing else.
            view.show(image, fills: true, fadesIn: false, keepsFade: true)
            view.setFills(false)
            #expect(view.isFadingIn)
            view.show(image, fills: true, fadesIn: false)
            #expect(!view.isFadingIn)
            PreviewPictureView.reducesMotion = { true }
            view.show(image, fills: true, fadesIn: true)
            #expect(!view.isFadingIn)
        }

        // MARK: On the pictures

        // The format shows at the picture's top left only where Settings → Previews turns it on (off at first), only
        // where the folder has pictures of more than one, and only on pictures: a document's page says what it is. The
        // tags show at the top right as dots.
        @Test func theFormatShowsOnlyWhereTheFolderMixesFormatsAndTagsAreDots() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, probe, _) = try await openPictures(harness, ["a.png", "b.png"], width: 300, height: 200)
            #expect(!tab.preferences.previewFormatBadges)
            tab.updatePreferences { $0.previewFormatBadges = true }
            #expect(probe.previewItems.values.allSatisfy { $0.badge.isHidden })
            let folder = URL(fileURLWithPath: tab.content.folderPath)
            try "notes".write(to: folder.appendingPathComponent("notes.txt"), atomically: true, encoding: .utf8)
            tab.perform(.refreshOrApplySearchSort)
            #expect(
                await waitUntil {
                    probe.layout()
                    return tab.content.entries.count == 3 && probe.previewItems["notes.txt"] != nil
                })
            #expect(probe.previewItems.values.allSatisfy { $0.badge.isHidden })
            try writePicture(folder.appendingPathComponent("c.jpg"), width: 300, height: 200)
            try FinderTags.write([FinderTag(name: "Red", color: .red)], to: folder.appendingPathComponent("a.png").path)
            tab.perform(.refreshOrApplySearchSort)
            #expect(
                await waitUntil {
                    probe.layout()
                    return tab.content.entries.count == 4 && probe.previewItems["c.jpg"]?.badge.isHidden == false
                })
            #expect(probe.previewItems["c.jpg"]?.badge.stringValue == "JPG")
            #expect(probe.previewItems["a.png"]?.badge.stringValue == "PNG")
            #expect(probe.previewItems["notes.txt"]?.badge.isHidden == true)
            // Off again, the folder's formats mixed still: none.
            tab.updatePreferences { $0.previewFormatBadges = false }
            probe.layout()
            #expect(probe.previewItems.values.allSatisfy { $0.badge.isHidden })
            tab.updatePreferences { $0.previewFormatBadges = true }
            probe.layout()
            #expect(probe.previewItems["c.jpg"]?.badge.isHidden == false)
            tab.content.tagsChanged([folder.appendingPathComponent("a.png").path])
            #expect(
                await waitUntil {
                    probe.layout()
                    return probe.previewItems["a.png"]?.tagDots.colors == [.red]
                })
            let item = try #require(probe.previewItems["a.png"])
            item.view.layoutSubtreeIfNeeded()
            #expect(!item.tagBackdrop.isHidden && item.tagBackdrop.frame.maxX <= item.pictureFrame.maxX)
            #expect(item.badge.frame.minX >= item.pictureFrame.minX)
            await harness.close()
        }

        // The selection never tints the picture. In Preview Rows it is a ring in the accent on the picture's edge, a gap
        // of the background inside it; in Preview Grid the Icons view's backdrop behind the whole square place. A
        // caption below is on the Icons view's pill, in its text color.
        @Test func theSelectionIsARingInRowsAndABackdropInGrid() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, probe, _) = try await openPictures(harness, ["a.png", "b.png"], width: 300, height: 200)
            tab.perform(.previewCaptionName)
            tab.content.select(paths: [try path(tab, "a.png")])
            probe.layout()
            var selected = try #require(probe.previewItems["a.png"])
            var other = try #require(probe.previewItems["b.png"])
            #expect(!selected.ring.isHidden && selected.ring.superview != nil && other.ring.superview == nil)
            #expect(selected.ring.layer?.borderWidth == PreviewItem.ringWidth)
            // On the picture's edge, the gap inside it: all within the place, nothing over the picture.
            #expect(selected.ring.frame == selected.pictureFrame)
            #expect(selected.ringGapView?.frame == selected.pictureFrame.insetBy(dx: 3, dy: 3))
            #expect(selected.selectedBackdrop?.isHidden != false)
            #expect(selected.view.bounds.contains(selected.ring.frame))
            #expect(selected.caption.pillColor != nil && other.caption.pillColor == nil)

            tab.perform(.viewAsPreviewGrid)
            #expect(
                await waitUntil {
                    probe.layout()
                    return probe.previewItems["a.png"]?.selectedBackdrop?.isHidden == false
                })
            selected = try #require(probe.previewItems["a.png"])
            other = try #require(probe.previewItems["b.png"])
            #expect(selected.ring.isHidden && selected.ringGapView?.isHidden != false)
            let backdrop = try #require(selected.selectedBackdrop)
            // Behind the whole square place, a little past it, and behind the picture.
            #expect(backdrop.frame.width == backdrop.frame.height)
            #expect(backdrop.frame.height > selected.pictureFrame.height + PreviewItem.backdropPadding * 2)
            #expect(backdrop.frame.contains(selected.pictureFrame))
            #expect(
                selected.view.subviews.firstIndex(of: backdrop)! < selected.view.subviews.firstIndex(
                    of: selected.picture)!)
            #expect(other.selectedBackdrop?.isHidden != false)
            #expect(selected.caption.pillColor != nil)
            // Over the window's own background, the theme's text faint (dark in the light theme); over neutral grey and
            // black, a light veil that reads on them in either theme.
            func white(_ view: PreviewLayerView) -> (white: CGFloat, alpha: CGFloat)? {
                guard let color = view.layer?.backgroundColor.flatMap(NSColor.init(cgColor:))?.usingColorSpace(.sRGB)
                else { return nil }
                return ((color.redComponent + color.greenComponent + color.blueComponent) / 3, color.alphaComponent)
            }
            let onWindow = try #require(white(backdrop))
            #expect(onWindow.alpha < 0.2 && (tab.content.theme.isDark ? onWindow.white > 0.5 : onWindow.white < 0.5))
            for (command, alpha) in [(AppCommand.pictureBackgroundBlack, 0.2), (.pictureBackgroundNeutralGrey, 0.24)] {
                tab.perform(command)
                probe.layout()
                let veil = try #require(probe.previewItems["a.png"]?.selectedBackdrop.flatMap(white))
                #expect(veil.white > 0.99 && abs(veil.alpha - alpha) < 0.01, "\(command)")
            }
            await harness.close()
        }

        // A folder's caption is right under its icon, in its middle, in Grid and in Rows; On Top puts a picture's caption
        // on its foot on the fade, and leaves a folder's below its icon, inside its place, with no fade. The tags go on
        // the icon's corner, not the place's.
        @Test func captionsGoRightUnderWhatIsDrawnAndOnTopOnlyOnPictures() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, probe, _) = try await openPictures(harness, ["a.png"], width: 300, height: 200)
            let folder = URL(fileURLWithPath: tab.content.folderPath)
            try FileManager.default.createDirectory(
                at: folder.appendingPathComponent("Album"), withIntermediateDirectories: false)
            try FinderTags.write(
                [FinderTag(name: "Red", color: .red)], to: folder.appendingPathComponent("Album").path)
            tab.perform(.refreshOrApplySearchSort)
            #expect(
                await waitUntil {
                    probe.layout()
                    return probe.previewItems["Album"]?.iconView.isHidden == false
                })
            tab.content.tagsChanged([folder.appendingPathComponent("Album").path])
            for layout in [AppCommand.viewAsPreviewGrid, .viewAsPreviewRows] {
                tab.perform(layout)
                tab.perform(.previewCaptionName)
                tab.perform(.previewCaptionsUnder)
                probe.layout()
                let album = try #require(probe.previewItems["Album"])
                album.view.layoutSubtreeIfNeeded()
                let icon = album.iconView.frame
                #expect(abs(album.caption.frame.minY - (icon.maxY + CGFloat(PreviewPlaces.captionGap))) <= 1)
                #expect(abs(album.caption.frame.midX - icon.midX) <= 1 && album.caption.centred)
                tab.perform(.previewCaptionsOver)
                probe.layout()
                album.view.layoutSubtreeIfNeeded()
                #expect(album.fade.isHidden && album.caption.centred)
                #expect(album.caption.frame.minY >= album.iconView.frame.maxY)
                #expect(album.caption.frame.maxY <= album.view.bounds.maxY + 1)
                let picture = try #require(probe.previewItems["a.png"])
                picture.view.layoutSubtreeIfNeeded()
                #expect(!picture.fade.isHidden && !picture.caption.centred)
                #expect(picture.caption.frame.maxY <= picture.pictureFrame.maxY)
            }
            #expect(
                await waitUntil {
                    probe.layout()
                    return probe.previewItems["Album"]?.tagBackdrop.isHidden == false
                })
            let album = try #require(probe.previewItems["Album"])
            album.view.layoutSubtreeIfNeeded()
            #expect(album.iconView.frame.contains(album.tagBackdrop.frame))
            await harness.close()
        }

        // In Grid a portrait picture is narrower than its square; its caption below still has the square's width, so
        // its name and facts aren't cut to the picture's.
        @Test func aPortraitPicturesCaptionInGridIsAsWideAsItsSquare() async throws {
            let harness = try ExplorerHarness.windowless()
            let (_, probe, _) = try await openPictures(
                harness, ["portrait.png"], width: 100, height: 300, layout: .grid)
            let item = try #require(probe.previewItems["portrait.png"])
            item.view.layoutSubtreeIfNeeded()
            let place = item.view.bounds
            #expect(item.pictureFrame.width < place.width * 0.5)
            #expect(abs(item.caption.frame.width - place.width) <= 1)
            #expect(abs(item.caption.frame.minX - place.minX) <= 1)
            await harness.close()
        }

        // A picture that comes soon after its place showed shows at once; one that comes late fades in.
        @Test func onlyALatePictureFadesIn() async throws {
            let reduces = PreviewPictureView.reducesMotion
            let after = PreviewItem.fadeAfter
            defer {
                PreviewPictureView.reducesMotion = reduces
                PreviewItem.fadeAfter = after
            }
            PreviewPictureView.reducesMotion = { false }
            PreviewItem.fadeAfter = 30
            let harness = try ExplorerHarness.windowless()
            let (_, probe, _) = try await openPictures(harness, ["a.png"], width: 300, height: 200)
            let item = try #require(probe.previewItems["a.png"])
            #expect(item.picture.fades == 0)
            await harness.close()
        }

        // The rename field is where the caption is, and follows when the picture comes or changes.
        @Test func theRenameFieldIsWhereTheCaptionIs() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _, previews) = try await openPictures(harness, ["a.png"], width: 600, height: 150)
            let entry = try #require(tab.content.entries.first)
            tab.content.select(paths: [entry.path])
            #expect(tab.content.beginRename(path: entry.path))
            let field = try #require(previews.renameField)
            let caption = try #require(previews.places.caption(ofItem: 0))
            #expect(field.frame.minY <= CGFloat(caption.y) && field.frame.maxY >= CGFloat(caption.y))
            #expect(field.frame == previews.renamePlacement(at: 0).base || field.frame.width >= CGFloat(caption.width))
            await harness.close()
        }

        // MARK: Clicks

        // A click takes an item only on what is drawn (its picture, a few points around it) and on its caption's
        // text: the room above a wide picture in its Grid square, and the strip beside a short name, are empty space,
        // where a click selects nothing, as in Finder; a drag's box over them touches nothing either.
        @Test func aClickTakesWhatIsDrawnNotItsPlace() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, probe, previews) = try await openPictures(
                harness, ["a.png"], width: 900, height: 300, layout: .grid)
            let item = try #require(probe.previewItems["a.png"])
            let collection = previews.collection
            let place = item.view.frame
            let drawn = item.view.convert(item.drawnFrame, to: collection)
            #expect(drawn.height < place.height / 2)
            // On the picture, and on the name.
            #expect(previews.itemIndex(at: NSPoint(x: drawn.midX, y: drawn.midY)) == 0)
            let text = item.caption.convert(item.caption.textBounds, to: collection)
            #expect(previews.itemIndex(at: NSPoint(x: text.midX, y: text.midY)) == 0)
            // Above the picture in its square, and beside the name: nothing.
            #expect(previews.itemIndex(at: NSPoint(x: drawn.midX, y: place.minY + 4)) == nil)
            #expect(text.minX > place.minX + 10)
            #expect(previews.itemIndex(at: NSPoint(x: place.minX + 2, y: text.midY)) == nil)
            // A box over the empty room above the picture touches nothing; one over the picture, the item.
            let above = DragSelectionBox(
                left: Double(place.minX + 2), top: Double(place.minY + 2), right: Double(place.maxX - 2),
                bottom: Double(drawn.minY - PreviewItem.clickSlack - 2))
            #expect(previews.marqueeHits(box: above, sizes: [:]).isEmpty)
            let over = DragSelectionBox(
                left: Double(drawn.minX), top: Double(drawn.minY), right: Double(drawn.midX), bottom: Double(drawn.midY)
            )
            #expect(previews.marqueeHits(box: over, sizes: [:]).count == 1)
            _ = tab
            await harness.close()
        }

        // MARK: The screen

        // A window that moves to a sharper screen asks for its previews again at that screen's pixels.
        @Test func aSharperScreenAsksForSharperPreviews() async throws {
            defer { PreviewsViewController.screenForTests = nil }
            PreviewsViewController.screenForTests = (scale: 1, longestSide: 10_000)
            let harness = try ExplorerHarness.windowless()
            let (tab, probe, previews) = try await openPictures(harness, ["a.png"], width: 3000, height: 2000)
            let item = try #require(probe.previewItems["a.png"])
            let soft = previews.thumbnailPixelSize
            let width = try #require(item.picture.image?.size.width)
            #expect(width <= CGFloat(soft))

            PreviewsViewController.screenForTests = (scale: 3, longestSide: 10_000)
            // The size in use is the pane's until it is told of the screen.
            #expect(previews.thumbnailPixelSize == soft)
            NotificationCenter.default.post(name: NSWindow.didChangeBackingPropertiesNotification, object: tab.window)
            let sharp = previews.thumbnailPixelSize
            #expect(sharp > soft + 256)
            #expect(await waitUntil { (item.picture.image?.size.width ?? 0) > CGFloat(soft) })
            // Made at the disk cache's step at or above the size asked.
            let made = PreviewDiskCache.bucket(for: sharp) ?? sharp
            #expect((item.picture.image?.size.width ?? 0) <= CGFloat(made))
            // Another window's screen changes nothing here.
            let loaded = item.picture.image
            NotificationCenter.default.post(name: NSWindow.didChangeBackingPropertiesNotification, object: NSWindow())
            #expect(item.picture.image === loaded)
            await harness.close()
        }

        // A new size is asked for once it rests: the pictures on screen are drawn at each step meanwhile.
        @Test func previewsAreAskedForAtANewSizeOnceItRests() async throws {
            let rest = PreviewsViewController.sizeRest
            defer { PreviewsViewController.sizeRest = rest }
            PreviewsViewController.sizeRest = 0.05
            let harness = try ExplorerHarness.windowless()
            let (tab, probe, previews) = try await openPictures(harness, ["a.png"], width: 3000, height: 2000)
            let before = previews.thumbnailPixelSize
            for _ in 0..<30 { tab.perform(.increaseSize) }
            probe.layout()
            #expect(previews.thumbnailPixelSize == before)
            #expect(await waitUntil { previews.thumbnailPixelSize > before })
            await harness.close()
        }
    }
}
