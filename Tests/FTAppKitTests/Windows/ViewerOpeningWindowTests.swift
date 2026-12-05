// The Viewer view comes up in one go: Space keeps the view before on screen until the file is read and its picture
// made, so what the Viewer view shows is in it from its first frame; a viewer made at once draws no message meanwhile
import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct ViewerOpeningWindowTests {
        /// The item called `name` in the harness's folder, as the tab names the folder.
        private func real(_ harness: ExplorerHarness, _ name: String = "") -> String {
            guard let resolved = realpath(harness.folder.path, nil) else { return harness.folder.path + "/" + name }
            defer { free(resolved) }
            let folder = String(cString: resolved)
            return name.isEmpty ? folder : folder + "/" + name
        }

        /// A tab on the harness's folder in Icons: three pictures p1 to p3, a text t.txt, a drawing d.svg, and
        /// link.jpg, a symbolic link to p1.jpg.
        private func opened(_ harness: ExplorerHarness) async throws -> MainWindowController {
            let folder = harness.folder
            for (index, color) in [TestPictures.Color.blue, .green, .red].enumerated() {
                try TestPictures.writeJPEG(
                    width: 600, height: 400, color: color, to: folder.appending("p\(index + 1).jpg"))
            }
            try "words\n".write(to: folder.appending("t.txt"), atomically: true, encoding: .utf8)
            try "<svg xmlns=\"http://www.w3.org/2000/svg\"/>\n".write(
                to: folder.appending("d.svg"), atomically: true, encoding: .utf8)
            try FileManager.default.createSymbolicLink(
                atPath: folder.appending("link.jpg").path, withDestinationPath: folder.appending("p1.jpg").path)
            let tab = try await harness.open()
            tab.perform(.refreshOrApplySearchSort)
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: real(harness, "t.txt")) != nil })
            tab.perform(.viewAsIcons)
            return tab
        }

        /// What the viewer shows the moment the Viewer view comes up.
        private struct Entered {
            var picture: Bool
            var text: Bool
            var message: String?
            var status: String?
        }

        // Space on a picture keeps the view before until the picture is made, then brings the Viewer view up with the
        // picture drawn, its size in the status bar and no message, all at once.
        @Test func spaceComesUpWithThePictureDrawn() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            tab.holdsViewerOpening = true
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "p2.jpg")])
            var entered: Entered?
            #expect(
                tab.viewFile(then: {
                    let viewer = tab.viewerInView
                    entered = Entered(
                        picture: viewer?.showsPicture == true, text: viewer?.isText == true,
                        message: viewer?.messageTitle, status: viewer?.lastStatus)
                }))
            #expect(pane.viewer == nil && tab.shownViewMode == .icons, "the view before stays meanwhile")
            #expect(await waitUntil { entered != nil })
            #expect(entered?.picture == true)
            #expect(entered?.message == nil)
            #expect(entered?.status?.hasPrefix("600 × 400") == true)
            #expect(pane.viewBeforeViewer == .icons)
        }

        // A text file comes up with its text in it.
        @Test func spaceComesUpWithTheTextShown() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            tab.holdsViewerOpening = true
            tab.activePane.content.select(paths: [real(harness, "t.txt")])
            var entered: Entered?
            tab.viewFile(then: {
                let viewer = tab.viewerInView
                entered = Entered(
                    picture: viewer?.showsPicture == true, text: viewer?.isText == true, message: viewer?.messageTitle,
                    status: viewer?.lastStatus)
            })
            #expect(await waitUntil { entered != nil })
            #expect(entered?.text == true && entered?.message == nil)
        }

        // A second Space while the Viewer view is being made ready brings it up at once.
        @Test func secondSpaceComesUpAtOnce() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            tab.holdsViewerOpening = true
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "p3.jpg")])
            #expect(tab.viewFile())
            #expect(pane.viewer == nil)
            #expect(tab.viewFile())
            #expect(pane.viewer != nil && tab.shownViewMode == .viewer)
            #expect(tab.viewerInView?.path == real(harness, "p3.jpg"))
        }

        // Another view chosen meanwhile wins: the Viewer view doesn't come up over it.
        @Test func anotherViewChosenMeanwhileWins() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            tab.holdsViewerOpening = true
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "p1.jpg")])
            #expect(tab.viewFile())
            tab.perform(.viewAsList)
            #expect(pane.viewerOpening == nil, "taken back at once")
            try await Task.sleep(for: MainWindowController.viewerOpeningLimit + .milliseconds(200))
            #expect(pane.viewer == nil && pane.viewerOpening == nil)
            #expect(tab.shownViewMode != .viewer && tab.shownViewMode != .icons)
        }

        // A press while it is being made ready brings it up at once, and runs what that press asked for once it is up:
        // Space, then Compare.
        @Test func compareWhileItComesUpStillCompares() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            tab.holdsViewerOpening = true
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "p1.jpg")])
            #expect(tab.viewFile())
            #expect(pane.viewer == nil)
            tab.compareSelection()
            #expect(pane.viewer != nil)
            #expect(await waitUntil { tab.viewerInView?.isComparing == true })
        }

        // Esc while it is being made ready takes it back: it doesn't come up, and the picture loader is asked for
        // nothing more for it. Space again brings it up.
        @Test func escTakesItBack() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            tab.holdsViewerOpening = true
            let pane = tab.activePane
            let path = real(harness, "p2.jpg")
            pane.content.select(paths: [path])
            #expect(tab.viewFile())
            let escape = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                    characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53))
            #expect(tab.escapeViewerOpening(escape))
            #expect(pane.viewerOpening == nil)
            #expect(PictureLoader.shared.listenerCount(of: path) == 0)
            try await Task.sleep(for: MainWindowController.viewerOpeningLimit + .milliseconds(200))
            #expect(pane.viewer == nil && tab.shownViewMode == .icons)
            #expect(!tab.escapeViewerOpening(escape), "nothing left to take back")
            #expect(tab.viewFile())
            #expect(await waitUntil { pane.viewer != nil })
        }

        // A drawing the viewer reads as text isn't begun as a picture, whatever kind macOS gives it.
        @Test func anSVGIsNoPictureFile() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let content = tab.activePane.content
            let svg = try #require(content.listedEntry(at: real(harness, "d.svg")))
            let jpeg = try #require(content.listedEntry(at: real(harness, "p1.jpg")))
            let link = try #require(content.listedEntry(at: real(harness, "link.jpg")))
            #expect(!MainWindowController.isPictureFile(svg))
            #expect(MainWindowController.isPictureFile(jpeg))
            #expect(!MainWindowController.isPictureFile(link))
        }

        // The pane's Viewer view keeps its viewer for the next one: left, it lets go of what it showed (its picture,
        // Compare), the loader asked for nothing for it; back, the same viewer shows the next file as one just made.
        @Test func theViewerIsKeptAndComesBackAsMade() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            let picture = real(harness, "p1.jpg")
            pane.content.select(paths: [picture])
            #expect(tab.viewFile())
            let viewer = try #require(tab.viewerInView)
            #expect(await waitUntil { viewer.showsPicture })
            tab.compareSelection()
            #expect(await waitUntil { viewer.isComparing })
            #expect(await tab.closeViewer(in: pane))
            #expect(pane.viewer == nil)
            #expect(viewer.path == nil && !viewer.isComparing && !viewer.showsSeveral)
            #expect(viewer.pictures.main.path == nil && viewer.pictures.candidate.path == nil)
            #expect(PictureLoader.shared.listenerCount(of: picture) == 0)
            #expect(viewer.strip == nil && viewer.filmstrip.items.isEmpty)

            pane.content.select(paths: [real(harness, "t.txt")])
            #expect(tab.viewFile())
            #expect(tab.viewerInView === viewer, "the same viewer")
            #expect(viewer.messageTitle == nil)
            #expect(await waitUntil { viewer.isText })
            #expect(!viewer.isComparing && !viewer.showsPicture)
            // Left with both find bars open and words typed: the next Viewer view has neither.
            viewer.scrollView.isFindBarVisible = true
            viewer.findBar.field.stringValue = "words"
            #expect(await tab.closeViewer(in: pane))
            #expect(!viewer.scrollView.isFindBarVisible && viewer.findBar.field.stringValue.isEmpty)
            #expect(viewer.findBar.isHidden)
            pane.content.select(paths: [real(harness, "p3.jpg")])
            #expect(tab.viewFile())
            #expect(tab.viewerInView === viewer)
            #expect(viewer.shownBodyIsPicture && !viewer.isText)
            #expect(await waitUntil { viewer.showsPicture })
        }

        // A file read past the time the view before is held is read once: the viewer waits for the read begun, rather
        // than reading the file again.
        @Test func aSlowReadIsReadOnce() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            tab.holdsViewerOpening = true
            let reads = ReadCount()
            tab.readViewerFile = { path in
                reads.add()
                try? await Task.sleep(for: MainWindowController.viewerOpeningLimit + .milliseconds(250))
                return await ViewerFile.read(path)
            }
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "t.txt")])
            #expect(tab.viewFile())
            #expect(await waitUntil { pane.viewer != nil })
            let viewer = try #require(tab.viewerInView)
            #expect(!viewer.isText, "up before the read is over")
            #expect(await waitUntil { viewer.isText })
            #expect(reads.count == 1)
        }

        // A viewer showing pictures makes none of the parts few files need: no PDF view, movie player, card, find bar or
        // conflict bar. The first PDF, folder or find makes its part, shown in its place.
        @Test func thePartsFewFilesNeedAreMadeWhenNeeded() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            var box = CGRect(x: 0, y: 0, width: 300, height: 400)
            let context = try #require(CGContext(harness.folder.appending("d.pdf") as CFURL, mediaBox: &box, nil))
            context.beginPDFPage(nil)
            context.fill(CGRect(x: 10, y: 10, width: 50, height: 50))
            context.endPDFPage()
            context.closePDF()
            let tab = try await opened(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "p1.jpg")])
            #expect(tab.viewFile())
            let viewer = try #require(tab.viewerInView)
            #expect(await waitUntil { viewer.showsPicture })
            #expect(tab.stepFile(by: 1, beeps: false))
            #expect(await waitUntil { viewer.path == real(harness, "p2.jpg") && viewer.showsPicture })
            #expect(viewer.pdfViewIfMade == nil && viewer.mediaViewIfMade == nil && viewer.cardIfMade == nil)
            #expect(viewer.findBarIfMade == nil)
            #expect(Views.all(ViewerConflictBar.self, in: viewer.view).isEmpty, "no conflict bar either")
            // Made later, a card takes the background behind pictures chosen meanwhile.
            viewer.pictureBackground = .black

            pane.content.select(paths: [real(harness, "d.pdf")])
            #expect(await waitUntil { viewer.pdfViewIfMade?.document != nil })
            let pdf = try #require(viewer.pdfViewIfMade)
            #expect(!pdf.isHidden && pdf.superview != nil && pdf.frame.width > 0)
            viewer.showFind()
            let find = try #require(viewer.findBarIfMade)
            #expect(!find.isHidden && find.superview === viewer.view)

            pane.content.select(paths: [real(harness, "Alpha")])
            #expect(await waitUntil { viewer.shownCard == .folder })
            let card = try #require(viewer.cardIfMade)
            #expect(!card.isHidden && card.superview != nil)
            #expect(card.background == .black)
            #expect(pdf.isHidden && pdf.document == nil, "the PDF before let go")
        }

        // Compare from the list on one picture begins once the Viewer view is up, with the picture after it.
        @Test func compareFromTheListBeginsOnceTheViewerIsUp() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            tab.holdsViewerOpening = true
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "p1.jpg")])
            tab.compareSelection()
            #expect(await waitUntil { tab.viewerInView?.isComparing == true })
            #expect(tab.viewerInView?.path == real(harness, "p1.jpg"))
        }

        // Shown at once (a window not on screen): a picture file is begun from the list before it is read, and
        // nothing says "No Files Here" meanwhile; a link to a picture waits for its read, with an empty body, then
        // shows its original's picture.
        @Test func aViewerMadeAtOnceDrawsNoMessageWhileReading() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "p2.jpg")])
            #expect(tab.viewFile())
            let viewer = try #require(tab.viewerInView)
            #expect(viewer.shownBodyIsPicture, "begun before the read")
            #expect(viewer.messageTitle == nil)
            #expect(await tab.closeViewer(in: pane))

            pane.content.select(paths: [real(harness, "link.jpg")])
            #expect(tab.viewFile())
            let linked = try #require(tab.viewerInView)
            #expect(!linked.shownBodyIsPicture, "a link is read first")
            #expect(linked.messageTitle == nil)
            #expect(await waitUntil { linked.showsPicture })
        }
    }
}

/// How many times a file was read, counted from off the main thread.
private final class ReadCount: @unchecked Sendable {
    private let lock = NSLock()
    private var reads = 0
    func add() { lock.withLock { reads += 1 } }
    var count: Int { lock.withLock { reads } }
}
