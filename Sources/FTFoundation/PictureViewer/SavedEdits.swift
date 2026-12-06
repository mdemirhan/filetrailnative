// The edits Lightroom or Capture One saved for a RAW, of what the viewer applies: its tone and color
import Foundation

/// The edits another app saved for a RAW, as the viewer applies them: exposure, white balance, tone, curves, color,
/// texture and clarity, sharpening and noise reduction, a vignette. Every value is the app's own brought to one scale,
/// and is a change from how that app first renders the picture: macOS renders a RAW its own way, so the picture is an
/// estimate of how it looks in that app, not the same picture. Crops, straightening, turns, lens corrections, local
/// adjustments, healing, dehaze and grain are left out (the owner, 2026-12-06: tone and color only).
public struct SavedEdits: Equatable, Sendable {
    /// The app whose edits these are.
    public enum App: String, Equatable, Sendable {
        case lightroom, captureOne

        /// As the bar's badge and Info name it.
        public var name: String {
            switch self {
            case .lightroom: "Lightroom"
            case .captureOne: "Capture One"
            }
        }
    }

    /// The white balance chosen in place of the camera's.
    public enum WhiteBalance: Equatable, Sendable {
        /// A temperature in kelvins and a tint, as Lightroom keeps them: macOS's RAW filter takes the same.
        case temperature(kelvin: Double, tint: Double)
        /// Gains of the red and blue channels against the camera's own white balance, green as it is, as Capture One's
        /// multipliers give them over the ones it started from.
        case gains(red: Double, blue: Double)
    }

    /// The color bands Lightroom's HSL adjusts, by their middle hue in degrees.
    public enum ColorBand: Int, CaseIterable, Sendable {
        case red, orange, yellow, green, aqua, blue, purple, magenta

        /// The band's middle, in degrees around the color wheel.
        public var hue: Double {
            switch self {
            case .red: 0
            case .orange: 30
            case .yellow: 60
            case .green: 120
            case .aqua: 180
            case .blue: 240
            case .purple: 270
            case .magenta: 300
            }
        }

        /// Its name in Lightroom's settings: `HueAdjustmentRed`.
        var lightroomName: String {
            switch self {
            case .red: "Red"
            case .orange: "Orange"
            case .yellow: "Yellow"
            case .green: "Green"
            case .aqua: "Aqua"
            case .blue: "Blue"
            case .purple: "Purple"
            case .magenta: "Magenta"
            }
        }
    }

    /// One band's shift: of its hue, in degrees, and of its saturation and luminance, -1...1.
    public struct BandShift: Equatable, Sendable {
        public var hue = 0.0
        public var saturation = 0.0
        public var luminance = 0.0

        public init(hue: Double = 0, saturation: Double = 0, luminance: Double = 0) {
            self.hue = hue
            self.saturation = saturation
            self.luminance = luminance
        }

        public var isNone: Bool { hue == 0 && saturation == 0 && luminance == 0 }
    }

    /// A tint laid over a range of tones: its hue in degrees and its strength, 0...1.
    public struct Tint: Equatable, Sendable {
        public var hue = 0.0
        public var saturation = 0.0

        public init(hue: Double = 0, saturation: Double = 0) {
            self.hue = hue
            self.saturation = saturation
        }

        public var isNone: Bool { saturation == 0 }
    }

    /// Lightroom's Color Grading (and Split Toning before it): a tint over the shadows, the midtones and the
    /// highlights, and one over them all.
    public struct ColorGrading: Equatable, Sendable {
        public var shadows = Tint()
        public var midtones = Tint()
        public var highlights = Tint()
        public var global = Tint()

        public init() {}

        public var isNone: Bool { shadows.isNone && midtones.isNone && highlights.isNone && global.isNone }
    }

    /// Gains of red, green and blue laid over a range of tones, as Capture One's Color Balance keeps them: 1 changes
    /// nothing.
    public struct Gains: Equatable, Sendable {
        public var red = 1.0
        public var green = 1.0
        public var blue = 1.0

        public init(red: Double = 1, green: Double = 1, blue: Double = 1) {
            self.red = red
            self.green = green
            self.blue = blue
        }

        public var isNone: Bool { red == 1 && green == 1 && blue == 1 }
    }

