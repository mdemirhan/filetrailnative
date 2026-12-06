// The wholes the viewer's loader makes and keeps: only for a file a slot shows, apart from the pictures made at the
// screen's size, outside the budget while on screen, handed once to the slot that shows the file, and never asked for
// again in a loop when refused
import AppKit
import CoreImage
import FTFoundation
import FTTestSupport
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import FTAppKit

/// Holds back work off the main thread until opened, once for each opening.
private final class Gate: @unchecked Sendable {
    private let semaphore = DispatchSemaphore(value: 0)

    func wait() { semaphore.wait() }
    func open() { semaphore.signal() }
}

/// The steps begun, by file, and whether each was asked for a whole; told from off the main thread.
private final class Steps: @unchecked Sendable {
    private let lock = NSLock()
    private var begun: [(path: String, step: PictureLoader.Step, whole: Bool)] = []
    private var mostRaws = 0
    private var raws = 0

    func begin(_ job: PictureJob, raw: Bool) {
        lock.withLock {
            begun.append((job.path, job.step, job.whole != nil))
            if raw {
                raws += 1
                mostRaws = max(mostRaws, raws)
            }
        }
    }

    func end(raw: Bool) { lock.withLock { if raw { raws -= 1 } } }

    /// By the path's bytes: two spellings of one name are two files.
    func count(_ path: String, _ step: PictureLoader.Step) -> Int {
        lock.withLock { begun.filter { $0.path.utf8.elementsEqual(path.utf8) && $0.step == step }.count }
    }

    func count(_ step: PictureLoader.Step) -> Int { lock.withLock { begun.filter { $0.step == step }.count } }

    func asked(_ path: String, _ step: PictureLoader.Step) -> Bool {
        lock.withLock { begun.contains { $0.path.utf8.elementsEqual(path.utf8) && $0.step == step && $0.whole } }
    }

    var mostRawsAtOnce: Int { lock.withLock { mostRaws } }
}

@MainActor
@Suite struct PictureWholeLoaderTests {
    private static let screen = CGSize(width: 100, height: 75)
    private static let gigabyte: UInt64 = 1 << 30

    /// What a slot asks for: the picture at the screen's size, and its whole as said.
    private func wants(whole: Bool = false, now: Bool = false) -> PictureWants {
        PictureWants(embedded: false, rendered: true, room: Self.screen, hdr: false, whole: whole, wholeNow: now)
    }

    /// Work of the size given (a picture `side` by `side * 3 / 4`), made at once: its header, its picture at the
    /// screen's size, and its whole where one is asked and allowed; RAWs where the path says.
    private func work(
        side: Int, steps: Steps, failsWhole: Bool = false, wholes gate: Gate? = nil, renders: Gate? = nil,
        screen: Int = 100
    ) throws -> PictureLoader.Work {
        return { job in
            // Each picture a picture of its own, as each rendering makes, so the loader counts each and tells the
            // versions of a file apart.
            guard let large = TestPictures.image(width: side, height: side * 3 / 4, color: .green),
                let small = TestPictures.image(width: screen, height: screen * 3 / 4, color: .red)
            else {
                return PictureMade(job.kept, refused: true)
            }
            let raw = job.path.hasSuffix(".dng")
            let rendersRaw = job.step == .render || (job.step == .whole && raw)
            steps.begin(job, raw: rendersRaw)
            defer { steps.end(raw: rendersRaw) }
            var made = job.kept
            let header = PictureHeader(pixelSize: CGSize(width: side, height: side * 3 / 4), isRaw: raw)
            switch job.step {
            case .first:
                made.header = header
                made.headerTried = true
                made.longestSide = PictureLoader.longestSide(header, room: job.wants.room)
                if !raw {
                    made.rendered = DecodedPicture(image: small, isHDR: false)
                    made.renderTried = true
                }
                return PictureMade(made)
            case .render:
                renders?.wait()
                made.rendered = DecodedPicture(image: small, isHDR: false)
                made.renderTried = true
                guard let ask = job.whole else { return PictureMade(made) }
                return Self.whole(ask, made: made, header: header, large: large, fails: failsWhole)
            case .whole:
                gate?.wait()
                guard let ask = job.whole else { return PictureMade(made) }
                return Self.whole(ask, made: made, header: header, large: large, fails: failsWhole)
            }
        }
    }

    /// A part a slot keeps, of `bytes`, with a picture of its own; the whole `whole` is, where given.
    private func held(_ bytes: Int, _ path: String, shown: Bool = true, whole: WholePicture? = nil) throws -> HeldPart {
        let image = try whole?.picture.image ?? #require(TestPictures.image(width: 1, height: 1, color: .red))
        return HeldPart(image: image, bytes: bytes, path: path, shown: shown, whole: whole)
    }

