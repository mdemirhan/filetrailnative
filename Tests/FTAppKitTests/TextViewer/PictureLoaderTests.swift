// The viewer's pictures read off the main thread: a RAW's embedded JPEG, then the RAW rendered; the files ahead; the
// work for files left behind taken back; the memory they keep
import AppKit
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

/// Holds back work off the main thread until opened.
private final class Gate: @unchecked Sendable {
    private let semaphore = DispatchSemaphore(value: 0)

    func wait() { semaphore.wait() }
    func open() { semaphore.signal() }
}

/// The paths whose work has begun, told from off the main thread.
private final class Started: @unchecked Sendable {
    private let lock = NSLock()
    private var paths: Set<String> = []

    func add(_ path: String) { lock.withLock { _ = paths.insert(path) } }
    func has(_ path: String) -> Bool { lock.withLock { paths.contains(path) } }
}

/// The renderings begun, in order, and how many ran at once at most.
private final class Order: @unchecked Sendable {
    private let lock = NSLock()
    private var running = 0
    private var most = 0
    private var started: [String] = []

    func begin(_ path: String) {
        lock.withLock {
            running += 1
            most = max(most, running)
            started.append(path)
        }
    }

    func end() { lock.withLock { running -= 1 } }
    var mostAtOnce: Int { lock.withLock { most } }
    var begun: [String] { lock.withLock { started } }
}

/// Work for each path held until the test ends it: what began, in order, what runs now, oldest first, and how many
/// ended, told from off the main thread.
private final class HeldWork: @unchecked Sendable {
    private let lock = NSLock()
    private var gates: [String: DispatchSemaphore] = [:]
    private var started: [String] = []
    private var inWork: [String] = []
    private var most = 0
    private var endedCount = 0

    private func gate(_ path: String) -> DispatchSemaphore {
        lock.withLock {
            if let gate = gates[path] { return gate }
            let gate = DispatchSemaphore(value: 0)
            gates[path] = gate
            return gate
        }
    }

    /// The work for `path`: held until `end(path)`.
    func run(_ path: String) {
        lock.withLock {
            started.append(path)
            inWork.append(path)
            most = max(most, inWork.count)
        }
        gate(path).wait()
        lock.withLock {
            inWork.removeAll { $0 == path }
            endedCount += 1
        }
    }

    /// Lets `path`'s work end, now or as soon as it begins.
    func end(_ path: String) { gate(path).signal() }

    var begun: [String] { lock.withLock { started } }
    var running: [String] { lock.withLock { inWork } }
    var mostAtOnce: Int { lock.withLock { most } }
    var ended: Int { lock.withLock { endedCount } }
}

@MainActor
@Suite struct PictureLoaderTests {
    private static let screen = CGSize(width: 1600, height: 1000)

    private func wants(embedded: Bool = true, rendered: Bool = true) -> PictureWants {
        PictureWants(embedded: embedded, rendered: rendered, room: Self.screen, hdr: false)
    }

    /// Waits until `loader` has made what `done` asks of `path`.
    private func loaded(
        _ loader: PictureLoader, _ path: String, _ done: @escaping (PictureVersions) -> Bool
    ) async -> PictureVersions? {
        let found = await waitUntil(timeout: .seconds(60)) { loader.versions(of: path).map(done) == true }
        if !found {
            // What was made, and what still waits or runs, to tell a stall from work that never began.
            let kept = loader.versions(of: path)
            Issue.record(
                """
                not made: header \(kept?.headerTried == true), embedded \(kept?.embeddedTried == true), rendered \
                \(kept?.renderTried == true); \(loader.workCount) at work, waiting \(loader.waitingPaths.count)
                """)
        }
        return found ? loader.versions(of: path) : nil
    }

    private func color(_ picture: DecodedPicture?) -> TestPictures.Color? {
        picture.flatMap { TestPictures.middleColor(of: $0.image) }
    }

    private func near(_ color: TestPictures.Color?, _ expected: TestPictures.Color, within: Double = 0.2) -> Bool {
        guard let color else { return false }
        return abs(color.red - expected.red) < within && abs(color.green - expected.green) < within
            && abs(color.blue - expected.blue) < within
    }

