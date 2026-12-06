// A RAW rendered with its saved edits or auto-adjusted, the same at every size, and kept apart from the RAW rendered
// plain
import AppKit
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

@MainActor
@Suite struct RawAdjustmentsTests {
    private static let screen = CGSize(width: 1600, height: 1000)
    private static let edits = RawAdjustments(savedEdits: true)
    private static let auto = RawAdjustments(autoAdjust: true)

    private func dng(_ folder: TemporaryDirectory, _ name: String = "shot.dng", gray: Double = 0.2) throws -> URL {
        let url = folder.url.appending(path: name)
        try TestPictures.writeDNG(
            width: 600, height: 400, raw: TestPictures.Color(gray, gray, gray), embedded: .red,
            embeddedWidth: 300, to: url)
        return url
    }

    /// A Lightroom sidecar beside `raw` that brightens it by `stops`.
    private func lightroomSidecar(beside raw: URL, stops: String) throws {
        let packet = """
            <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
            <rdf:Description rdf:about="" xmlns:crs="http://ns.adobe.com/camera-raw-settings/1.0/"
             crs:HasSettings="True" crs:Exposure2012="\(stops)"/>
            </rdf:RDF></x:xmpmeta>
            """
        try Data(packet.utf8).write(to: raw.deletingPathExtension().appendingPathExtension("xmp"))
    }

    /// The RAW at `url` rendered at the screen's size as the loader renders it for `adjustments`.
    private func developed(
        _ url: URL, header: PictureHeader, longestSide: Int, adjustments: RawAdjustments
    ) -> (picture: DecodedPicture?, develop: RawDevelop) {
        PictureReader.developed(
            url, header: header, longestSide: longestSide, hdr: false,
            edits: RawDevelop.savedEdits(ofPicture: url.path, for: adjustments), autoAdjust: adjustments.autoAdjust)
    }

    private func header(_ url: URL) throws -> PictureHeader {
        try #require(PictureReader.header(url, path: url.path))
    }

    private func brightness(_ picture: DecodedPicture?) -> Double? {
        picture.flatMap { brightness($0.image) }
    }

    private func brightness(_ image: CGImage) -> Double? {
        TestPictures.middleColor(of: image).map { ($0.red + $0.green + $0.blue) / 3 }
    }

    // MARK: The renderings

    // Use Saved Edits renders the RAW with the edits beside it, and says so; off, the same file is rendered plain.
    @Test func savedEditsAreRenderedWithTheRaw() throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let url = try dng(folder)
        try lightroomSidecar(beside: url, stops: "+1.50")
        let header = try header(url)
        let plain = developed(
            url, header: header, longestSide: 600, adjustments: .none)
        let edited = developed(
            url, header: header, longestSide: 600, adjustments: Self.edits)
        #expect(plain.develop.applied == .nothing && plain.develop.isPlain)
        #expect(edited.develop.applied == .edits(.lightroom))
        let (before, after) = (try #require(brightness(plain.picture)), try #require(brightness(edited.picture)))
        #expect(after > before + 0.1, "\(before) → \(after)")
    }