    private nonisolated static func whole(
        _ ask: WholeAsk, made: PictureVersions, header: PictureHeader, large: CGImage, fails: Bool
    ) -> PictureMade {
        guard ask.allows(header, hdr: false, longestSide: made.longestSide), !fails,
            let screen = made.rendered?.image
        else { return PictureMade(made, refused: true) }
        return PictureMade(
            made, whole: WholePicture(picture: DecodedPicture(image: large, isHDR: false), screen: screen))
    }

    private func bytes(side: Int) -> Int { side * (side * 3 / 4) * 4 }

    /// A slot showing `path`: the loader makes a whole only for a file a slot listens to.
    @discardableResult
    private func show(_ path: String, on loader: PictureLoader, _ wants: PictureWants) -> Int? {
        loader.load(path, wants: wants, ahead: false) { _ in }
    }

    // Asked for now, the whole of a file made at the screen's size already is made by a step of its own, kept apart
    // from its pictures, outside the budget while its file is shown, and handed once to the slot that shows it.
    @Test func aWholeIsKeptApartAndHandedOnce() async throws {
        let steps = Steps()
        let loader = PictureLoader(
            memoryLimit: 64 << 20, pressure: MemoryPressure(), work: try work(side: 800, steps: steps))
        let token = show("/a.jpg", on: loader, wants())
        #expect(await waitUntil { loader.versions(of: "/a.jpg")?.rendered != nil && loader.workCount == 0 })
        #expect(loader.keptWhole(of: "/a.jpg") == nil && steps.count("/a.jpg", .whole) == 0)
        let pictures = try #require(loader.versions(of: "/a.jpg")).bytes

        loader.load("/a.jpg", wants: wants(whole: true, now: true), ahead: false)
        #expect(await waitUntil { loader.keptWhole(of: "/a.jpg") != nil })
        let whole = try #require(loader.keptWhole(of: "/a.jpg"))
        #expect(whole.picture.image.width == 800)
        #expect(loader.partsShown == bytes(side: 800) && loader.partsHeld == 0 && loader.memoryUsed == pictures)

        let screen = try #require(loader.versions(of: "/a.jpg")?.rendered?.image)
        // Only for the picture it was made with.
        let other = try #require(TestPictures.image(width: 100, height: 75, color: .blue))
        #expect(loader.takeWhole(of: "/a.jpg", screen: other) == nil)
        #expect(loader.takeWhole(of: "/a.jpg", screen: screen)?.picture.image === whole.picture.image)
        #expect(loader.takeWhole(of: "/a.jpg", screen: screen) == nil)
        #expect(loader.partsShown == 0 && loader.partsHeld == 0)
        // Kept by the slot it was handed to, it isn't made again, however often it is asked for; let go, it is.
        let slot = ObjectIdentifier(loader)
        loader.holdParts([try held(whole.bytes, "/a.jpg", whole: whole)], for: slot)
        for _ in 0..<3 { loader.load("/a.jpg", wants: wants(whole: true, now: true), ahead: false) }
        #expect(loader.workCount == 0 && steps.count("/a.jpg", .whole) == 1)
        // Another slot showing the file shares it, counted once.
        let otherSlot = ObjectIdentifier(steps)
        let shared = try #require(loader.takeWhole(of: "/a.jpg", screen: screen))
        #expect(shared.picture.image === whole.picture.image)
        loader.holdParts([try held(whole.bytes, "/a.jpg", whole: shared)], for: otherSlot)
        // On screen in both: counted once, and outside the budget.
        #expect(loader.partsShown == whole.bytes && loader.partsHeld == 0)
        loader.forgetSlot(otherSlot)
        loader.holdParts([], for: slot)
        loader.load("/a.jpg", wants: wants(whole: true, now: true), ahead: false)
        #expect(await waitUntil { loader.keptWhole(of: "/a.jpg") != nil })
        #expect(steps.count("/a.jpg", .whole) == 2)
        loader.stopListening("/a.jpg", token)
    }

    // With a RAW rendered anyway, a whole asked for goes in the same rendering: one step, not two.
    @Test func aRawsWholeIsMadeWithItsRendering() async throws {
        let steps = Steps()
        let loader = PictureLoader(
            memoryLimit: 64 << 20, pressure: MemoryPressure(), work: try work(side: 800, steps: steps))
        show("/a.dng", on: loader, wants(whole: true))
        #expect(await waitUntil { loader.keptWhole(of: "/a.dng") != nil && loader.workCount == 0 })
        #expect(steps.count("/a.dng", .render) == 1 && steps.asked("/a.dng", .render))
        #expect(steps.count("/a.dng", .whole) == 0)
        // A RAW's first step (its header and embedded JPEG) is never asked for one.
        #expect(!steps.asked("/a.dng", .first))
    }

