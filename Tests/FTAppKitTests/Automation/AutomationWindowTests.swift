// The capture automation's steps on an explorer window that is never shown: commands go to the window's own handler,
// and a shared preference with no handler of its own goes out as Settings sends it
#if DEBUG
    import AppKit
    import FTFoundation
    import Testing

    @testable import FTAppKit

    extension ExplorerWindowlessTests {
        @MainActor
        @Suite struct AutomationWindowTests {
            @Test func commandsGoToTheWindowsOwnHandler() async throws {
                let harness = try ExplorerHarness.windowless()
                let tab = try await harness.open()
                let window = try #require(tab.window)
                #expect(AutomationCommands.run("viewAsIcons", controller: tab, window: window).status == .ok)
                #expect(tab.viewMode == .icons)
                #expect(AutomationCommands.run("viewAsDetails", controller: tab, window: window).status == .ok)
                #expect(tab.viewMode == .details)
                let open = tab.panels.propertiesOpen
                #expect(AutomationCommands.run("toggleInfoPanel", controller: tab, window: window).status == .ok)
                #expect(tab.panels.propertiesOpen == !open)
                // The zoom commands are the system's here; an unknown id is an error.
                #expect(AutomationCommands.run("zoomIn", controller: tab, window: window).status == .unsupported)
                #expect(AutomationCommands.run("explode", controller: tab, window: window).status == .failed)
                await harness.close()
            }

            @Test func sharedPreferencesWithoutAHandlerGoOutAsSettingsSendsThem() async throws {
                let harness = try ExplorerHarness.windowless()
                let tab = try await harness.open()
                let window = try #require(tab.window)
                #expect(tab.preferences.returnKeyAction == .rename)
                func apply(_ prefs: [String: Scenario.PrefValue]) -> AutomationRunner.Outcome {
                    AutomationPrefs.apply(prefs, context: .init(controller: tab, window: window, prefs: prefs))
                }
                #expect(!AutomationPrefs.hasHandler(.returnKeyAction))
                #expect(apply(["returnKeyAction": .string("open")]).status == .ok)
                #expect(tab.preferences.returnKeyAction == .viewer)
                // A window session key has no handler: it is only seeded before launch.
                #expect(!AutomationPrefs.hasHandler(.lastVisitedPath))
                let session = apply(["lastVisitedPath": .string("/")])
                #expect(session.status == .partial)
                #expect(session.message == "unsupported: lastVisitedPath")
                await harness.close()
            }

            // A filter's matching goes to the panes already open, which keep their own once open, and to the app's
            // preference for those opened later
            @Test func filterMatchingGoesToTheOpenPanes() async throws {
                let harness = try ExplorerHarness.windowless()
                let tab = try await harness.open()
                let window = try #require(tab.window)
                func apply(_ prefs: [String: Scenario.PrefValue]) -> AutomationRunner.Outcome {
                    AutomationPrefs.apply(prefs, context: .init(controller: tab, window: window, prefs: prefs))
                }
                #expect(tab.panes.allSatisfy { $0.content.filterMode == .fuzzy })
                #expect(apply(["listFilterMatch": .string("contains")]).status == .ok)
                #expect(tab.preferences.listFilterMatch == .contains)
                #expect(tab.panes.allSatisfy { $0.content.filterMode == .contains })
                #expect(apply(["listFilterMatch": .string("loose")]).status == .failed)
                await harness.close()
            }

            // A field being edited is where the drag goes, and it takes no files.
            @Test func aFieldBeingEditedIsWhereAFileDragGoes() async throws {
                let harness = try ExplorerHarness.windowless()
                let tab = try await harness.open()
                let window = try #require(tab.window)
                let field = try #require(tab.searchField)
                let urls = [URL(fileURLWithPath: "/tmp/outside/a.txt")]

                #expect(window.makeFirstResponder(field))
                let editor = try #require(field.currentEditor())
                #expect(editor is FileRefusingFieldEditor)
                let name = String(describing: type(of: editor))
                let result = await AutomationDrag.playFiles(urls, over: field, refused: true, hold: false)
                #expect(result == .refused(by: name))
                #expect(field.stringValue.isEmpty)

                // A drop that gets there anyway types nothing.
                let info = AutomationDraggingInfo(urls: urls, location: .zero, window: window)
                defer { info.draggingPasteboard.releaseGlobally() }
                #expect(!editor.performDragOperation(info))
                #expect(field.stringValue.isEmpty)
                // Other drags it leaves alone.
                #expect(FileRefusingFieldEditor.carriesFiles(info.draggingPasteboard))
                info.draggingPasteboard.clearContents()
                info.draggingPasteboard.setString("typed", forType: .string)
                #expect(!FileRefusingFieldEditor.carriesFiles(info.draggingPasteboard))
                await harness.close()
            }
        }
    }
#endif
