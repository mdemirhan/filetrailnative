// The viewer's pictures read off the main thread: a RAW's embedded JPEG, then the RAW rendered; the files ahead; the
// work for files left behind taken back; the memory they keep
import AppKit
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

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
        loader.keep(only: [paths[7], paths[6]])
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
