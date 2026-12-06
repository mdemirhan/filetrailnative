#if DEBUG
    import AppKit

    /// Synthesized mouse events, delivered through `NSApp`: no Accessibility permission is needed, and the
    /// app doesn't have to be frontmost.
    @MainActor
    enum MouseEvents {
        /// The window a press lands on is key first, with the app in front: the first click on a window not in front
        /// only brings it forward (`FirstClickGate`). One whose sheet or popover has the keyboard stays as it is.
        static func comeForward(_ window: NSWindow) {
            guard !window.isKeyWindow, window.attachedSheet == nil, NSApp.keyWindow?.parent !== window,
                NSApp.modalWindow == nil
            else { return }
            AutomationFocus.activate()
            window.makeKeyAndOrderFront(nil)
        }

        /// The views the pointer is over now, as far as a scenario has moved it.
        private static var hovered: [NSView] = []

        /// The pointer moves to `point`: this moves no real pointer, but the views whose tracking areas it leaves and
        /// enters are told, as they are with a real pointer, which stays where it clicked. Tracking areas go by the
        /// pointer alone, whatever lies over them.
        static func movePointer(to point: NSPoint, in window: NSWindow) {
            guard let frameView = window.contentView?.superview else { return }
            var under: [NSView] = []
            collectTracking(in: frameView, at: point, into: &under)
            for view in hovered where !under.contains(where: { $0 === view }) {
                if let event = crossing(.mouseExited, at: point, in: view.window ?? window) {
                    view.mouseExited(with: event)
                }
            }
            for view in under where !hovered.contains(where: { $0 === view }) {
                if let event = crossing(.mouseEntered, at: point, in: window) { view.mouseEntered(with: event) }
            }
            hovered = under
        }

        private static func collectTracking(in view: NSView, at point: NSPoint, into under: inout [NSView]) {
            guard !view.isHidden else { return }
            let local = view.convert(point, from: nil)
            guard view.bounds.contains(local) else { return }
            let tracks = view.trackingAreas.contains { area in
                area.options.contains(.mouseEnteredAndExited) && area.owner === view
                    && (area.options.contains(.inVisibleRect) || area.rect.contains(local))
            }
            if tracks { under.append(view) }
            for subview in view.subviews { collectTracking(in: subview, at: point, into: &under) }
        }

        private static func crossing(_ type: NSEvent.EventType, at point: NSPoint, in window: NSWindow) -> NSEvent? {
            NSEvent.enterExitEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)
        }

        /// The center of a view, in its window's base coordinates; for a button that takes a click on part of its frame
        /// only (a checkbox laid out wider than its box and title), the middle of that part, where a user's click lands.
        static func center(of view: NSView) -> NSPoint {
            let bounds = view.bounds
            let rect = view.convert(bounds, to: nil)
            let middle = NSPoint(x: rect.midX, y: rect.midY)
            guard let button = view as? NSButton, let cell = button.cell, let window = view.window,
                let probe = event(.leftMouseDown, at: middle, in: window),
                cell.hitTest(for: probe, in: bounds, of: button).isEmpty
            else { return middle }
            let drawn = min(bounds.width, ceil(cell.cellSize.width))
            let x =
                button.userInterfaceLayoutDirection == .rightToLeft ? bounds.maxX - drawn / 2 : bounds.minX + drawn / 2
            return view.convert(NSPoint(x: x, y: bounds.midY), to: nil)
        }

        static func event(
            _ type: NSEvent.EventType, at point: NSPoint, in window: NSWindow, clickCount: Int = 1,
            modifiers: NSEvent.ModifierFlags = []
        ) -> NSEvent? {
            NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: modifiers, timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: clickCount,
                pressure: type == .leftMouseUp || type == .rightMouseUp ? 0 : 1)
        }

        /// The down and up events of `count` left clicks: the second pair has a click count of 2, as a
        /// double click does.
        static func clicks(
            at point: NSPoint, in window: NSWindow, count: Int, modifiers: NSEvent.ModifierFlags
        ) -> [(down: NSEvent, up: NSEvent)] {
            (1...max(1, count)).compactMap { number in
                guard let down = event(.leftMouseDown, at: point, in: window, clickCount: number, modifiers: modifiers),
                    let up = event(.leftMouseUp, at: point, in: window, clickCount: number, modifiers: modifiers)
                else { return nil }
                return (down, up)
            }
        }

        /// Clicks: each mouse-up is queued before its mouse-down is sent, so a view that tracks the mouse
        /// in a loop of its own (a table row, a button) finds it there and the loop ends.
        static func click(
            at point: NSPoint, in window: NSWindow, count: Int, modifiers: NSEvent.ModifierFlags
        ) async -> Bool {
            let pairs = clicks(at: point, in: window, count: count, modifiers: modifiers)
            guard pairs.count == max(1, count) else { return false }
            comeForward(window)
            movePointer(to: point, in: window)
            for (down, up) in pairs {
                NSApp.postEvent(up, atStart: false)
                NSApp.sendEvent(down)
                // Lets the run loop take the queued mouse-up if the view didn't.
                try? await Task.sleep(for: .milliseconds(30))
            }
            return true
        }

        /// A press held for a while, then released. Both go through the event queue: a view tracking the
        /// press runs its own loop, and the main queue (this task) still runs inside it, so the release
        /// arrives on time.
        static func press(
            at point: NSPoint, in window: NSWindow, holdMilliseconds: Int, modifiers: NSEvent.ModifierFlags
        ) async -> Bool {
            guard let down = event(.leftMouseDown, at: point, in: window, modifiers: modifiers) else { return false }
            comeForward(window)
            movePointer(to: point, in: window)
            NSApp.postEvent(down, atStart: false)
            try? await Task.sleep(for: .milliseconds(holdMilliseconds))
            guard let up = event(.leftMouseUp, at: point, in: window, modifiers: modifiers) else { return false }
            NSApp.postEvent(up, atStart: false)
            try? await Task.sleep(for: .milliseconds(50))
            return true
        }

        /// A press, a drag in steps, and a release. A view that starts a native drag session (`NSDraggingSession`)
        /// can't be driven this way: the window server runs that session, not these events.
        /// A drag held at `end` while `whileHeld` runs off the main thread, as the view's own tracking loop has the main
        /// thread until the mouse goes up.
        static func drag(
            from start: NSPoint, to end: NSPoint, in window: NSWindow, whileHeld: @escaping @Sendable () -> Void
        ) async -> Bool {
            guard let down = event(.leftMouseDown, at: start, in: window, modifiers: []),
                let up = event(.leftMouseUp, at: end, in: window, modifiers: [])
            else { return false }
            comeForward(window)
            movePointer(to: start, in: window)
            for step in 1...8 {
                let fraction = Double(step) / 8
                let point = NSPoint(
                    x: start.x + (end.x - start.x) * fraction, y: start.y + (end.y - start.y) * fraction)
                if let move = event(.leftMouseDragged, at: point, in: window, modifiers: []) {
                    NSApp.postEvent(move, atStart: false)
                }
            }
            nonisolated(unsafe) let release = up
            let app = NSApp
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) {
                whileHeld()
                // Off the main thread, which the tracking loop holds and which serves no queue meanwhile; postEvent may
                // be called from any thread. A nil `atStart` is NO.
                _ = app?.perform(#selector(NSApplication.postEvent(_:atStart:)), with: release, with: nil)
            }
            NSApp.sendEvent(down)
            return true
        }

        /// A drag that takes `milliseconds`, a step every frame of a 60 Hz display, each step handled before the next
        /// is sent, then held a moment at its end before the release: as a hand drags, so what follows the pointer
        /// over time (a picture moved while the drag is past its edge) is seen.
        static func drag(
            from start: NSPoint, to end: NSPoint, in window: NSWindow, modifiers: NSEvent.ModifierFlags,
            milliseconds: Int
        ) async -> Bool {
            guard let down = event(.leftMouseDown, at: start, in: window, modifiers: modifiers),
                let up = event(.leftMouseUp, at: end, in: window, modifiers: modifiers)
            else { return false }
            comeForward(window)
            movePointer(to: start, in: window)
            NSApp.sendEvent(down)
            let steps = max(2, milliseconds / 16)
            for step in 1...steps {
                let fraction = Double(step) / Double(steps)
                let point = NSPoint(
                    x: start.x + (end.x - start.x) * fraction, y: start.y + (end.y - start.y) * fraction)
                guard let move = event(.leftMouseDragged, at: point, in: window, modifiers: modifiers) else {
                    return false
                }
                NSApp.sendEvent(move)
                try? await Task.sleep(for: .milliseconds(16))
            }
            try? await Task.sleep(for: .milliseconds(300))
            NSApp.sendEvent(up)
            movePointer(to: end, in: window)
            return true
        }

        static func drag(
            from start: NSPoint, to end: NSPoint, in window: NSWindow, modifiers: NSEvent.ModifierFlags
        ) async -> Bool {
            guard let down = event(.leftMouseDown, at: start, in: window, modifiers: modifiers),
                let up = event(.leftMouseUp, at: end, in: window, modifiers: modifiers)
            else { return false }
            let steps = 8
            var moves: [NSEvent] = []
            for step in 1...steps {
                let fraction = Double(step) / Double(steps)
                let point = NSPoint(
                    x: start.x + (end.x - start.x) * fraction, y: start.y + (end.y - start.y) * fraction)
                if let move = event(.leftMouseDragged, at: point, in: window, modifiers: modifiers) {
                    moves.append(move)
                }
            }
            comeForward(window)
            movePointer(to: start, in: window)
            for move in moves { NSApp.postEvent(move, atStart: false) }
            NSApp.postEvent(up, atStart: false)
            NSApp.sendEvent(down)
            try? await Task.sleep(for: .milliseconds(60))
            movePointer(to: end, in: window)
            return true
        }
    }
#endif
