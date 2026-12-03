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
    /// the folder on screen is until the tree tidies. Timed here is the key's own work, with long folders shortened
    /// and without: in a debug build it took 55 ms a step at first and 150 ms after forty (shortened), and 70 ms a step
    /// (not), where it now takes 15 and 22 ms, the same at the fortieth step as at the first. Each subfolder was held
    /// against every folder stepped on, and paths and row ids were compared as strings; how a long folder's run is
    /// worked out with hundreds of folders shown is timed on its own in `TreeTidyTests`.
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
        func median(_ values: ArraySlice<Double>) -> Double { values.sorted()[values.count / 2] }
        let early = median(steps[5..<15])
        let late = median(steps.suffix(10))
        // A step late in the walk takes about as long as one early on, not twice as long or more.
        #expect(late < early * 2 + 0.005, "early \(early) s, late \(late) s a step")
        // And each is quick: 15 to 22 ms here, where the strings compared took 55 to 150.
        #expect(median(steps[...]) < 0.05, "\(median(steps[...])) s a step")
    }
}