    public var app: App
    /// Exposure, in stops.
    public var exposure = 0.0
    /// The white balance chosen; nil for the camera's.
    public var whiteBalance: WhiteBalance?
    /// The tone sliders, each -1...1 and 0 for no change: Contrast, Brightness (Capture One's), Highlights, Shadows,
    /// Whites and Blacks. A negative Highlights darkens the highlights, a positive Shadows lightens the shadows.
    public var contrast = 0.0
    public var brightness = 0.0
    public var highlights = 0.0
    public var shadows = 0.0
    public var whites = 0.0
    public var blacks = 0.0
    /// Lightroom's parametric curve: its four regions, darkest first, each -1...1.
    public var parametric = [0.0, 0.0, 0.0, 0.0]
    /// Levels, Capture One's: the black and white points of the tones, 0...1, and the midtone, -1...1.
    public var blackPoint = 0.0
    public var whitePoint = 1.0
    public var midtone = 0.0
    /// The point curves: of the tones, then of each channel.
    public var curve = ToneCurve.identity
    public var redCurve = ToneCurve.identity
    public var greenCurve = ToneCurve.identity
    public var blueCurve = ToneCurve.identity
    /// Local contrast, -1...1: Texture (Capture One's Structure), at a small radius, and Clarity, at a large one.
    public var texture = 0.0
    public var clarity = 0.0
    /// Vibrance and saturation, -1...1.
    public var vibrance = 0.0
    public var saturation = 0.0
    /// Lightroom's HSL, by band.
    public var bands: [ColorBand: BandShift] = [:]
    /// Black and white.
    public var grayscale = false
    public var grading = ColorGrading()
    /// Capture One's Color Balance: over every tone, then over the shadows, the midtones and the highlights.
    public var balance = Gains()
    public var shadowBalance = Gains()
    public var midtoneBalance = Gains()
    public var highlightBalance = Gains()
    /// Sharpening and noise reduction against the app's own first values, -1...1: 0 as that app has them at first, 1
    /// as much as macOS's RAW filter does, -1 none.
    public var sharpening = 0.0
    public var luminanceNoiseReduction = 0.0
    public var colorNoiseReduction = 0.0
    /// A vignette, -1...1: negative darkens the corners.
    public var vignette = 0.0

    public init(app: App) {
        self.app = app
    }

    /// Whether anything is applied: edits that leave everything as the app first had it are no edits, and a RAW with
    /// only those is auto-adjusted where Auto-Adjust is on.
    public var isEmpty: Bool { self == SavedEdits(app: app) }

    /// Whether the tone sliders, the levels or the curves change anything: the tables they make are needed.
    public var changesTones: Bool {
        contrast != 0 || brightness != 0 || highlights > 0 || whites != 0 || blacks != 0
            || parametric.contains { $0 != 0 } || blackPoint != 0 || whitePoint != 1 || midtone != 0
            || !curve.isIdentity || !redCurve.isIdentity || !greenCurve.isIdentity || !blueCurve.isIdentity
    }

    /// Whether the colors are changed by band, graded or balanced by tone, or made black and white: the color table
    /// they make is needed.
    public var changesColors: Bool {
        grayscale || !grading.isNone || bands.values.contains { !$0.isNone } || !shadowBalance.isNone
            || !midtoneBalance.isNone || !highlightBalance.isNone
    }
}

// MARK: Lightroom

