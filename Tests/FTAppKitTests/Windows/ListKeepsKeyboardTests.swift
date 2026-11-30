// The list keeps the keyboard through the status bar's controls and the commands that change how it shows
import AppKit
import FTFoundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct ListKeepsKeyboardTests {
        // The status bar's controls never take the keyboard: with Full Keyboard Access a click would have given it
        // them, and the list's arrows would then move the slider.
        @Test func theStatusBarsControlsRefuseTheKeyboard() {
            let bar = PathBarRowView(frame: NSRect(x: 0, y: 0, width: 800, height: 28))
            for control in [
                bar.sizeSlider, bar.previewControls.layoutButton, bar.previewControls.captionsButton,
                bar.sidecarControl.button,
            ] as [NSControl] {
                #expect(control.refusesFirstResponder && !control.acceptsFirstResponder)
            }
        }

        // Make Bigger, Make Smaller, the layout and the captions leave the keyboard in the list; a change that left it
        // with nothing, or in the status bar, gives it back.
        @Test func viewOptionCommandsLeaveTheKeyboardInTheList() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _) = try await harness.openGrid(.viewAsPreviews, files: 12)
            let pane = tab.activePane
            pane.content.focusList()
            #expect(tab.paneWithListKeyboard === pane)
            for command in [
                AppCommand.increaseSize, .decreaseSize, .previewLayoutRows, .previewCaptionDetails, .resetSize,
            ] {
                tab.perform(command)
                #expect(tab.paneWithListKeyboard === pane, "\(command)")
            }
            #expect(
                AppCommand.allCases.filter { $0.rawValue.hasPrefix("viewAs") }.allSatisfy {
                    MainWindowController.keepsListKeyboard.contains($0)
                })
            // Lost to nothing, or to the status bar: back to the list.
            let window = try #require(tab.window)
            window.makeFirstResponder(nil)
            tab.giveListKeyboardBack(pane)
            #expect(tab.paneWithListKeyboard === pane)
            await harness.close()
        }

        // A layout chosen from the bar's menu gives the keyboard to that pane's list, from wherever it was, as a click on the
        // bar does.
        @Test func usingTheStatusBarGivesTheKeyboardToItsList() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _) = try await harness.openGrid(.viewAsPreviews, files: 6)
            let pane = tab.activePane
            tab.perform(.focusTreePane)
            #expect(tab.paneWithListKeyboard == nil)
            let layouts = try #require(pane.content.contentShell.pathBarRow.previewControls.layoutButton.menu)
            let rows = try #require(layouts.items.first { $0.title == "Rows" })
            layouts.performActionForItem(at: layouts.index(of: rows))
            #expect(await waitUntil { tab.paneWithListKeyboard === pane })
            await harness.close()
        }
    }
}
