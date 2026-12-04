import AppKit
import FTFileSystem
import FTFoundation
import FTOperations
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite(.restoresWindowSeams) struct ConvertImagesInWindowTests {
        /// What the sheet asked to convert, in order.
        final class Requests {
            var all: [(paths: [String], options: ImageConversionOptions)] = []
            /// The folder each was saved into, nil beside the originals.
            var destinations: [String?] = []
        }

        struct Opened {
            var harness: ExplorerHarness
            var tab: MainWindowController
            var operations: AppWriteOperations
            var requests: Requests
            var folder: String

            func path(_ name: String) -> String { folder + "/" + name }
        }

        /// A tab on a folder of `names`, the conversions only recorded and every picture read as 2400 × 1600.
        private func open(names: [String] = ["a.jpg", "b.png", "notes.txt"]) async throws -> Opened {
            let harness = try ExplorerHarness.windowless()
            for name in names {
                try "x".write(to: harness.folder.appending(name), atomically: true, encoding: .utf8)
            }
            let tab = try await harness.open()
            let operations = AppWriteOperations(
                userData: harness.folder.url, directoryService: harness.services.directoryService,
                windows: harness.windows, trash: .standIn, emptyTrash: { (true, nil) }, log: { _ in })
            let requests = Requests()
            MainWindowController.runConvertImages = { _, paths, options, destination in
                requests.all.append((paths, options))
                requests.destinations.append(destination)
            }
            MainWindowController.readImageInfos = { paths in
                paths.map { _ in ImageInfo(size: PixelSize(width: 2400, height: 1600)) }
            }
            let folder = tab.content.entries.first.map { NodePath.dirname($0.path) } ?? tab.folderPath
            return Opened(harness: harness, tab: tab, operations: operations, requests: requests, folder: folder)
        }

        private func close(_ opened: Opened) async {
            opened.tab.convertImagesSheet?.onCancel()
            withExtendedLifetime(opened.operations) {}
            await opened.harness.close()
        }

        private func select(_ opened: Opened, _ names: [String]) {
            opened.tab.content.applySelection(ContentSelection.of(names.map(opened.path)))
        }

        /// The sheet once the pictures' sizes are read.
        private func sheet(_ tab: MainWindowController) async throws -> ConvertImagesSheetView {
            #expect(await waitUntil { tab.convertImagesSheet.map { !$0.sheet.isReading } ?? false })
            let sheet = try #require(tab.convertImagesSheet)
            tab.window?.contentView?.layoutSubtreeIfNeeded()
            return sheet
        }

        @Test func imagesOnlyAreConvertedAndTheMenuCountsThem() async throws {
            let opened = try await open()
            select(opened, ["a.jpg", "b.png"])
            #expect(!opened.tab.menuState.disabledCommands.contains(.convertImages))
            #expect(opened.tab.menuState.convertImagesCount == 2)
            // Anything else among them: none is converted.
            select(opened, ["a.jpg", "notes.txt"])
            #expect(opened.tab.menuState.disabledCommands.contains(.convertImages))
            await close(opened)
        }

        @Test func theSheetConvertsWhatWasSelectedAsChosenAndRemembersIt() async throws {
            let opened = try await open()
            select(opened, ["a.jpg", "b.png"])
            opened.tab.perform(.convertImages)
            let sheet = try await sheet(opened.tab)
            #expect(sheet.titleLabel.stringValue == "Convert 2 Images")
            sheet.formatPopUp.choose("HEIC")
            sheet.sizePopUp.choose("Fit Within 1280 px")
            #expect(sheet.summaryText == "2 images, each made smaller")
            sheet.convertButton.perform()
            #expect(await waitUntil { opened.requests.all.count == 1 })
            #expect(opened.tab.convertImagesSheet == nil)
            #expect(opened.requests.all.first?.paths == [opened.path("a.jpg"), opened.path("b.png")])
            #expect(opened.requests.all.first?.options.format == .heic)
            #expect(opened.requests.all.first?.options.size == .fitWithin(1280))
            #expect(opened.tab.preferences.convertImagesSettings.format == .heic)
            await close(opened)
        }

        // The two Location radios are one group by the keyboard: the arrow keys take the keyboard from the one picked
        // to the other and pick it, and back; at either end they stay. With no folder chosen yet, the keyboard stays on
        // the one picked while the panel asks, and there once it is cancelled.
        @Test func theLocationRadiosAreOneGroupByTheKeyboard() async throws {
            let opened = try await open()
            let panel = FolderPanelStandIn()
            MainWindowController.pickDirectory = { start, _ in panel.ask(from: start) }
            let gate = ConvertCheckGate()
            MainWindowController.checkConvertDestination = { folder, _ in await gate.answer(for: folder) }
            select(opened, ["a.jpg"])
            opened.tab.perform(.convertImages)
            let view = try await sheet(opened.tab)
            func arrow(_ key: Int) -> NSEvent {
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                    windowNumber: view.window?.windowNumber ?? 0, context: nil,
                    characters: String(Character(UnicodeScalar(key)!)),
                    charactersIgnoringModifiers:
                        String(Character(UnicodeScalar(key)!)), isARepeat: false, keyCode: 0)!
            }
            #expect(view.besideRadio.isPicked && view.focusOrder().contains(view.besideRadio))
            view.window?.makeFirstResponder(view.besideRadio)
            view.besideRadio.keyDown(with: arrow(NSUpArrowFunctionKey))
            #expect(view.besideRadio.isPicked && !view.sheet.savesElsewhere)
            // No folder chosen: the panel asks, the keyboard on the choice still picked; Cancel leaves it there.
            view.besideRadio.keyDown(with: arrow(NSDownArrowFunctionKey))
            #expect(view.window?.firstResponder === view.besideRadio)
            #expect(await waitUntil { panel.asked.count == 1 })
            #expect(await waitUntil { view.besideRadio.isPicked && !view.elsewhereRadio.isPicked })
            #expect(!view.sheet.savesElsewhere)
            #expect(view.window?.firstResponder === view.besideRadio)
            #expect(view.focusOrder().contains(view.besideRadio))
            // A folder chosen: the keyboard goes with the choice.
            panel.answer = opened.folder + "/Converted"
            view.besideRadio.keyDown(with: arrow(NSDownArrowFunctionKey))
            #expect(await waitUntil { view.sheet.savesElsewhere && view.elsewhereRadio.isPicked })
            #expect(view.window?.firstResponder === view.elsewhereRadio)
            #expect(view.focusOrder().contains(view.elsewhereRadio) && !view.focusOrder().contains(view.besideRadio))
            // Back: the way to "Beside the originals" from the keyboard.
            view.elsewhereRadio.keyDown(with: arrow(NSUpArrowFunctionKey))
            #expect(await waitUntil { !view.sheet.savesElsewhere && view.besideRadio.isPicked })
            #expect(view.window?.firstResponder === view.besideRadio)
            await close(opened)
        }

        // Location: beside the originals at first. In another folder with none chosen, the panel asks for one, at
        // the first picture's folder (one pane), Cancel staying beside them; a folder chosen is looked at, Convert
        // waiting, and the images are saved there. The folder is remembered and the sheet starts beside the originals
        // again when it opens next. Choose… is there whichever is picked, and a folder chosen with it is saved into.
        @Test func theImagesCanBeSavedToAnotherFolder() async throws {
            let opened = try await open()
            let panel = FolderPanelStandIn()
            MainWindowController.pickDirectory = { start, _ in panel.ask(from: start) }
            let gate = ConvertCheckGate()
            MainWindowController.checkConvertDestination = { folder, _ in await gate.answer(for: folder) }
            select(opened, ["a.jpg", "b.png"])
            opened.tab.perform(.convertImages)
            let first = try await sheet(opened.tab)
            #expect(!first.sheet.savesElsewhere && first.besideRadio.isPicked && !first.elsewhereRadio.isPicked)
            #expect(first.noteTexts.last == ConvertImagesSheet.whereTheyGo)
            #expect(first.chooseButton.isEnabled)
            // No folder chosen yet: no line for its name.
            #expect(first.elsewhereRadio.title == "In another folder" && first.folderName.isHidden)
            // In another folder with none: the panel, then Cancel stays beside the originals.
            first.elsewhereRadio.pick()
            #expect(await waitUntil { panel.asked.count == 1 })
            #expect(panel.asked.first == opened.folder)
            #expect(await waitUntil { first.besideRadio.isPicked && !first.elsewhereRadio.isPicked })
            #expect(!first.sheet.savesElsewhere)
            // A folder chosen: saved into, its name under the choice in italics, Convert waiting for the look.
            let target = opened.folder + "/Converted"
            panel.answer = target
            first.elsewhereRadio.pick()
            #expect(await waitUntil { first.sheet.savesElsewhere })
            #expect(first.elsewhereRadio.isPicked && !first.besideRadio.isPicked)
            // Laid out as the next pass would, before its places are read.
            opened.tab.window?.contentView?.layoutSubtreeIfNeeded()
            #expect(first.folderName.frame.minY >= first.elsewhereRadio.frame.maxY)
            #expect(first.chooseButton.frame.midY == first.elsewhereRadio.frame.midY)
            #expect(!first.folderName.isHidden && first.folderName.stringValue == "Converted")
            #expect(first.folderName.font.map { NSFontManager.shared.traits(of: $0).contains(.italicFontMask) } == true)
            #expect(first.folderName.toolTip == target)
            #expect(!first.convertButton.isEnabled)
            await gate.release(nil)
            #expect(await waitUntil { first.convertButton.isEnabled })
            #expect(first.noteTexts.last == ConvertImagesSheet.whereTheyGo)
            first.convertButton.perform()
            #expect(await waitUntil { opened.requests.destinations == [target] })
            #expect(opened.tab.preferences.convertImagesSettings.destinationFolder == target)

            // Opened again: the folder remembered, beside the originals; In another folder looks at it again.
            opened.tab.perform(.convertImages)
            let again = try await sheet(opened.tab)
            #expect(!again.sheet.savesElsewhere && again.besideRadio.isPicked)
            #expect(!again.folderName.isHidden && again.folderName.stringValue == "Converted")
            again.elsewhereRadio.pick()
            #expect(await waitUntil { again.sheet.savesElsewhere })
            #expect(panel.asked.count == 2, "no panel: the folder remembered is looked at")
            // A folder that can't be written: said, and Convert dimmed.
            await gate.release(.notWritable)
            #expect(
                await waitUntil {
                    again.warningTexts.contains("Files can\u{2019}t be saved in \u{201C}Converted\u{201D}")
                })
            #expect(!again.convertButton.isEnabled)
            // Beside the originals: Convert back.
            again.besideRadio.pick()
            #expect(!again.sheet.savesElsewhere && again.convertButton.isEnabled)
            // Choose… from there: the folder chosen is saved into, and looked at.
            let other = opened.folder + "/Other"
            panel.answer = other
            again.chooseButton.performClick(nil)
            #expect(await waitUntil { again.sheet.savesElsewhere && again.elsewhereRadio.isPicked })
            #expect(panel.asked.count == 3 && again.folderName.stringValue == "Other")
            #expect(!again.convertButton.isEnabled)
            await gate.release(nil)
            #expect(await waitUntil { again.convertButton.isEnabled })
            again.besideRadio.pick()
            again.convertButton.perform()
            #expect(await waitUntil { opened.requests.destinations == [target, nil] })
            #expect(opened.tab.preferences.convertImagesSettings.destinationFolder == other)
            await close(opened)
        }

        // A Mac that can't write AVIF isn't offered it, and a format chosen on one that can gives way.
        @Test func aFolderInTheTrashOrALinkIntoItTakesNoImages() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let home = harness.folder.url.appendingPathComponent("home").path
            let inTrash = home + "/.Trash/Kept"
            try FileManager.default.createDirectory(atPath: inTrash, withIntermediateDirectories: true)
            let link = harness.folder.url.appendingPathComponent("Link").path
            try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: inTrash)
            let plain = harness.folder.url.appendingPathComponent("Plain").path
            try FileManager.default.createDirectory(atPath: plain, withIntermediateDirectories: true)
            let look = MainWindowController.lookAtConvertDestination
            #expect(await look(inTrash, home) == .inTrash)
            #expect(await look(link, home) == .inTrash)
            #expect(await look(plain, home) == nil)
            #expect(await look(plain + "/Gone", home) == .gone)
        }

        @Test func onlyTheFormatsTheMacCanWriteAreOffered() async throws {
            let formats = MainWindowController.writableImageFormats
            defer { MainWindowController.writableImageFormats = formats }
            let opened = try await open()
            select(opened, ["a.jpg"])
            opened.tab.perform(.convertImages)
            #expect(try await sheet(opened.tab).formatPopUp.titles == ImageFormat.writableHere.map(\.title))
            opened.tab.convertImagesSheet?.onCancel()

            MainWindowController.writableImageFormats = { [.jpeg, .heic, .png, .tiff] }
            opened.tab.updatePreferences { $0.convertImagesSettings.format = .avif }
            opened.tab.perform(.convertImages)
            let sheet = try await sheet(opened.tab)
            #expect(sheet.formatPopUp.titles == ["JPEG", "HEIC", "PNG", "TIFF"])
            #expect(sheet.sheet.settings.format == .jpeg)
            sheet.formatPopUp.choose("TIFF")
            sheet.convertButton.perform()
            #expect(await waitUntil { opened.requests.all.count == 1 })
            #expect(opened.requests.all.first?.options.format == .tiff)
            await close(opened)
        }

        @Test func forOneImageTheLargerSizesAreGrayed() async throws {
            let opened = try await open()
            select(opened, ["a.jpg"])
            opened.tab.perform(.convertImages)
            let sheet = try await sheet(opened.tab)
            #expect(sheet.titleLabel.stringValue == "Convert Image")
            #expect(sheet.sizePopUp.titles.contains("Fit Within 3840 px (This image is 2400 px)"))
            #expect(sheet.sizePopUp.enabledTitles.contains("Fit Within 1920 px"))
            #expect(!sheet.sizePopUp.enabledTitles.contains("Fit Within 2560 px (This image is 2400 px)"))
            await close(opened)
        }

        @Test func anExactSizeLargerThanAnImageGraysConvert() async throws {
            let opened = try await open()
            select(opened, ["a.jpg", "b.png"])
            opened.tab.perform(.convertImages)
            let sheet = try await sheet(opened.tab)
            sheet.sizePopUp.choose("Custom\u{2026}")
            sheet.proportionalCheck.toggle()
            batchRenameType(sheet.widthField, "3000")
            batchRenameType(sheet.heightField, "1000")
            #expect(!sheet.convertButton.isEnabled)
            #expect(sheet.warningTexts.first?.hasPrefix("2 of the images are smaller than 3000") == true)
            sheet.convertButton.perform()
            #expect(opened.requests.all.isEmpty)
            await close(opened)
        }

        @Test func escapeClosesTheSheetAndNothingIsConverted() async throws {
            let opened = try await open()
            select(opened, ["a.jpg"])
            opened.tab.perform(.convertImages)
            _ = try await sheet(opened.tab)
            DialogKeys.press(53, "\u{1B}", in: opened.tab.window)
            #expect(await waitUntil { opened.tab.convertImagesSheet == nil })
            #expect(opened.requests.all.isEmpty)
            await close(opened)
        }

        // A width typed through an input method (Japanese, Chinese, Korean input): the keys pressed while it composes
        // are its own, so Tab leaves the keyboard in the field, Return converts nothing and Escape leaves the sheet
        // up. Once the text is the field's own, Return converts.
        @Test func theKeysAreTheInputMethodsWhileItComposes() async throws {
            let opened = try await open()
            select(opened, ["a.jpg"])
            opened.tab.perform(.convertImages)
            let sheet = try await sheet(opened.tab)
            sheet.sizePopUp.choose("Custom\u{2026}")
            try DialogKeys.compose("1200", in: sheet.widthField.field)
            #expect(sheet.convertButton.isEnabled)
            DialogKeys.press(KeyCode.tab, "\t", in: opened.tab.window)
            #expect(sheet.widthField.holdsKeyboard)
            try DialogKeys.compose("1200", in: sheet.widthField.field)
            DialogKeys.press(KeyCode.returnKey, "\r", in: opened.tab.window)
            for _ in 0..<5 { await Task.yield() }
            #expect(opened.requests.all.isEmpty)
            #expect(opened.tab.convertImagesSheet === sheet)
            try DialogKeys.compose("1200", in: sheet.widthField.field)
            DialogKeys.press(KeyCode.escape, "\u{1b}", in: opened.tab.window)
            #expect(opened.tab.convertImagesSheet === sheet)
            try DialogKeys.compose("1200", in: sheet.widthField.field).unmarkText()
            DialogKeys.press(KeyCode.returnKey, "\r", in: opened.tab.window)
            #expect(await waitUntil { opened.requests.all.count == 1 })
            if case .custom(let width, _, _, _)? = opened.requests.all.first?.options.size {
                #expect(width == 1200)
            } else {
                Issue.record("the size converted to is not the one typed")
            }
            #expect(opened.tab.convertImagesSheet == nil)
            await close(opened)
        }
    }
}

/// The folder panel: where each opening started, and the folder it answers (nil for Cancel).
@MainActor
final class FolderPanelStandIn {
    private(set) var asked: [String?] = []
    var answer: String?

    func ask(from start: String?) -> String? {
        asked.append(start)
        return answer
    }
}

/// Holds the look at a folder until the test answers it, so a test sees Convert wait for it.
actor ConvertCheckGate {
    private var waiting: [CheckedContinuation<ConvertImagesSheet.DestinationProblem?, Never>] = []
    private var answers: [ConvertImagesSheet.DestinationProblem?] = []

    func answer(for folder: String) async -> ConvertImagesSheet.DestinationProblem? {
        if !answers.isEmpty { return answers.removeFirst() }
        return await withCheckedContinuation { waiting.append($0) }
    }

    /// Answers the look waiting, or the next one asked.
    func release(_ problem: ConvertImagesSheet.DestinationProblem?) {
        if waiting.isEmpty {
            answers.append(problem)
        } else {
            waiting.removeFirst().resume(returning: problem)
        }
    }
}
