// A picture zoomed past the size it was made at, made whole where its rules allow: at once, or after the area shown
// for a large RAW, never among several shown; with More, fitted too, and the file just left kept, but never a file ahead
import AppKit
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

/// Holds back the whole steps off the main thread until opened.
private final class WholeGate: @unchecked Sendable {
    private let semaphore = DispatchSemaphore(value: 0)

    func wait() { semaphore.wait() }
    func open() { semaphore.signal() }
}

/// The steps begun, by file, and whether each was asked for a whole; told from off the main thread.
private final class StepLog: @unchecked Sendable {
    private let lock = NSLock()
    private var begun: [(path: String, step: PictureLoader.Step, whole: Bool)] = []

    func add(_ job: PictureJob) { lock.withLock { begun.append((job.path, job.step, job.whole != nil)) } }

    func askedWhole(_ path: String) -> Bool { lock.withLock { begun.contains { $0.path == path && $0.whole } } }

    func count(_ path: String, _ step: PictureLoader.Step) -> Int {
        lock.withLock { begun.filter { $0.path == path && $0.step == step }.count }
    }

    func count(_ path: String) -> Int { lock.withLock { begun.filter { $0.path == path }.count } }
}

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct PictureWholeSlotTests {
        private static let gigabyte: UInt64 = 1 << 30
        /// A large RAW is anything past 100,000 pixels here, so small files stand for large ones.
        private static var largeRaws: PictureWholeRules {
            var rules = PictureWholeRules()
            rules.largeRawPixels = 100_000
            rules.rest = .milliseconds(100)
            return rules
        }

        /// A viewer's pictures with a loader of their own, the steps it begins logged, on a window 300 by 200 points
        /// that never comes on screen, made for a screen 800 by 600 pixels: a picture of 1600 by 1200 is made at 800
        /// by 600, and fitted shows no more than that.
        private func viewer(
            memory: UInt64 = 16 << 30, budget: Int? = nil, rules: PictureWholeRules = largeRaws,
            refusesWholes: Bool = false, pressure: MemoryPressure = MemoryPressure(), wholes gate: WholeGate? = nil
        ) -> (pictures: ViewerPictures, window: NSWindow, steps: StepLog, loader: PictureLoader) {
            let steps = StepLog()
            let loader = PictureLoader(
                memoryLimit: budget, pressure: pressure, physicalMemory: memory, wholeRules: rules
            ) { job in
                steps.add(job)
                if job.step == .whole { gate?.wait() }
                if refusesWholes, job.step == .whole { return PictureMade(job.kept, refused: true) }
                return PictureLoader.work(job)
            }
            let (pictures, window) = viewer(on: loader)
            return (pictures, window, steps, loader)
        }

        /// Another viewer's pictures on `loader`, as two panes have, on a window of its own that never comes on screen.
        private func viewer(on loader: PictureLoader) -> (pictures: ViewerPictures, window: NSWindow) {
            let pictures = ViewerPictures(loader: loader)
            pictures.room = { (CGSize(width: 800, height: 600), false) }
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 300, height: 200), styleMask: .borderless, backing: .buffered,
                defer: true)
            window.contentView = pictures.stage
            pictures.stage.layoutSubtreeIfNeeded()
            return (pictures, window)
        }

        /// Shows `url` in the viewer's picture and waits for its picture at the screen's size: a RAW rendered.
        private func show(_ url: URL, in pictures: ViewerPictures) async throws -> PictureSlot {
            let slot = pictures.main
            pictures.show(url.path, modified: nil, fit: .opening, scale: 1)
            #expect(
                await waitUntil(timeout: .seconds(60)) {
                    slot.path == url.path && slot.drawn != nil && slot.drawn?.image === slot.versions.rendered?.image
                })
            return slot
        }

        /// Zoomed to 100% and rested.
        private func zoomedIn(_ slot: PictureSlot) async throws {
            slot.imageView.actualSize()
            try await Task.sleep(for: .seconds(ViewerImageView.settleDelay * 2))
        }

        private func isWhole(_ slot: PictureSlot, _ width: CGFloat, _ height: CGFloat) -> Bool {
            guard let part = slot.partDrawn else { return false }
            return part.rect == CGRect(x: 0, y: 0, width: width, height: height) && part.resolution == 1
        }

        private func dng(_ folder: TemporaryDirectory, _ name: String, width: Int = 1600, height: Int = 1200) throws
            -> URL
        {
            let url = folder.url.appending(path: name)
            try TestPictures.writeDNG(
                width: width, height: height, raw: .green, embedded: .red, embeddedWidth: 160, to: url)
            return url
        }

        // A RAW zoomed in is made whole at once by the loader, with no area made first: a pan needs nothing more, and
        // fitted again and zoomed in again, the whole is drawn again without being made again.
        /// Pictures at `paths`, as several shown together have them.
        private func pictureEntries(_ paths: [String]) -> [ViewerPictures.SeveralEntry] {
            paths.map { ViewerPictures.SeveralEntry(path: $0, isPicture: true, kind: .file, wantsPreview: false) }
        }

        @Test func aRawZoomedInIsMadeWholeAtOnce() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let url = try dng(folder, "a.dng")
            let (pictures, window, steps, _) = viewer(rules: PictureWholeRules())
            defer { withExtendedLifetime(window) {} }
            let slot = try await show(url, in: pictures)
            try await zoomedIn(slot)
            #expect(await waitUntil(timeout: .seconds(60)) { isWhole(slot, 1600, 1200) })
            #expect(slot.partsBegun == 0 && slot.wholesAsked == 1)
            // Drawn once the view has rested, never on the frame that zooms.
            #expect(await waitUntil { slot.imageView.detailRect == CGRect(x: 0, y: 0, width: 1600, height: 1200) })
            #expect(isGreen(slot.imageView.detailImage))
            let made = steps.count(url.path)
            slot.imageView.move(middle: CGPoint(x: 0.1, y: 0.9))
            try await Task.sleep(for: .seconds(ViewerImageView.settleDelay * 3))
            #expect(steps.count(url.path) == made && slot.partsBegun == 0 && slot.wholesAsked == 1)
            // Fitted, it stays drawn, on the screen for the next zoom, which shows it at once.
            slot.imageView.fitToPane()
            try await Task.sleep(for: .seconds(ViewerImageView.settleDelay * 2))
            #expect(slot.imageView.detailRect == CGRect(x: 0, y: 0, width: 1600, height: 1200))
            slot.imageView.actualSize()
            #expect(slot.imageView.detailRect == CGRect(x: 0, y: 0, width: 1600, height: 1200))
            #expect(steps.count(url.path) == made)
        }

        // A large RAW zoomed in has the area shown made first, its whole not asked for until it rests.
        @Test func aLargeRawHasTheAreaShownFirst() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let url = try dng(folder, "a.dng")
            var rules = Self.largeRaws
            rules.rest = .seconds(60)
            let (pictures, window, _, _) = viewer(rules: rules)
            defer { withExtendedLifetime(window) {} }
            let slot = try await show(url, in: pictures)
            try await zoomedIn(slot)
            #expect(await waitUntil(timeout: .seconds(60)) { slot.partDrawn != nil })
            #expect(!isWhole(slot, 1600, 1200) && slot.partsBegun == 1 && slot.wholesAsked == 0)
        }

        // Rested, a large RAW's area gives way to its whole.
        @Test func aLargeRawsAreaGivesWayToItsWholeOnceRested() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let url = try dng(folder, "a.dng")
            let (pictures, window, _, _) = viewer()
            defer { withExtendedLifetime(window) {} }
            let slot = try await show(url, in: pictures)
            try await zoomedIn(slot)
            #expect(await waitUntil(timeout: .seconds(60)) { isWhole(slot, 1600, 1200) })
            #expect(slot.partsBegun == 1 && slot.wholesAsked == 1)
        }

        // A large RAW moved within its area asks for its whole at once, without waiting for the rest.
        @Test func aLargeRawMovedAsksForItsWholeAtOnce() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let url = try dng(folder, "a.dng")
            var rules = Self.largeRaws
            rules.rest = .seconds(60)
            let (pictures, window, _, _) = viewer(rules: rules)
            defer { withExtendedLifetime(window) {} }
            let slot = try await show(url, in: pictures)
            try await zoomedIn(slot)
            #expect(await waitUntil(timeout: .seconds(60)) { slot.partDrawn != nil })
            #expect(slot.wholesAsked == 0)
            let middle = slot.imageView.place.middle
            slot.imageView.move(middle: CGPoint(x: middle.x + 0.01, y: middle.y))
            #expect(await waitUntil(timeout: .seconds(60)) { isWhole(slot, 1600, 1200) })
            #expect(slot.wholesAsked == 1)
        }

        // Stepped away before it rests, a large RAW's whole is never asked for: no rendering that couldn't be stopped
        // holds up the next file.
        @Test func aLargeRawSteppedAwayBeforeItRestsHasNoWhole() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let (a, b) = (try dng(folder, "a.dng"), try dng(folder, "b.dng"))
            var rules = Self.largeRaws
            rules.rest = .seconds(2)
            let (pictures, window, steps, _) = viewer(rules: rules)
            defer { withExtendedLifetime(window) {} }
            let slot = try await show(a, in: pictures)
            try await zoomedIn(slot)
            #expect(await waitUntil(timeout: .seconds(60)) { slot.partDrawn != nil })
            _ = try await show(b, in: pictures)
            try await Task.sleep(for: .seconds(2.5))
            #expect(steps.count(a.path, .whole) == 0 && slot.wholesAsked == 0)
        }

        // On a Mac of 8 GB a large RAW has areas made only: its rendering whole would take 2 to 3.4 GB.
        @Test func aLargeRawOnASmallMacHasAreasOnly() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let url = try dng(folder, "a.dng")
            let (pictures, window, steps, _) = viewer(memory: 8 << 30)
            defer { withExtendedLifetime(window) {} }
            let slot = try await show(url, in: pictures)
            try await zoomedIn(slot)
            #expect(await waitUntil(timeout: .seconds(60)) { slot.partDrawn != nil })
            try await Task.sleep(for: .milliseconds(400))
            #expect(slot.wholesAsked == 0 && steps.count(url.path, .whole) == 0)
            #expect(!isWhole(slot, 1600, 1200))
        }

        // A picture shown is made whole at all its pixels whatever the budget holds, as what is on screen is outside it:
        // zoomed out a little and at 100% alike, at Standard and with More.
        @Test(arguments: [MemoryForSpeed.standard, .more])
        func aPictureShownIsMadeWholeWhateverTheBudget(memory: MemoryForSpeed) async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let url = try dng(folder, "a.dng")
            // 8 MB, less than the whole's 7.7 MB beside the pictures kept.
            let (pictures, window, _, loader) = viewer(budget: 8 << 20, rules: PictureWholeRules())
            defer { withExtendedLifetime(window) {} }
            pictures.memory = memory
            let slot = try await show(url, in: pictures)
            slot.imageView.zoom(to: 0.7 / window.backingScaleFactor)
            #expect(await waitUntil(timeout: .seconds(60)) { isWhole(slot, 1600, 1200) })
            try await zoomedIn(slot)
            #expect(isWhole(slot, 1600, 1200) && slot.partsBegun == 0)
            #expect(loader.partsHeld == 0 && loader.partsShown == 1600 * 1200 * 4)
        }
        // A whole refused after it was asked for (its making failed) has the area shown made in its place.
        @Test func aWholeRefusedHasTheAreaShownMade() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let url = try dng(folder, "a.dng")
            let (pictures, window, _, _) = viewer(rules: PictureWholeRules(), refusesWholes: true)
            defer { withExtendedLifetime(window) {} }
            let slot = try await show(url, in: pictures)
            try await zoomedIn(slot)
            #expect(await waitUntil(timeout: .seconds(60)) { slot.partDrawn != nil })
            #expect(slot.wholesAsked == 1 && slot.partsBegun == 1 && !isWhole(slot, 1600, 1200))
        }

        // With More, a RAW is rendered whole with its picture at the screen's size, in one rendering, and fitted it
        // keeps the whole, drawn once the picture has rested, so it is on the screen before the zoom: zoomed in, it
        // shows at once with nothing asked or handed to the screen.
        @Test func withMoreARawIsRenderedWholeOnce() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let url = try dng(folder, "a.dng")
            let (pictures, window, steps, _) = viewer(rules: PictureWholeRules())
            defer { withExtendedLifetime(window) {} }
            pictures.prepareAhead([], aheadCount: 0, memory: .more)
            let slot = try await show(url, in: pictures)
            #expect(await waitUntil(timeout: .seconds(60)) { isWhole(slot, 1600, 1200) })
            #expect(steps.count(url.path, .render) == 1 && steps.count(url.path, .whole) == 0)
            #expect(slot.wholesAsked == 0)
            #expect(await waitUntil { slot.imageView.detailRect == CGRect(x: 0, y: 0, width: 1600, height: 1200) })
            let drawn = slot.imageView.detailImage
            slot.imageView.actualSize()
            #expect(slot.imageView.detailImage === drawn)
        }

        // With More, a JPEG fitted shows its picture at the screen's size as soon as before, its whole waiting for a
        // rest.
        @Test func withMoreAJPEGFittedWaitsForARestForItsWhole() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let url = folder.url.appending(path: "a.jpg")
            try TestPictures.writeJPEG(width: 1600, height: 1200, color: .green, to: url)
            var rules = Self.largeRaws
            rules.rest = .seconds(60)
            let (pictures, window, steps, _) = viewer(rules: rules)
            defer { withExtendedLifetime(window) {} }
            pictures.memory = .more
            let slot = try await show(url, in: pictures)
            #expect(steps.count(url.path, .whole) == 0 && slot.partDrawn == nil && slot.wholesAsked == 0)
        }

        // With More, a JPEG fitted is made whole after a rest, by a step of its own.
        @Test func withMoreAJPEGFittedIsMadeWholeAfterARest() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let url = folder.url.appending(path: "a.jpg")
            try TestPictures.writeJPEG(width: 1600, height: 1200, color: .green, to: url)
            let (pictures, window, steps, _) = viewer()
            defer { withExtendedLifetime(window) {} }
            pictures.memory = .more
            let slot = try await show(url, in: pictures)
            #expect(await waitUntil(timeout: .seconds(60)) { isWhole(slot, 1600, 1200) })
            #expect(
                slot.wholesAsked == 1 && steps.count(url.path, .whole) == 1,
                "\(slot.wholesAsked) asked, \(steps.count(url.path, .whole)) made")
        }

        // With More, the files ahead are rendered at the screen's size only: no whole is made for a file not shown, which
        // would put its upload to the screen on the frames of the step.
        @Test func withMoreNoFileAheadIsMadeWhole() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let (a, b) = (try dng(folder, "a.dng"), try dng(folder, "b.dng"))
            let (pictures, window, steps, loader) = viewer(memory: 32 << 30, rules: PictureWholeRules())
            defer { withExtendedLifetime(window) {} }
            pictures.memory = .more
            _ = try await show(a, in: pictures)
            pictures.prepareAhead([b.path], aheadCount: 1, memory: .more)
            #expect(await waitUntil(timeout: .seconds(60)) { loader.versions(of: b.path)?.rendered != nil })
            #expect(await waitUntil { loader.workCount == 0 })
            #expect(loader.keptWhole(of: b.path) == nil && steps.count(b.path, .whole) == 0)
            #expect(!steps.askedWhole(b.path))
        }

        // With More, the file just left keeps its whole: stepped back to, it shows at once, made no more.
        @Test func withMoreTheFileLeftKeepsItsWhole() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let (a, b) = (try dng(folder, "a.dng"), try dng(folder, "b.dng"))
            let (pictures, window, steps, loader) = viewer(rules: PictureWholeRules())
            defer { withExtendedLifetime(window) {} }
            pictures.memory = .more
            let slot = try await show(a, in: pictures)
            #expect(await waitUntil(timeout: .seconds(60)) { isWhole(slot, 1600, 1200) })
            _ = try await show(b, in: pictures)
            // Kept for later, counted in the budget.
            #expect(loader.partsHeld >= 1600 * 1200 * 4)
            let made = steps.count(a.path)
            pictures.show(a.path, modified: nil, fit: .opening, scale: 1)
            #expect(slot.path == a.path && isWhole(slot, 1600, 1200))
            try await Task.sleep(for: .milliseconds(300))
            #expect(steps.count(a.path) == made)
        }

        // Several shown are small: each has the part shown made, never its whole.
        @Test func severalMakeNoWholes() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let (a, b) = (folder.url.appending(path: "a.jpg"), folder.url.appending(path: "b.jpg"))
            for url in [a, b] { try TestPictures.writeJPEG(width: 1600, height: 1200, color: .green, to: url) }
            let (pictures, window, steps, _) = viewer(rules: PictureWholeRules())
            defer { withExtendedLifetime(window) {} }
            pictures.prepareAhead([], aheadCount: 0, memory: .more)
            pictures.showSeveral(pictureEntries([a.path, b.path]), lead: a.path, more: 0)
            pictures.stage.layoutSubtreeIfNeeded()
            let slot = try #require(pictures.severalSlots.first)
            #expect(
                await waitUntil(timeout: .seconds(60)) {
                    slot.drawn != nil && slot.drawn?.image === slot.versions.rendered?.image
                })
            try await zoomedIn(slot)
            #expect(await waitUntil(timeout: .seconds(60)) { slot.partDrawn != nil })
            try await Task.sleep(for: .milliseconds(300))
            #expect(slot.wholesAsked == 0 && slot.partsBegun >= 1)
            #expect(steps.count(a.path, .whole) == 0)
        }

        // A large RAW moved past its area before its whole came asks for its whole alone: an area asked beside it would
        // wait for the whole's rendering and come after it.
        @Test func aLargeRawMovedPastItsAreaAsksForItsWholeAlone() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let url = try dng(folder, "a.dng")
            var rules = Self.largeRaws
            rules.rest = .seconds(60)
            let (pictures, window, _, _) = viewer(rules: rules)
            defer { withExtendedLifetime(window) {} }
            let slot = try await show(url, in: pictures)
            slot.imageView.actualSize()
            slot.imageView.move(middle: CGPoint(x: 0.1, y: 0.1))
            #expect(await waitUntil(timeout: .seconds(60)) { slot.partDrawn != nil })
            #expect(slot.partsBegun == 1)
            slot.imageView.move(middle: CGPoint(x: 0.9, y: 0.9))
            #expect(await waitUntil(timeout: .seconds(60)) { isWhole(slot, 1600, 1200) })
            #expect(slot.partsBegun == 1 && slot.wholesAsked == 1)
        }

        // Two viewers on the same file share its whole, counted once: the second, zoomed in, shows it at once with
        // nothing made, where it once waited for one that never came.
        @Test func twoViewersOnOneFileShareItsWhole() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let url = try dng(folder, "a.dng")
            let (first, window, steps, loader) = viewer(rules: PictureWholeRules())
            defer { withExtendedLifetime(window) {} }
            let (second, secondWindow) = viewer(on: loader)
            defer { withExtendedLifetime(secondWindow) {} }
            let one = try await show(url, in: first)
            try await zoomedIn(one)
            #expect(await waitUntil(timeout: .seconds(60)) { isWhole(one, 1600, 1200) })
            let made = steps.count(url.path)
            let two = try await show(url, in: second)
            try await zoomedIn(two)
            #expect(await waitUntil { isWhole(two, 1600, 1200) })
            #expect(await waitUntil { two.imageView.detailImage != nil })
            #expect(two.imageView.detailImage === one.imageView.detailImage)
            #expect(steps.count(url.path) == made && two.partsBegun == 0)
            #expect(loader.partsShown == 1600 * 1200 * 4 && loader.partsHeld == 0)
        }

        // In Compare, Make Select shows the candidate's whole as the select's at once, made once.
        @Test func makeSelectSharesTheCandidatesWhole() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let (a, b, c) = (try dng(folder, "a.dng"), try dng(folder, "b.dng"), try dng(folder, "c.dng"))
            let (pictures, window, steps, _) = viewer(rules: PictureWholeRules())
            defer { withExtendedLifetime(window) {} }
            _ = try await show(a, in: pictures)
            pictures.beginCompare(candidate: b.path)
            pictures.stage.layoutSubtreeIfNeeded()
            let candidate = pictures.candidate
            #expect(
                await waitUntil(timeout: .seconds(60)) {
                    candidate.drawn != nil && candidate.drawn?.image === candidate.versions.rendered?.image
                })
            try await zoomedIn(candidate)
            #expect(await waitUntil(timeout: .seconds(60)) { isWhole(candidate, 1600, 1200) })
            let made = steps.count(b.path)
            // Make Select: the candidate becomes the select, and the candidate steps on.
            pictures.show(
                b.path, modified: nil, fit: .none, scale: candidate.imageView.scale, keepsCompare: true,
                handsWholeOver: true)
            pictures.stepCandidate(to: c.path)
            #expect(await waitUntil { isWhole(pictures.main, 1600, 1200) })
            #expect(steps.count(b.path) == made && pictures.main.partsBegun == 0)
        }

        // J to the embedded JPEG takes the whole away, as it is of the RAW rendered; back to the RAW zoomed in, its
        // whole, kept aside, shows again at once.
        @Test func jTakesAwayTheWholeAndBackBringsIt() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let url = try dng(folder, "a.dng")
            let (pictures, window, _, _) = viewer(rules: PictureWholeRules())
            defer { withExtendedLifetime(window) {} }
            let slot = try await show(url, in: pictures)
            try await zoomedIn(slot)
            #expect(await waitUntil(timeout: .seconds(60)) { isWhole(slot, 1600, 1200) })
            slot.switchRaw()
            #expect(slot.badge == .embedded && slot.partDrawn == nil && slot.imageView.detailRect == nil)
            slot.switchRaw()
            #expect(slot.badge == .raw(.nothing))
            // Kept aside, it shows again at once.
            #expect(isWhole(slot, 1600, 1200) && slot.wholesAsked == 1)
        }

        // Two viewers on one file zoomed differently on a small budget share one whole at all its pixels.
        @Test func twoViewersZoomedDifferentlyShareOneWhole() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let url = try dng(folder, "a.dng")
            let (first, window, steps, loader) = viewer(budget: 8 << 20, rules: PictureWholeRules())
            defer { withExtendedLifetime(window) {} }
            let (second, secondWindow) = viewer(on: loader)
            defer { withExtendedLifetime(secondWindow) {} }
            let one = try await show(url, in: first)
            one.imageView.zoom(to: 0.7 / window.backingScaleFactor)
            #expect(await waitUntil(timeout: .seconds(60)) { isWhole(one, 1600, 1200) })
            let two = try await show(url, in: second)
            try await zoomedIn(two)
            #expect(await waitUntil { isWhole(two, 1600, 1200) })
            #expect(steps.count(url.path, .whole) == 1 && two.partsBegun == 0)
            #expect(loader.partsShown == 1600 * 1200 * 4)
        }
        // Two large pictures side by side, a RAW and a JPEG, both have their wholes on a budget that holds neither.
        @Test func picturesSideBySideAreMadeWholeWhateverTheBudget() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let a = try dng(folder, "a.dng")
            let b = folder.url.appending(path: "b.jpg")
            try TestPictures.writeJPEG(width: 1600, height: 1200, color: .green, to: b)
            let (first, window, _, loader) = viewer(budget: 4 << 20, rules: PictureWholeRules())
            defer { withExtendedLifetime(window) {} }
            let (second, secondWindow) = viewer(on: loader)
            defer { withExtendedLifetime(secondWindow) {} }
            let one = try await show(a, in: first)
            let two = try await show(b, in: second)
            try await zoomedIn(one)
            try await zoomedIn(two)
            #expect(await waitUntil(timeout: .seconds(60)) { isWhole(one, 1600, 1200) && isWhole(two, 1600, 1200) })
            #expect(one.partsBegun == 0 && two.partsBegun == 0)
        }

        // macOS very short of memory: the whole on screen goes, outside the budget as it is, and the part shown is
        // made in its place, not the whole again.
        @Test func memoryVeryShortTurnsTheWholeOnScreenToAreas() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let url = try dng(folder, "a.dng")
            let pressure = MemoryPressure()
            let (pictures, window, _, loader) = viewer(rules: PictureWholeRules(), pressure: pressure)
            defer { withExtendedLifetime(window) {} }
            let slot = try await show(url, in: pictures)
            try await zoomedIn(slot)
            #expect(await waitUntil(timeout: .seconds(60)) { isWhole(slot, 1600, 1200) })
            pressure.tell(.critical)
            #expect(await waitUntil(timeout: .seconds(60)) { slot.partDrawn != nil && !isWhole(slot, 1600, 1200) })
            #expect(slot.partsBegun == 1 && slot.wholesAsked == 1 && loader.partsShown < 1600 * 1200 * 4)
            slot.imageView.move(middle: CGPoint(x: 0.3, y: 0.3))
            try await Task.sleep(for: .seconds(ViewerImageView.settleDelay * 3))
            #expect(slot.wholesAsked == 1)
        }
        // Swap at Standard: the select's whole goes to the candidate, which shows its file, rather than being made
        // again; the candidate's to the select.
        @Test func swapHandsBothWholesOver() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let (a, b) = (try dng(folder, "a.dng"), try dng(folder, "b.dng"))
            let (pictures, window, steps, loader) = viewer(rules: PictureWholeRules())
            defer { withExtendedLifetime(window) {} }
            let main = try await show(a, in: pictures)
            try await zoomedIn(main)
            #expect(await waitUntil(timeout: .seconds(60)) { isWhole(main, 1600, 1200) })
            pictures.beginCompare(candidate: b.path)
            pictures.stage.layoutSubtreeIfNeeded()
            let candidate = pictures.candidate
            #expect(
                await waitUntil(timeout: .seconds(60)) {
                    candidate.drawn != nil && candidate.drawn?.image === candidate.versions.rendered?.image
                })
            try await zoomedIn(candidate)
            #expect(await waitUntil(timeout: .seconds(60)) { isWhole(candidate, 1600, 1200) })
            let made = (steps.count(a.path), steps.count(b.path))
            // Swap: b becomes the select, a the candidate.
            pictures.show(
                b.path, modified: nil, fit: .none, scale: candidate.imageView.scale, keepsCompare: true,
                handsWholeOver: true)
            pictures.stepCandidate(to: a.path)
            // Both at once, synchronously, and nothing asked or begun afterwards.
            #expect(isWhole(main, 1600, 1200) && isWhole(candidate, 1600, 1200))
            try await Task.sleep(for: .milliseconds(300))
            #expect(await waitUntil { loader.workCount == 0 })
            #expect(steps.count(a.path) == made.0 && steps.count(b.path) == made.1)
            #expect(candidate.wholesAsked == 1 && candidate.partsBegun == 0)
        }

        // Very short of memory while the whole is being made: it is neither kept nor shown, and the part shown is made.
        @Test func memoryVeryShortWhileTheWholeIsMadeKeepsNone() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let url = try dng(folder, "a.dng")
            let pressure = MemoryPressure()
            let gate = WholeGate()
            let (pictures, window, steps, loader) = viewer(
                rules: PictureWholeRules(), pressure: pressure, wholes: gate)
            defer { withExtendedLifetime(window) {} }
            let slot = try await show(url, in: pictures)
            try await zoomedIn(slot)
            #expect(await waitUntil { steps.count(url.path, .whole) == 1 })
            pressure.tell(.critical)
            gate.open()
            #expect(await waitUntil(timeout: .seconds(60)) { loader.workCount == 0 && slot.partDrawn != nil })
            #expect(!isWhole(slot, 1600, 1200) && slot.partsBegun == 1)
            #expect(loader.keptWhole(of: url.path) == nil && loader.partsShown < 1600 * 1200 * 4)
        }

        // With More, a step back while zoomed in lands on the file left's whole drawn at once, not after a rest: the
        // landing frame changes the picture anyway.
        @Test func aStepBackZoomedInLandsOnTheWholeKept() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let (a, b) = (try dng(folder, "a.dng"), try dng(folder, "b.dng"))
            let (pictures, window, _, _) = viewer(rules: PictureWholeRules())
            defer { withExtendedLifetime(window) {} }
            pictures.memory = .more
            let slot = try await show(a, in: pictures)
            try await zoomedIn(slot)
            #expect(await waitUntil(timeout: .seconds(60)) { isWhole(slot, 1600, 1200) })
            pictures.show(b.path, modified: nil, fit: .none, scale: slot.imageView.scale)
            #expect(
                await waitUntil(timeout: .seconds(60)) {
                    slot.path == b.path && slot.drawn?.image === slot.versions.rendered?.image
                })
            pictures.show(a.path, modified: nil, fit: .none, scale: slot.imageView.scale)
            #expect(slot.path == a.path && slot.drawn != nil)
            #expect(slot.imageView.detailRect == CGRect(x: 0, y: 0, width: 1600, height: 1200))
        }

        // A large RAW's area stays drawn until its whole takes its place, in one frame: the picture never shows soft
        // between them.
        @Test func aLargeRawsAreaStaysDrawnUntilItsWholeTakesItsPlace() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let url = try dng(folder, "a.dng")
            let (pictures, window, _, _) = viewer()
            defer { withExtendedLifetime(window) {} }
            let slot = try await show(url, in: pictures)
            try await zoomedIn(slot)
            #expect(await waitUntil(timeout: .seconds(60)) { slot.imageView.detailRect != nil })
            let whole = CGRect(x: 0, y: 0, width: 1600, height: 1200)
            let until = ContinuousClock.now + .seconds(60)
            var gaps = 0
            while slot.imageView.detailRect != whole, ContinuousClock.now < until {
                if slot.imageView.detailRect == nil { gaps += 1 }
                try await Task.sleep(for: .milliseconds(2))
            }
            #expect(slot.imageView.detailRect == whole && gaps == 0)
            #expect(isGreen(slot.imageView.detailImage))
        }

        // A whole that comes while the picture is moved isn't handed to the screen until the view rests: never on the
        // frames of a pan.
        @Test func aWholeIsNotDrawnWhileThePictureMoves() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let url = try dng(folder, "a.dng")
            let gate = WholeGate()
            let (pictures, window, steps, _) = viewer(rules: PictureWholeRules(), wholes: gate)
            defer { withExtendedLifetime(window) {} }
            let slot = try await show(url, in: pictures)
            try await zoomedIn(slot)
            #expect(await waitUntil(timeout: .seconds(60)) { steps.count(url.path, .whole) == 1 })
            let whole = CGRect(x: 0, y: 0, width: 1600, height: 1200)
            let middle = slot.imageView.place.middle
            var moves = 0
            var lastMove = ContinuousClock.now
            // Moved again before the view rests (`ViewerImageView.settleDelay`); whether the whole is on the screen is
            // looked at only where the view didn't rest between two moves (a busy Mac may hold one back that long).
            func move() async throws {
                let rested = ContinuousClock.now - lastMove >= .seconds(ViewerImageView.settleDelay)
                if moves > 0, !rested { #expect(slot.imageView.detailRect != whole) }
                moves += 1
                let nudge = moves.isMultiple(of: 2) ? 0.001 : -0.001
                slot.imageView.move(middle: CGPoint(x: middle.x + nudge, y: middle.y))
                lastMove = .now
                try await Task.sleep(for: .seconds(ViewerImageView.settleDelay / 4))
            }
            try await move()
            gate.open()
            let until = ContinuousClock.now + .seconds(60)
            while !isWhole(slot, 1600, 1200), ContinuousClock.now < until { try await move() }
            #expect(isWhole(slot, 1600, 1200))
            for _ in 0..<8 { try await move() }
            // At rest: drawn.
            #expect(await waitUntil { slot.imageView.detailRect == whole })
        }

        // A file renamed with its whole shown keeps it, drawn, and nothing is made again.
        @Test func aRenamedFileKeepsItsWholeShown() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let url = try dng(folder, "a.dng")
            let (pictures, window, steps, loader) = viewer(rules: PictureWholeRules())
            defer { withExtendedLifetime(window) {} }
            let slot = try await show(url, in: pictures)
            try await zoomedIn(slot)
            #expect(
                await waitUntil(timeout: .seconds(60)) { slot.imageView.detailRect != nil && isWhole(slot, 1600, 1200) }
            )
            let renamed = folder.url.appending(path: "b.dng")
            try FileManager.default.moveItem(at: url, to: renamed)
            slot.moved(to: renamed.path)
            try await Task.sleep(for: .seconds(ViewerImageView.settleDelay * 3))
            #expect(await waitUntil { loader.workCount == 0 })
            #expect(slot.path == renamed.path && isWhole(slot, 1600, 1200))
            #expect(slot.imageView.detailRect == CGRect(x: 0, y: 0, width: 1600, height: 1200))
            #expect(steps.count(renamed.path) == 0 && slot.wholesAsked == 1)
        }

        // A file changed on disk with its whole shown: read again, it is made whole again as it is now.
        @Test func aFileChangedOnDiskIsMadeWholeAgain() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let url = try dng(folder, "a.dng")
            let (pictures, window, steps, _) = viewer(rules: PictureWholeRules())
            defer { withExtendedLifetime(window) {} }
            let slot = try await show(url, in: pictures)
            try await zoomedIn(slot)
            #expect(await waitUntil(timeout: .seconds(60)) { isWhole(slot, 1600, 1200) })
            try TestPictures.writeDNG(
                width: 1600, height: 1200, raw: .blue, embedded: .red, embeddedWidth: 160, to: url)
            slot.readAgain()
            #expect(
                await waitUntil(timeout: .seconds(60)) {
                    isWhole(slot, 1600, 1200)
                        && slot.imageView.detailRect == CGRect(x: 0, y: 0, width: 1600, height: 1200)
                        && isBlue(slot.imageView.detailImage)
                })
            #expect(slot.wholesAsked == 2)
            #expect(steps.count(url.path, .whole) + steps.count(url.path, .render) >= 3)
        }

        // The picture shown alone, hidden behind several shown, lets go of its whole, as nothing shows it; shown alone again,
        // zoomed in, it is made whole again.
        @Test func severalLetGoOfTheHiddenPicturesWhole() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let (a, b) = (try dng(folder, "a.dng"), try dng(folder, "b.dng"))
            let (pictures, window, _, loader) = viewer(rules: PictureWholeRules())
            defer { withExtendedLifetime(window) {} }
            let slot = try await show(a, in: pictures)
            try await zoomedIn(slot)
            #expect(await waitUntil(timeout: .seconds(60)) { isWhole(slot, 1600, 1200) })
            pictures.showSeveral(pictureEntries([a.path, b.path]), lead: a.path, more: 0)
            pictures.stage.layoutSubtreeIfNeeded()
            #expect(slot.partDrawn == nil && slot.imageView.detailRect == nil)
            #expect(await waitUntil { loader.partsShown < 1600 * 1200 * 4 && loader.partsHeld == 0 })
            pictures.endSeveral()
            pictures.stage.layoutSubtreeIfNeeded()
            try await zoomedIn(slot)
            #expect(await waitUntil(timeout: .seconds(60)) { isWhole(slot, 1600, 1200) })
        }

        // Two viewers on one file, one showing several (its picture shown alone hidden behind, on the same file), the other
        // zoomed in: the whole is made once and shown in the second; the first, taking none, never takes it away (it
        // once did, and the file was made whole again and again).
        @Test func aViewerShowingSeveralLeavesTheOtherViewersWhole() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let (x, y) = (folder.url.appending(path: "x.jpg"), folder.url.appending(path: "y.jpg"))
            for url in [x, y] { try TestPictures.writeJPEG(width: 1600, height: 1200, color: .green, to: url) }
            let (first, window, steps, loader) = viewer(rules: PictureWholeRules())
            defer { withExtendedLifetime(window) {} }
            let (second, secondWindow) = viewer(on: loader)
            defer { withExtendedLifetime(secondWindow) {} }
            _ = try await show(x, in: first)
            first.showSeveral(pictureEntries([x.path, y.path]), lead: x.path, more: 0)
            first.stage.layoutSubtreeIfNeeded()
            let severalSlot = try #require(first.severalSlots.first)
            #expect(
                await waitUntil(timeout: .seconds(60)) {
                    severalSlot.drawn != nil && severalSlot.drawn?.image === severalSlot.versions.rendered?.image
                })
            let two = try await show(x, in: second)
            try await zoomedIn(two)
            #expect(await waitUntil(timeout: .seconds(60)) { isWhole(two, 1600, 1200) })
            try await Task.sleep(for: .milliseconds(500))
            #expect(await waitUntil { loader.workCount == 0 })
            #expect(steps.count(x.path, .whole) == 1 && isWhole(two, 1600, 1200))
            // Neither picture of the first viewer holds a whole.
            #expect(first.main.partDrawn == nil && severalSlot.partDrawn == nil)
        }

        // Several shown left for another picture (a click in the filmstrip): the picture shown before them asks for no
        // whole on its way out.
        @Test func leavingSeveralForAnotherPictureAsksNoWholeOfTheOne() async throws {
            let folder = try TemporaryDirectory()
            defer { folder.remove() }
            let (a, b) = (try dng(folder, "a.dng"), try dng(folder, "b.dng"))
            let (pictures, window, steps, loader) = viewer(rules: PictureWholeRules())
            defer { withExtendedLifetime(window) {} }
            let slot = try await show(a, in: pictures)
            try await zoomedIn(slot)
            #expect(await waitUntil(timeout: .seconds(60)) { isWhole(slot, 1600, 1200) })
            let made = steps.count(a.path, .whole) + steps.count(a.path, .render)
            pictures.showSeveral(pictureEntries([a.path, b.path]), lead: a.path, more: 0)
            pictures.stage.layoutSubtreeIfNeeded()
            pictures.endSeveral()
            pictures.show(b.path, modified: nil, fit: .none, scale: slot.imageView.scale)
            try await Task.sleep(for: .milliseconds(500))
            #expect(await waitUntil(timeout: .seconds(60)) { loader.workCount == 0 })
            #expect(steps.count(a.path, .whole) + steps.count(a.path, .render) == made)
        }

        private func isBlue(_ image: CGImage?) -> Bool {
            guard let color = image.flatMap(TestPictures.middleColor) else { return false }
            return color.blue > color.red && color.blue > color.green
        }

        private func isGreen(_ image: CGImage?) -> Bool {
            guard let color = image.flatMap(TestPictures.middleColor) else { return false }
            return color.green > color.red && color.green > color.blue
        }
    }
}
