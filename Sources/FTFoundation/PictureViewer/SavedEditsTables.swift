// The tables saved edits map a picture's tones and colors through, worked out once for a picture
import Foundation

extension SavedEdits {
    /// The tone tables of the edits: their levels, tone sliders and curves, each channel's own curve after them,
    /// `count` steps from black to white of a gamma-encoded picture (Display P3), each value 0...1.
    public func toneTables(count: Int) -> (red: [Double], green: [Double], blue: [Double]) {
        let stages = toneStages
        let master = (0..<count).map { step -> Double in
            stages.reduce(Double(step) / Double(count - 1)) { tone, stage in min(max(stage(tone), 0), 1) }
        }
        return (
            master.map { redCurve.value(at: $0) }, master.map { greenCurve.value(at: $0) },
            master.map { blueCurve.value(at: $0) }
        )
    }

    /// Each step a tone goes through, in order: the levels, Blacks and Whites, Brightness, Contrast, a positive
    /// Highlights (a negative one darkens the highlights with their surroundings, apart from these), the parametric
    /// curve, and the point curve.
    private var toneStages: [(Double) -> Double] {
        var stages: [(Double) -> Double] = []
        if blackPoint != 0 || whitePoint != 1 || midtone != 0 {
            let (black, white, gamma) = (blackPoint, whitePoint, pow(2, -midtone))
            stages.append { pow(min(max(($0 - black) / (white - black), 0), 1), gamma) }
        }
        if blacks != 0 {
            let lift = abs(blacks) * 0.1
            stages.append(blacks > 0 ? { lift + $0 * (1 - lift) } : { ($0 - lift) / (1 - lift) })
        }
        if whites != 0 {
            let reach = abs(whites) * 0.1
            stages.append(whites > 0 ? { $0 / (1 - reach) } : { $0 * (1 - reach) })
        }
        if brightness != 0 {
            let gamma = pow(2, -brightness * 0.6)
            stages.append { pow($0, gamma) }
        }
        if contrast != 0 {
            let curve = ToneCurve(points: [
                .init(0, 0), .init(0.25, 0.25 - 0.08 * contrast), .init(0.5, 0.5), .init(0.75, 0.75 + 0.08 * contrast),
                .init(1, 1),
            ])
            stages.append { curve.value(at: $0) }
        }
        if highlights > 0 {
            let curve = ToneCurve(points: [
                .init(0, 0), .init(0.5, 0.5), .init(0.8, 0.8 + 0.08 * highlights), .init(1, 1),
            ])
            stages.append { curve.value(at: $0) }
        }
        if parametric.contains(where: { $0 != 0 }) {
            let middles = [0.125, 0.375, 0.625, 0.875]
            let points =
                [ToneCurve.Point(0, 0)]
                + zip(middles, parametric).map { ToneCurve.Point($0, $0 + 0.08 * $1) } + [ToneCurve.Point(1, 1)]
            let curve = ToneCurve(points: points)
            stages.append { curve.value(at: $0) }
        }
        if !curve.isIdentity {
            let curve = self.curve
            stages.append { curve.value(at: $0) }
        }
        return stages
    }

    /// The color table of the edits, `dimension` steps on each side, red changing fastest, then green, then blue, each
    /// entry red, green, blue and alpha of a gamma-encoded picture (Display P3), 0...1: HSL by band, then black and
    /// white, then the grading's tints and Capture One's balance by tone.
    public func colorTable(dimension: Int) -> [Float] {
        var table = [Float](repeating: 0, count: dimension * dimension * dimension * 4)
        let last = Double(dimension - 1)
        let shifts = bandShifts
        var index = 0
        for blue in 0..<dimension {
            for green in 0..<dimension {
                for red in 0..<dimension {
                    let color = adjusted((Double(red) / last, Double(green) / last, Double(blue) / last), shifts)
                    table[index] = Float(color.0)
                    table[index + 1] = Float(color.1)
                    table[index + 2] = Float(color.2)
                    table[index + 3] = 1
                    index += 4
                }
            }
        }
        return table
    }

    private typealias RGB = (Double, Double, Double)

    /// The bands' shifts around the color wheel, by hue, the bands not shifted at nothing.
    private var bandShifts: [(hue: Double, shift: BandShift)] {
        ColorBand.allCases.map { ($0.hue, bands[$0] ?? BandShift()) }
    }