    // Asked for only with the picture made anyway (not now), a whole isn't made by a step of its own.
    @Test func aWholeNotAskedForNowWaitsForAPictureMadeAnyway() async throws {
        let steps = Steps()
        let loader = PictureLoader(
            memoryLimit: 64 << 20, pressure: MemoryPressure(), work: try work(side: 800, steps: steps))
        show("/a.jpg", on: loader, wants(whole: true))
        #expect(await waitUntil { loader.versions(of: "/a.jpg")?.rendered != nil && loader.workCount == 0 })
        try await Task.sleep(for: .milliseconds(100))
        #expect(steps.count("/a.jpg", .whole) == 0 && loader.keptWhole(of: "/a.jpg") == nil)
    }

    // A whole of a file no slot shows (read ahead, or behind) isn't made, and one made is let go when its slot no longer
    // shows the file and hadn't taken it.
    @Test func aWholeOfAFileNoSlotShowsIsNotMadeOrKept() async throws {
        let steps = Steps()
        let loader = PictureLoader(
            memoryLimit: 64 << 20, pressure: MemoryPressure(), work: try work(side: 800, steps: steps))
        loader.load("/a.jpg", wants: wants(whole: true, now: true), ahead: true)
        #expect(await waitUntil { loader.versions(of: "/a.jpg")?.rendered != nil && loader.workCount == 0 })
        try await Task.sleep(for: .milliseconds(100))
        #expect(steps.count("/a.jpg", .whole) == 0)

        let token = show("/a.jpg", on: loader, wants(whole: true, now: true))
        #expect(await waitUntil { loader.keptWhole(of: "/a.jpg") != nil })
        loader.stopListening("/a.jpg", token)
        #expect(loader.keptWhole(of: "/a.jpg") == nil && loader.partsHeld == 0 && loader.partsShown == 0)
    }

    // What is on screen takes nothing from the budget, a whole kept for the file shown with it: neither pushes out the
    // pictures made ahead. The part of the file left uses what those leave free, and gives way to them.
    @Test func whatIsOnScreenIsOutsideTheBudgetAndThePartBehindGivesWay() async throws {
        let steps = Steps()
        let picture = bytes(side: 800)
        // Pictures at the screen's size of 800 by 600, wholes of 1,600 by 1,200: the budget holds four pictures.
        let loader = PictureLoader(
            memoryLimit: picture * 4, pressure: MemoryPressure(),
            work: try work(side: 1600, steps: steps, screen: 800))
        let viewer = ObjectIdentifier(steps)
        let slot = ObjectIdentifier(loader)
        var released = 0
        let shownPart = try held(10 * picture, "/shown.jpg")
        loader.onPartBehindWanted(by: slot) {
            released += 1
            loader.holdParts([shownPart], for: slot)
        }
        loader.holdParts([shownPart, try held(picture, "/left.jpg", shown: false)], for: slot)
        #expect(loader.partsShown == 10 * picture && loader.partsHeld == picture)
        // The files read ahead: three fit beside the part behind.
        let ahead = ["/a.jpg", "/b.jpg", "/c.jpg", "/d.jpg"]
        loader.keep(only: ahead, for: viewer)
        for path in ahead.prefix(3) { loader.load(path, wants: wants(), ahead: true) }
        #expect(await waitUntil { loader.workCount == 0 && loader.memoryUsed == 3 * picture })
        #expect(released == 0 && loader.partsHeld == picture)
        // A whole for a file shown in another slot (four pictures' worth) is on screen too: nothing gives way to it.
        let token = show("/a.jpg", on: loader, wants(whole: true, now: true))
        #expect(await waitUntil { loader.keptWhole(of: "/a.jpg") != nil })
        #expect(released == 0 && loader.partsShown == 14 * picture && loader.partsHeld == picture)
        #expect(loader.memoryUsed == 3 * picture)
        // The fourth file read ahead: the part behind gives way to it.
        loader.load("/d.jpg", wants: wants(), ahead: true)
        #expect(await waitUntil { loader.workCount == 0 && loader.memoryUsed == 4 * picture })
        #expect(released == 1 && loader.partsHeld == 0)
        loader.stopListening("/a.jpg", token)
        loader.forgetSlot(slot)
        #expect(loader.partsShown == 0)
    }

