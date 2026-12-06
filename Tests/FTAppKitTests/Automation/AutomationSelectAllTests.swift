#if DEBUG
    import AppKit
    import FTFoundation
    import Testing
    @testable import FTAppKit

    extension ExplorerWindowlessTests {
        @MainActor
        @Suite struct AutomationSelectAllTests {
            /// The driver sends Select All to the scenario's window, which need not be key: the list it focuses selects
            /// every entry.
            @Test func selectAllCommandSelectsTheList() async throws {
                let harness = try ExplorerHarness.windowless()
                let tab = try await harness.open()
                let window = try #require(tab.window)
                tab.perform(.viewAsDetails)
                #expect(await waitUntil { tab.content.entries.count == 4 })
                #expect(AutomationCommands.run("focusContentPane", controller: tab, window: window).status == .ok)
                #expect(tab.focusedPane == .content)
                #expect(AutomationCommands.run("editSelectAll", controller: tab, window: window).status == .ok)
                #expect(await waitUntil { tab.selectedPaths.count == 4 })
                await harness.close()
            }

            /// In the Viewer view it goes to the window, as from the menu: with one file shown, its text; with nothing
            /// selected, every item.
            @Test func selectAllCommandInTheViewerSelectsWhatIsInFront() async throws {
                let harness = try ExplorerHarness.windowless()
                try "words\n".write(to: harness.folder.appending("w.txt"), atomically: true, encoding: .utf8)
                let tab = try await harness.open()
                let window = try #require(tab.window)
                tab.perform(.refreshOrApplySearchSort)
                let text = try #require(
                    await waitUntil { tab.content.entries.contains { $0.name == "w.txt" } }
                        ? tab.content.entries.first { $0.name == "w.txt" }?.path : nil)
                tab.content.select(paths: [text])
                tab.perform(.viewAsViewer)
                let viewer = try #require(tab.viewerInView)
                #expect(await waitUntil { viewer.path == text && viewer.textView.string == "words\n" })
                tab.focusPane(tab.activePane)
                #expect(AutomationCommands.run("editSelectAll", controller: tab, window: window).status == .ok)
                #expect(viewer.textView.selectedRange() == NSRange(location: 0, length: 6))
                #expect(tab.selectedPaths == [text])
                tab.perform(.deselectAll)
                #expect(await waitUntil { viewer.showsNothing })
                #expect(AutomationCommands.run("editSelectAll", controller: tab, window: window).status == .ok)
                #expect(await waitUntil { tab.selectedPaths.count == tab.content.entries.count })
                await harness.close()
            }
        }
    }
#endif