    private func adjusted(_ color: RGB, _ shifts: [(hue: Double, shift: BandShift)]) -> RGB {
        var color = color
        if bands.values.contains(where: { !$0.isNone }) { color = shifted(color, shifts) }
        if grayscale {
            let gray = Self.luma(color)
            color = (gray, gray, gray)
        }
        let luma = Self.luma(color)
        // How much of the shadows, midtones and highlights the tone is.
        let shadowWeight = (1 - luma) * (1 - luma)
        let highlightWeight = luma * luma
        let midtoneWeight = max(0, 1 - shadowWeight - highlightWeight)
        if !grading.isNone {
            for (tint, weight) in [
                (grading.shadows, shadowWeight), (grading.midtones, midtoneWeight),
                (grading.highlights, highlightWeight), (grading.global, 1.0),
            ] where !tint.isNone {
                let hue = Self.rgb(hue: tint.hue, saturation: 1, lightness: 0.5)
                let strength = tint.saturation * weight * 0.3
                color = (
                    color.0 + (hue.0 - 0.5) * strength, color.1 + (hue.1 - 0.5) * strength,
                    color.2 + (hue.2 - 0.5) * strength
                )
            }
        }
        if !shadowBalance.isNone || !midtoneBalance.isNone || !highlightBalance.isNone {
            func gain(_ part: KeyPath<Gains, Double>) -> Double {
                1 + (shadowBalance[keyPath: part] - 1) * shadowWeight
                    + (midtoneBalance[keyPath: part] - 1) * midtoneWeight
                    + (highlightBalance[keyPath: part] - 1) * highlightWeight
            }
            color = (color.0 * gain(\.red), color.1 * gain(\.green), color.2 * gain(\.blue))
        }
        return (min(max(color.0, 0), 1), min(max(color.1, 0), 1), min(max(color.2, 0), 1))
    }

    /// `color` with the shift of the bands around its hue, each band's weight falling to nothing at the bands beside
    /// it, and more of it the more colorful it is: a gray isn't shifted.
    private func shifted(_ color: RGB, _ shifts: [(hue: Double, shift: BandShift)]) -> RGB {
        var (hue, saturation, lightness) = Self.hsl(color)
        guard saturation > 0 else { return color }
        // The bands either side of the hue (the bands go round from red at 0°), and how far it is from the first
        // toward the second.
        var lower = shifts.count - 1
        for index in shifts.indices where shifts[index].hue <= hue { lower = index }
        let below = shifts[lower]
        let above = shifts[(lower + 1) % shifts.count]
        let end = above.hue > below.hue ? above.hue : above.hue + 360
        let span = end - below.hue
        let into = (hue >= below.hue ? hue : hue + 360) - below.hue
        let t = span > 0 ? into / span : 0
        func mix(_ part: KeyPath<BandShift, Double>) -> Double {
            below.shift[keyPath: part] * (1 - t) + above.shift[keyPath: part] * t
        }
        let strength = min(saturation * 2, 1)
        hue = (hue + mix(\.hue) * strength + 360).truncatingRemainder(dividingBy: 360)
        saturation = min(max(saturation * (1 + mix(\.saturation)), 0), 1)
        lightness = min(max(lightness + mix(\.luminance) * 0.25 * strength, 0), 1)
        return Self.rgb(hue: hue, saturation: saturation, lightness: lightness)
    }

    /// Rec. 709's luma of a gamma-encoded color.
    private static func luma(_ color: RGB) -> Double { 0.2126 * color.0 + 0.7152 * color.1 + 0.0722 * color.2 }

    /// Hue in degrees, saturation and lightness, 0...1.
    private static func hsl(_ color: RGB) -> (Double, Double, Double) {
        let high = max(color.0, color.1, color.2)
        let low = min(color.0, color.1, color.2)
        let lightness = (high + low) / 2
        let range = high - low
        guard range > 1e-9 else { return (0, 0, lightness) }
        let saturation = range / (1 - abs(2 * lightness - 1))
        let hue: Double
        if high == color.0 {
            hue = 60 * ((color.1 - color.2) / range).truncatingRemainder(dividingBy: 6)
        } else if high == color.1 {
            hue = 60 * ((color.2 - color.0) / range + 2)
        } else {
            hue = 60 * ((color.0 - color.1) / range + 4)
        }
        return ((hue + 360).truncatingRemainder(dividingBy: 360), min(saturation, 1), lightness)
    }

    private static func rgb(hue: Double, saturation: Double, lightness: Double) -> RGB {
        let chroma = (1 - abs(2 * lightness - 1)) * saturation
        let sector = degrees(hue) / 60
        let x = chroma * (1 - abs(sector.truncatingRemainder(dividingBy: 2) - 1))
        let (r, g, b): RGB =
            switch Int(sector) % 6 {
            case 0: (chroma, x, 0)
            case 1: (x, chroma, 0)
            case 2: (0, chroma, x)
            case 3: (0, x, chroma)
            case 4: (x, 0, chroma)
            default: (chroma, 0, x)
            }
        let m = lightness - chroma / 2
        return (r + m, g + m, b + m)
    }
}