    // A whole that can't be made (a picture no larger than the screen's, one whose making fails) is refused for good:
    // asked for again and again, it begins no step, and nothing loops.
    @Test func aWholeThatCantBeMadeIsNotAskedForAgain() async throws {
        let steps = Steps()
        let loader = PictureLoader(
            memoryLimit: 64 << 20, pressure: MemoryPressure(),
            work: try work(side: 800, steps: steps, failsWhole: true))
        show("/a.jpg", on: loader, wants(whole: true, now: true))
        for _ in 0..<2 { loader.load("/a.jpg", wants: wants(whole: true, now: true), ahead: false) }
        #expect(await waitUntil { loader.workCount == 0 && steps.count("/a.jpg", .whole) == 1 })
        try await Task.sleep(for: .milliseconds(200))
        for _ in 0..<3 { loader.load("/a.jpg", wants: wants(whole: true, now: true), ahead: false) }
        #expect(loader.workCount == 0 && steps.count("/a.jpg", .whole) == 1)
        #expect(
            loader.wholeRefused(of: "/a.jpg", adjustments: .none)
                && !loader.wholeComing(of: "/a.jpg", adjustments: .none))
        // Changed on disk: asked again.
        loader.forget("/a.jpg")
        #expect(!loader.wholeRefused(of: "/a.jpg", adjustments: .none))

