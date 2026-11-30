// Settings → General ▸ Use more memory, disk and processor for speed in the Previews view: the previews' memory, the
// pages read ahead, the folders left kept for Back and the disk the previews take, which follow a change at once; and
// the pictures kept on disk, which a file changed on screen replaces
import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct PreviewsMemoryTests {
        /// `count` JPEGs of 300 by 200 in a folder of the harness's.
        private func folder(_ harness: ExplorerHarness, _ name: String, count: Int) throws -> URL {
            let folder = try harness.makeFolder(named: name, files: 0)
            for index in 0..<count {
                try TestPictures.writeJPEG(
                    width: 300, height: 200, color: index % 2 == 0 ? .red : .green, exif: nil,
                    to: folder.appendingPathComponent(String(format: "%03d.jpg", index)))
            }
            return folder
        }

        /// The Previews pane of `tab`, laid out, once its pictures on screen are in.
        private func previews(_ harness: ExplorerHarness, _ tab: MainWindowController, count: Int) async throws
            -> (GridProbe, PreviewsViewController)
        {
            let probe = GridProbe(tab: tab)
            #expect(await waitUntil { tab.content.entries.count == count && probe.pane != nil })
            harness.layout(tab)
            probe.layout()
            let pane = try #require(probe.pane as? PreviewsViewController)
            #expect(
                await waitUntil {
                    probe.layout()
                    return !probe.previewItems.isEmpty
                        && probe.previewItems.values.allSatisfy { $0.picture.image != nil }
                })
            return (probe, pane)
        }

        /// Puts the setting back for the other tests: the budgets are the app's.
        private func standard(_ tab: MainWindowController) {
            tab.updatePreferences { $0.memoryForSpeed = .standard }
            PreviewThumbnails.apply(.standard)
        }

        // The pages read ahead are as the setting says: two the way the pane goes and one the other at Standard, four
        // and two with More where half the previews' memory holds them, Standard's where it doesn't; one ahead where a
        // page holds more than 120 either way.
        @Test func thePagesReadAheadFollowTheSetting() {
            let megabyte = 1 << 20
            let pages = PreviewsViewController.pages
            #expect(pages(.standard, 30, 768, 1024 * megabyte) == (2, 1))
            #expect(pages(.more, 30, 768, 1024 * megabyte) == (4, 2))
            // 30 pictures of 768 a page take about 47 MB: seven pages don't fit in half of 512 MB, nor six, five do;
            // the page behind goes first, down to Standard's one, then those ahead.
            #expect(pages(.more, 30, 768, 512 * megabyte) == (3, 1))
            #expect(pages(.more, 30, 768, 128 * megabyte) == (2, 1))
            #expect(pages(.standard, 30, 768, 128 * megabyte) == (2, 1))
            #expect(pages(.standard, 200, 256, 1024 * megabyte) == (1, 1))
            #expect(pages(.more, 200, 256, 1024 * megabyte) == (1, 2))
        }

        // A change of the setting reaches the Previews view at once: the memory its previews may take, the folders
        // left it keeps, the disk they take, and the pages it reads ahead.
        @Test func theSettingChangesTheMemoryAndTheReadAheadAtOnce() async throws {
            let harness = try ExplorerHarness.windowless()
            let pictures = try folder(harness, "Pictures", count: 240)
            let tab = try await harness.open(pictures.path)
            defer { standard(tab) }
            standard(tab)
            tab.perform(.viewAsPreviewGrid)
            let (_, pane) = try await previews(harness, tab, count: 240)
            let physical = ProcessInfo.processInfo.physicalMemory
            #expect(PreviewThumbnails.memoryLimit == ThumbnailStore.previewMemoryLimit(physicalMemory: physical))
            #expect(PreviewThumbnails.store.foldersKept == 0)
            #expect(PreviewThumbnails.diskCache.limit == 1 << 30)
            #expect(await waitUntil { !pane.prefetchedPaths.isEmpty })
            let clip = pane.scroll.contentView.bounds
            let perPage = pane.items(in: clip, viewport: clip.size).count
            let standardAhead = pane.prefetchedPaths.count
            #expect(standardAhead <= perPage * 3)

            tab.updatePreferences { $0.memoryForSpeed = .more }
            #expect(PreviewThumbnails.memory == .more)
            #expect(
                PreviewThumbnails.memoryLimit
                    == ThumbnailStore.previewMemoryLimit(physicalMemory: physical, memory: .more))
            #expect(PreviewThumbnails.store.foldersKept == 3)
            #expect(PreviewThumbnails.diskCache.limit == 2 << 30)
            #expect(tab.content.memoryForSpeed == .more)
            #expect(await waitUntil { pane.prefetchedPaths.count > standardAhead })

            standard(tab)
            #expect(PreviewThumbnails.memoryLimit == ThumbnailStore.previewMemoryLimit(physicalMemory: physical))
            #expect(PreviewThumbnails.store.foldersKept == 0)
            #expect(await waitUntil { pane.prefetchedPaths.count <= standardAhead })
            await harness.close()
        }

        // With More, the previews of a folder left stay in memory apart from the next folder's, and Back shows them
        // at once.
        @Test func withMoreAFolderLeftIsKeptForBack() async throws {
            let harness = try ExplorerHarness.windowless()
            let first = try folder(harness, "First", count: 6)
            let second = try folder(harness, "Second", count: 6)
            let tab = try await harness.open(first.path)
            defer { standard(tab) }
            tab.updatePreferences { $0.memoryForSpeed = .more }
            tab.perform(.viewAsPreviewGrid)
            _ = try await previews(harness, tab, count: 6)
            let paths = tab.content.entries.map { DiskPath($0.path) }
            await tab.navigate(to: second.path)
            #expect(await waitUntil { NodePath.basename(tab.folderPath) == "Second" })
            let kept = PreviewThumbnails.store.keptFolderPaths
            #expect(kept.last.map { !$0.isEmpty && $0.isSubset(of: Set(paths)) } == true)
            tab.goBack(nil)
            #expect(await waitUntil { NodePath.basename(tab.folderPath) == "First" })
            let probe = GridProbe(tab: tab)
            harness.layout(tab)
            probe.layout()
            // Shown again with no wait: the pictures were kept.
            #expect(!probe.previewItems.isEmpty)
            #expect(probe.previewItems.values.allSatisfy { $0.picture.image != nil })
            await harness.close()
        }

        // A picture changed while its folder is on screen shows its new content, made again by ImageIO, and the
        // picture kept on disk is replaced by it.
        @Test func aPictureChangedOnScreenReplacesTheOneKeptOnDisk() async throws {
            let harness = try ExplorerHarness.windowless()
            let pictures = try folder(harness, "Changed", count: 1)
            let file = pictures.appendingPathComponent("000.jpg")
            let tab = try await harness.open(pictures.path)
            tab.perform(.viewAsPreviewGrid)
            let (probe, pane) = try await previews(harness, tab, count: 1)
            let bucket = try #require(PreviewDiskCache.bucket(for: pane.thumbnailPixelSize))
            let cache = PreviewThumbnails.diskCache
            cache.waitForWork()
            let before = try #require(PreviewDiskCache.source(ofPath: file.path))
            #expect(cache.read(before, bucket: bucket) != nil)

            try TestPictures.writeJPEG(width: 300, height: 200, color: .blue, exif: nil, to: file)
            tab.services.directoryService.cache.clear()
            let path = tab.content.entries[0].path
            harness.windows.folderChanged(
                windowID: tab.windowID, FolderChange(path: tab.folderPath, changedPaths: [path]))
            func isBlue() -> Bool {
                probe.layout()
                guard
                    let image = probe.previewItems["000.jpg"]?.picture.image?
                        .cgImage(forProposedRect: nil, context: nil, hints: nil),
                    let color = TestPictures.middleColor(of: image)
                else { return false }
                return color.blue > 0.7 && color.red < 0.3
            }
            #expect(await waitUntil { isBlue() })
            cache.waitForWork()
            let after = try #require(PreviewDiskCache.source(ofPath: file.path))
            #expect(!after.sameVersion(as: before))
            let kept = try #require(cache.read(after, bucket: bucket))
            let color = try #require(TestPictures.middleColor(of: kept.image))
            #expect(color.blue > 0.7 && color.red < 0.3)
            #expect(cache.read(before, bucket: bucket) == nil)
            await harness.close()
        }
    }
}
