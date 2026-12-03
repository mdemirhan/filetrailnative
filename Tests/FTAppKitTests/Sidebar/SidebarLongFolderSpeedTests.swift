// The folder tree drawn while a folder of 3,000 is walked with the arrow keys, timed by the CPU the main thread spends
import AppKit
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

@MainActor
struct SidebarLongFolderSpeedTests {
    private static let names = (0..<3_000).map { String(format: "project-%04d", $0) }

    /// Each arrow opens the next folder of a folder of 3,000 and draws the tree again, the folders stepped on drawn as
    /// the folder on screen is until the tree tidies. The time each step takes stays the same however many steps came
    /// before it: it grew with each (0.4 s at first, over 1 s after thirty steps in a debug build), as every subfolder
    /// was held against every folder stepped on. With long folders shortened and without.
    @Test(arguments: [true, false])
    func walkingAFolderOf3000WithTheArrowsStaysQuick(shortens: Bool) async {
        let huge = BehaviourRig.path("huge")
        let rig = BehaviourRig(shortens: shortens, more: [huge: Self.names])
        await rig.show("huge/project-1500")
        #expect(rig.isSelected("huge/project-1500"))
        var steps: [Double] = []
        for _ in 0..<40 {
            // ↓, and on "N more" →, which shows its folders and goes on to the first, as a person walks through.
            let code: UInt16 = rig.model.selected?.isMore == true ? 124 : 125
            let event = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)!
            // The key's own work: the row chosen, its folder asked for, the tree shaped and drawn again.
            let (_, seconds) = CPUTime.measureThread { rig.controller.sidebarList(rig.tree, keyDown: event) }
            steps.append(seconds)
            await rig.deliver()
        }
        // Forty steps on, the last one or two given to "N more".
        let reached = rig.model.selected?.filesystemPath.flatMap {
            Self.names.firstIndex(of: ($0 as NSString).lastPathComponent)
        }
        #expect((1_538...1_540).contains(reached ?? 0), "\(rig.model.selected?.rawValue ?? "none")")
        #expect(rig.model.holdsTidy)
        let first = steps.prefix(10).reduce(0, +)
        let last = steps.suffix(10).reduce(0, +)
        // The last ten steps take about as long as the first ten, not three times as long or more.
        #expect(last < first * 2 + 0.05, "first ten \(first) s, last ten \(last) s")
        #expect(steps.reduce(0, +) < 2, "\(steps.reduce(0, +)) s")
    }
}