        // No larger than the picture made at the screen's size: no step at all.
        let small = Steps()
        let same = PictureLoader(
            memoryLimit: 64 << 20, pressure: MemoryPressure(), work: try work(side: 100, steps: small))
        show("/s.jpg", on: same, wants(whole: true, now: true))
        #expect(await waitUntil { same.versions(of: "/s.jpg")?.rendered != nil && same.workCount == 0 })
        #expect(small.count("/s.jpg", .whole) == 0 && same.wholeRefused(of: "/s.jpg", adjustments: .none))
    }

    // A RAW's whole made by a step of its own takes the one turn RAWs are rendered in: held back, no other whole and
    // no rendering begins beside it.
    @Test func rawWholesAreRenderedOneAtATime() async throws {
        let steps = Steps()
        let gate = Gate()
        let loader = PictureLoader(
            memoryLimit: 256 << 20, pressure: MemoryPressure(), work: try work(side: 800, steps: steps, wholes: gate))
        loader.use(.more)
        let paths = (0..<3).map { "/\($0).dng" }
        // Rendered at the screen's size first, so each whole is a step of its own.
        for path in paths { loader.load(path, wants: wants(), ahead: true) }
        #expect(
            await waitUntil { loader.workCount == 0 && paths.allSatisfy { loader.versions(of: $0)?.rendered != nil } })
        // Each shown by a slot of its own (several shown together, or viewers side by side), and another file read ahead.
        for path in paths { show(path, on: loader, wants(whole: true, now: true)) }
        loader.load("/3.dng", wants: wants(), ahead: true)
        for made in 1...paths.count {
            #expect(await waitUntil { steps.count(.whole) == made })
            try await Task.sleep(for: .milliseconds(100))
            // Held back: the one turn is its.
            #expect(steps.count(.whole) == made && steps.count("/3.dng", .render) == 0)
            gate.open()
        }
        #expect(await waitUntil { loader.workCount == 0 && paths.allSatisfy { loader.keptWhole(of: $0) != nil } })
        #expect(steps.count("/3.dng", .render) == 1 && steps.mostRawsAtOnce == 1)
    }

    // A long session fills the pictures kept with files stepped past long ago: those give way first, the part of the
    // file left staying, to the pictures of the files wanted now.
    @Test func picturesOfFilesNoLongerWantedGiveWayBeforeThePartBehind() async throws {
        let steps = Steps()
        let picture = bytes(side: 800)
        let loader = PictureLoader(
            memoryLimit: picture * 4, pressure: MemoryPressure(),
            work: try work(side: 1600, steps: steps, screen: 800))
        let viewer = ObjectIdentifier(steps)
        let slot = ObjectIdentifier(loader)
        var released = 0
        loader.onPartBehindWanted(by: slot) { released += 1 }
        let old = (0..<4).map { "/old\($0).jpg" }
        loader.keep(only: old, for: viewer)
        for path in old { loader.load(path, wants: wants(), ahead: true) }
        #expect(await waitUntil { loader.workCount == 0 && loader.memoryUsed == 4 * picture })
        // Stepped on: the old files are wanted no more, the file left keeps its part, the next one is read ahead.
        loader.keep(only: ["/next.jpg"], for: viewer)
        loader.holdParts([try held(picture, "/left.jpg", shown: false)], for: slot)
        loader.load("/next.jpg", wants: wants(), ahead: true)
        #expect(await waitUntil { loader.workCount == 0 && loader.versions(of: "/next.jpg")?.rendered != nil })
        #expect(released == 0 && loader.partsHeld == picture)
        #expect(loader.memoryUsed + loader.partsHeld <= picture * 4)
        #expect(old.filter { loader.versions(of: $0) != nil }.count == 2)
    }

    // A whole asked for the file shown and stepped away from before its step began isn't made: its slot no longer
    // listens and no viewer keeps it, so it would be thrown away.
    @Test func aWholeOfAFileSteppedAwayFromIsNotMade() async throws {
        let steps = Steps()
        let gate = Gate()
        let loader = PictureLoader(
            memoryLimit: 256 << 20, pressure: MemoryPressure(), work: try work(side: 800, steps: steps, wholes: gate))
        for path in ["/a.dng", "/b.dng"] { loader.load(path, wants: wants(), ahead: true) }
        #expect(await waitUntil { loader.workCount == 0 && loader.versions(of: "/b.dng")?.rendered != nil })
        let a = loader.load("/a.dng", wants: wants(whole: true, now: true), ahead: false) { _ in }
        #expect(await waitUntil { steps.count("/a.dng", .whole) == 1 })
        // While a's whole is held back, b's is asked for, and then b is stepped away from.
        let b = loader.load("/b.dng", wants: wants(whole: true, now: true), ahead: false) { _ in }
        loader.stopListening("/b.dng", b)
        gate.open()
        #expect(await waitUntil { loader.workCount == 0 })
        #expect(steps.count("/b.dng", .whole) == 0 && loader.keptWhole(of: "/b.dng") == nil)
        loader.stopListening("/a.dng", a)
    }

    // A whole waiting while the pictures kept let go of its file (pushed out by the files read ahead) is made once the
    // file is read again, not refused for good.
    @Test func aWholeWhoseFileWasLetGoWhileItWaitedIsStillMade() async throws {
        let steps = Steps()
        let gate = Gate()
        // Room for two pictures at the screen's size (100 by 75, rows as the system pads them), so two more files read
        // push the first ones out.
        let picture = try #require(TestPictures.image(width: 100, height: 75, color: .red))
        let loader = PictureLoader(
            memoryLimit: 2 * DecodedPicture(image: picture, isHDR: false).bytes, pressure: MemoryPressure(),
            work: try work(side: 800, steps: steps, wholes: gate))
        for path in ["/a.dng", "/b.dng"] { loader.load(path, wants: wants(), ahead: true) }
        #expect(await waitUntil { loader.workCount == 0 && loader.versions(of: "/b.dng")?.rendered != nil })
        let a = loader.load("/a.dng", wants: wants(whole: true, now: true), ahead: false) { _ in }
        #expect(await waitUntil { steps.count("/a.dng", .whole) == 1 })
        let b = loader.load("/b.dng", wants: wants(whole: true, now: true), ahead: false) { _ in }
        // b's whole waits for a's turn; two files read ahead meanwhile push b's pictures out.
        for path in ["/c.jpg", "/d.jpg"] { loader.load(path, wants: wants(), ahead: true) }
        // Its picture at the screen's size is let go (its file read again from the start, its rendering waiting).
        #expect(await waitUntil { loader.versions(of: "/b.dng")?.rendered == nil })
        gate.open()
        gate.open()
        #expect(await waitUntil { loader.keptWhole(of: "/b.dng") != nil })
        #expect(!loader.wholeRefused(of: "/b.dng", adjustments: .none))
        loader.stopListening("/a.dng", a)
        loader.stopListening("/b.dng", b)
    }

    // A whole asked for while the file's picture at the screen's size is being made: what is asked is kept for when
    // that ends, and its whole is made then (it was once lost, the step running with what it began with).
    @Test func aWholeAskedWhileItsFilesRenderingRunsIsMadeAfter() async throws {
        let steps = Steps()
        let renders = Gate()
        let loader = PictureLoader(
            memoryLimit: 256 << 20, pressure: MemoryPressure(),
            work: try work(side: 800, steps: steps, renders: renders))
        let a = show("/a.dng", on: loader, wants())
        #expect(await waitUntil { steps.count("/a.dng", .render) == 1 })
        loader.load("/a.dng", wants: wants(whole: true, now: true), ahead: false)
        renders.open()
        #expect(await waitUntil { loader.keptWhole(of: "/a.dng") != nil && loader.workCount == 0 })
        #expect(steps.count("/a.dng", .whole) == 1)
        // Its slot gone by the time it ends: nothing more is made.
        let b = show("/b.dng", on: loader, wants())
        #expect(await waitUntil { steps.count("/b.dng", .render) == 1 })
        loader.load("/b.dng", wants: wants(whole: true, now: true), ahead: false)
        loader.stopListening("/b.dng", b)
        renders.open()
        #expect(await waitUntil { loader.workCount == 0 })
        try await Task.sleep(for: .milliseconds(100))
        #expect(steps.count("/b.dng", .whole) == 0 && loader.keptWhole(of: "/b.dng") == nil)
        loader.stopListening("/a.dng", a)
    }

    // A file changed on disk while its whole was made: the whole of the file as it was is never kept; the file, still
    // shown, is read again and made whole as it is now.
    @Test func aWholeOfAFileChangedWhileItWasMadeIsNotKept() async throws {
        let steps = Steps()
        let gate = Gate()
        let loader = PictureLoader(
            memoryLimit: 256 << 20, pressure: MemoryPressure(), work: try work(side: 800, steps: steps, wholes: gate))
        show("/a.jpg", on: loader, wants())
        #expect(await waitUntil { loader.workCount == 0 && loader.versions(of: "/a.jpg")?.rendered != nil })
        let before = try #require(loader.versions(of: "/a.jpg")?.rendered?.image)
        loader.load("/a.jpg", wants: wants(whole: true, now: true), ahead: false)
        #expect(await waitUntil { steps.count("/a.jpg", .whole) == 1 })
        loader.forget("/a.jpg")
        gate.open()
        #expect(await waitUntil { steps.count("/a.jpg", .whole) == 2 })
        #expect(loader.keptWhole(of: "/a.jpg") == nil)
        gate.open()
        #expect(await waitUntil { loader.workCount == 0 && loader.keptWhole(of: "/a.jpg") != nil })
        let now = try #require(loader.versions(of: "/a.jpg")?.rendered?.image)
        #expect(now !== before && loader.keptWhole(of: "/a.jpg")?.screen === now)
    }

    // A file changed on disk while its whole was made, its slot asking for none any more (zoomed out): the file is read
    // again, and no whole is made of it, as the step begun before was asked for one.
    @Test func aFileChangedWhileItsWholeWasMadeIsNotMadeWholeUnasked() async throws {
        let steps = Steps()
        let gate = Gate()
        let loader = PictureLoader(
            memoryLimit: 256 << 20, pressure: MemoryPressure(), work: try work(side: 800, steps: steps, wholes: gate))
        show("/a.jpg", on: loader, wants())
        #expect(await waitUntil { loader.workCount == 0 && loader.versions(of: "/a.jpg")?.rendered != nil })
        loader.load("/a.jpg", wants: wants(whole: true, now: true), ahead: false)
        #expect(await waitUntil { steps.count("/a.jpg", .whole) == 1 })
        // Zoomed out, then changed on disk.
        loader.load("/a.jpg", wants: wants(), ahead: false)
        loader.forget("/a.jpg")
        gate.open()
        #expect(await waitUntil { loader.workCount == 0 && steps.count("/a.jpg", .first) == 2 })
        try await Task.sleep(for: .milliseconds(100))
        #expect(steps.count("/a.jpg", .whole) == 1 && loader.keptWhole(of: "/a.jpg") == nil)
    }

    // A file renamed with its whole made and not yet taken: the whole goes with it, and nothing is made again. A
    // file moved to where another was refused isn't refused for it.
    @Test func aRenamedFileKeepsItsWhole() async throws {
        let steps = Steps()
        let loader = PictureLoader(
            memoryLimit: 64 << 20, pressure: MemoryPressure(), work: try work(side: 800, steps: steps))
        let token = show("/a.jpg", on: loader, wants(whole: true, now: true))
        #expect(await waitUntil { loader.keptWhole(of: "/a.jpg") != nil && loader.workCount == 0 })
        let whole = try #require(loader.keptWhole(of: "/a.jpg"))
        loader.move("/a.jpg", to: "/b.jpg")
        loader.stopListening("/a.jpg", token)
        #expect(loader.keptWhole(of: "/b.jpg")?.picture.image === whole.picture.image)
        let moved = show("/b.jpg", on: loader, wants(whole: true, now: true))
        #expect(loader.workCount == 0 && steps.count(.whole) == 1)
        loader.stopListening("/b.jpg", moved)

        let small = Steps()
        let refusing = PictureLoader(
            memoryLimit: 64 << 20, pressure: MemoryPressure(), work: try work(side: 100, steps: small))
        show("/r.jpg", on: refusing, wants(whole: true, now: true))
        #expect(await waitUntil { refusing.workCount == 0 && refusing.wholeRefused(of: "/r.jpg", adjustments: .none) })
        // A file the loader knows (read ahead, its whole never asked for) moved over it.
        refusing.load("/n.jpg", wants: wants(), ahead: true)
        #expect(await waitUntil { refusing.versions(of: "/n.jpg")?.rendered != nil && refusing.workCount == 0 })
        refusing.move("/n.jpg", to: "/r.jpg")
        #expect(!refusing.wholeRefused(of: "/r.jpg", adjustments: .none))
    }

    // A whole is made and kept only for a file a slot that takes wholes shows: one listening that takes none (a place of several)
    // neither asks for it nor keeps it; the last that takes them stopping lets go of what is kept and waits.
    @Test func aWholeIsKeptOnlyWhileASlotThatTakesWholesShowsTheFile() async throws {
        let steps = Steps()
        let loader = PictureLoader(
            memoryLimit: 64 << 20, pressure: MemoryPressure(), work: try work(side: 800, steps: steps))
        let together = loader.load("/a.jpg", wants: wants(whole: true, now: true), ahead: false, takesWholes: false) {
            _ in
        }
        #expect(await waitUntil { loader.versions(of: "/a.jpg")?.rendered != nil && loader.workCount == 0 })
        try await Task.sleep(for: .milliseconds(100))
        #expect(steps.count("/a.jpg", .whole) == 0)
        let zoomed = show("/a.jpg", on: loader, wants(whole: true, now: true))
        #expect(await waitUntil { loader.keptWhole(of: "/a.jpg") != nil })
        #expect(loader.partsShown == bytes(side: 800))
        // The one that takes none going changes nothing.
        loader.stopListening("/a.jpg", together)
        #expect(loader.keptWhole(of: "/a.jpg") != nil)
        // The one that takes them taking none any more (several shown in its place): let go.
        loader.takesWholes(false, "/a.jpg", token: zoomed)
        #expect(loader.keptWhole(of: "/a.jpg") == nil && loader.partsShown == 0 && loader.partsHeld == 0)
        loader.load("/a.jpg", wants: wants(whole: true, now: true), ahead: false)
        #expect(loader.workCount == 0 && steps.count("/a.jpg", .whole) == 1)
        // Taking them again: made again.
        loader.takesWholes(true, "/a.jpg", token: zoomed)
        loader.load("/a.jpg", wants: wants(whole: true, now: true), ahead: false)
        #expect(await waitUntil { loader.keptWhole(of: "/a.jpg") != nil })
        #expect(steps.count("/a.jpg", .whole) == 2)
        loader.stopListening("/a.jpg", zoomed)
    }

    // Two slots following one rename: the second, finding nothing by the old name, leaves what the first moved.
    @Test func aSecondSlotFollowingARenameLeavesWhatTheFirstMoved() async throws {
        let steps = Steps()
        let loader = PictureLoader(
            memoryLimit: 64 << 20, pressure: MemoryPressure(), work: try work(side: 800, steps: steps))
        let one = show("/a.jpg", on: loader, wants(whole: true, now: true))
        #expect(await waitUntil { loader.keptWhole(of: "/a.jpg") != nil && loader.workCount == 0 })
        loader.move("/a.jpg", to: "/b.jpg")
        loader.stopListening("/a.jpg", one)
        let moved = show("/b.jpg", on: loader, wants())
        loader.move("/a.jpg", to: "/b.jpg")
        #expect(loader.keptWhole(of: "/b.jpg") != nil && loader.versions(of: "/b.jpg")?.rendered != nil)
        loader.stopListening("/b.jpg", moved)
    }

    // Told that memory is short, the loader lets go of the wholes no slot has taken; one changed on disk is let go; one
    // renamed follows its file.
    @Test func wholesGoWhenMemoryIsShortAndFollowTheirFile() async throws {
        let steps = Steps()
        let pressure = MemoryPressure()
        let loader = PictureLoader(
            memoryLimit: 64 << 20, pressure: pressure, work: try work(side: 800, steps: steps))
        for path in ["/a.jpg", "/b.jpg"] { show(path, on: loader, wants(whole: true, now: true)) }
        #expect(await waitUntil { loader.keptWhole(of: "/a.jpg") != nil && loader.keptWhole(of: "/b.jpg") != nil })
        loader.move("/a.jpg", to: "/c.jpg")
        #expect(loader.keptWhole(of: "/a.jpg") == nil && loader.keptWhole(of: "/c.jpg") != nil)
        loader.forget("/c.jpg")
        #expect(loader.keptWhole(of: "/c.jpg") == nil)
        pressure.tell(.warning)
        #expect(loader.keptWhole(of: "/b.jpg") == nil && loader.partsShown == 0 && loader.partsHeld == 0)
    }

    // Two files whose names differ only in how their accent is stored are two files: each has its own whole, kept,
    // refused and handed over apart, never one taken for the other.
    @Test func twoSpellingsOfOneNameHaveTheirOwnWholes() async throws {
        let steps = Steps()
        let loader = PictureLoader(
            memoryLimit: 64 << 20, pressure: MemoryPressure(), work: try work(side: 800, steps: steps))
        let composed = "/s/\u{E9}t\u{E9}.jpg"
        let decomposed = "/s/e\u{301}te\u{301}.jpg"
        let token = show(composed, on: loader, wants(whole: true, now: true))
        #expect(await waitUntil { loader.keptWhole(of: composed) != nil && loader.workCount == 0 })
        #expect(loader.keptWhole(of: decomposed) == nil && !loader.wholeComing(of: decomposed, adjustments: .none))
        let screen = try #require(loader.versions(of: composed)?.rendered?.image)
        #expect(loader.takeWhole(of: decomposed, screen: screen) == nil)
        let whole = try #require(loader.takeWhole(of: composed, screen: screen))
        loader.holdParts([try held(whole.bytes, composed, whole: whole)], for: ObjectIdentifier(loader))
        // Kept by a slot showing one spelling, it isn't the other's.
        #expect(loader.takeWhole(of: decomposed, screen: screen) == nil)
        show(decomposed, on: loader, wants(whole: true, now: true))
        #expect(await waitUntil { loader.keptWhole(of: decomposed) != nil && loader.workCount == 0 })
        #expect(steps.count(composed, .whole) == 1 && steps.count(decomposed, .whole) == 1)
        loader.stopListening(composed, token)
    }

    // A RAW rendered whole once gives both: its picture at the screen's size, made from the whole, and the whole at
    // its own pixels, of the RAW's own color; one no larger than the screen's size gives the picture alone.
    @Test func aRawRenderedWholeGivesBothPictures() throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let url = folder.url.appending(path: "shot.dng")
        try TestPictures.writeDNG(width: 800, height: 600, raw: .green, embedded: .red, embeddedWidth: 200, to: url)
        let header = try #require(PictureReader.header(url, path: url.path))
        let both = try #require(
            PictureReader.renderedWithWhole(url, header: header, longestSide: 200, hdr: false, develop: .plain))
        let whole = try #require(both.whole)
        #expect(whole.image.width == 800 && whole.image.height == 600)
        #expect(max(both.rendered.image.width, both.rendered.image.height) == 200)
        for picture in [whole, both.rendered] {
            let color = try #require(TestPictures.middleColor(of: picture.image))
            #expect(color.green > color.red && color.green > color.blue, "\(color)")
        }
        let alone = try #require(
            PictureReader.renderedWithWhole(url, header: header, longestSide: 800, hdr: false, develop: .plain))
        #expect(alone.whole == nil && alone.rendered.image.width == 800)
    }

    // A JPEG made whole is read upright, as its orientation turns it, in its own colors.
    @Test func aJPEGMadeWholeIsUpright() throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let url = folder.url.appending(path: "turned.jpg")
        // Stored 300 by 200, red on the left and blue on the right; turned a quarter clockwise to be seen (6), the
        // red comes to the top.
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(
            CGContext(
                data: nil, width: 300, height: 200, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 150, height: 200))
        context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
        context.fill(CGRect(x: 150, y: 0, width: 150, height: 200))
        let stored = try #require(context.makeImage())
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(
            destination, stored,
            [kCGImagePropertyOrientation: 6, kCGImageDestinationLossyCompressionQuality: 0.95] as [CFString: Any]
                as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))

        let header = try #require(PictureReader.header(url, path: url.path))
        #expect(header.pixelSize == CGSize(width: 200, height: 300))
        let whole = try #require(PictureReader.whole(url, header: header, hdr: false, develop: .plain))
        #expect(whole.image.width == 200 && whole.image.height == 300)
        let top = try #require(whole.image.cropping(to: CGRect(x: 0, y: 0, width: 200, height: 100)))
        let foot = try #require(whole.image.cropping(to: CGRect(x: 0, y: 200, width: 200, height: 100)))
        let (red, blue) = (
            try #require(TestPictures.middleColor(of: top)), try #require(TestPictures.middleColor(of: foot))
        )
        #expect(red.red > 0.8 && red.blue < 0.2, "\(red)")
        #expect(blue.blue > 0.8 && blue.red < 0.2, "\(blue)")
    }

    // A CMYK JPEG made whole comes out in its colors, as a print shop's JPEG would show.
    @Test func aCMYKJPEGMadeWholeKeepsItsColors() throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let url = folder.url.appending(path: "cmyk.jpg")
        let space = try #require(CGColorSpace(name: CGColorSpace.genericCMYK))
        let context = try #require(
            CGContext(
                data: nil, width: 400, height: 300, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.none.rawValue))
        // Magenta and yellow full, no cyan: a red.
        context.setFillColor(CGColor(genericCMYKCyan: 0, magenta: 1, yellow: 1, black: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 400, height: 300))
        let stored = try #require(context.makeImage())
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, stored, nil)
        #expect(CGImageDestinationFinalize(destination))
        let header = try #require(PictureReader.header(url, path: url.path))
        let whole = try #require(PictureReader.whole(url, header: header, hdr: false, develop: .plain))
        #expect(whole.image.width == 400 && whole.image.height == 300)
        let color = try #require(TestPictures.middleColor(of: whole.image))
        #expect(color.red > 0.7 && color.green < 0.4 && color.blue < 0.4, "\(color)")
    }
}
