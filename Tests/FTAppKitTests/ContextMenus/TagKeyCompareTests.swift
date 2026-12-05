// A tag key while Compare shows two pictures tags the two selected, as in a list; the bottom bar tells of the candidate
import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests.TagKeyPressTests {
    @Test func aTagKeyInCompareTagsTheTwoAndStaysOnThem() async throws {
        let harness = try ExplorerHarness.windowless()
        for (index, color) in [TestPictures.Color.red, .green, .blue].enumerated() {
            try TestPictures.writeJPEG(
                width: 400, height: 300, color: color, to: harness.folder.appending("\(index + 1).jpg"))
        }
        let tab = try await opened(harness)
        let pictures = tab.content.entries.map(\.path).filter { $0.hasSuffix(".jpg") }
        try #require(pictures.count == 3)
        defer { for path in pictures { try? FinderTags.write([], to: path) } }
        setKeys(tab, selectNext: true)
        let pane = tab.activePane
        tab.content.select(paths: [pictures[0]])
        tab.perform(.viewFile)
        let viewer = try #require(pane.viewer)
        #expect(await waitUntil { viewer.path == pictures[0] && viewer.pictures.main.drawn != nil })
        tab.focusPane(pane)
        #expect(await waitUntil { viewer.hasKeyboard })
        tab.perform(.compare)
        #expect(await waitUntil { viewer.comparePath == pictures[1] })
        #expect(pane.content.selection.paths == [pictures[0], pictures[1]])

        // Both selected, both tagged, as in a list; with two tagged there is no next one to show, so Compare stays on
        // them (the owner, 2026-12-05).
        #expect(tab.viewerPagesKey(try option(1, tab)))
        await written(tab)
        #expect(read(pictures[1]) == [FinderTag(name: "Green", color: .green)])
        #expect(read(pictures[0]) == [FinderTag(name: "Green", color: .green)])
        #expect(read(pictures[2]).isEmpty)
        #expect(viewer.comparePath == pictures[1] && viewer.path == pictures[0])
        await harness.close()
    }

    // The bottom bar tells of the candidate in Compare, whose name the bar says and whose tags it shows: its pixels and
    // its zoom, not the select's; sizes are the selection's, on the right, as in every view.
    @Test func theBottomBarTellsOfTheCandidateInCompare() async throws {
        let harness = try ExplorerHarness.windowless()
        try TestPictures.writeJPEG(width: 400, height: 300, color: .red, to: harness.folder.appending("1.jpg"))
        try TestPictures.writeJPEG(width: 640, height: 480, color: .green, to: harness.folder.appending("2.jpg"))
        let tab = try await opened(harness)
        let pictures = tab.content.entries.map(\.path).filter { $0.hasSuffix(".jpg") }.sorted()
        try #require(pictures.count == 2)
        let pane = tab.activePane
        tab.content.select(paths: [pictures[0]])
        tab.perform(.viewFile)
        let viewer = try #require(pane.viewer)
        let bar = pane.content.contentShell.pathBarRow
        #expect(await waitUntil { viewer.path == pictures[0] && viewer.pictures.main.drawn != nil })
        #expect(await waitUntil { bar.fileStatus?.hasPrefix("400 × 300") == true }, "\(bar.fileStatus ?? "none")")
        // The palette's Next File and Previous File are on where a step would go: the first file has none before it.
        #expect(tab.paletteKeyCommandCanRun(.nextViewerFile) == true)
        #expect(tab.paletteKeyCommandCanRun(.previousViewerFile) == false)
        tab.perform(.compare)
        let candidate = viewer.pictures.candidate.imageView
        #expect(
            await waitUntil {
                viewer.pictures.candidate.drawn != nil && bar.fileStatus?.hasPrefix("640 × 480") == true
            },
            "\(bar.fileStatus ?? "none")")
        // Its zoom, too: the two are zoomed by the share of each picture.
        let percent = Int((candidate.scale * 100).rounded())
        #expect(bar.fileStatus == "640 × 480 · \(percent)%", "\(bar.fileStatus ?? "none")")
        // With two pictures the candidate has nowhere to step, past the select.
        #expect(tab.paletteKeyCommandCanRun(.nextViewerFile) == false)
        #expect(tab.paletteKeyCommandCanRun(.previousViewerFile) == false)
        await harness.close()
    }
}