    // A DNG's own develop settings, as Lightroom writes them into it, are its saved edits.
    @Test func aDNGsOwnSettingsAreItsSavedEdits() throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let url = folder.url.appending(path: "own.dng")
        let packet = """
            <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
            <rdf:Description rdf:about="" xmlns:crs="http://ns.adobe.com/camera-raw-settings/1.0/"
             crs:HasSettings="True" crs:Exposure2012="+1.25"/>
            </rdf:RDF></x:xmpmeta>
            """
        try TestPictures.writeDNG(
            width: 600, height: 400, raw: TestPictures.Color(0.2, 0.2, 0.2), embedded: .red, embeddedWidth: 300,
            xmp: packet, to: url)
        let found = try #require(RawDevelop.savedEdits(ofPicture: url.path, for: Self.edits))
        #expect(found.edits.exposure == 1.25 && found.source == url.path)
        #expect(RawDevelop.savedEdits(ofPicture: url.path, for: .none) == nil)
    }

    // Saved edits win over Auto-Adjust: a RAW with edits is never auto-adjusted on top of them.
    @Test func savedEditsWinOverAutoAdjust() throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let url = try dng(folder)
        try lightroomSidecar(beside: url, stops: "+1.00")
        let both = developed(
            url, header: try header(url), longestSide: 600,
            adjustments: RawAdjustments(savedEdits: true, autoAdjust: true))
        #expect(both.develop.applied == .edits(.lightroom) && both.develop.auto == nil)
    }

    // Auto-Adjust works the adjustment out once, from the picture at the screen's size, and its part at 100% and its
    // whole are rendered with that same adjustment, so zooming in shows the picture zoomed.
    @Test func autoAdjustIsWorkedOutOnceAndAppliedToPartsAndWholes() throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let url = try dng(folder, gray: 0.08)
        let header = try header(url)
        let plain = developed(
            url, header: header, longestSide: 300, adjustments: .none)
        let adjusted = developed(
            url, header: header, longestSide: 300, adjustments: Self.auto)
        #expect(adjusted.develop.applied == .auto && adjusted.develop.auto != nil)
        let screen = try #require(brightness(adjusted.picture))
        #expect(abs(screen - (try #require(brightness(plain.picture)))) > 0.02)
        let part = PictureReader.part(
            url, header: header, rect: CGRect(x: 200, y: 100, width: 200, height: 200), hdr: false,
            develop: adjusted.develop)
        let whole = PictureReader.whole(url, header: header, hdr: false, develop: adjusted.develop)
        #expect(abs((try #require(brightness(part))) - screen) < 0.02)
        #expect(abs((try #require(brightness(whole))) - screen) < 0.02)
        // Rendered whole with its picture at the screen's size, as More does, the edits are in both.
        let both = try #require(
            PictureReader.renderedWithWhole(
                url, header: header, longestSide: 300, hdr: false, develop: adjusted.develop))
        #expect(abs((try #require(brightness(both.rendered))) - screen) < 0.02)
    }

    // Select Area's copy of a RAW is rendered as the pane renders it: what is worked out where no rendering says so is
    // what the loader's rendering applies (its saved edits, or Auto-Adjust's adjustment), and the copy has it.
    @Test func anAreaCopiedOfARawHasThePanesLook() throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let url = try dng(folder)
        let header = try header(url)
        let rect = CGRect(x: 200, y: 100, width: 200, height: 200)
        let plain = try #require(
            PictureAreaCopy.image(url, header: header, upright: rect, rotation: PictureRotation(), develop: .plain))
        // Auto-Adjust, nothing saved: the adjustment found as the loader finds it.
        let auto = RawDevelop.workedOut(ofPicture: url.path, header: header, adjustments: Self.auto, longestSide: 300)
        let loaded = developed(url, header: header, longestSide: 300, adjustments: Self.auto)
        #expect(auto.applied == .auto)
        let autoCopy = try #require(
            PictureAreaCopy.image(url, header: header, upright: rect, rotation: PictureRotation(), develop: auto))
        let screen = try #require(brightness(loaded.picture))
        let copied = try #require(brightness(autoCopy))
        #expect(abs(copied - screen) < 0.02, "\(copied) vs \(screen)")
        // Saved edits beside it: they are what is worked out, with Auto-Adjust on too, and the copy is brighter.
        try lightroomSidecar(beside: url, stops: "+1.50")
        let both = RawAdjustments(savedEdits: true, autoAdjust: true)
        let edits = RawDevelop.workedOut(ofPicture: url.path, header: header, adjustments: both, longestSide: 300)
        #expect(edits.applied == .edits(.lightroom) && edits.auto == nil)
        let editsCopy = try #require(
            PictureAreaCopy.image(url, header: header, upright: rect, rotation: PictureRotation(), develop: edits))
        let (before, after) = (
            try #require(brightness(plain)),
            try #require(brightness(editsCopy))
        )
        #expect(after > before + 0.1, "\(before) → \(after)")
    }

    // A part of a RAW with its saved edits is rendered with them, as its picture is.
    @Test func aPartWithSavedEditsMatchesItsPicture() throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let url = try dng(folder)
        try lightroomSidecar(beside: url, stops: "-1.00")
        let header = try header(url)
        let edited = developed(
            url, header: header, longestSide: 300, adjustments: Self.edits)
        let part = PictureReader.part(
            url, header: header, rect: CGRect(x: 100, y: 100, width: 100, height: 100), hdr: false,
            develop: edited.develop)
        #expect(abs((try #require(brightness(part))) - (try #require(brightness(edited.picture)))) < 0.02)
    }

    // MARK: The loader

    /// Work that makes a RAW of 4000 × 3000, its embedded JPEG red and each rendering a new picture, counting its steps
    /// and the adjustments each rendering was asked for, told from off the main thread.
    private final class Steps: @unchecked Sendable {
        private let lock = NSLock()
        private var made: [(step: PictureLoader.Step, adjustments: RawAdjustments)] = []
        var all: [(step: PictureLoader.Step, adjustments: RawAdjustments)] { lock.withLock { made } }
        /// The renderings asked for with `adjustments`.
        func renders(_ adjustments: RawAdjustments) -> Int {
            all.filter { $0.step == .render && $0.adjustments == adjustments }.count
        }
        var renders: Int { all.filter { $0.step == .render }.count }
        var firsts: Int { all.filter { $0.step == .first }.count }

        var work: PictureLoader.Work {
            { [self] job in
                lock.withLock { made.append((job.step, job.wants.adjustments)) }
                var versions = job.kept
                if !versions.headerTried {
                    var header = PictureHeader(pixelSize: CGSize(width: 4000, height: 3000))
                    header.isRaw = true
                    versions.header = header
                    versions.headerTried = true
                    versions.longestSide = 1600
                    versions.modified = Date(timeIntervalSince1970: 1)
                }
                if job.step == .first, job.wants.embedded, !versions.embeddedTried {
                    versions.embedded = TestPictures.image(width: 8, height: 6, color: .red).map {
                        DecodedPicture(image: $0, isHDR: false)
                    }
                    versions.embeddedTried = true
                }
                if job.step == .render {
                    versions.rendered = TestPictures.image(width: 16, height: 12, color: .blue).map {
                        DecodedPicture(image: $0, isHDR: false)
                    }
                    versions.develop = job.wants.adjustments.isNone ? .plain : RawDevelop(edits: nil, auto: nil)
                    versions.renderTried = true
                }
                return PictureMade(versions)
            }
        }
    }

    private func wants(_ adjustments: RawAdjustments) -> PictureWants {
        PictureWants(embedded: true, rendered: true, room: Self.screen, hdr: false, adjustments: adjustments)
    }

    // A RAW asked for another way is rendered again for it: what no adjustment changes is taken from what was kept
    // (no header or embedded JPEG read again), and nothing rendered the other way is handed out for it, so a file
    // stepped to goes from its embedded JPEG to the RAW rendered as asked, never by way of the RAW rendered otherwise.
    @Test func aRawAskedForAnotherWayIsRenderedAgainFromWhatWasKept() async throws {
        let steps = Steps()
        let loader = PictureLoader(pressure: MemoryPressure(), work: steps.work)
        var plainHeard: [PictureVersions] = []
        let plain = loader.load("/a.dng", wants: wants(.none), ahead: false) { plainHeard.append($0) }
        #expect(await waitUntil { plainHeard.last?.renderTried == true })
        loader.stopListening("/a.dng", plain)
        let before = try #require(plainHeard.last?.rendered?.image)
        var heard: [PictureVersions] = []
        let token = loader.load("/a.dng", wants: wants(Self.edits), ahead: false) { heard.append($0) }
        // Heard at once: the header and the embedded JPEG kept, no rendering.
        #expect(heard.first?.standsIn == false && heard.first?.embedded != nil && heard.first?.rendered == nil)
        #expect(await waitUntil { heard.last?.renderTried == true })
        #expect(heard.allSatisfy { $0.rendered?.image !== before })
        #expect(
            steps.firsts == 1 && steps.renders(RawAdjustments.none) == 1 && steps.renders(Self.edits) == 1,
            "\(steps.all)")
        // Each way keeps its own.
        #expect(loader.versions(of: "/a.dng", adjustments: .none)?.rendered?.image === before)
        #expect(loader.versions(of: "/a.dng", adjustments: Self.edits)?.rendered?.image === heard.last?.rendered?.image)
        loader.stopListening("/a.dng", token)

        // Asked for the first way again: kept, nothing made.
        var again: [PictureVersions] = []
        let back = loader.load("/a.dng", wants: wants(.none), ahead: false) { again.append($0) }
        #expect(again.first?.rendered?.image === before && again.first?.standsIn == false)
        try await Task.sleep(for: .milliseconds(100))
        #expect(steps.renders == 2)
        loader.stopListening("/a.dng", back)
    }

    // Two panes asking for one RAW two ways at once each have it rendered once: neither's rendering makes the other's
    // asked for again.
    @Test func twoWaysAtOnceEachRenderOnce() async throws {
        let steps = Steps()
        let loader = PictureLoader(pressure: MemoryPressure(), work: steps.work)
        var first: [PictureVersions] = []
        var second: [PictureVersions] = []
        let one = loader.load("/a.dng", wants: wants(.none), ahead: false) { first.append($0) }
        let two = loader.load("/a.dng", wants: wants(Self.auto), ahead: false) { second.append($0) }
        #expect(await waitUntil { first.last?.renderTried == true && second.last?.renderTried == true })
        try await Task.sleep(for: .milliseconds(200))
        #expect(steps.renders(RawAdjustments.none) == 1 && steps.renders(Self.auto) == 1, "\(steps.all)")
        #expect(first.last?.rendered?.image !== second.last?.rendered?.image)
        loader.stopListening("/a.dng", one)
        loader.stopListening("/a.dng", two)
    }

    // A file changed on disk, or its sidecars, is forgotten every way it was asked for; moved, every way goes with it.
    @Test func aFileForgottenOrMovedIsSoEveryWay() async throws {
        let steps = Steps()
        let loader = PictureLoader(pressure: MemoryPressure(), work: steps.work)
        loader.load("/a.dng", wants: wants(.none), ahead: false)
        loader.load("/a.dng", wants: wants(Self.edits), ahead: false)
        #expect(
            await waitUntil {
                loader.versions(of: "/a.dng")?.renderTried == true
                    && loader.versions(of: "/a.dng", adjustments: Self.edits)?.renderTried == true
            })
        loader.move("/a.dng", to: "/b.dng")
        #expect(loader.versions(of: "/a.dng") == nil && loader.versions(of: "/a.dng", adjustments: Self.edits) == nil)
        #expect(loader.versions(of: "/b.dng")?.rendered != nil)
        #expect(loader.versions(of: "/b.dng", adjustments: Self.edits)?.rendered != nil)
        loader.forget("/b.dng")
        #expect(loader.versions(of: "/b.dng") == nil && loader.versions(of: "/b.dng", adjustments: Self.edits) == nil)
    }

    // What a viewer wants is kept the way it asks for it: work waiting for a file asked for another way is taken back.
    @Test func whatAViewerWantsIsKeptTheWayItAsks() async throws {
        let held = Held()
        let steps = Steps()
        let inner = steps.work
        let loader = PictureLoader(pressure: MemoryPressure()) { job in
            held.wait()
            return inner(job)
        }
        let viewer = ObjectIdentifier(self as AnyObject)
        // Two running, held, so the third waits.
        loader.load("/busy.dng", wants: wants(RawAdjustments.none), ahead: false)
        loader.load("/b.dng", wants: wants(RawAdjustments.none), ahead: true)
        loader.load("/a.dng", wants: wants(Self.edits), ahead: true)
        #expect(loader.waitingPaths == ["/a.dng"], "\(loader.waitingPaths)")
        loader.keep(only: ["/busy.dng", "/a.dng", "/b.dng"], adjustments: Self.edits, for: viewer)
        #expect(loader.waitingPaths == ["/a.dng"])
        loader.keep(only: ["/busy.dng", "/a.dng", "/b.dng"], adjustments: RawAdjustments.none, for: viewer)
        #expect(loader.waitingPaths.isEmpty)
        held.release()
        loader.keep(only: [], for: viewer)
    }

    // Made again for a larger room one way, the file's pictures kept the other ways stay; its saved edits changed, only
    // the ways that apply them go.
    @Test func aLargerRoomOrNewEditsForgetOnlyTheWaysTheyTouch() async throws {
        let steps = Steps()
        let loader = PictureLoader(pressure: MemoryPressure(), work: steps.work)
        let small = PictureWants(
            embedded: true, rendered: true, room: CGSize(width: 400, height: 300), hdr: false,
            adjustments: RawAdjustments.none)
        loader.load("/a.dng", wants: small, ahead: false)
        loader.load("/a.dng", wants: wants(Self.edits), ahead: false)
        loader.load("/a.dng", wants: wants(Self.auto), ahead: false)
        #expect(
            await waitUntil {
                [RawAdjustments.none, Self.edits, Self.auto].allSatisfy {
                    loader.versions(of: "/a.dng", adjustments: $0)?.renderTried == true
                }
            })
        let edited = loader.versions(of: "/a.dng", adjustments: Self.edits)?.rendered?.image
        // The plain one asked for a larger room: only it is made again.
        loader.load("/a.dng", wants: wants(RawAdjustments.none), ahead: false)
        #expect(loader.versions(of: "/a.dng", adjustments: Self.edits)?.rendered?.image === edited)
        loader.forgetSavedEdits(of: "/a.dng")
        #expect(loader.versions(of: "/a.dng", adjustments: Self.edits) == nil)
        #expect(loader.versions(of: "/a.dng", adjustments: Self.auto)?.rendered != nil)
    }

    // Work waiting for a way of asking that a slot still listens for isn't lost when that way is forgotten (edits
    // found changed in another pane): it is asked for again from the start and made once the work before it ends.
    @Test func waitingWorkAListenerNeedsSurvivesAForget() async throws {
        let held = Held()
        let steps = Steps()
        let inner = steps.work
        let loader = PictureLoader(pressure: MemoryPressure()) { job in
            if job.path.hasPrefix("/busy") { held.wait() }
            return inner(job)
        }
        var busy: [Int?] = []
        for path in ["/busy1.dng", "/busy2.dng"] {
            busy.append(loader.load(path, wants: wants(RawAdjustments.none), ahead: false) { _ in })
        }
        var heard: [PictureVersions] = []
        let token = loader.load("/a.dng", wants: wants(Self.edits), ahead: false) { heard.append($0) }
        #expect(loader.waitingPaths.contains("/a.dng"), "\(loader.waitingPaths)")
        loader.forgetSavedEdits(of: "/a.dng")
        #expect(loader.waitingPaths.contains("/a.dng"), "\(loader.waitingPaths)")
        held.release()
        #expect(await waitUntil { heard.last?.renderTried == true })
        loader.stopListening("/a.dng", token)
        for (path, token) in zip(["/busy1.dng", "/busy2.dng"], busy) { loader.stopListening(path, token) }
    }

    // J while the RAW rendered plain stands in for it rendered with its edits: the embedded JPEG the loader read
    // meanwhile is drawn at once, though the slot let it pass while the picture stood in (shown under RAW Only, so it
    // had none of its own), not the picture standing in until the rendering ends.
    @Test func jDuringTheWaitDrawsTheEmbeddedJPEGReadMeanwhile() async throws {
        let held = Held()
        let steps = Steps()
        let inner = steps.work
        let loader = PictureLoader(pressure: MemoryPressure()) { job in
            if job.step == .render, !job.wants.adjustments.isNone { held.wait() }
            return inner(job)
        }
        defer { held.release() }
        let pictures = ViewerPictures(loader: loader)
        // A room the work's renderings are made for, so none is made again for a larger one.
        pictures.room = { (CGSize(width: 800, height: 600), false) }
        let slot = pictures.main
        var settings = TextViewerSettings()
        settings.rawFiles.show = .rawOnly
        pictures.settings = settings
        pictures.show("/a.dng", modified: nil, fit: .opening, scale: 1)
        #expect(await waitUntil { slot.badge == .raw(.nothing) && !slot.isRendering })
        let plain = try #require(slot.drawn?.image)
        #expect(slot.versions.embedded == nil)
        // Its embedded JPEG wanted from now on, then Use Saved Edits on: the plain RAW stands in while the embedded
        // JPEG is read and the rendering waits.
        settings.rawFiles.show = .embeddedThenRaw
        pictures.settings = settings
        settings.rawFiles.savedEdits = true
        pictures.settings = settings
        #expect(slot.isRendering && slot.drawn?.image === plain)
        #expect(await waitUntil { loader.versions(of: "/a.dng", adjustments: Self.edits)?.embedded != nil })
        #expect(slot.drawn?.image === plain)
        slot.switchRaw()
        #expect(slot.badge == .embedded && !slot.isRendering)
        let embedded = try #require(loader.versions(of: "/a.dng", adjustments: Self.edits)?.embedded?.image)
        #expect(slot.drawn?.image === embedded)
        // J back: the RAW only as rendered for Use Saved Edits (this work finds no edits, so it applies nothing).
        held.release()
        #expect(await waitUntil { loader.versions(of: "/a.dng", adjustments: Self.edits)?.renderTried == true })
        slot.switchRaw()
        #expect(await waitUntil { slot.badge == .raw(.nothing) && !slot.isRendering })
        let rendered = try #require(loader.versions(of: "/a.dng", adjustments: Self.edits)?.rendered?.image)
        #expect(slot.drawn?.image === rendered && rendered !== plain)
    }

    /// Holds the work back until released, from off the main thread.
    private final class Held: @unchecked Sendable {
        private let lock = NSLock()
        private let semaphore = DispatchSemaphore(value: 0)
        private var released = false

        func wait() {
            guard !lock.withLock({ released }) else { return }
            semaphore.wait()
            semaphore.signal()
        }

        func release() {
            lock.withLock { released = true }
            semaphore.signal()
        }
    }
}
