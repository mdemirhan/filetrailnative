// What the pane shows at each frame while the Viewer view opens: the scenario's `viewerOpening` step
#if DEBUG
    import AppKit
    import QuartzCore

    /// Opens the selection in the Viewer view, as Space does, and notes at each frame the display draws what the pane
    /// holds: the List still, or the viewer's body, background, picture, bar, status and filmstrip. Consecutive frames
    /// that hold the same are one look; a one-shot opening is one look after the List.
    @MainActor
    final class ViewerOpeningProbe: NSObject {
        private struct Frame {
            let ms: Double
            let state: String
        }

        private var frames: [Frame] = []
        private let began = ContinuousClock.now
        private let read: () -> String
        private weak var root: NSView?

        private init(root: NSView, read: @escaping () -> String) {
            self.root = root
            self.read = read
        }

        private var elapsedMs: Double { Self.ms(ContinuousClock.now - began) }

        /// Read as laid out: the layout AppKit does before this frame's commit is done now, so the frame noted is the one
        /// drawn.
        @objc private func tick(_ link: CADisplayLink) {
            root?.layoutSubtreeIfNeeded()
            frames.append(Frame(ms: elapsedMs, state: read()))
        }

        static func run(
            controller: MainWindowController, window: NSWindow, milliseconds: Int, file: URL
        ) async -> AutomationRunner.Outcome {
            let pane = controller.activePane
            guard pane.shownViewMode != .viewer, let root = window.contentView else {
                return AutomationRunner.Outcome(.failed, "the pane shows the Viewer already")
            }
            let probe = ViewerOpeningProbe(root: root) {
                pane.content.viewerPane.map { $0.viewer.probeState } ?? "the folder's view (\(pane.shownViewMode))"
            }
            let link = root.displayLink(target: probe, selector: #selector(tick(_:)))
            link.add(to: .main, forMode: .common)
            // A few frames of the view before.
            try? await Task.sleep(for: .milliseconds(100))
            // Made ahead or not, the opening is another one: the report says which.
            let madeAhead = controller.keptViewerPane(of: pane) != nil
            let pressedAt = probe.elapsedMs
            controller.viewFile()
            let pressTook = probe.elapsedMs - pressedAt
            try? await Task.sleep(for: .milliseconds(milliseconds))
            link.invalidate()
            _ = await controller.closeViewer(in: pane)

            // The looks after the press: frames in a row that held the same.
            let after = probe.frames.filter { $0.ms > pressedAt }
            var looks: [(first: Frame, count: Int)] = []
            for frame in after {
                if let last = looks.last, last.first.state == frame.state {
                    looks[looks.count - 1].count += 1
                } else {
                    looks.append((frame, 1))
                }
            }
            let firstMs = (after.first?.ms ?? pressedAt) - pressedAt
            var longestGap = 0.0
            for (previous, next) in zip(after, after.dropFirst()) {
                longestGap = max(longestGap, next.ms - previous.ms)
            }
            let settledMs = (looks.last?.first.ms ?? pressedAt) - pressedAt
            var lines = [
                "viewer made before the press: \(madeAhead ? "yes" : "no")",
                String(
                    format:
                        "press took %.1f ms of the main thread; %d frames after it; longest gap between frames %.1f ms",
                    pressTook, after.count, longestGap),
                String(
                    format: "first frame after the press at +%.1f ms; %d looks after it; the last from +%.1f ms",
                    firstMs,
                    looks.count, settledMs),
                "",
            ]
            if let before = probe.frames.last(where: { $0.ms <= pressedAt }) {
                lines.append("before: \(before.state)")
            }
            for (index, look) in looks.enumerated() {
                lines.append(
                    String(
                        format: "look %d at +%.1f ms, %d frame(s): ", index + 1, look.first.ms - pressedAt, look.count)
                        + look.first.state)
            }
            let text = lines.joined(separator: "\n") + "\n"
            do {
                try text.write(to: file, atomically: true, encoding: .utf8)
            } catch {
                return AutomationRunner.Outcome(.failed, "couldn't write \(file.lastPathComponent)")
            }
            return AutomationRunner.Outcome(
                .ok,
                String(
                    format:
                        "first frame +%.1f ms, %d looks, last at +%.1f ms, press %.1f ms, longest frame gap %.1f ms",
                    firstMs, looks.count, settledMs, pressTook, longestGap))
        }

        private static func ms(_ duration: Duration) -> Double {
            let parts = duration.components
            return Double(parts.seconds) * 1000 + Double(parts.attoseconds) / 1e15
        }

        static func hex(_ color: NSColor?) -> String {
            guard let rgb = color?.usingColorSpace(.sRGB) else { return "none" }
            return String(
                format: "#%02X%02X%02X/%.2f", Int(rgb.redComponent * 255), Int(rgb.greenComponent * 255),
                Int(rgb.blueComponent * 255), rgb.alphaComponent)
        }

        /// To a tenth of a point: a picture fitted again at the same place differs from itself by a hair (669.99999…
        /// against 670.00000…), which whole points would note as a move of a point.
        static func rect(_ rect: NSRect) -> String {
            String(format: "(%.1f,%.1f %.1fx%.1f)", rect.minX, rect.minY, rect.width, rect.height)
        }
    }
#endif
