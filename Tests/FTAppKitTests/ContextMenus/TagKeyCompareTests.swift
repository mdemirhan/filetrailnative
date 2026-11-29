// A tag key while Compare shows two pictures: it tags the candidate, never the select, and steps the candidate on
import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests.TagKeyPressTests {
    @Test func aTagKeyInCompareTagsTheCandidateAndStepsItOn() async throws {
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
        viewer.beginCompare(candidate: pictures[1])
        #expect(viewer.comparePath == pictures[1])

        #expect(tab.viewerPagesKey(try option(1, tab)))
        await written(tab)
        #expect(read(pictures[1]) == [FinderTag(name: "Green", color: .green)])
        #expect(read(pictures[0]).isEmpty)
        // Moving on steps the candidate, the select staying on the left.
        #expect(await waitUntil { viewer.comparePath == pictures[2] })
        #expect(viewer.path == pictures[0])
        await harness.close()
    }
}
