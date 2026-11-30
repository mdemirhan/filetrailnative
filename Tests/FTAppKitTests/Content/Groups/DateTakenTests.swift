// Date Taken: a group of each day with its count, in every view; an order; and a column of the List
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
    @Suite struct DateTakenTests {
        /// A small JPEG with `taken` as its DateTimeOriginal, or none.
        private func photo(_ url: URL, taken: String?) throws {
            let context = try #require(
                CGContext(
                    data: nil, width: 40, height: 30, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            context.setFillColor(CGColor(srgbRed: 0.3, green: 0.4, blue: 0.5, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 30))
            let destination = try #require(
                CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
            let properties: [CFString: Any] =
                taken.map { [kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: $0]] } ?? [:]
            CGImageDestinationAddImage(destination, try #require(context.makeImage()), properties as CFDictionary)
            #expect(CGImageDestinationFinalize(destination))
        }

        /// A folder of two photos taken on one day of 2024, one on another, a photo without the date and a text file.
        private func open(_ harness: ExplorerHarness, _ view: AppCommand) async throws -> MainWindowController {
            let folder = try harness.makeFolder(named: "Shoot", files: 0)
            try photo(folder.appendingPathComponent("a.jpg"), taken: "2024:03:02 09:00:00")
            try photo(folder.appendingPathComponent("b.jpg"), taken: "2024:03:02 17:30:00")
            try photo(folder.appendingPathComponent("c.jpg"), taken: "2024:05:10 12:00:00")
            try photo(folder.appendingPathComponent("d.jpg"), taken: nil)
            try Data("notes".utf8).write(to: folder.appendingPathComponent("e.txt"))
            let tab = try await harness.open(folder.path)
            tab.perform(view)
            #expect(await waitUntil { tab.content.entries.count == 5 })
            harness.layout(tab)
            return tab
        }

        /// Today, as Date Taken's groups name it.
        private var today: String {
            DayGroups(now: Date()).key(milliseconds: Int64(Date().timeIntervalSince1970 * 1000)).group.title
        }

        // Grouped by Date Taken, each day is a group, the latest first, each counting its items; a file without a
        // photo's date goes by the day it was made. In the Previews view each day has its title over its rows.
        @Test func eachDayIsAGroupWithItsCount() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await open(harness, .viewAsPreviewGrid)
            await tab.group(by: .groupByDateTaken, expecting: [today, "Fri, May 10, 2024", "Sat, Mar 2, 2024"])
            let groups = tab.content.groups
            #expect(groups.map(\.group.countText) == ["2 items", "1 item", "2 items"])
            #expect(Set(tab.content.entries[groups[2].range].map(\.name)) == ["a.jpg", "b.jpg"])
            harness.layout(tab)
            let probe = GridProbe(tab: tab)
            probe.layout()
            let labels = descendants(of: probe.grid, GroupHeaderView.self).compactMap { $0.accessibilityLabel() }
            #expect(labels.contains("Fri, May 10, 2024, 1 item"))
            #expect(tab.menuState.groupBy == .dateTaken)
            await harness.close()
        }

        // Sorted by Date Taken, the photos go by when they were taken, newest first as the other dates.
        @Test func sortedByDateTakenThePhotosGoByWhenTheyWereTaken() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await open(harness, .viewAsIcons)
            tab.perform(.toggleFoldersFirst)
            tab.perform(.sortByDateTaken)
            #expect(
                await waitUntil {
                    tab.content.entries.map(\.name).suffix(3) == ["c.jpg", "b.jpg", "a.jpg"]
                })
            #expect(tab.activePane.shownSortBy == .dateTaken)
            await harness.close()
        }

        // The List's Date Taken column: a photo's date once its header is read, the creation date of anything else.
        @Test func theColumnShowsWhenEachPhotoWasTaken() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await open(harness, .viewAsDetails)
            tab.perform(.showDateTakenColumn)
            #expect(tab.content.columnState.columns.contains(.dateTaken))
            let entries = Dictionary(uniqueKeysWithValues: tab.content.entries.map { ($0.name, $0) })
            let text = try #require(entries["e.txt"])
            #expect(tab.content.dateTaken(of: text) == text.listedCreatedAt)
            let photo = try #require(entries["c.jpg"])
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = .current
            let taken = try #require(calendar.date(from: DateComponents(year: 2024, month: 5, day: 10, hour: 12)))
            #expect(await waitUntil { tab.content.dateTaken(of: photo) == taken })
            let undated = try #require(entries["d.jpg"])
            #expect(await waitUntil { tab.content.dateTaken(of: undated) == undated.listedCreatedAt })
            await harness.close()
        }

        // A photo found in iCloud only shows its creation date and is read again after the next listing, once it may
        // have come down; not each time its row is drawn meanwhile.
        @Test func aPhotoInICloudOnlyIsReadAgainAfterTheNextListing() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await open(harness, .viewAsDetails)
            let photo = try #require(tab.content.entries.first { $0.name == "c.jpg" })
            let key = DiskPath(photo.path)
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = .current
            let taken = try #require(calendar.date(from: DateComponents(year: 2024, month: 5, day: 10, hour: 12)))
            // Its date asked for this listing and read; then found in iCloud only, as a read finds a file evicted
            // meanwhile: it isn't asked for again until the folder is listed again.
            #expect(await waitUntil { tab.content.dateTaken(of: photo) == taken })
            PreviewFactsCache.shared.keep(.inCloudOnly, of: key, stamp: PreviewFactsCache.Stamp(photo))
            #expect(tab.content.dateTaken(of: photo) == photo.listedCreatedAt)
            try await Task.sleep(for: .milliseconds(300))
            #expect(tab.content.dateTaken(of: photo) == photo.listedCreatedAt)
            // Listed again (here by Refresh; a change on the disk lists it again too), it is read again.
            tab.perform(.refreshOrApplySearchSort)
            #expect(await waitUntil { !tab.isNavigating })
            let listed = try #require(tab.content.entries.first { $0.name == "c.jpg" })
            _ = tab.content.dateTaken(of: listed)
            #expect(await waitUntil { tab.content.dateTaken(of: listed) == taken })
            await harness.close()
        }
    }
}
