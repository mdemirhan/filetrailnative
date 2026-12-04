// Checks the automation's hover: moving the pointer tells the views on a real tracking area that it enters and
// leaves
import AppKit
import Testing

@testable import FTAppKit

@MainActor
@Suite struct AutomationPointerTests {
    private final class Tracked: NSView {
        var crossings: [String] = []

        override init(frame: NSRect) {
            super.init(frame: frame)
            addTrackingArea(
                NSTrackingArea(
                    rect: .zero, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func mouseEntered(with event: NSEvent) { crossings.append("entered") }
        override func mouseExited(with event: NSEvent) { crossings.append("exited") }
    }

    // The clicked control shows its hover, and the one the pointer left doesn't.
    @Test func movingThePointerTellsTheViewsItEntersAndLeaves() throws {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled], backing: .buffered,
            defer: true)
        window.isReleasedWhenClosed = false
        let one = Tracked(frame: NSRect(x: 0, y: 0, width: 50, height: 50))
        let two = Tracked(frame: NSRect(x: 100, y: 0, width: 50, height: 50))
        let host = try #require(window.contentView)
        host.addSubview(one)
        host.addSubview(two)
        MouseEvents.movePointer(to: MouseEvents.center(of: one), in: window)
        #expect(one.crossings == ["entered"])
        #expect(two.crossings.isEmpty)
        MouseEvents.movePointer(to: MouseEvents.center(of: one), in: window)
        #expect(one.crossings == ["entered"])
        MouseEvents.movePointer(to: MouseEvents.center(of: two), in: window)
        #expect(one.crossings == ["entered", "exited"])
        #expect(two.crossings == ["entered"])
        MouseEvents.movePointer(to: NSPoint(x: 80, y: 80), in: window)
        #expect(two.crossings == ["entered", "exited"])
    }

    // A checkbox laid out wider than its box and title takes a click only there: its center for a click is the middle
    // of that part, at the left in a left-to-right layout and at the right in a right-to-left one, where the button
    // itself takes the click; any other view's is the middle of its frame.
    @Test(arguments: [NSUserInterfaceLayoutDirection.leftToRight, .rightToLeft])
    func aWideCheckboxIsClickedOnItsBoxAndTitle(_ direction: NSUserInterfaceLayoutDirection) throws {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 100), styleMask: [.titled], backing: .buffered,
            defer: true)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let host = try #require(window.contentView)
        let box = NSButton(checkboxWithTitle: "Fold", target: nil, action: nil)
        box.userInterfaceLayoutDirection = direction
        box.frame = NSRect(x: 20, y: 30, width: 300, height: 22)
        host.addSubview(box)
        let cell = try #require(box.cell)
        let drawn = ceil(cell.cellSize.width)
        #expect(drawn < 150)
        let point = MouseEvents.center(of: box)
        let inBox = box.convert(point, from: nil)
        let expected = direction == .rightToLeft ? box.bounds.maxX - drawn / 2 : box.bounds.minX + drawn / 2
        #expect(abs(inBox.x - expected) < 0.5 && abs(inBox.y - box.bounds.midY) < 0.5)
        let probe = try #require(MouseEvents.event(.leftMouseDown, at: point, in: window))
        #expect(!cell.hitTest(for: probe, in: box.bounds, of: box).isEmpty)
        // A plain view: the middle of its frame.
        let plain = NSView(frame: NSRect(x: 10, y: 10, width: 60, height: 20))
        host.addSubview(plain)
        #expect(plain.convert(MouseEvents.center(of: plain), from: nil) == NSPoint(x: 30, y: 10))
    }
}
