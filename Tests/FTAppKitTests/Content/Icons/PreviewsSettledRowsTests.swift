// Preview Rows fills in from the top as its shapes come: a row shows once it is settled and never moves; a file late
// past the wait shows as a square and takes its shape in its own row; a pane gone past the rows waiting shows them as
// before; a folder seen before is laid out from the facts kept on disk; Grid waits for nothing
import AppKit
import CoreGraphics
import FTFileSystem
import FTFoundation
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import FTAppKit

/// Holds the reads of the files' facts until a test lets them go, and notes which were asked for.
private final class FactsGate: @unchecked Sendable {
    private let condition = NSCondition()
    private var open: Set<String> = []
    private var all = false
    private var names: [String] = []
    /// What a file is found to have in place of reading it: for one whose preview can't come either, so its shape
    /// comes only through here.
    var answers: [String: PreviewFacts.Found] = [:]

    var asked: [String] { condition.withLock { names } }

    func release(_ released: [String]) {
        condition.withLock {
            open.formUnion(released)
            condition.broadcast()
        }
    }

    func releaseAll() {
        condition.withLock {
            all = true
            condition.broadcast()
        }
    }

    func forget() { condition.withLock { names = [] } }

    func read(_ path: String) -> PreviewFacts.Found {
        let name = NodePath.basename(path)
        condition.withLock {
            names.append(name)
            while !all && !open.contains(name) { condition.wait() }
        }
        if let answer = condition.withLock({ answers[name] }) { return answer }
        return PreviewFacts.find(path)
    }
}

