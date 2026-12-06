// Checks that the viewer steps through every file of a folder of mixed kinds, showing a card for what it doesn't show
// the content of, and that each card's button, the viewer's Open and ⌘O run what the list's commands run
import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct ViewerCardTests {
        /// The item called `name` in the harness's folder, as the tab names the folder (/private/var, not /var): a
        /// link is named, not followed.
        private func real(_ harness: ExplorerHarness, _ name: String) -> String {
            guard let resolved = realpath(harness.folder.path, nil) else { return harness.folder.path + "/" + name }
            defer { free(resolved) }
            return String(cString: resolved) + "/" + name
        }

        /// Each file's card, by name; nil for one whose content shows.
        static let kinds: [String: ViewerCard?] = [
            "a.jpg": nil, "b.txt": nil, "c.pkg": .installer, "d.dmg": .diskImage, "e.webloc": .webLink,
            "f.command": .other, "g.zip": .archive, "note.txt": nil, "Tool.app": .app, "Setup link": .link,
        ]

        /// A tab on the harness's folder (three folders, note.txt) with a file of each kind, an app, and a link to
        /// the installer, read.
        private func tabWithKinds(_ harness: ExplorerHarness) async throws -> MainWindowController {
            let folder = harness.folder
            try TestPictures.writeJPEG(width: 40, height: 30, color: .blue, to: folder.appending("a.jpg"))
            try "text\n".write(to: folder.appending("b.txt"), atomically: true, encoding: .utf8)
            for name in ["c.pkg", "d.dmg", "g.zip"] {
                try Data([0, 1, 2, 3]).write(to: folder.appending(name))
            }
            let webloc = try PropertyListSerialization.data(
                fromPropertyList: ["URL": "https://example.com/page"], format: .xml, options: 0)
            try webloc.write(to: folder.appending("e.webloc"))
            try "#!/bin/sh\necho hi\n".write(to: folder.appending("f.command"), atomically: true, encoding: .utf8)
            try FileManager.default.createDirectory(
                at: folder.appending("Tool.app/Contents/MacOS"), withIntermediateDirectories: true)
            let info = try PropertyListSerialization.data(
                fromPropertyList: [
                    "CFBundleShortVersionString": "3.2", "CFBundlePackageType": "APPL",
                    "CFBundleIdentifier":
                        "com.example.filetrail-test-tool",
                ], format: .xml, options: 0)
            try info.write(to: folder.appending("Tool.app/Contents/Info.plist"))
            try FileManager.default.createSymbolicLink(
                atPath: folder.appending("Setup link").path, withDestinationPath: folder.appending("c.pkg").path)
            let tab = try await harness.open()
            tab.perform(.refreshOrApplySearchSort)
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: real(harness, "Setup link")) != nil })
            return tab
        }

        /// `path` in the Viewer view, any Viewer view before closed first.
        private func open(_ path: String, in tab: MainWindowController) async throws -> TextViewerController {
            if tab.activePane.viewer != nil { #expect(await tab.closeViewer(in: tab.activePane)) }
            tab.activePane.content.select(paths: [path])
            tab.perform(.viewFile)
            return try #require(tab.activePane.viewer)
        }

        /// Whether `viewer` has read `name` and shows it as it should: its card, or its content.
        private func showsAsItShould(_ viewer: TextViewerController, _ name: String) -> Bool {
            guard viewer.fileName == name, viewer.file != nil, let expected = Self.kinds[name] else { return false }
            return viewer.shownCard == expected
        }

        // → goes through every file of the list in its order, an app and a link among them, the folders passed over;
        // each file the viewer doesn't show the content of has its card, and the count counts files only.
        // A program with no extension holds nothing the viewer shows: a card, not Quick Look's icon; one with an
        // extension the rule doesn't know is still Quick Look's to draw.
        // The card is drawn on the background behind pictures: in the window's own look over its own color, in the
        // dark look's light text over black, and over 18% grey with nothing dimmed, where any dimming reads badly.
        @Test func theCardIsWrittenOnTheBackground() throws {
            let card = ViewerCardView(frame: NSRect(x: 0, y: 0, width: 600, height: 500))
            card.show(
                name: "Disk.sparseimage",
                facts: ViewerCardFacts(
                    card: .diskImage, icon: nil, kind: "Sparse Disk Image", size: 10_000_000, modified: Date(),
                    appName: nil, extra: "/a/b"),
                unavailable: nil)
            func colors() throws -> [NSColor] {
                try ["name", "details", "date", "extra"].map {
                    let label = try #require(identified("textViewer.card.\($0)", in: card).first as? NSTextField)
                    return try #require(label.textColor)
                }
            }
            #expect(card.appearance == nil)
            #expect(try colors() == [.labelColor, .secondaryLabelColor, .secondaryLabelColor, .secondaryLabelColor])
            card.background = .black
            #expect(card.appearance?.name == .darkAqua)
            #expect(try colors() == [.labelColor, .secondaryLabelColor, .secondaryLabelColor, .secondaryLabelColor])
            card.background = .neutralGrey
            #expect(card.appearance?.name == .darkAqua)
            #expect(try colors() == [.white, .white, .white, .white])
            let grey = try #require(card.layer?.backgroundColor.flatMap(NSColor.init(cgColor:))?.usingColorSpace(.sRGB))
            #expect(abs(grey.redComponent - 118.0 / 255) < 0.01)
            card.background = .window
            #expect(card.appearance == nil)
            #expect(try colors() == [.labelColor, .secondaryLabelColor, .secondaryLabelColor, .secondaryLabelColor])
        }

        @Test func aBinaryWithNoExtensionIsACard() async throws {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("card-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            let program = folder.appendingPathComponent("tool")
            try Data([0xCF, 0xFA, 0xED, 0xFE, 0, 0, 0, 0]).write(to: program)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)
            let read = await ViewerFile.read(program.path)
            guard case .card = read.content else {
                Issue.record("a program with no extension is a card: \(read.content)")
                return
            }
            let bin = folder.appendingPathComponent("data.bin")
            try Data([0, 1, 2, 3, 0, 0xFF]).write(to: bin)
            if case .card = await ViewerFile.read(bin.path).content {
                Issue.record("a .bin stays Quick Look's")
            }
        }

        @Test func steppingStopsAtEveryFileAndShowsCards() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithKinds(harness)
            let pane = tab.activePane
            let files = pane.content.entries.filter { !$0.kind.isDirectoryKind }.map(\.name)
            #expect(Set(files) == Set(Self.kinds.keys), "\(files)")
            let viewer = try await open(real(harness, files[0]), in: tab)
            var seen: [String] = []
            for (index, name) in files.enumerated() {
                #expect(await waitUntil { showsAsItShould(viewer, name) }, "\(name) shows \(viewer.fileName ?? "")")
                // Its place among every item, the folders listed first too.
                let place = pane.content.position(of: real(harness, name))
                #expect(viewer.position.map { $0.index == place && $0.count == pane.content.entries.count } == true)
                seen.append(viewer.fileName ?? "")
                if index < files.count - 1 { #expect(tab.stepFile(by: 1, beeps: false)) }
            }
            #expect(seen == files)
            #expect(!tab.stepFile(by: 1, beeps: false), "the steps stop at the last file")
            // The bar shows no picture tools over a card.
            #expect(viewer.shownCard != nil && !viewer.showsPicture)
        }

        // Each card says what the file is and shows its button: an app its version and Open, a web link its address
        // and the browser, a link where it leads and Show Original.
        @Test func eachCardSaysWhatItIs() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithKinds(harness)
            let viewer = try await open(real(harness, "Tool.app"), in: tab)
            #expect(await waitUntil { viewer.shownCard == .app })
            #expect(viewer.card.shownText.name == "Tool.app")
            #expect(viewer.card.shownText.extra == "Version 3.2")
            #expect(viewer.card.shownText.button == "Open")
            #expect(viewer.card.shownText.date.hasPrefix("Modified "))

            let webLink = try await open(real(harness, "e.webloc"), in: tab)
            #expect(await waitUntil { webLink.shownCard == .webLink })
            #expect(webLink.card.shownText.extra == "https://example.com/page")
            #expect(webLink.card.shownText.button.hasPrefix("Open"))
            #expect(!webLink.card.shownText.details.isEmpty)

            let link = try await open(real(harness, "Setup link"), in: tab)
            #expect(await waitUntil { link.shownCard == .link })
            #expect(link.card.shownText.extra == real(harness, "c.pkg"))
            #expect(link.card.shownText.button == "Show Original")

            let image = try await open(real(harness, "d.dmg"), in: tab)
            #expect(await waitUntil { image.shownCard == .diskImage })
            #expect(image.card.shownText.button == "Mount" && image.card.shownText.extra == nil)
            #expect(image.card.shownText.details.contains(SizeText.size(4)))
        }

        /// Presses the card's button, as a click does.
        private func press(_ viewer: TextViewerController) throws {
            let button = viewer.card.button
            #expect(button.isEnabled && !button.isHidden)
            #expect(NSApp.sendAction(try #require(button.action), to: button.target, from: button))
        }

        // The buttons run what the list runs: an app, an installer, a script and a web link are handed to macOS as
        // ⌘O hands them; a disk image is mounted by the app; Show Original selects the original in the list.
        @Test func eachButtonRunsItsCommand() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithKinds(harness)
            var handedToMacOS: [String] = []
            tab.openFile = { handedToMacOS.append($0.path) }
            var mounted: [String] = []
            harness.windows.mountDiskImage = {
                mounted.append($0)
                return DiskImageOpenResponse(status: .handedOff)
            }
            for name in ["Tool.app", "c.pkg", "f.command", "e.webloc"] {
                let viewer = try await open(real(harness, name), in: tab)
                #expect(await waitUntil { showsAsItShould(viewer, name) })
                try press(viewer)
                #expect(await waitUntil { handedToMacOS.last == real(harness, name) }, "\(name): \(handedToMacOS)")
            }
            let image = try await open(real(harness, "d.dmg"), in: tab)
            #expect(await waitUntil { image.shownCard == .diskImage })
            try press(image)
            #expect(await waitUntil { mounted == [real(harness, "d.dmg")] })

            let link = try await open(real(harness, "Setup link"), in: tab)
            #expect(await waitUntil { link.shownCard == .link })
            try press(link)
            #expect(
                await waitUntil {
                    tab.activePane.viewer == nil
                        && tab.activePane.content.selection.paths == [real(harness, "c.pkg")]
                })
            #expect(handedToMacOS.count == 4)
        }

        // The viewer's right-click menu, the list's for the file shown, starts with Open, which opens it as ⌘O does;
        // ⌘O opens it too. Either way it is handed to macOS (a stand-in here).
        @Test func theViewersOpenAndCommandOOpenTheFileShown() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithKinds(harness)
            final class Handed: @unchecked Sendable { var paths: [String] = [] }
            let handed = Handed()
            var handedToMacOS: [String] { handed.paths }
            tab.openFile = { handed.paths.append($0.path) }
            let spy = SystemOpener(
                openPath: { path in
                    await MainActor.run { handed.paths.append(path) }
                    return ""
                }, openWithApplication: { _, _ in }, reveal: { _ in }, openURL: { _ in })
            tab.opener = spy
            tab.contextMenus.opener = spy
            let b = real(harness, "b.txt")
            let viewer = try await open(b, in: tab)
            #expect(await waitUntil { viewer.isText })
            let menu = try #require(viewer.fileContextMenu())
            let first = try #require(menu.items.first)
            #expect(first.title == "Open")
            #expect(menu.items.dropFirst().first?.title == "Open With")
            #expect(NSApp.sendAction(try #require(first.action), to: first.target, from: first))
            #expect(await waitUntil { handedToMacOS == [b] })

            let app = try await open(real(harness, "Tool.app"), in: tab)
            #expect(await waitUntil { app.shownCard == .app })
            #expect(try #require(app.fileContextMenu()).items.first?.title == "Open")
            #expect(tab.commandAvailability()(.openSelection))
            tab.perform(.openSelection)
            #expect(await waitUntil { handedToMacOS == [b, real(harness, "Tool.app")] })
        }

        // Extract on an archive's card takes it apart beside it, as File ▸ Extract does.
        @Test func extractTakesTheArchiveApart() async throws {
            let maker = try TemporaryDirectory(prefix: "filetrail-card-zip")
            defer { maker.remove() }
            try FileManager.default.createDirectory(atPath: "\(maker.path)/Box", withIntermediateDirectories: false)
            try FileManager.default.createDirectory(atPath: "\(maker.path)/Shown", withIntermediateDirectories: false)
            try Data("x".utf8).write(to: URL(fileURLWithPath: "\(maker.path)/Box/inside.txt"))
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
            process.arguments = ["-q", "-r", "Shown/Box.zip", "Box"]
            process.currentDirectoryURL = URL(fileURLWithPath: maker.path)
            try process.run()
            process.waitUntilExit()
            #expect(process.terminationStatus == 0)
            let window = try await WritingWindow.open("\(maker.path)/Shown")
            let tab = window.tab
            #expect(await waitUntil { tab.content.entries.contains { $0.name == "Box.zip" } })
            window.select(["Box.zip"])
            tab.perform(.viewFile)
            let viewer = try #require(tab.activePane.viewer)
            #expect(await waitUntil { viewer.shownCard == .archive })
            #expect(viewer.card.shownText.button == "Extract")
            try press(viewer)
            let extracted = window.folder.appendingPathComponent("Box/inside.txt").path
            #expect(await waitUntil { FileManager.default.fileExists(atPath: extracted) })
            #expect(await waitUntil { tab.writeActions?.session.activeOperationId == nil })
            await window.close()
        }
    }
}