extension SavedEdits {
    /// The develop settings Lightroom, Camera Raw or Bridge saved in an XMP packet (`crs:`); nil for a packet with
    /// none, or with only settings that leave the picture as Lightroom first renders it.
    public static func lightroom(_ properties: [XMPProperty]) -> SavedEdits? {
        var values: [String: [String]] = [:]
        for property in properties where property.namespace == XMPNamespace.cameraRaw {
            values[property.name] = property.values
        }
        guard !values.isEmpty else { return nil }
        func number(_ name: String) -> Double? {
            guard let text = values[name]?.first?.trimmingCharacters(in: .whitespaces) else { return nil }
            let unsigned = text.hasPrefix("+") ? String(text.dropFirst()) : text
            guard let value = Double(unsigned), value.isFinite else { return nil }
            return value
        }
        func slider(_ name: String, range: Double = 100) -> Double {
            min(max((number(name) ?? 0) / range, -1), 1)
        }
        var edits = SavedEdits(app: .lightroom)
        // Process 2012 and later name their sliders with the year; an earlier process's Exposure is the same stops.
        edits.exposure = min(max(number("Exposure2012") ?? number("Exposure") ?? 0, -5), 5)
        if let balance = values["WhiteBalance"]?.first, balance != "As Shot", let kelvin = number("Temperature"),
            (1000...60000).contains(kelvin)
        {
            edits.whiteBalance = .temperature(kelvin: kelvin, tint: min(max(number("Tint") ?? 0, -150), 150))
        }
        if values["Contrast2012"] != nil {
            edits.contrast = slider("Contrast2012")
        } else if let earlier = number("Contrast") {
            // An earlier process's Contrast starts at 25.
            edits.contrast = min(max((earlier - 25) / 100, -1), 1)
        }
        edits.highlights = slider("Highlights2012")
        edits.shadows = slider("Shadows2012")
        edits.whites = slider("Whites2012")
        edits.blacks = slider("Blacks2012")
        if values["Highlights2012"] == nil, let recovery = number("HighlightRecovery") {
            // An earlier process's Recovery and Fill Light, 0...100: what Highlights and Shadows took over from.
            edits.highlights = -min(max(recovery / 100, 0), 1)
        }
        if values["Shadows2012"] == nil, let fill = number("FillLight") {
            edits.shadows = min(max(fill / 100, 0), 1)
        }
        edits.parametric = ["ParametricShadows", "ParametricDarks", "ParametricLights", "ParametricHighlights"].map {
            slider($0)
        }
        edits.curve = curve(values["ToneCurvePV2012"] ?? values["ToneCurve"])
        edits.redCurve = curve(values["ToneCurvePV2012Red"])
        edits.greenCurve = curve(values["ToneCurvePV2012Green"])
        edits.blueCurve = curve(values["ToneCurvePV2012Blue"])
        edits.texture = slider("Texture")
        edits.clarity = slider(values["Clarity2012"] != nil ? "Clarity2012" : "Clarity")
        edits.vibrance = slider("Vibrance")
        edits.saturation = slider("Saturation")
        for band in ColorBand.allCases {
            let shift = BandShift(
                hue: min(max(number("HueAdjustment\(band.lightroomName)") ?? 0, -100), 100) * 0.3,
                saturation: slider("SaturationAdjustment\(band.lightroomName)"),
                luminance: slider("LuminanceAdjustment\(band.lightroomName)"))
            if !shift.isNone { edits.bands[band] = shift }
        }
        edits.grayscale = values["ConvertToGrayscale"]?.first?.lowercased() == "true"
        edits.grading = grading(number)
        // Lightroom's first values for a RAW: Sharpening 40, Color noise reduction 25, Luminance 0.
        if let sharpness = number("Sharpness") { edits.sharpening = relative(sharpness, first: 40, most: 150) }
        if let luminance = number("LuminanceSmoothing") {
            edits.luminanceNoiseReduction = relative(luminance, first: 0, most: 100)
        }
        if let color = number("ColorNoiseReduction") {
            edits.colorNoiseReduction = relative(color, first: 25, most: 100)
        }
        edits.vignette = slider("PostCropVignetteAmount")
        return edits.isEmpty ? nil : edits
    }

    /// A point curve as Lightroom keeps it: "x, y" items, each 0...255.
    private static func curve(_ items: [String]?) -> ToneCurve {
        guard let items else { return .identity }
        let points = items.compactMap { item -> ToneCurve.Point? in
            let parts = item.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2, let x = Double(parts[0]), let y = Double(parts[1]) else { return nil }
            return ToneCurve.Point(x / 255, y / 255)
        }
        return ToneCurve(points: points)
    }

    /// Color Grading's tints, or Split Toning's where an earlier process saved those.
    private static func grading(_ number: (String) -> Double?) -> ColorGrading {
        var grading = ColorGrading()
        func tint(_ hue: String, _ saturation: String) -> Tint {
            Tint(hue: degrees(number(hue) ?? 0), saturation: min(max((number(saturation) ?? 0) / 100, 0), 1))
        }
        grading.shadows = tint("ColorGradeShadowHue", "ColorGradeShadowSat")
        grading.midtones = tint("ColorGradeMidtoneHue", "ColorGradeMidtoneSat")
        grading.highlights = tint("ColorGradeHighlightHue", "ColorGradeHighlightSat")
        grading.global = tint("ColorGradeGlobalHue", "ColorGradeGlobalSat")
        if grading.shadows.isNone, grading.highlights.isNone {
            grading.shadows = tint("SplitToningShadowHue", "SplitToningShadowSaturation")
            grading.highlights = tint("SplitToningHighlightHue", "SplitToningHighlightSaturation")
        }
        return grading
    }

