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
