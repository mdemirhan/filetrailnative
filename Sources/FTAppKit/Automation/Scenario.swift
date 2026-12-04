#if DEBUG
    import FTFileSystem
    import FTFoundation
    import Foundation

    /// One UI state or flow to capture, as written in a scenario's JSON file. The app plays it through
    /// `--automation`.
    struct Scenario: Equatable, Sendable {
        var name: String
        /// The folder relative paths in `open` steps start from: absolute, `~/…`, or relative to the fixtures
        /// folder (`$FILETRAIL_DEV_CACHE/fixtures`, by default `~/Library/Caches/filetrail-dev/fixtures`).
        var root: String?
        var steps: [Step]

        /// A logical element of `tools/capture/elements.json`, narrowed to one of several by its text or
        /// its place (top to bottom, then left to right).
        struct ElementRef: Equatable, Sendable, CustomStringConvertible {
            var name: String
            var index: Int?
            var text: String?

            init(_ name: String, index: Int? = nil, text: String? = nil) {
                self.name = name
                self.index = index
                self.text = text
            }

            var description: String {
                var parts = [name]
                if let text { parts.append("“\(text)”") }
                if let index { parts.append("#\(index)") }
                return parts.joined(separator: " ")
            }
        }

        enum MouseButton: String, Equatable, Sendable {
            case left, right
        }

        enum Step: Equatable, Sendable {
            case window(width: Double, height: Double)
            /// Zooms the window to fill the screen, as the green button does.
            case maximize
            case prefs([String: PrefValue])
            case open(path: String)
            case select(names: [String])
            case key(key: String, modifiers: [String])
            /// With `queued`, the keys are put at the end of the app's queue at once, where keys typed faster than the
            /// app keeps up wait, and taken from it as the app gets to them; otherwise each is handled as it is sent.
            case type(text: String, queued: Bool)
            case command(id: String)
            case wait(milliseconds: Int)
            case snapshot(name: String)
            /// `holdMilliseconds` keeps the button down that long (a press and hold).
            case click(ElementRef, button: MouseButton, count: Int, modifiers: [String], holdMilliseconds: Int)
            case menu(path: [String])
            /// Roots the folder tree here, as Use as Tree Root does.
            case rootTree(path: String)
            /// Moves the divider between two panes to the given left-pane share (0.2 to 0.8).
            case paneSplit(share: Double)
            /// The window as the screen shows it, shadow included, for the README (`WindowShot`).
            case windowShot(name: String)
            /// `windowShot` in the middle of a marquee, between two points measured from the window's top left.
            case marqueeShot(start: NSPoint, end: NSPoint, name: String)
            case expectSheet(name: String)
            case newTab
            case selectTab(index: Int)
            case selectWindow(index: Int?, title: String?)
            /// Scrolls the folder's view by `distance` points (back when negative) over `milliseconds`, a step each frame;
            /// the step's message says how long the main thread took over the frames.
            case scroll(distance: Double, milliseconds: Int)
            /// Chooses the item titled `item` of the pop-up button `element`, as a click on it in its menu does: the
            /// menu itself is not shown, as its tracking loop would hold the run.
            case choose(ElementRef, item: String)
            /// Scrolls the folder tree to `top` points from its top, as a hand would.
            case scrollTree(top: Double)
            /// The wheel turned over the folder tree by `by` points (down when positive), as a trackpad sends it, and
            /// how far the rows moved on screen.
            case wheelTree(by: Double)
            /// Clicks the tree's row of `path` (`count` times; on its `part`: "row", "chevron" or "trail"), or a long
            /// folder's "N more" when `more` names its first folder's index. Fails when the row clicked moved on screen
            /// and `still` asks it not to.
            case clickTreeRow(path: String, part: String, count: Int, more: Int?, still: Bool)
            /// The pointer leaves the folder tree for the file list.
            case pointerOffTree
            /// The tree's rows as drawn, one a line in the step's message: its top, the name in the bar under it, then each row indented by depth,
            /// "▾" open, "▸" closed, "⊟" folded with its trail, "…" a "N more", "*" selected.
            case treeState
            /// The pointer over the picture `picture` the active pane's viewer shows (0 the select, 1 Compare's
            /// candidate, or Survey's pictures in order), at `x` and `y` shares across and down of the picture as it was
            /// last shown fitted, as the viewer is told of a pointer's move; the real pointer doesn't move.
            case viewerPointer(picture: Int, x: Double, y: Double)
            /// Z's key down over the viewer, as the system sends it.
            case viewerZoomDown
            /// Z's key let go: `held` past the key's repeat delay, or a tap.
            case viewerZoomUp(held: Bool)

            /// The step's name as written in the file.
            var kind: String {
                switch self {
                case .window: "window"
                case .maximize: "maximize"
                case .prefs: "prefs"
                case .open: "open"
                case .select: "select"
                case .key: "key"
                case .type: "type"
                case .command: "command"
                case .wait: "wait"
                case .snapshot: "snapshot"
                case .rootTree: "rootTree"
                case .paneSplit: "paneSplit"
                case .windowShot: "windowShot"
                case .marqueeShot: "marqueeShot"
                case .click: "click"
                case .menu: "menu"
                case .expectSheet: "expectSheet"
                case .newTab: "newTab"
                case .selectTab: "selectTab"
                case .selectWindow: "selectWindow"
                case .scroll: "scroll"
                case .choose: "choose"
                case .scrollTree: "scrollTree"
                case .wheelTree: "wheelTree"
                case .clickTreeRow: "clickTreeRow"
                case .pointerOffTree: "pointerOffTree"
                case .treeState: "treeState"
                case .viewerPointer: "viewerPointer"
                case .viewerZoomDown: "viewerZoomDown"
                case .viewerZoomUp: "viewerZoomUp"
                }
            }
        }

        /// A preference value: the preferences include lists and objects (favorites, columns).
        indirect enum PrefValue: Equatable, Sendable {
            case string(String)
            case number(Double)
            case bool(Bool)
            case null
            case array([PrefValue])
            case object([String: PrefValue])

            var string: String? {
                if case .string(let value) = self { return value }
                return nil
            }

            var number: Double? {
                if case .number(let value) = self { return value }
                return nil
            }

            var bool: Bool? {
                if case .bool(let value) = self { return value }
                return nil
            }

            init?(json: Any) {
                switch json {
                case let text as String: self = .string(text)
                case let number as NSNumber:
                    self = Scenario.isBool(number) ? .bool(number.boolValue) : .number(number.doubleValue)
                case is NSNull: self = .null
                case let list as [Any]:
                    var values: [PrefValue] = []
                    for element in list {
                        guard let value = PrefValue(json: element) else { return nil }
                        values.append(value)
                    }
                    self = .array(values)
                case let object as [String: Any]:
                    var values: [String: PrefValue] = [:]
                    for (key, element) in object {
                        guard let value = PrefValue(json: element) else { return nil }
                        values[key] = value
                    }
                    self = .object(values)
                default: return nil
                }
            }
        }

        struct ParseError: Error, Equatable, CustomStringConvertible {
            let description: String
        }

        /// Reads a scenario file. Unknown top-level keys (`description`, `setup`, …) are ignored; an
        /// unknown step or a step missing a value is an error, so that a typo doesn't pass silently.
        static func parse(_ data: Data) throws -> Scenario {
            let object: Any
            do {
                object = try JSONSerialization.jsonObject(with: data)
            } catch {
                throw ParseError(description: "not JSON: \(error.localizedDescription)")
            }
            guard let top = object as? [String: Any] else { throw ParseError(description: "not a JSON object") }
            guard let name = top["name"] as? String, !name.isEmpty else {
                throw ParseError(description: "missing \"name\"")
            }
            guard let rawSteps = top["steps"] as? [Any] else { throw ParseError(description: "missing \"steps\"") }
            let steps = try rawSteps.enumerated().map { index, raw in
                guard let step = raw as? [String: Any] else {
                    throw ParseError(description: "step \(index + 1): not an object")
                }
                return try parseStep(step, index: index + 1)
            }
            return Scenario(name: name, root: top["root"] as? String, steps: steps)
        }

        private static func parseStep(_ step: [String: Any], index: Int) throws -> Step {
            guard let kind = step["step"] as? String else {
                throw ParseError(description: "step \(index): missing \"step\"")
            }
            func fail(_ message: String) -> ParseError {
                ParseError(description: "step \(index) (\(kind)): \(message)")
            }
            func string(_ key: String) throws -> String {
                guard let value = step[key] as? String else { throw fail("missing \"\(key)\"") }
                return value
            }
            func number(_ key: String) throws -> Double {
                guard let value = step[key] as? NSNumber, !isBool(value) else {
                    throw fail("missing number \"\(key)\"")
                }
                return value.doubleValue
            }
            func optionalInt(_ key: String) throws -> Int? {
                guard step[key] != nil else { return nil }
                return Int(try number(key))
            }
            func element() throws -> ElementRef {
                switch step["element"] {
                case let name as String:
                    return ElementRef(name, index: try optionalInt("index"), text: step["text"] as? String)
                case let object as [String: Any]:
                    guard let name = (object["name"] ?? object["element"]) as? String else {
                        throw fail("\"element\" has no \"name\"")
                    }
                    let position = object["index"] as? NSNumber
                    return ElementRef(name, index: position.map(\.intValue), text: object["text"] as? String)
                default:
                    throw fail("missing element \"element\"")
                }
            }
            func modifiers() throws -> [String] {
                guard let value = step["modifiers"] else { return [] }
                guard let list = value as? [String] else { throw fail("\"modifiers\" is not a list") }
                return list
            }
            switch kind {
            case "window":
                return .window(width: try number("width"), height: try number("height"))
            case "maximize":
                return .maximize
            case "viewerPointer":
                return .viewerPointer(
                    picture: step["picture"] as? Int ?? 0, x: try number("x"), y: step["y"] as? Double ?? 0.5)
            case "viewerZoomDown":
                return .viewerZoomDown
            case "viewerZoomUp":
                return .viewerZoomUp(held: step["held"] as? Bool ?? false)
            case "prefs":
                guard let values = step["prefs"] as? [String: Any] else { throw fail("missing \"prefs\"") }
                var prefs: [String: PrefValue] = [:]
                for (key, value) in values {
                    guard let parsed = PrefValue(json: value) else { throw fail("\"\(key)\" is not a JSON value") }
                    prefs[key] = parsed
                }
                return .prefs(prefs)
            case "open":
                return .open(path: try string("path"))
            case "select":
                guard let names = step["names"] as? [String] else { throw fail("missing \"names\"") }
                return .select(names: names)
            case "key":
                return .key(key: try string("key"), modifiers: try modifiers())
            case "type":
                return .type(text: try string("text"), queued: step["queued"] as? Bool ?? false)
            case "command":
                return .command(id: try string("id"))
            case "wait":
                return .wait(milliseconds: Int(try number("ms")))
            case "snapshot":
                return .snapshot(name: try string("name"))
            case "rootTree":
                return .rootTree(path: try string("path"))
            case "paneSplit":
                return .paneSplit(share: try number("share"))
            case "windowShot":
                return .windowShot(name: try string("name"))
            case "marqueeShot":
                guard let start = step["start"] as? [Double], let end = step["end"] as? [Double], start.count == 2,
                    end.count == 2
                else { throw fail("\"start\" and \"end\" are [x, y]") }
                return .marqueeShot(
                    start: NSPoint(x: start[0], y: start[1]), end: NSPoint(x: end[0], y: end[1]),
                    name: try string("name"))
            case "click":
                let buttonName = step["button"] as? String ?? "left"
                guard let button = MouseButton(rawValue: buttonName) else { throw fail("unknown button \(buttonName)") }
                let count = try optionalInt("count") ?? 1
                guard (1...3).contains(count) else { throw fail("\"count\" must be 1 to 3") }
                let hold = try optionalInt("holdMs") ?? 0
                guard hold >= 0, hold <= 5000 else { throw fail("\"holdMs\" must be 0 to 5000") }
                return .click(
                    try element(), button: button, count: count, modifiers: try modifiers(),
                    holdMilliseconds: hold)
            case "menu":
                guard let path = step["path"] as? [String], !path.isEmpty else { throw fail("missing \"path\"") }
                return .menu(path: path)
            case "expectSheet":
                return .expectSheet(name: try string("name"))
            case "newTab":
                return .newTab
            case "selectTab":
                return .selectTab(index: Int(try number("index")))
            case "selectWindow":
                let position = try optionalInt("index")
                let title = step["title"] as? String
                guard position != nil || title != nil else { throw fail("needs \"index\" or \"title\"") }
                return .selectWindow(index: position, title: title)
            case "scroll":
                return .scroll(distance: try number("distance"), milliseconds: Int(try number("ms")))
            case "choose":
                return .choose(try element(), item: try string("item"))
            case "scrollTree":
                return .scrollTree(top: try number("top"))
            case "wheelTree":
                return .wheelTree(by: try number("by"))
            case "clickTreeRow":
                return .clickTreeRow(
                    path: try string("path"), part: step["part"] as? String ?? "row",
                    count: try optionalInt("count") ?? 1,
                    more: try optionalInt("more"), still: step["still"] as? Bool ?? true)
            case "pointerOffTree":
                return .pointerOffTree
            case "treeState":
                return .treeState
            default:
                throw ParseError(description: "step \(index): unknown step \"\(kind)\"")
            }
        }

        fileprivate static func isBool(_ number: NSNumber) -> Bool {
            CFGetTypeID(number) == CFBooleanGetTypeID()
        }

        /// The folder an `open` step names, as the scenario spells it: nothing is asked of the disk.
        func resolve(_ path: String, environment: [String: String] = ProcessInfo.processInfo.environment) -> String {
            let home = DiskPath.home.string
            func expand(_ text: String) -> String {
                if text == "~" { return home }
                if text.hasPrefix("~/") { return home + text.dropFirst() }
                return text
            }
            let cache = expand(environment["FILETRAIL_DEV_CACHE"] ?? "~/Library/Caches/filetrail-dev")
            let fixtures = (cache as NSString).appendingPathComponent("fixtures")
            var base = expand(root ?? "")
            if !base.hasPrefix("/") { base = (fixtures as NSString).appendingPathComponent(base) }
            let target = expand(path)
            let full = target.hasPrefix("/") ? target : (base as NSString).appendingPathComponent(target)
            return (full as NSString).standardizingPath
        }
    }
#endif
