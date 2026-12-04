#if DEBUG
    // The viewer's pointer and Z's key in a scenario, for trying Z at the pointer and held by hand
    import AppKit
    import FTFoundation

    extension AutomationRunner {
        /// When the last `viewerZoomDown` was sent, for its `viewerZoomUp`.
        @MainActor private static var zoomDownAt: TimeInterval = 0
        /// Each picture as it was last shown fitted, in the window, by its place among the pictures shown: what a
        /// pointer's shares are of while it is zoomed.
        @MainActor private static var fitted: [Int: NSRect] = [:]

        /// `viewerPointer`, `viewerZoomDown` and `viewerZoomUp`, over the active pane's viewer.
        func viewerZoomStep(_ step: Scenario.Step, window: NSWindow) -> Outcome {
            guard let controller = currentController, let viewer = controller.activePane.viewer else {
                return Outcome(.failed, "no viewer in the active pane")
            }
            switch step {
            case .viewerPointer(let picture, let x, let y):
                let pictures = viewer.pictures
                let slots =
                    pictures.isSurveying ? pictures.surveyShown : [pictures.main, pictures.candidate]
                guard slots.indices.contains(picture) else { return Outcome(.failed, "no picture \(picture)") }
                let view = slots[picture].imageView
                if view.fit != .none, let canvas = view.documentView {
                    Self.fitted[picture] = canvas.convert(canvas.bounds, to: nil)
                }
                guard let frame = Self.fitted[picture] else {
                    return Outcome(.failed, "picture \(picture) never fitted")
                }
                let point = NSPoint(x: frame.minX + frame.width * x, y: frame.maxY - frame.height * y)
                pictures.pointer = { point }
                guard
                    let event = NSEvent.mouseEvent(
                        with: .mouseMoved, location: point, modifierFlags: [], timestamp: 0,
                        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0)
                else { return Outcome(.failed, "no event") }
                viewer.view.mouseMoved(with: event)
                return Outcome(.ok)
            case .viewerZoomDown:
                Self.zoomDownAt = ProcessInfo.processInfo.systemUptime
                guard let event = zoomKey(.keyDown, at: Self.zoomDownAt, window: window) else {
                    return Outcome(.failed, "no event")
                }
                window.sendEvent(event)
                return Outcome(.ok)
            case .viewerZoomUp(let held):
                let time = Self.zoomDownAt + (held ? NSEvent.keyRepeatDelay + 0.2 : 0.05)
                guard let event = zoomKey(.keyUp, at: time, window: window) else { return Outcome(.failed, "no event") }
                controller.viewerKeyUp(event)
                return Outcome(.ok)
            default:
                return Outcome(.failed, "not a viewer step")
            }
        }

        private func zoomKey(_ type: NSEvent.EventType, at time: TimeInterval, window: NSWindow) -> NSEvent? {
            NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: [], timestamp: time, windowNumber: window.windowNumber,
                context: nil, characters: "z", charactersIgnoringModifiers: "z", isARepeat: false, keyCode: 6)
        }
    }
#endif