    // A RAW: its header and its embedded JPEG first, at the screen's size, then the RAW rendered from its data, of
    // the RAW's own color.
    @Test func aRawGivesItsEmbeddedJPEGThenItsRenderedPicture() async throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let url = folder.url.appending(path: "shot.dng")
        try TestPictures.writeDNG(
            width: 600, height: 400, raw: .green, embedded: .red, embeddedWidth: 300, to: url)
        let loader = PictureLoader(pressure: MemoryPressure())
        var heard: [PictureVersions] = []
        loader.load(url.path, wants: wants(), ahead: false) { heard.append($0) }
        let made = try #require(await loaded(loader, url.path) { $0.renderTried })
        let header = try #require(made.header)
        #expect(header.isRaw && header.readsInImageIO)
        #expect(header.pixelSize == CGSize(width: 600, height: 400))
        #expect(made.embedded?.image.width == 300)
        #expect(near(color(made.embedded), .red), "\(String(describing: color(made.embedded)))")
        let rendered = try #require(made.rendered)
        #expect(rendered.image.width == 600)
        #expect(color(rendered).map { $0.green > $0.red && $0.green > $0.blue } == true)
        // The embedded JPEG was heard before the RAW was rendered.
        #expect(heard.first { $0.embedded != nil }?.rendered == nil)
        #expect(loader.memoryUsed == made.bytes)
    }

    // Embedded JPEG Only asks for nothing more; RAW Only reads no embedded JPEG.
    @Test func whatIsMadeIsWhatTheSettingAsksFor() async throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let one = folder.url.appending(path: "one.dng")
        let two = folder.url.appending(path: "two.dng")
        for url in [one, two] {
            try TestPictures.writeDNG(width: 800, height: 600, raw: .green, embedded: .red, embeddedWidth: 400, to: url)
        }
        let loader = PictureLoader(pressure: MemoryPressure())
        loader.load(one.path, wants: wants(rendered: false), ahead: false)
        let embedded = try #require(await loaded(loader, one.path) { $0.embeddedTried })
        try await Task.sleep(for: .milliseconds(300))
        #expect(embedded.embedded != nil && loader.versions(of: one.path)?.renderTried == false)
        loader.load(two.path, wants: wants(embedded: false), ahead: false)
        let raw = try #require(await loaded(loader, two.path) { $0.renderTried })
        #expect(raw.rendered != nil && raw.embedded == nil && !raw.embeddedTried)
    }

    // A picture that isn't a RAW has one picture: Embedded JPEG Only decodes it, shown or far ahead, as the other
    // settings do.
    @Test func aJPEGIsDecodedWhateverTheRawSettingAsks() async throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let shown = folder.url.appending(path: "shown.jpg")
        let ahead = folder.url.appending(path: "ahead.jpg")
        try TestPictures.writeJPEG(width: 600, height: 400, color: .red, to: shown)
        try TestPictures.writeJPEG(width: 600, height: 400, color: .blue, to: ahead)
        let loader = PictureLoader(pressure: MemoryPressure())
        loader.load(shown.path, wants: wants(rendered: false), ahead: false)
        let made = try #require(await loaded(loader, shown.path) { $0.renderTried })
        #expect(near(color(made.rendered), .red) && made.embedded == nil)
        var far = wants(rendered: false)
        far.rendersRaw = false
        loader.load(ahead.path, wants: far, ahead: true)
        let madeAhead = try #require(await loaded(loader, ahead.path) { $0.renderTried })
        #expect(near(color(madeAhead.rendered), .blue))
    }

    // The files ahead wait behind the file shown, and a step takes back the work for those left behind.
    @Test func workForFilesLeftBehindIsTakenBack() async throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        var paths: [String] = []
        for index in 0..<8 {
            let url = folder.url.appending(path: "\(index).jpg")
            try TestPictures.writeJPEG(width: 400, height: 300, color: .blue, to: url)
            paths.append(url.path)
        }
        let loader = PictureLoader(pressure: MemoryPressure())
        for path in paths { loader.load(path, wants: wants(), ahead: true) }
        // Two at a time: the rest wait.
        #expect(loader.waitingPaths.count == paths.count - PictureLoader.concurrentWork)
        loader.load(paths[7], wants: wants(), ahead: false)
        // The file shown goes before those ahead.
        loader.keep(only: [paths[7], paths[6]], for: ObjectIdentifier(loader))
        #expect(Set(loader.waitingPaths).isSubset(of: [paths[7], paths[6]]))
        #expect(await loaded(loader, paths[7]) { $0.renderTried } != nil)
        #expect(await waitUntil { loader.workCount == 0 })
        // What began runs to its end and is kept; what was taken back was never made.
        #expect(loader.versions(of: paths[0])?.rendered != nil)
        #expect(loader.versions(of: paths[3]) == nil)
    }

    // Under its budget, the least recently used go first; told memory is short, half goes, or all when very short.
    @Test func thePicturesKeptStayUnderTheirBudget() async throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let pressure = MemoryPressure()
        // One 400 by 300 picture is 480,000 bytes: the budget holds two.
        let loader = PictureLoader(memoryLimit: 1_000_000, pressure: pressure)
        var paths: [String] = []
        for index in 0..<3 {
            let url = folder.url.appending(path: "\(index).jpg")
            try TestPictures.writeJPEG(width: 400, height: 300, color: .grey, to: url)
            paths.append(url.path)
            loader.load(url.path, wants: wants(), ahead: false)
            #expect(await loaded(loader, url.path) { $0.renderTried } != nil)
        }
        #expect(loader.memoryUsed <= 1_000_000)
        #expect(loader.versions(of: paths[0]) == nil && loader.versions(of: paths[2]) != nil)
        pressure.tell(.critical)
        #expect(loader.memoryUsed == 0)
        // A file changed on disk is read again.
        loader.load(paths[2], wants: wants(), ahead: false)
        #expect(await loaded(loader, paths[2]) { $0.renderTried } != nil)
        loader.forget(paths[2])
        #expect(loader.versions(of: paths[2]) == nil)
    }

    // A camera macOS doesn't know: the JPEG in the file is found by its structure; nothing is rendered.
    @Test func aRawMacOSCantReadShowsTheJPEGInIt() async throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let url = folder.url.appending(path: "new.cr3")
        let preview = try #require(TestPictures.image(width: 640, height: 480, color: .red))
        var data = Data((0..<5000).map { UInt8(truncatingIfNeeded: $0 &* 37) })
        data.append(try #require(TestPictures.jpeg(preview)))
        data.append(Data(repeating: 0x5A, count: 4000))
        try data.write(to: url)
        let loader = PictureLoader(pressure: MemoryPressure())
        loader.load(url.path, wants: wants(), ahead: false)
        let made = try #require(await loaded(loader, url.path) { $0.embeddedTried && $0.renderTried })
        #expect(made.header?.isRaw == true && made.header?.readsInImageIO == false)
        #expect(made.header?.pixelSize == CGSize(width: 640, height: 480))
        #expect(near(color(made.embedded), .red))
        #expect(made.rendered == nil)
    }

    // A part of a picture is made at its own pixels, or at a share of them, of the place asked for; the share is the
    // screen's rounded up to a step of a half of a power of two.
    @Test func aPartIsMadeAtTheShareAskedFor() throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let url = folder.url.appending(path: "p.jpg")
        try TestPictures.writeJPEG(
            width: 1000, height: 600, color: .grey, exif: nil, blackColumns: 500, to: url)
        let header = try #require(PictureReader.header(url, path: url.path))
        // The right half, grey.
        let rect = CGRect(x: 600, y: 100, width: 300, height: 400)
        let full = try #require(PictureReader.part(url, header: header, rect: rect, hdr: false, develop: .plain))
        #expect(full.image.width == 300 && full.image.height == 400)
        #expect(near(color(full), .grey, within: 0.1), "\(String(describing: color(full)))")
        let half = try #require(
            PictureReader.part(url, header: header, rect: rect, hdr: false, resolution: 0.5, develop: .plain))
        #expect(half.image.width == 150 && half.image.height == 200)
        #expect(near(color(half), .grey, within: 0.1), "\(String(describing: color(half)))")
        // The left half, black: the place is the one asked for.
        let left = PictureReader.part(
            url, header: header, rect: CGRect(x: 100, y: 100, width: 200, height: 200), hdr: false, resolution: 0.5,
            develop: .plain)
        #expect(color(left).map { $0.red < 0.1 && $0.green < 0.1 } == true)

        // A RAW's part, rendered at the share asked for.
        let dng = folder.url.appending(path: "shot.dng")
        try TestPictures.writeDNG(
            width: 600, height: 400, raw: .green, embedded: .red, embeddedWidth: 300, to: dng)
        let raw = try #require(PictureReader.header(dng, path: dng.path))
        let square = CGRect(x: 200, y: 100, width: 200, height: 200)
        let rawHalf = try #require(
            PictureReader.part(dng, header: raw, rect: square, hdr: false, resolution: 0.5, develop: .plain))
        #expect(abs(rawHalf.image.width - 100) <= 1 && abs(rawHalf.image.height - 100) <= 1)
        #expect(color(rawHalf).map { $0.green > $0.red && $0.green > $0.blue } == true)
        let rawFull = try #require(PictureReader.part(dng, header: raw, rect: square, hdr: false, develop: .plain))
        #expect(abs(rawFull.image.width - 200) <= 1)

        #expect(PictureSlot.partResolution(shown: 1.5) == 1)
        #expect(PictureSlot.partResolution(shown: 1) == 1)
        #expect(abs(PictureSlot.partResolution(shown: 0.6) - 0.7071) < 0.001)
        #expect(PictureSlot.partResolution(shown: 0.5) == 0.5)
        #expect(abs(PictureSlot.partResolution(shown: 0.3) - 0.3536) < 0.001)
    }

    // What is on screen at its own pixels takes nothing from the pictures kept: a large picture looked at never pushes
    // out the pictures made ahead. A part kept of a file stepped away from is counted, and gives way to them.
    @Test func thePartsOnScreenTakeNothingFromThePicturesKept() async throws {
        let image = try #require(TestPictures.image(width: 100, height: 100, color: .red))
        let work: PictureLoader.Work = { job in
            var made = job.kept
            made.headerTried = true
            made.header = PictureHeader(pixelSize: CGSize(width: 100, height: 100))
            made.rendered = DecodedPicture(image: image, isHDR: false)
            made.renderTried = true
            return PictureMade(made)
        }
        let bytes = DecodedPicture(image: image, isHDR: false).bytes
        let loader = PictureLoader(memoryLimit: bytes * 8, pressure: MemoryPressure(), work: work)
        let paths = (0..<6).map { "/\($0).jpg" }
        // The files read ahead and behind: wanted, so their pictures never give way to parts kept for later.
        loader.keep(only: paths, for: ObjectIdentifier(loader))
        for path in paths { loader.load(path, wants: wants(), ahead: true) }
        #expect(await waitUntil { loader.workCount == 0 })
        #expect(loader.memoryUsed == 6 * bytes)
        let slot = ObjectIdentifier(Started())
        func part(_ bytes: Int, shown: Bool) throws -> HeldPart {
            let picture = try #require(TestPictures.image(width: 1, height: 1, color: .red))
            return HeldPart(image: picture, bytes: bytes, path: "/shown.jpg", shown: shown, whole: nil)
        }
        let onScreen = try part(bytes * 100, shown: true)
        loader.holdParts([onScreen], for: slot)
        #expect(loader.partsShown == bytes * 100 && loader.partsHeld == 0)
        #expect(loader.memoryUsed == 6 * bytes)
        // Kept of a file stepped away from: past what the pictures leave free, it gives way.
        var released = 0
        loader.onPartBehindWanted(by: slot) {
            released += 1
            loader.holdParts([onScreen], for: slot)
        }
        loader.holdParts([onScreen, try part(bytes, shown: false)], for: slot)
        #expect(released == 0 && loader.partsHeld == bytes)
        loader.holdParts([onScreen, try part(bytes * 3, shown: false)], for: slot)
        #expect(released == 1 && loader.partsHeld == 0 && loader.memoryUsed == 6 * bytes)
        loader.forgetSlot(slot)
        #expect(loader.partsShown == 0)
    }

    // Two files whose names differ only in how their accent is stored are two files, each with its own picture: kept,
    // heard of, kept wanted and forgotten apart, never one taken for the other.
    @Test func twoSpellingsOfOneNameHaveTheirOwnPictures() async throws {
        let red = try #require(TestPictures.image(width: 10, height: 10, color: .red))
        let blue = try #require(TestPictures.image(width: 10, height: 10, color: .blue))
        let composed = "/s/\u{E9}t\u{E9}.jpg"
        let decomposed = "/s/e\u{301}te\u{301}.jpg"
        let work: PictureLoader.Work = { job in
            var made = job.kept
            made.headerTried = true
            made.header = PictureHeader(pixelSize: CGSize(width: 10, height: 10))
            let image = job.path.unicodeScalars.contains("\u{301}") ? blue : red
            made.rendered = DecodedPicture(image: image, isHDR: false)
            made.renderTried = true
            return PictureMade(made)
        }
        let loader = PictureLoader(memoryLimit: 10_000_000, pressure: MemoryPressure(), work: work)
        var heard: [String: CGImage] = [:]
        loader.load(composed, wants: wants(), ahead: false) { heard["composed"] = $0.rendered?.image }
        loader.load(decomposed, wants: wants(), ahead: false) { heard["decomposed"] = $0.rendered?.image }
        #expect(await waitUntil { loader.workCount == 0 && heard.count == 2 })
        #expect(heard["composed"] === red && heard["decomposed"] === blue)
        #expect(loader.versions(of: composed)?.rendered?.image === red)
        #expect(loader.versions(of: decomposed)?.rendered?.image === blue)
        loader.forget(decomposed)
        #expect(loader.versions(of: decomposed) == nil && loader.versions(of: composed) != nil)
        #expect(loader.listenerCount(of: composed) == 1 && loader.listenerCount(of: decomposed) == 1)
    }

    // A RAW ImageIO refuses is scanned for its JPEG once: the JPEG found for its header is the one shown, without
    // reading the file again (gone here before it is shown).
    @Test func aRawMacOSCantReadIsScannedOnce() throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let url = folder.url.appending(path: "new.cr3")
        let preview = try #require(TestPictures.image(width: 640, height: 480, color: .red))
        var data = Data((0..<5000).map { UInt8(truncatingIfNeeded: $0 &* 37) })
        data.append(try #require(TestPictures.jpeg(preview)))
        data.append(Data(repeating: 0x5A, count: 4000))
        try data.write(to: url)
        #expect(PictureReader.header(url, path: url.path) == nil)
        let raw = try #require(PictureReader.unsupportedRaw(url, path: url.path))
        #expect(raw.header.pixelSize == CGSize(width: 640, height: 480) && !raw.header.readsInImageIO)
        try FileManager.default.removeItem(at: url)
        let shown = PictureReader.embedded(url, header: raw.header, longestSide: 320, found: raw.jpeg)
        #expect(shown?.image.width == 320)
        #expect(near(color(shown), .red))
        #expect(PictureReader.embedded(url, header: raw.header, longestSide: 320) == nil)
    }

    // A RAW's embedded JPEG asked for while the RAW renders: the two run side by side, each from what was kept when it
    // began, and whichever ends last keeps what the other made.
    @Test func twoJobsForOneFileKeepWhatEachMade() async throws {
        let image = try #require(TestPictures.image(width: 8, height: 8, color: .red))
        let picture = DecodedPicture(image: image, isHDR: false)
        let rendering = Gate()
        let work: PictureLoader.Work = { job in
            let step = job.step
            let wants = job.wants
            let kept = job.kept
            var made = kept
            switch step {
            case .first:
                let header = PictureHeader(pixelSize: CGSize(width: 8, height: 8), isRaw: true)
                made.header = header
                made.headerTried = true
                made.longestSide = PictureLoader.longestSide(header, room: wants.room)
                if wants.embedded {
                    made.embedded = picture
                    made.embeddedTried = true
                }
            case .render:
                rendering.wait()
                made.rendered = picture
                made.renderTried = true
            case .whole:
                break
            }
            return PictureMade(made)
        }
        let loader = PictureLoader(pressure: MemoryPressure(), work: work)
        let path = "/shot.dng"
        // RAW Only: the header, then the RAW rendered, which is held back.
        loader.load(path, wants: wants(embedded: false), ahead: false)
        #expect(await waitUntil { loader.versions(of: path)?.headerTried == true && loader.workCount == 1 })
        // J: the embedded JPEG, made while the RAW still renders.
        loader.load(path, wants: wants(), ahead: false)
        #expect(await waitUntil { loader.versions(of: path)?.embedded != nil })
        rendering.open()
        #expect(await waitUntil { loader.versions(of: path)?.renderTried == true })
        let kept = try #require(loader.versions(of: path))
        #expect(kept.embedded != nil && kept.embeddedTried)
        #expect(kept.rendered != nil)
    }

    // Stepping faster than pictures are made: the work begun for files stepped past, which no one waits for any more,
    // doesn't hold back the file shown now, which is made at once. More memory for speed makes three at once.
    @Test func theFileShownIsNotHeldBehindFilesSteppedPast() async throws {
        let held = Gate()
        let started = Started()
        let work: PictureLoader.Work = { job in
            let path = job.path
            let kept = job.kept
            started.add(path)
            if path != "/c.jpg" { held.wait() }
            var made = kept
            made.headerTried = true
            return PictureMade(made)
        }
        let loader = PictureLoader(pressure: MemoryPressure(), work: work)
        #expect(loader.atOnce == 2)
        for path in ["/a.jpg", "/b.jpg"] {
            let token = loader.load(path, wants: wants(), ahead: false) { _ in }
            #expect(await waitUntil { started.has(path) })
            loader.stopListening(path, token)
        }
        loader.load("/c.jpg", wants: wants(), ahead: false) { _ in }
        #expect(await waitUntil { started.has("/c.jpg") }, "c waited behind a and b")
        held.open()
        held.open()
        #expect(await waitUntil { loader.workCount == 0 })
        loader.use(.more)
        #expect(loader.atOnce == 3)
        loader.use(.standard)
        #expect(loader.atOnce == 2)
    }

    // A picture changed on disk while its first decoding runs: what that made is of the file as it was, and it is
    // made again for the file shown, rather than never.
    @Test func aPictureChangedWhileItIsMadeIsMadeAgain() async throws {
        let held = Gate()
        let calls = Order()
        let image = try #require(TestPictures.image(width: 8, height: 8, color: .red))
        let work: PictureLoader.Work = { job in
            let path = job.path
            let kept = job.kept
            calls.begin(path)
            if calls.begun.count == 1 { held.wait() }
            calls.end()
            var made = kept
            made.header = PictureHeader(pixelSize: CGSize(width: 8, height: 8))
            made.headerTried = true
            made.rendered = DecodedPicture(image: image, isHDR: false)
            made.renderTried = true
            made.modified = Date(timeIntervalSince1970: Double(calls.begun.count))
            return PictureMade(made)
        }
        let loader = PictureLoader(pressure: MemoryPressure(), work: work)
        var heard: [PictureVersions] = []
        let token = loader.load("/a.jpg", wants: wants(), ahead: false) { heard.append($0) }
        #expect(await waitUntil { calls.begun.count == 1 })
        // Changed on disk meanwhile: the slot forgets it and asks again, as it does for the file shown.
        loader.forget("/a.jpg")
        loader.load("/a.jpg", wants: wants(), ahead: false)
        held.open()
        #expect(await waitUntil { loader.versions(of: "/a.jpg") != nil }, "\(calls.begun.count) begun")
        #expect(calls.begun.count == 2)
        #expect(heard.count == 1 && heard.first?.modified == Date(timeIntervalSince1970: 2))
        loader.stopListening("/a.jpg", token)
    }

    // A picture kept made for a smaller room, asked for in a larger one (several shown, then one of them alone): the
    // one asking hears the smaller at once, to draw until the larger is made, rather than nothing; asked for as
    // changed on disk, it hears nothing of what was kept.
    @Test func aPictureMadeSmallerStandsInUntilTheLargerIsMade() async throws {
        let held = Gate()
        let calls = Order()
        let small = try #require(TestPictures.image(width: 8, height: 6, color: .red))
        let large = try #require(TestPictures.image(width: 16, height: 12, color: .blue))
        let work: PictureLoader.Work = { job in
            calls.begin(job.path)
            // The second making, for the larger room, waits until the test has heard what stands in for it.
            if calls.begun.count == 2 { held.wait() }
            calls.end()
            var made = job.kept
            made.header = PictureHeader(pixelSize: CGSize(width: 4000, height: 3000))
            made.headerTried = true
            let longest = PictureDecodeSize.longestSide(of: CGSize(width: 4000, height: 3000), room: job.wants.room)
            made.rendered = DecodedPicture(image: calls.begun.count == 1 ? small : large, isHDR: false)
            made.renderTried = true
            made.longestSide = longest
            made.modified = Date(timeIntervalSince1970: 1)
            return PictureMade(made)
        }
        let loader = PictureLoader(pressure: MemoryPressure(), work: work)
        let place = PictureWants(embedded: true, rendered: true, room: CGSize(width: 400, height: 300), hdr: false)
        loader.load("/a.jpg", wants: place, ahead: false)
        #expect(await loaded(loader, "/a.jpg") { $0.renderTried } != nil)
        var heard: [PictureVersions] = []
        let token = loader.load("/a.jpg", wants: wants(), ahead: false) { heard.append($0) }
        // Heard at once, before the larger is made: the smaller.
        #expect(heard.count == 1 && heard.first?.rendered?.image === small)
        held.open()
        #expect(await waitUntil { heard.last?.rendered?.image === large }, "\(heard.count) heard")
        loader.stopListening("/a.jpg", token)

        // Changed on disk: nothing of the file as it was is heard.
        var heardChanged: [PictureVersions] = []
        let room = PictureWants(embedded: true, rendered: true, room: CGSize(width: 3200, height: 2000), hdr: false)
        let changed = loader.load("/a.jpg", wants: room, modified: Date(timeIntervalSince1970: 2), ahead: false) {
            heardChanged.append($0)
        }
        #expect(heardChanged.isEmpty)
        loader.stopListening("/a.jpg", changed)
    }

    // A picture no one waits for any more isn't made again once it changed: only the file shown and those listened
    // to are.
    @Test func aPictureChangedWhileItIsMadeAheadIsLeft() async throws {
        let held = Gate()
        let calls = Order()
        let work: PictureLoader.Work = { job in
            let path = job.path
            let kept = job.kept
            calls.begin(path)
            held.wait()
            calls.end()
            var made = kept
            made.headerTried = true
            return PictureMade(made)
        }
        let loader = PictureLoader(pressure: MemoryPressure(), work: work)
        loader.load("/ahead.jpg", wants: wants(), ahead: true)
        #expect(await waitUntil { calls.begun.count == 1 })
        loader.forget("/ahead.jpg")
        held.open()
        #expect(await waitUntil { loader.workCount == 0 })
        try await Task.sleep(for: .milliseconds(100))
        #expect(calls.begun.count == 1 && loader.versions(of: "/ahead.jpg") == nil)
    }

    // A picture kept already that ImageIO can't read: the slot hears of it at once, while it is still being shown,
    // and gives it to Quick Look, clearing itself. It listens no longer: a later picture of that file never takes the
    // place of the one shown after it.
    @Test func aSlotClearedAsItHearsOfAPictureKeptListensNoLonger() async throws {
        let readable = Started()
        let image = try #require(TestPictures.image(width: 8, height: 8, color: .red))
        let work: PictureLoader.Work = { job in
            let path = job.path
            let kept = job.kept
            var made = kept
            made.headerTried = true
            if path != "/bad.jpg" || readable.has("/bad.jpg") {
                made.header = PictureHeader(pixelSize: CGSize(width: 8, height: 8))
                made.rendered = DecodedPicture(image: image, isHDR: false)
                made.renderTried = true
            }
            return PictureMade(made)
        }
        let loader = PictureLoader(pressure: MemoryPressure(), work: work)
        let pictures = ViewerPictures(loader: loader)
        // As the viewer does: a picture it can't read is Quick Look's, and the slot is cleared.
        pictures.onChange = { [weak pictures] in
            if let pictures, pictures.main.versions.isUnreadable { pictures.clear() }
        }
        pictures.show("/bad.jpg", modified: nil, fit: .opening, scale: 1)
        #expect(await waitUntil { pictures.main.path == nil })
        #expect(loader.listenerCount(of: "/bad.jpg") == 0)
        // Kept now: heard of at once.
        pictures.show("/bad.jpg", modified: nil, fit: .opening, scale: 1)
        #expect(pictures.main.path == nil)
        #expect(loader.listenerCount(of: "/bad.jpg") == 0)

        pictures.show("/good.jpg", modified: nil, fit: .opening, scale: 1)
        #expect(await waitUntil { pictures.main.drawn != nil })
        readable.add("/bad.jpg")
        loader.forget("/bad.jpg")
        loader.load("/bad.jpg", wants: wants(), ahead: true)
        #expect(await waitUntil { loader.versions(of: "/bad.jpg")?.header != nil })
        #expect(pictures.main.path == "/good.jpg" && pictures.main.versions.header != nil)
        #expect(!pictures.main.versions.isUnreadable)
    }

    // Holding → steps faster than pictures are made: each file landed on begins at once while there is room, but the
    // work begun for those stepped past, which runs to its end, never piles up past the room the file shown and those
    // ahead have, and a file stepped past before its work began never has it begun. Each file's work is held until the
    // test ends it, the oldest every second step (a picture takes longer to make than a held key takes to repeat), so
    // what the loader decides doesn't hang on how busy the Mac is.
    @Test func steppingFastDoesntPileUpWorkForFilesSteppedPast() async throws {
        let held = HeldWork()
        let work: PictureLoader.Work = { job in
            held.run(job.path)
            var made = job.kept
            made.headerTried = true
            return PictureMade(made)
        }
        let loader = PictureLoader(pressure: MemoryPressure(), work: work)
        let paths = (0..<40).map { "/\($0).jpg" }
        var token: Int?
        var shown: String?
        var ended = 0
        var seen = 0
        // The work the loader began is all under way, and what was ended is taken in by the loader.
        func settled() async -> Bool {
            await waitUntil {
                held.ended == ended && held.running.count == loader.workCount - loader.waitingPaths.count
            }
        }
        func begunSinceLastLook() -> [String] {
            let begun = held.begun
            defer { seen = begun.count }
            return Array(begun[seen...])
        }
        // Each step takes back the work not begun for those left behind.
        for (step, path) in paths.enumerated() {
            if let shown { loader.stopListening(shown, token) }
            let room = loader.workCount - loader.waitingPaths.count < loader.atOnce + 2
            token = loader.load(path, wants: wants(), ahead: false) { _ in }
            shown = path
            loader.keep(only: [path], for: ObjectIdentifier(loader))
            #expect(await settled(), "step \(step)")
            let begun = begunSinceLastLook()
            #expect(begun == (room ? [path] : []), "step \(step): \(begun) begun, room \(room)")
            guard step % 2 == 1, let oldest = held.running.first else { continue }
            held.end(oldest)
            ended += 1
            #expect(await settled(), "step \(step), \(oldest) ended")
            let next = begunSinceLastLook()
            #expect(next.allSatisfy { $0 == path }, "step \(step), \(oldest) ended: \(next) begun")
        }
        let last = try #require(paths.last)
        for path in paths { held.end(path) }
        #expect(await waitUntil { loader.versions(of: last) != nil })
        #expect(await waitUntil { loader.workCount == 0 })
        print(
            "Stepping 40 files, the oldest work ended every second step: \(held.mostAtOnce) at once at most, \(held.begun.count) begun"
        )
        #expect(held.mostAtOnce <= loader.atOnce + 2, "\(held.mostAtOnce) at once")
        #expect(held.begun.count < paths.count, "\(held.begun.count) begun")
        #expect(Set(held.begun).count == held.begun.count, "\(held.begun)")
        #expect(held.begun.last == last)
        loader.stopListening(last, token)
    }

    // A RAW whose rendering waits while another renders, and whose header and embedded JPEG are let go from the
    // budget meanwhile: its rendering reads them again first, and the slot never hears less than it had.
    @Test func aRawLetGoBeforeItsRenderingBeginsIsReadAgain() async throws {
        let held = Gate()
        let renders = Started()
        let image = try #require(TestPictures.image(width: 100, height: 100, color: .red))
        let picture = DecodedPicture(image: image, isHDR: false)
        let work: PictureLoader.Work = { job in
            let step = job.step
            let path = job.path
            let wants = job.wants
            let kept = job.kept
            var made = kept
            switch step {
            case .first:
                if !made.headerTried {
                    let raw = path.hasSuffix(".arw")
                    made.header = PictureHeader(pixelSize: CGSize(width: 100, height: 100), isRaw: raw)
                    made.headerTried = true
                    made.longestSide = PictureLoader.longestSide(made.header, room: wants.room)
                    if !raw {
                        made.rendered = picture
                        made.renderTried = true
                    }
                }
                if made.header?.isRaw == true, wants.embedded {
                    made.embedded = picture
                    made.embeddedTried = true
                }
            case .render:
                renders.add(path)
                if path == "/y.arw" { held.wait() }
                guard made.header != nil else { return PictureMade(made) }
                made.rendered = picture
                made.renderTried = true
            case .whole:
                break
            }
            return PictureMade(made)
        }
        // Room for three pictures.
        let loader = PictureLoader(memoryLimit: picture.bytes * 3, pressure: MemoryPressure(), work: work)
        let y = loader.load("/y.arw", wants: wants(), ahead: false) { _ in }
        #expect(await waitUntil { renders.has("/y.arw") })
        var heard: [PictureVersions] = []
        let x = loader.load("/x.arw", wants: wants(), ahead: false) { heard.append($0) }
        #expect(await waitUntil { loader.versions(of: "/x.arw")?.embedded != nil })
        // The files ahead fill the budget: x's header and embedded JPEG are let go before its rendering begins.
        for index in 0..<4 { loader.load("/\(index).jpg", wants: wants(), ahead: true) }
        #expect(await waitUntil { loader.versions(of: "/x.arw") == nil })
        held.open()
        #expect(
            await waitUntil { loader.versions(of: "/x.arw")?.renderTried == true },
            "\(String(describing: loader.versions(of: "/x.arw")))")
        let last = try #require(heard.last)
        #expect(last.header?.isRaw == true && last.rendered != nil)
        // Once it had a header, never one without.
        let first = try #require(heard.firstIndex { $0.headerTried })
        #expect(heard[first...].allSatisfy { $0.header != nil })
        loader.stopListening("/y.arw", y)
        loader.stopListening("/x.arw", x)
    }

    // Two viewers share the loader: a step in one takes back only its own work not begun, never the other's.
    @Test func aStepInOneViewerKeepsTheOthersWork() async throws {
        let held = Gate()
        let started = Started()
        let work: PictureLoader.Work = { job in
            let path = job.path
            let kept = job.kept
            started.add(path)
            if path.hasPrefix("/busy") { held.wait() }
            var made = kept
            made.headerTried = true
            return PictureMade(made)
        }
        let loader = PictureLoader(pressure: MemoryPressure(), work: work)
        let first = Gate()
        let second = Gate()
        let (one, two) = (ObjectIdentifier(first), ObjectIdentifier(second))
        // The room taken, so what follows waits.
        for path in ["/busy1.jpg", "/busy2.jpg"] { loader.load(path, wants: wants(), ahead: true) }
        #expect(await waitUntil { started.has("/busy1.jpg") && started.has("/busy2.jpg") })
        loader.load("/one-next.jpg", wants: wants(), ahead: true)
        loader.keep(only: ["/one-next.jpg"], for: one)
        loader.load("/two-next.jpg", wants: wants(), ahead: true)
        loader.keep(only: ["/two-next.jpg"], for: two)
        #expect(Set(loader.waitingPaths) == ["/one-next.jpg", "/two-next.jpg"])
        // The first viewer steps on: its own file ahead is taken back, the other's stays.
        loader.keep(only: ["/one-after.jpg"], for: one)
        #expect(loader.waitingPaths == ["/two-next.jpg"])
        // A viewer gone keeps nothing.
        loader.keep(only: [], for: two)
        #expect(loader.waitingPaths.isEmpty)
        held.open()
        held.open()
        #expect(await waitUntil { loader.workCount == 0 })
        withExtendedLifetime((first, second)) {}
    }

    // RAW Only, and a RAW macOS reads but can't render: its embedded JPEG is read then and shown; with none, the slot
    // says it has nothing to show, for Quick Look to show it.
    @Test func rawOnlyShowsTheEmbeddedJPEGOfARawThatDoesntRender() async throws {
        let image = try #require(TestPictures.image(width: 100, height: 100, color: .red))
        let work: PictureLoader.Work = { job in
            let step = job.step
            let path = job.path
            let wants = job.wants
            let kept = job.kept
            var made = kept
            switch step {
            case .first:
                if !made.headerTried {
                    made.header = PictureHeader(pixelSize: CGSize(width: 100, height: 100), isRaw: true)
                    made.headerTried = true
                    made.longestSide = PictureLoader.longestSide(made.header, room: wants.room)
                }
                if wants.embedded, !made.embeddedTried {
                    made.embedded = path == "/none.arw" ? nil : DecodedPicture(image: image, isHDR: false)
                    made.embeddedTried = true
                }
            case .render:
                made.renderTried = true
            case .whole:
                break
            }
            return PictureMade(made)
        }
        let loader = PictureLoader(pressure: MemoryPressure(), work: work)
        let pictures = ViewerPictures(loader: loader)
        var settings = TextViewerSettings()
        settings.rawFiles.show = .rawOnly
        pictures.settings = settings
        pictures.show("/shot.arw", modified: nil, fit: .opening, scale: 1)
        #expect(await waitUntil { pictures.main.drawn != nil }, "\(pictures.main.versions)")
        #expect(pictures.main.badge == .unsupported && !pictures.main.cannotShow)
        pictures.show("/none.arw", modified: nil, fit: .opening, scale: 1)
        #expect(await waitUntil { pictures.main.cannotShow })
        #expect(pictures.main.drawn == nil)
    }

    // A slot gone listens no longer.
    @Test func aSlotGoneStopsListening() async throws {
        let work: PictureLoader.Work = { job in
            let kept = job.kept
            var made = kept
            made.headerTried = true
            return PictureMade(made)
        }
        let loader = PictureLoader(pressure: MemoryPressure(), work: work)
        do {
            let pictures = ViewerPictures(loader: loader)
            pictures.show("/a.jpg", modified: nil, fit: .opening, scale: 1)
            #expect(loader.listenerCount(of: "/a.jpg") == 1)
        }
        #expect(await waitUntil { loader.listenerCount(of: "/a.jpg") == 0 })
    }

    // RAWs are rendered one at a time, the file shown's first, and a file far ahead asks for its embedded JPEG only:
    // its RAW isn't rendered ahead.
    @Test func rawsAreRenderedOneAtATimeTheFileShownsFirst() async throws {
        let renders = Started()
        let order = Order()
        let work: PictureLoader.Work = { job in
            let step = job.step
            let path = job.path
            let wants = job.wants
            let kept = job.kept
            var made = kept
            switch step {
            case .first:
                let header = PictureHeader(pixelSize: CGSize(width: 8, height: 8), isRaw: true)
                made.header = header
                made.headerTried = true
                made.longestSide = PictureLoader.longestSide(header, room: wants.room)
                made.embeddedTried = true
            case .render:
                order.begin(path)
                Thread.sleep(forTimeInterval: 0.05)
                order.end()
                made.renderTried = true
                renders.add(path)
            case .whole:
                break
            }
            return PictureMade(made)
        }
        let loader = PictureLoader(pressure: MemoryPressure(), work: work)
        loader.use(.more)
        loader.load("/shown.arw", wants: wants(), ahead: false) { _ in }
        loader.load("/next.arw", wants: wants(), ahead: true)
        loader.load("/after.arw", wants: wants(), ahead: true)
        var far = wants()
        far.rendersRaw = false
        loader.load("/far.arw", wants: far, ahead: true)
        #expect(await waitUntil { loader.workCount == 0 })
        #expect(order.mostAtOnce == 1)
        #expect(order.begun.first == "/shown.arw")
        #expect(renders.has("/next.arw") && renders.has("/after.arw") && !renders.has("/far.arw"))
        #expect(loader.versions(of: "/far.arw")?.embeddedTried == true)
    }

    // A RAW shown and left before its rendering began (its viewer closed, or a Viewer view that didn't come up, while
    // another RAW was rendered) holds back no RAW read ahead elsewhere: once no viewer wants it, it is the file shown no
    // longer.
    @Test func aRawLeftBeforeItsRenderingHoldsNoRawAheadBack() async throws {
        let renders = Started()
        let busy = DispatchSemaphore(value: 0)
        let work: PictureLoader.Work = { job in
            var made = job.kept
            switch job.step {
            case .first:
                let read = PictureHeader(pixelSize: CGSize(width: 8, height: 8), isRaw: true)
                made.header = read
                made.headerTried = true
                made.longestSide = PictureLoader.longestSide(read, room: job.wants.room)
                made.embeddedTried = true
            case .render:
                if job.path == "/busy.arw" { busy.wait() }
                made.renderTried = true
                renders.add(job.path)
            case .whole:
                break
            }
            return PictureMade(made)
        }
        let loader = PictureLoader(pressure: MemoryPressure(), work: work)
        // Held for the test, so the two can't share an address.
        let owners = (NSObject(), NSObject())
        defer { withExtendedLifetime(owners) {} }
        let elsewhere = ObjectIdentifier(owners.0)
        // Another viewer's RAW ahead is being rendered, the one rendering at a time.
        loader.keep(only: ["/busy.arw", "/ahead.arw"], for: elsewhere)
        loader.load("/busy.arw", wants: wants(), ahead: true)
        #expect(await waitUntil { loader.versions(of: "/busy.arw")?.headerTried == true })
        // A RAW shown meanwhile, its rendering waiting for that one, is left before it begins.
        let viewer = ObjectIdentifier(owners.1)
        loader.keep(only: ["/left.arw"], for: viewer)
        let token = loader.load("/left.arw", wants: wants(), ahead: false) { _ in }
        #expect(await waitUntil { loader.versions(of: "/left.arw")?.headerTried == true })
        loader.stopListening("/left.arw", token)
        loader.keep(only: [], for: viewer)
        loader.load("/ahead.arw", wants: wants(), ahead: true)
        busy.signal()
        #expect(await waitUntil { renders.has("/ahead.arw") })
        #expect(!renders.has("/left.arw"))
    }

    // Standard makes three files ahead ready and one behind: every RAW ahead is rendered, the one behind has its
    // embedded JPEG only.
    @Test func everyRawAheadIsRenderedAndTheOneBehindIsNot() async throws {
        let renders = Started()
        let work: PictureLoader.Work = { job in
            let step = job.step
            let path = job.path
            let wants = job.wants
            let kept = job.kept
            var made = kept
            switch step {
            case .first:
                let header = PictureHeader(pixelSize: CGSize(width: 8, height: 8), isRaw: true)
                made.header = header
                made.headerTried = true
                made.longestSide = PictureLoader.longestSide(header, room: wants.room)
                made.embeddedTried = true
            case .render:
                made.renderTried = true
                renders.add(path)
            case .whole:
                break
            }
            return PictureMade(made)
        }
        let loader = PictureLoader(pressure: MemoryPressure(), work: work)
        let pictures = ViewerPictures(loader: loader)
        var settings = TextViewerSettings()
        settings.rawFiles.show = .rawOnly
        pictures.settings = settings
        let ahead = ["/a1.arw", "/a2.arw", "/a3.arw"]
        pictures.prepareAhead(ahead + ["/b1.arw"], aheadCount: MemoryForSpeed.standard.filesAhead, memory: .standard)
        #expect(await waitUntil { loader.workCount == 0 && ahead.allSatisfy(renders.has) })
        #expect(!renders.has("/b1.arw") && loader.versions(of: "/b1.arw")?.embeddedTried == true)
    }

    // Work of which only the latest matters: one runs at a time, the last asked for waits in place of the others, and
    // what was asked before a cancel is no longer wanted.
    @Test func latestWorkRunsOneAtATimeAndTheLastAskedFor() async throws {
        let work = LatestWork()
        let first = Gate()
        var ran: [Int] = []
        var taken: [Int] = []
        func ask(_ number: Int, _ gate: Gate? = nil) {
            work.run { isCurrent in
                ran.append(number)
                await PictureWork.run { gate?.wait() }
                if isCurrent() { taken.append(number) }
            }
        }
        ask(1, first)
        for number in 2...5 { ask(number) }
        #expect(work.startedCount == 1)
        first.open()
        #expect(await waitUntil { !work.isBusy })
        // The first, which had begun, and the last asked for; none of those between.
        #expect(ran == [1, 5] && taken == [1, 5])
        let second = Gate()
        ask(6, second)
        ask(7)
        work.cancel()
        second.open()
        #expect(await waitUntil { !work.isBusy })
        // Asked before the cancel: what ran is dropped, and what waited never runs.
        #expect(ran == [1, 5, 6] && taken == [1, 5])
    }

    // The Viewer view's strip: worked out from a list, kept for that list only, every item a place the arrows stop
    // at, folders too (the owner, 2026-12-06), the files among them read ahead and the pictures among those; nothing
    // selected finds the item that took the place of those that went.
    @Test func theStripIsKeptForItsListAndStepsThroughEveryItem() {
        var list = ["a.jpg", "Sub", "notes.txt", "b.dng", "c.png", "Zed.jpg"].map { name in
            ContentModelTests.entry(name, kind: name == "Sub" || name == "Zed.jpg" ? .directory : .file)
        }
        let strip = ViewerStrip(list)
        #expect(strip.count == 6 && strip.items.count == 6)
        #expect(strip.files == ["/f/a.jpg", "/f/notes.txt", "/f/b.dng", "/f/c.png"])
        #expect(strip.pictures == ["/f/a.jpg", "/f/b.dng", "/f/c.png"], "a folder named as a picture is none")
        #expect(strip.isOf(list))
        let copy = list
        #expect(strip.isOf(copy))
        // A list changed, even to one equal to it, is another.
        list[0] = ContentModelTests.entry("a.jpg")
        #expect(!strip.isOf(list))
        #expect(!strip.isOf(Array(copy.reversed())))
        #expect(strip.fileRank(at: 0) == 0 && strip.fileRank(at: 1) == nil && strip.fileRank(at: 2) == 1)
        #expect(strip.item(from: 0, by: 1) == "/f/Sub", "the folder a stop")
        #expect(strip.item(from: 0, by: 2) == "/f/notes.txt")
        #expect(strip.item(from: 4, by: 1) == "/f/Zed.jpg")
        #expect(strip.item(from: 5, by: 1) == nil, "past the end")
        #expect(strip.item(from: 2, by: -1) == "/f/Sub")
        #expect(strip.picture(from: 0, by: 1) == "/f/b.dng", "over the folder and the text")
        #expect(strip.picture(from: 4, by: 1) == nil, "the folder named as a picture passed over")
        #expect(strip.picture(from: 0, by: -1) == nil)
        #expect(strip.endItem(last: true) == "/f/Zed.jpg" && strip.endItem(last: false) == "/f/a.jpg")
        #expect(strip.item(near: nil) == "/f/a.jpg")
        #expect(strip.item(near: 1) == "/f/Sub", "a folder takes the place too")
        #expect(strip.item(near: 9) == "/f/Zed.jpg", "from the end, the one before")
        #expect(strip.item(near: 1, skipping: [DiskPath("/f/Sub")]) == "/f/notes.txt", "one going passed over")
        #expect(strip.item(near: 5, skipping: [DiskPath("/f/Zed.jpg")]) == "/f/c.png")
        #expect(ViewerStrip([ContentModelTests.entry("Sub", kind: .directory)]).item(near: 0) == "/f/Sub")
        #expect(ViewerStrip([]).item(near: 0) == nil)
    }

    // A step through a folder of thousands goes from the item shown, the list told apart without going through it: a
    // thousand steps cost less than working the strip out once.
    @Test func aStepCostsTheSameInAFolderOfThousands() {
        let list = (0..<5_000).map { ContentModelTests.entry("IMG_\($0).\($0 % 3 == 0 ? "dng" : "txt")") }
        let (strip, once) = CPUTime.measureThread { () -> ViewerStrip in
            let strip = ViewerStrip(list)
            _ = strip.pictures
            return strip
        }
        let (found, steps) = CPUTime.measureThread { () -> Int in
            var found = 0
            for step in 0..<1_000 where strip.isOf(list) {
                if strip.item(from: step, by: 1) == list[step + 1].path { found += 1 }
                if strip.picture(from: step * 3, by: 1) == list[step * 3 + 3].path { found += 1 }
            }
            return found
        }
        #expect(found == 2_000)
        #expect(steps < once, "a thousand steps \(steps) s, once \(once) s")
    }

    // The lens: trimmed, and a blank one in EXIF gives way to the one in EXIF's auxiliary dictionary.
    @Test func aBlankLensGivesWayToTheAuxiliaryOne() {
        let blank = PictureReader.facts([
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifLensModel: "  "] as [CFString: Any],
            kCGImagePropertyExifAuxDictionary: [kCGImagePropertyExifAuxLensModel: " NIKKOR Z 24-70mm f/4 S "]
                as [CFString: Any],
        ])
        #expect(blank.lens == "NIKKOR Z 24-70mm f/4 S")
        let named = PictureReader.facts([
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifLensModel: "XF35mmF1.4 R\n"] as [CFString: Any]
        ])
        #expect(named.lens == "XF35mmF1.4 R")
        let none = PictureReader.facts([
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifLensModel: ""] as [CFString: Any]
        ])
        #expect(none.lens == nil)
    }

    // The histogram and the warnings read the picture as it is drawn.
    @Test func theAnalysisCountsWhatIsBlownAndBlocked() throws {
        let image = try #require(
            TestPictures.image(width: 100, height: 50, color: .grey, blackColumns: 10, whiteColumns: 20))
        let analysis = try #require(PictureAnalysis.of(image, withMarks: true))
        #expect(abs(analysis.histogram.blownShare - 0.2) < 0.02)
        #expect(abs(analysis.histogram.blockedShare - 0.1) < 0.02)
        let marks = try #require(analysis.marks)
        #expect(marks.width == 100 && marks.height == 50)
        #expect(PictureAnalysis.of(image, withMarks: false)?.marks == nil)
    }
}