extension ExplorerWindowlessTests {
    @MainActor @Suite struct PreviewsSettledRowsTests {
        private func writePicture(_ url: URL, width: Int, height: Int) throws {
            let context = try #require(
                CGContext(
                    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            context.setFillColor(CGColor(srgbRed: 0.3, green: 0.5, blue: 0.6, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            let image = try #require(context.makeImage())
            let destination = try #require(
                CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(destination, image, nil)
            #expect(CGImageDestinationFinalize(destination))
        }

        /// A folder of pictures `shape(i)` gives each, read through `gate`, open in `layout`.
        private func open(
            _ harness: ExplorerHarness, _ gate: FactsGate, count: Int, named: String,
            layout: PreviewsLayout = .rows, unreadable: Set<Int> = [], shape: (Int) -> (Int, Int) = { _ in (600, 400) }
        ) async throws -> (MainWindowController, GridProbe, PreviewsViewController, [String]) {
            let folder = try harness.makeFolder(named: named, files: 0)
            let names = (0..<count).map { String(format: "%03d.png", $0) }
            for (index, name) in names.enumerated() {
                let (width, height) = shape(index)
                let url = folder.appendingPathComponent(name)
                if unreadable.contains(index) {
                    // No preview can be made of it: its shape comes from `gate`'s answer alone.
                    try Data(repeating: 7, count: 64).write(to: url)
                    gate.answers[name] = .facts(PreviewFacts(width: Double(width), height: Double(height)))
                } else {
                    try writePicture(url, width: width, height: height)
                }
            }
            PreviewsViewController.readFactsForTests = { gate.read($0) }
            let tab = try await harness.open(folder.path)
            tab.perform(layout == .rows ? .viewAsPreviewRows : .viewAsPreviewGrid)
            let probe = GridProbe(tab: tab)
            #expect(await waitUntil { tab.content.entries.count == count && probe.pane != nil })
            harness.layout(tab)
            probe.layout()
            let previews = try #require(probe.pane as? PreviewsViewController)
            return (tab, probe, previews, names)
        }

        /// Where each item is, while it shows.
        private func places(_ previews: PreviewsViewController, _ items: Range<Int>) -> [GridRect?] {
            let places = previews.places
            return items.map { places.place(ofItem: $0) }
        }

        private func shown(_ probe: GridProbe) -> Set<String> {
            probe.layout()
            return Set(probe.previewItems.keys)
        }

        // Nothing shows until the first rows' shapes are read; then the rows show from the top as their shapes and the
        // next picture's come, and none of them moves as the rest come in.
        @Test func rowsFillInFromTheTopAndNeverMove() async throws {
            let wait = PreviewsViewController.lateAfter
            PreviewsViewController.lateAfter = 30
            let gate = FactsGate()
            defer {
                gate.releaseAll()
                PreviewsViewController.readFactsForTests = nil
                PreviewsViewController.lateAfter = wait
            }
            let harness = try ExplorerHarness.windowless()
            let (_, probe, previews, names) = try await open(harness, gate, count: 30, named: "Settling") {
                $0 % 5 == 2 ? (400, 600) : (600, 400)
            }
            #expect(previews.isSettling && previews.shownEnd == 0)
            #expect(shown(probe).isEmpty)
            gate.release(Array(names.prefix(9)))
            #expect(await waitUntil { previews.shownEnd > 0 })
            let first = previews.shownEnd
            #expect(first <= 9)
            #expect(shown(probe) == Set(names.prefix(first)))
            let before = places(previews, 0..<first)
            gate.releaseAll()
            #expect(await waitUntil { !previews.isSettling })
            #expect(previews.shownEnd == 30)
            #expect(places(previews, 0..<first) == before)
            #expect(!shown(probe).isEmpty)
            await harness.close()
        }

        // A file whose read takes longer than the wait shows as a square, its row shown with it, and the rows after
        // go on as theirs come; the files behind it in the list aren't late, as another reader goes on to them. When it comes, narrower, it takes its width and the rest of its row slides left; the
        // other rows don't move.
        @Test func aLateFileShowsAsASquareAndTakesItsShapeInItsRowAlone() async throws {
            let wait = PreviewsViewController.lateAfter
            PreviewsViewController.lateAfter = 0.2
            let gate = FactsGate()
            defer {
                gate.releaseAll()
                PreviewsViewController.readFactsForTests = nil
                PreviewsViewController.lateAfter = wait
            }
            let harness = try ExplorerHarness.windowless()
            let (_, probe, previews, names) = try await open(
                harness, gate, count: 16, named: "Late", unreadable: [1]
            ) {
                $0 == 1 ? (300, 600) : (600, 400)
            }
            previews.factsReader.stuckAfter = .milliseconds(100)
            gate.release(names.filter { $0 != names[1] })
            #expect(await waitUntil { !previews.isSettling })
            #expect(previews.shownEnd == 16 && shown(probe).contains(names[1]))
            let laidOut = previews.places
            // Only the file whose read is slow is late: those behind it in the list, read by another reader, show
            // laid out by their shapes.
            #expect((0..<16).filter { $0 != 1 }.allSatisfy { laidOut.aspect(ofItem: $0) != nil })
            #expect(laidOut.aspect(ofItem: 1) == nil)
            let row = try #require(laidOut.row(ofItem: 1))
            let items = laidOut.rows[row].items
            let square = try #require(laidOut.place(ofItem: 1))
            // Laid out as a square, its row's widths scaled to fill the pane.
            #expect(abs(square.width / laidOut.rows[row].pictureHeight - 1) < 0.1)
            gate.release([names[1]])
            #expect(await waitUntil { previews.places.aspect(ofItem: 1) == 0.5 })
            let now = previews.places
            let narrowed = try #require(now.place(ofItem: 1))
            #expect(narrowed.width < square.width - 10 && narrowed.x == square.x && narrowed.y == square.y)
            let given = square.width - narrowed.width
            for item in items where item > 1 {
                #expect(now.place(ofItem: item)?.x == laidOut.place(ofItem: item).map { $0.x - given })
            }
            for item in 0..<16 where !items.contains(item) {
                #expect(now.place(ofItem: item) == laidOut.place(ofItem: item))
            }
            #expect(now.picture(ofItem: 1) == now.pictureRoom(ofItem: 1))
            await harness.close()
        }

        // Late and wider than its square, a picture keeps its place, drawn whole inside it.
        @Test func aLateWiderFileIsDrawnWholeInsideItsPlace() async throws {
            let wait = PreviewsViewController.lateAfter
            PreviewsViewController.lateAfter = 0.2
            let gate = FactsGate()
            defer {
                gate.releaseAll()
                PreviewsViewController.readFactsForTests = nil
                PreviewsViewController.lateAfter = wait
            }
            let harness = try ExplorerHarness.windowless()
            let (_, probe, previews, names) = try await open(
                harness, gate, count: 8, named: "LateWide", unreadable: [0]
            ) {
                $0 == 0 ? (900, 300) : (400, 400)
            }
            previews.factsReader.stuckAfter = .milliseconds(100)
            gate.release(Array(names.dropFirst()))
            #expect(await waitUntil { !previews.isSettling })
            let before = previews.places
            gate.release([names[0]])
            #expect(await waitUntil { previews.places.aspect(ofItem: 0) == 3 })
            let now = previews.places
            for item in 0..<8 { #expect(now.place(ofItem: item) == before.place(ofItem: item)) }
            let picture = try #require(now.picture(ofItem: 0))
            let room = try #require(now.pictureRoom(ofItem: 0))
            #expect(picture.width == room.width && picture.height < room.height && picture.maxY == room.maxY)
            probe.layout()
            #expect(probe.previewItems[names[0]]?.pictureFrame.height == CGFloat(picture.height))
            await harness.close()
        }

        // Gone past the rows waiting, the pane shows them laid out with what is known, as before rows waited.
        @Test func goingPastTheRowsWaitingShowsThemAsBefore() async throws {
            let wait = PreviewsViewController.lateAfter
            PreviewsViewController.lateAfter = 30
            let gate = FactsGate()
            defer {
                gate.releaseAll()
                PreviewsViewController.readFactsForTests = nil
                PreviewsViewController.lateAfter = wait
            }
            let harness = try ExplorerHarness.windowless()
            let (_, probe, previews, _) = try await open(harness, gate, count: 200, named: "Deep")
            #expect(previews.isSettling && previews.shownEnd == 0)
            previews.scrollClamped(to: NSPoint(x: 0, y: 100_000))
            #expect(await waitUntil { !previews.isSettling })
            #expect(previews.shownEnd == 200 && !shown(probe).isEmpty)
            await harness.close()
        }

        // A folder whose facts were read before, in memory no longer, as after a relaunch, is laid out from the facts
        // kept on disk: its rows show with no file read.
        @Test func aFolderSeenBeforeIsLaidOutFromTheFactsOnDisk() async throws {
            let gate = FactsGate()
            defer {
                gate.releaseAll()
                PreviewsViewController.readFactsForTests = nil
            }
            let harness = try ExplorerHarness.windowless()
            gate.releaseAll()
            let (tab, _, previews, names) = try await open(harness, gate, count: 12, named: "SeenBefore")
            #expect(await waitUntil { !previews.isSettling })
            #expect(Set(gate.asked) == Set(names))
            PreviewThumbnails.factsDisk.flush()
            PreviewFactsCache.shared.removeAll()
            let held = FactsGate()
            PreviewsViewController.readFactsForTests = { held.read($0) }
            defer { held.releaseAll() }
            // A new pane on the folder, reading through `held`, which lets nothing go.
            tab.perform(.viewAsIcons)
            tab.perform(.viewAsPreviewRows)
            let probe = GridProbe(tab: tab)
            #expect(await waitUntil { (probe.pane as? PreviewsViewController).map { $0 !== previews } ?? false })
            let again = try #require(probe.pane as? PreviewsViewController)
            #expect(await waitUntil { !again.isSettling && again.shownEnd == 12 })
            #expect(held.asked.isEmpty)
            await harness.close()
        }

        /// Waits until `previews` has `count` entries, after files went in or out.
        private func entries(_ previews: PreviewsViewController, _ tab: MainWindowController, _ count: Int) async
            -> Bool
        {
            await waitUntil { tab.content.entries.count == count && previews.places.itemCount == count }
        }

        // Files put in and taken out while rows wait leave no row waiting for a file it no longer is, and none for good.
        @Test func filesPutInOrTakenOutWhileRowsWaitLeaveNothingWaiting() async throws {
            let wait = PreviewsViewController.lateAfter
            PreviewsViewController.lateAfter = 30
            let gate = FactsGate()
            defer {
                gate.releaseAll()
                PreviewsViewController.readFactsForTests = nil
                PreviewsViewController.lateAfter = wait
            }
            let harness = try ExplorerHarness.windowless()
            let (tab, _, previews, names) = try await open(harness, gate, count: 20, named: "Churn")
            #expect(previews.isSettling)
            let folder = URL(fileURLWithPath: tab.content.folderPath)
            try writePicture(folder.appendingPathComponent("004a.png"), width: 600, height: 400)
            try FileManager.default.removeItem(at: folder.appendingPathComponent(names[19]))
            try FileManager.default.removeItem(at: folder.appendingPathComponent(names[10]))
            // Read again, as the folder's watch would: the files go in and out in place.
            tab.perform(.refreshOrApplySearchSort)
            #expect(await entries(previews, tab, 19))
            gate.releaseAll()
            #expect(await waitUntil { !previews.isSettling && previews.shownEnd == 19 })
            await harness.close()
        }

        // From Grid to Rows while the folder is being read: the rows wait for the shapes still to come, and show once
        // they do.
        @Test func gridToRowsWhileReadingShowsTheRowsOnceRead() async throws {
            let gate = FactsGate()
            defer {
                gate.releaseAll()
                PreviewsViewController.readFactsForTests = nil
            }
            let harness = try ExplorerHarness.windowless()
            let (tab, _, previews, names) = try await open(
                harness, gate, count: 24, named: "GridThenRows", layout: .grid)
            gate.release(Array(names.prefix(6)))
            tab.perform(.viewAsPreviewRows)
            #expect(previews.isSettling)
            gate.releaseAll()
            #expect(await waitUntil { !previews.isSettling && previews.shownEnd == 24 })
            await harness.close()
        }

        /// The first item of the second row, laid out with `aspect` for the rest and nothing known of it.
        private func firstOfSecondRow(_ previews: PreviewsViewController, count: Int, aspect: Double) -> Int? {
            let places = previews.places
            for candidate in 1..<count {
                var aspects = [Double?](repeating: aspect, count: count)
                aspects[candidate] = nil
                let laid = PreviewPlaces(metrics: previews.metrics, width: places.width, aspects: aspects)
                if laid.rows.first?.items.upperBound == candidate { return candidate }
            }
            return nil
        }

        // The picture a row shown looked at (the first of the first row hidden) takes a shape that comes for it in its
        // own row: the row shown doesn't move.
        @Test func theRowShownDoesntMoveForThePictureItLookedAt() async throws {
            let wait = PreviewsViewController.lateAfter
            PreviewsViewController.lateAfter = 30
            let gate = FactsGate()
            defer {
                gate.releaseAll()
                PreviewsViewController.readFactsForTests = nil
                PreviewsViewController.lateAfter = wait
            }
            let harness = try ExplorerHarness.windowless()
            let (_, _, previews, names) = try await open(
                harness, gate, count: 16, named: "LookedAt", unreadable: Set(0..<16)
            ) { _ in (600, 400) }
            let looked = try #require(firstOfSecondRow(previews, count: 16, aspect: 1.5))
            // Its header says no shape: its preview gives one later, as a document's does.
            gate.answers[names[looked]] = PreviewFacts.Found.none
            gate.release(Array(names.prefix(looked + 1)))
            #expect(await waitUntil { previews.shownEnd == looked })
            let shown = places(previews, 0..<looked)
            let key = DiskPath(previews.entries[looked].path)
            previews.pictureShapeKnown(of: key, size: NSSize(width: 200, height: 400))
            #expect(await waitUntil { previews.places.aspect(ofItem: looked) == 0.5 })
            #expect(places(previews, 0..<looked) == shown)
            await harness.close()
        }

        // A picture put in a folder shown in Rows is laid out by its shape, wide as it is, with the rows after it.
        @Test func aWidePicturePutInIsLaidOutByItsShape() async throws {
            let gate = FactsGate()
            gate.releaseAll()
            defer { PreviewsViewController.readFactsForTests = nil }
            let harness = try ExplorerHarness.windowless()
            let (tab, _, previews, _) = try await open(harness, gate, count: 8, named: "PutIn") { _ in (400, 400) }
            #expect(await waitUntil { !previews.isSettling })
            let folder = URL(fileURLWithPath: tab.content.folderPath)
            try writePicture(folder.appendingPathComponent("001a.png"), width: 900, height: 300)
            tab.perform(.refreshOrApplySearchSort)
            #expect(await entries(previews, tab, 9))
            func ratio() -> Double {
                let places = previews.places
                guard let place = places.place(ofItem: 2), let row = places.row(ofItem: 2) else { return 0 }
                return place.width / places.rows[row].pictureHeight
            }
            #expect(await waitUntil { ratio() > 2.5 })
            await harness.close()
        }

        // Below the screen nothing seen moves: a shape that comes there is laid out as a new layout would, not left in
        // a place of another shape.
        @Test func aShapeBelowTheScreenIsLaidOutByIt() async throws {
            let gate = FactsGate()
            gate.releaseAll()
            defer { PreviewsViewController.readFactsForTests = nil }
            let harness = try ExplorerHarness.windowless()
            let (_, _, previews, names) = try await open(
                harness, gate, count: 150, named: "Below", unreadable: Set(0..<150)
            ) { _ in (400, 400) }
            for name in names { gate.answers[name] = PreviewFacts.Found.none }
            #expect(await waitUntil { !previews.isSettling })
            let far = 140
            let key = DiskPath(previews.entries[far].path)
            previews.pictureShapeKnown(of: key, size: NSSize(width: 900, height: 300))
            #expect(
                await waitUntil {
                    let places = previews.places
                    guard let place = places.place(ofItem: far), let row = places.row(ofItem: far) else { return false }
                    return place.width / places.rows[row].pictureHeight > 2.5
                })
            await harness.close()
        }

        // Every reader held (a share that stopped answering): the first row waiting on screen shows anyway, the files
        // not read yet as squares, rather than waiting for good.
        @Test func everyReaderHeldShowsTheFirstRowAnyway() async throws {
            let wait = PreviewsViewController.lateAfter
            PreviewsViewController.lateAfter = 0.2
            let gate = FactsGate()
            defer {
                gate.releaseAll()
                PreviewsViewController.readFactsForTests = nil
                PreviewsViewController.lateAfter = wait
            }
            let harness = try ExplorerHarness.windowless()
            let (_, probe, previews, _) = try await open(
                harness, gate, count: 12, named: "Held", unreadable: Set(0..<12)
            ) { _ in (600, 400) }
            previews.factsReader.stuckAfter = .milliseconds(50)
            #expect(await waitUntil { previews.shownEnd > 0 })
            #expect(previews.factsReader.readers == PreviewFactsReading.mostReaders && !shown(probe).isEmpty)
            await harness.close()
        }

        // Grid's squares don't move with shapes: everything shows at once, nothing read.
        @Test func gridShowsEverythingAtOnce() async throws {
            let gate = FactsGate()
            defer {
                gate.releaseAll()
                PreviewsViewController.readFactsForTests = nil
            }
            let harness = try ExplorerHarness.windowless()
            let (_, probe, previews, _) = try await open(harness, gate, count: 12, named: "GridAtOnce", layout: .grid)
            #expect(!previews.isSettling && previews.shownEnd == 12)
            #expect(!shown(probe).isEmpty)
            await harness.close()
        }
    }
}
