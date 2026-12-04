// The filter bar: it takes its room over the list, which starts under it, its mode menu switches how typing finds
// names, a press on it makes its pane the active one, it says when nothing matches, and in a narrow pane it gives
// way a step at a time without drawing anything over anything else
import AppKit
import FTFileSystem
import FTFoundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct FilterBarTests {
        @Test func theListStartsUnderTheBarWhileItShows() async throws {
            let harness = try ExplorerHarness.windowless()
            let path = try harness.makeFolder(named: "Many", files: 30).path
            let tab = try await harness.open(path)
            #expect(await waitUntil { tab.content.entries.count == 30 })
            let container = tab.content.container
            container.frame = NSRect(x: 0, y: 0, width: 600, height: 400)
            container.layoutSubtreeIfNeeded()
            let pane = try #require(container.paneView)
            #expect(pane.frame.height == 400)

            tab.content.applyFilterKey(.type("0"))
            let bar = container.filterBar
            #expect(bar.isShowingFilter)
            // At once, not at the next layout: the selection is brought into view in the list's new height.
            let height = ListFilterBarView.height
            #expect(bar.frame == NSRect(x: 0, y: 0, width: 600, height: height))
            #expect(pane.frame.minY == bar.frame.maxY)
            #expect(pane.frame.maxY == 400)
            #expect(container.stateView.frame.minY >= bar.frame.maxY)

            tab.content.applyFilterKey(.clear)
            #expect(!bar.isShowingFilter)
            #expect(bar.isHidden)
            #expect(pane.frame.height == 400)
            await harness.close()
        }

        @Test func theModeMenuSwitchesHowTypingFindsNamesAndWhatViewsOpenedLaterStartWith() async throws {
            let harness = try ExplorerHarness.windowless()
            let path = try harness.makeFolder(named: "Many", files: 30).path
            let tab = try await harness.open(path)
            #expect(await waitUntil { tab.content.entries.count == 30 })
            #expect(tab.preferences.listFilterMatch == .fuzzy)
            // "-02": items 020 to 029 have it side by side; 002, 012 and the rest have its letters in order.
            for letter in "-02" { tab.content.applyFilterKey(.type(String(letter))) }
            let bar = tab.content.container.filterBar
            bar.layoutSubtreeIfNeeded()
            #expect(bar.modes.title == "Fuzzy")
            #expect(bar.modeMenu().items.map(\.state) == [.on, .off])
            let fuzzy = tab.content.entries.count

            // The mode shown, chosen again, changes nothing.
            bar.chooseMode(.fuzzy)
            #expect(tab.content.filterMode == .fuzzy)
            #expect(tab.content.entries.count == fuzzy)

            bar.chooseMode(.contains)
            #expect(tab.preferences.listFilterMatch == .contains)
            #expect(tab.content.filterMode == .contains)
            #expect(bar.modes.title == "Contains")
            #expect(bar.modeMenu().items.map(\.state) == [.off, .on])
            #expect(tab.content.entries.count == 10)
            #expect(fuzzy > 10)
            #expect(tab.content.entries.allSatisfy { $0.name.contains("-02") })

            bar.chooseMode(.fuzzy)
            #expect(tab.preferences.listFilterMatch == .fuzzy)
            #expect(tab.content.entries.count == fuzzy)
            await harness.close()
        }

        // A press on the bar of the pane that isn't active, or on one of its buttons, makes that pane the active
        // one, as a press on its list or its other bars does: what the button changes is then in the pane being used.
        @Test func aPressOnTheBarMakesItsPaneTheActiveOne() async throws {
            let harness = try ExplorerHarness.windowless()
            let path = try harness.makeFolder(named: "Many", files: 30).path
            let tab = try await harness.open(path)
            #expect(await waitUntil { tab.content.entries.count == 30 })
            let left = tab.activePane
            let right = tab.openSecondPane(at: harness.folder.path)
            #expect(await waitUntil { right.loaded && right.hasShownFolder && !right.isNavigating })
            harness.layout(tab)
            left.content.applyFilterKey(.type("0"))
            let bar = left.content.container.filterBar
            #expect(bar.isShowingFilter)

            tab.focusPane(right)
            _ = bar.add.sendAction(bar.add.action, to: bar.add.target)
            #expect(tab.activePane === left)
            #expect(left.content.paneFilters.names.count == 1)

            tab.focusPane(right)
            bar.clear.perform()
            #expect(tab.activePane === left)
            #expect(!left.content.paneFilters.hasChoices)

            tab.focusPane(right)
            let event = try #require(
                NSEvent.mouseEvent(
                    with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
                    windowNumber: tab.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 1,
                    pressure: 1))
            bar.mouseDown(with: event)
            #expect(tab.activePane === left)

            // The bar's close button hides it, as Hide Filters does.
            _ = bar.close.sendAction(bar.close.action, to: bar.close.target)
            #expect(!left.content.paneFilters.isShown)
            #expect(!bar.isShowingFilter)
            await harness.close()
        }

        @Test func theBarTurnsRedWhenNothingMatchesAndGoesWithTheName() async throws {
            let harness = try ExplorerHarness.windowless()
            let path = try harness.makeFolder(named: "Few", files: 5).path
            let tab = try await harness.open(path)
            #expect(await waitUntil { tab.content.entries.count == 5 })
            let bar = tab.content.container.filterBar
            tab.content.applyFilterKey(.type("0"))
            #expect(!bar.nothingMatches)
            #expect(bar.edgeColor == tab.content.theme.accent.border)
            tab.content.applyFilterKey(.type("zq"))
            #expect(tab.content.entries.isEmpty)
            #expect(bar.nothingMatches)
            #expect(bar.edgeColor == tab.content.theme.palette.danger)
            tab.content.applyFilterKey(.clear)
            #expect(!bar.isShowingFilter)
            #expect(!bar.nothingMatches)
            await harness.close()
        }

        // MARK: Room

        /// A bar with a name typed, a name added and a value chosen in each menu, laid out `width` wide.
        private func fullBar(width: CGFloat) -> ListFilterBarView {
            let bar = ListFilterBarView(frame: NSRect(x: 0, y: 0, width: width, height: ListFilterBarView.height))
            var state = FilterBarState()
            state.query = "img"
            state.shown = 12
            state.total = 340
            state.filters = PaneFilters(
                isShown: true, names: [NameFilter(text: "edit", mode: .contains)],
                chosen: [
                    .tags: [FilterValue.tag("Green").id], .category: [FilterValue.category(.pictures).id],
                    .fileExtension: [FilterValue.fileExtension("cr3").id], .rating: [FilterValue.rating(atLeast: 3).id],
                ])
            let titles = [
                FilterValue.tag("Green").id: "Green", FilterValue.category(.pictures).id: "Pictures",
                FilterValue.fileExtension("cr3").id: "cr3",
                FilterValue.rating(atLeast: 3).id: FilterValue.rating(atLeast: 3).title,
            ]
            state.title = { titles[$0] }
            bar.show(true, state: state, theme: AppearanceModel.shared.theme)
            bar.layoutSubtreeIfNeeded()
            return bar
        }

        private func shownControls(_ bar: ListFilterBarView) -> [NSView] {
            bar.subviews.filter { !$0.isHidden && $0.frame.width > 0 && ($0 is NSControl || $0 is NSTextField) }
        }

        @Test func atEveryWidthNothingOverlapsAndEverythingIsInside() {
            for width in stride(from: CGFloat(320), through: 1400, by: 20) {
                let bar = fullBar(width: width)
                let controls = shownControls(bar)
                for control in controls {
                    #expect(control.frame.minX >= 0 && control.frame.maxX <= width, "\(control) at \(width)")
                }
                for (index, one) in controls.enumerated() {
                    for other in controls[(index + 1)...] {
                        #expect(!one.frame.intersects(other.frame), "\(one) and \(other) at \(width)")
                    }
                }
                // Clear and the close button always stay.
                #expect(!bar.clear.isHidden && !bar.close.isHidden)
            }
        }

        // The menus leave one at a time from the right end as the bar narrows, as the toolbar's items do, never all
        // at once: each narrower width has as many or one more in the » menu.
        @Test func theMenusLeaveOneAtATimeFromTheRightEnd() {
            var previous = 0
            var seen: Set<Int> = []
            for width in stride(from: CGFloat(1400), through: 320, by: -4) {
                let bar = fullBar(width: width)
                let count = bar.overflowed.count
                #expect(count >= previous && count <= previous + 1, "at \(width)")
                previous = count
                seen.insert(count)
                if count > 0 {
                    #expect(!bar.overflow.isHidden)
                    // The last ones go first.
                    let expected: [ListFilterBarView.OverflowItem] =
                        Array(([.names] + FilterGroup.allCases.map { .group($0) }).suffix(count))
                    #expect(bar.overflowed == expected)
                }
            }
            #expect(seen == Set(0...FilterGroup.allCases.count + 1))
        }

        @Test func wideBarsSayTheMostAndTheMenusSayTheirTitles() {
            let bar = fullBar(width: 1400)
            #expect(bar.stage == ListFilterBarView.Stage())
            #expect(bar.groupButtons[.date]?.title == "Date")
            #expect(bar.groupButtons[.tags]?.title == "Green")
            #expect(bar.groupButtons[.category]?.title == "Pictures")
            #expect(bar.groupButtons[.fileExtension]?.title == "cr3")
            #expect(bar.names.title == "“edit”")
            // A menu with something chosen is highlighted; one without isn't.
            #expect(bar.groupButtons[.tags]?.state == .on)
            #expect(bar.groupButtons[.date]?.state == .off)
        }

        @Test func clearIsAlwaysThereAndDimmedWithNothingToClear() {
            let bar = ListFilterBarView(frame: NSRect(x: 0, y: 0, width: 800, height: ListFilterBarView.height))
            bar.show(true, state: FilterBarState(), theme: AppearanceModel.shared.theme)
            bar.layoutSubtreeIfNeeded()
            #expect(!bar.clear.isHidden)
            #expect(!bar.clear.isEnabled)
            let full = fullBar(width: 800)
            #expect(full.clear.isEnabled)
            // Where Clear is doesn't change with what is chosen.
            #expect(abs(full.clear.frame.maxX - bar.clear.frame.maxX) < 0.5)
        }
    }
}