    /// A hue brought round into 0..<360 degrees, whatever a file says.
    static func degrees(_ hue: Double) -> Double {
        guard hue.isFinite else { return 0 }
        let turned = hue.truncatingRemainder(dividingBy: 360)
        let round = turned < 0 ? turned + 360 : turned
        return round < 360 ? round : 0
    }

    /// `value` on an app's scale against that app's first value, as -1...1: 0 at `first`, 1 at `most`, -1 at 0.
    static func relative(_ value: Double, first: Double, most: Double) -> Double {
        if value >= first { return first >= most ? 0 : min((value - first) / (most - first), 1) }
        return first <= 0 ? 0 : max((value - first) / first, -1)
    }
}

// MARK: Capture One

extension SavedEdits {
    /// The adjustments Capture One saved for a picture in a session's settings file (`.cos`): those its picture was
    /// given (`AL`), each against what Capture One started from (`DL`); nil for a picture given none, or only ones
    /// that leave it as Capture One first renders it. Its first variant only; its layers (local adjustments) are left
    /// out.
    public static func captureOne(_ data: Data) -> SavedEdits? {
        guard let settings = CaptureOneSettings(data), !settings.adjusted.isEmpty else { return nil }
        let start = settings.defaults
        let given = settings.adjusted
        func text(_ key: String) -> String? { given[key] ?? start[key] }
        func number(_ key: String, in values: [String: String]) -> Double? {
            values[key].flatMap { Double($0.trimmingCharacters(in: .whitespaces)) }.flatMap { $0.isFinite ? $0 : nil }
        }
        /// The change a slider was given from where Capture One started it, on its scale.
        func change(_ key: String) -> Double {
            guard let now = number(key, in: given) else { return 0 }
            return now - (number(key, in: start) ?? 0)
        }
        func slider(_ key: String, range: Double = 100) -> Double { min(max(change(key) / range, -1), 1) }
        var edits = SavedEdits(app: .captureOne)
        edits.exposure = min(max(change("Exposure"), -5), 5)
        if let now = gains(given["WhiteBalance"]), let first = gains(start["WhiteBalance"]), now != first {
            let (red, blue) = (now.red / first.red, now.blue / first.blue)
            // A change of white balance is a few times either way at most: one past that isn't one.
            if (0.1...10).contains(red), (0.1...10).contains(blue) { edits.whiteBalance = .gains(red: red, blue: blue) }
        }
        edits.contrast = slider("Contrast", range: 50)
        edits.brightness = slider("Brightness", range: 50)
        edits.highlights = -slider("HighlightRecoveryEx")
        edits.shadows = slider("ShadowRecovery")
        edits.whites = -slider("WhiteRecovery")
        edits.blacks = slider("BlackRecovery")
        // Levels: the last of each is the tones', the others each channel's, which are left as they are.
        if given["Shadow"] != nil, let black = quad(text("Shadow"))?.last { edits.blackPoint = min(max(black, 0), 1) }
        if given["Highlight"] != nil, let white = quad(text("Highlight"))?.last {
            edits.whitePoint = min(max(white, 0), 1)
        }
        if given["Midtone"] != nil, let midtone = quad(text("Midtone"))?.last {
            edits.midtone = min(max(midtone, -1), 1)
        }
        if edits.whitePoint <= edits.blackPoint {
            edits.blackPoint = 0
            edits.whitePoint = 1
        }
        if given["GradationCurve"] != nil { edits.curve = curve(text("GradationCurve")) }
        if given["GradationCurveRed"] != nil { edits.redCurve = curve(text("GradationCurveRed")) }
        if given["GradationCurveGreen"] != nil { edits.greenCurve = curve(text("GradationCurveGreen")) }
        if given["GradationCurveBlue"] != nil { edits.blueCurve = curve(text("GradationCurveBlue")) }
        edits.clarity = slider("Clarity")
        edits.texture = slider("ClarityStructure")
        edits.saturation = slider("Saturation")
        edits.grayscale = given["BwEnabled"] != nil && number("BwEnabled", in: given) == 1
        if given["ColorBalance"] != nil, let balance = triple(text("ColorBalance")) { edits.balance = balance }
        if given["ColorBalanceShadow"] != nil, let balance = triple(text("ColorBalanceShadow")) {
            edits.shadowBalance = balance
        }
        if given["ColorBalanceMidtone"] != nil, let balance = triple(text("ColorBalanceMidtone")) {
            edits.midtoneBalance = balance
        }
        if given["ColorBalanceHighlight"] != nil, let balance = triple(text("ColorBalanceHighlight")) {
            edits.highlightBalance = balance
        }
        // Capture One's first values: Sharpening 180, noise reduction 50 for each.
        if let sharpening = number("UsmAmount", in: given) {
            edits.sharpening = relative(sharpening, first: 180, most: 1000)
        }
        if let luminance = number("NrAmount", in: given) {
            edits.luminanceNoiseReduction = relative(luminance, first: 50, most: 100)
        }
        if let color = number("CnrAmount", in: given) {
            edits.colorNoiseReduction = relative(color, first: 50, most: 100)
        }
        return edits.isEmpty ? nil : edits
    }

    /// Capture One's white balance multipliers, "red;green;blue", as gains of red and blue against green.
    private static func gains(_ text: String?) -> (red: Double, blue: Double)? {
        guard let values = numbers(text, separator: ";"), values.count == 3,
            values.allSatisfy({ $0 > 1e-6 && $0 < 1e6 })
        else { return nil }
        return (values[0] / values[1], values[2] / values[1])
    }

    private static func quad(_ text: String?) -> [Double]? {
        numbers(text, separator: ";").flatMap { $0.count == 4 ? $0 : nil }
    }

    private static func triple(_ text: String?) -> Gains? {
        guard let values = numbers(text, separator: ";"), values.count == 3, values.allSatisfy({ $0 > 0 && $0 < 10 })
        else { return nil }
        return Gains(red: values[0], green: values[1], blue: values[2])
    }

    private static func numbers(_ text: String?, separator: Character) -> [Double]? {
        guard let text else { return nil }
        let values = text.split(separator: separator).map { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard !values.isEmpty, values.allSatisfy({ $0?.isFinite == true }) else { return nil }
        return values.compactMap { $0 }
    }

    /// A point curve as Capture One keeps it: "x,y" pairs, 0...1, between semicolons.
    private static func curve(_ text: String?) -> ToneCurve {
        guard let text else { return .identity }
        let points = text.split(separator: ";").compactMap { pair -> ToneCurve.Point? in
            let parts = pair.split(separator: ",").map { Double($0.trimmingCharacters(in: .whitespaces)) }
            guard parts.count == 2, let x = parts[0], let y = parts[1] else { return nil }
            return ToneCurve.Point(x, y)
        }
        return ToneCurve(points: points)
    }
}

/// A Capture One settings file read: its first variant's starting values (`DL`) and the adjustments its picture was
/// given over them (`AL`), each by its key.
struct CaptureOneSettings {
    var defaults: [String: String] = [:]
    var adjusted: [String: String] = [:]

    /// Nil for bytes that aren't a settings file.
    init?(_ data: Data) {
        let reader = Reader()
        let parser = XMLParser(data: data)
        parser.delegate = reader
        guard parser.parse(), reader.sawImage else { return nil }
        defaults = reader.defaults
        adjusted = reader.adjusted
    }

    /// Reads `IMG › VAR › DL` and `IMG › VAR › AL`, the first `VAR` only, each `E`'s `K` and `V`.
    private final class Reader: NSObject, XMLParserDelegate {
        var defaults: [String: String] = [:]
        var adjusted: [String: String] = [:]
        var sawImage = false
        private var path: [String] = []
        private var variants = 0

        func parser(
            _ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
            attributes: [String: String]
        ) {
            if name == "IMG", path.isEmpty { sawImage = true }
            if name == "VAR", path == ["IMG"] { variants += 1 }
            if name == "E", variants == 1, path.count == 3, path[0] == "IMG", path[1] == "VAR",
                let key = attributes["K"], let value = attributes["V"]
            {
                switch path[2] {
                case "DL": defaults[key] = value
                case "AL": adjusted[key] = value
                default: break
                }
            }
            path.append(name)
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            if !path.isEmpty { path.removeLast() }
        }
    }
}
