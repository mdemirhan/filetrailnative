// A picture's histogram and what of it is clipped, and the marks of its blown highlights and blocked shadows
import Foundation

/// How many of a picture's pixels have each level of red, green and blue, from 0 to 255, and how much of it is
/// clipped: highlights blown where a channel is at the top, shadows blocked where every channel is at the bottom.
/// Made from 8-bit RGBA pixels in the picture's own order (`rgba`), off the main thread.
public struct PictureHistogram: Equatable, Sendable {
    public static let levels = 256
    /// A pixel whose brightest channel is at this level or above is blown: nothing of it is left to bring back.
    public static let blownLevel: UInt8 = 254
    /// A pixel whose brightest channel is at this level or below is blocked: black.
    public static let blockedLevel: UInt8 = 1

    public private(set) var red = [Int](repeating: 0, count: levels)
    public private(set) var green = [Int](repeating: 0, count: levels)
    public private(set) var blue = [Int](repeating: 0, count: levels)
    public private(set) var pixels = 0
    public private(set) var blown = 0
    public private(set) var blocked = 0

    /// The share of the picture blown, and blocked, from 0 to 1.
    public var blownShare: Double { pixels == 0 ? 0 : Double(blown) / Double(pixels) }
    public var blockedShare: Double { pixels == 0 ? 0 : Double(blocked) / Double(pixels) }

    /// The histogram of `width` by `height` pixels of 4 bytes, red first, `bytesPerRow` apart; alpha is left out.
    public init(rgba: UnsafeRawBufferPointer, width: Int, height: Int, bytesPerRow: Int) {
        guard width > 0, height > 0, bytesPerRow >= width * 4, rgba.count >= bytesPerRow * (height - 1) + width * 4
        else { return }
        var red = [Int](repeating: 0, count: Self.levels)
        var green = red
        var blue = red
        var blown = 0
        var blocked = 0
        let base = rgba.bindMemory(to: UInt8.self)
        for row in 0..<height {
            var at = row * bytesPerRow
            for _ in 0..<width {
                let r = base[at]
                let g = base[at + 1]
                let b = base[at + 2]
                red[Int(r)] += 1
                green[Int(g)] += 1
                blue[Int(b)] += 1
                let top = max(r, g, b)
                if top >= Self.blownLevel {
                    blown += 1
                } else if top <= Self.blockedLevel {
                    blocked += 1
                }
                at += 4
            }
        }
        self.red = red
        self.green = green
        self.blue = blue
        self.pixels = width * height
        self.blown = blown
        self.blocked = blocked
    }

    /// "0.4% shadows · 2.1% highlights" clipped, as the histogram's caption says it.
    public var clippedText: String {
        "\(Self.percent(blockedShare)) shadows · \(Self.percent(blownShare)) highlights"
    }

    /// A share as a percentage, with one decimal under 10%: "0%", "0.4%", "12%".
    static func percent(_ share: Double) -> String {
        let value = share * 100
        if value == 0 { return "0%" }
        if value < 0.1 { return "<0.1%" }
        return value < 10 ? String(format: "%.1f%%", value) : "\(Int(value.rounded()))%"
    }

    /// The count the bars are drawn against: the highest level but the two ends, which a picture with much black or
    /// white would otherwise make so tall that the rest lies flat.
    public var drawnPeak: Int {
        let inner = 1..<(Self.levels - 1)
        let peak = max(red[inner].max() ?? 0, green[inner].max() ?? 0, blue[inner].max() ?? 0)
        return max(1, peak)
    }
}

/// The marks of exposure over a picture: red where its highlights are blown, blue where its shadows are blocked, and
/// nothing elsewhere, as Lightroom's clipping warnings draw them, pixel for pixel over the picture.
public enum ExposureMarks {
    /// Writes into `marks` (4 bytes a pixel, premultiplied RGBA, `width * 4` a row) the marks of `width` by `height`
    /// pixels of `rgba`, `bytesPerRow` apart. Returns how many pixels were marked.
    @discardableResult
    public static func draw(
        rgba: UnsafeRawBufferPointer, width: Int, height: Int, bytesPerRow: Int,
        into marks: UnsafeMutableRawBufferPointer
    ) -> Int {
        guard width > 0, height > 0, marks.count >= width * height * 4,
            rgba.count >= bytesPerRow * (height - 1) + width * 4
        else { return 0 }
        let source = rgba.bindMemory(to: UInt8.self)
        let target = marks.bindMemory(to: UInt32.self)
        // Premultiplied RGBA in memory order: red, green, blue, alpha.
        let red = UInt32(littleEndian: 0xFF00_00FF)
        let blue = UInt32(littleEndian: 0xFFFF_0000)
        var marked = 0
        var out = 0
        for row in 0..<height {
            var at = row * bytesPerRow
            for _ in 0..<width {
                let top = max(source[at], source[at + 1], source[at + 2])
                if top >= PictureHistogram.blownLevel {
                    target[out] = red
                    marked += 1
                } else if top <= PictureHistogram.blockedLevel {
                    target[out] = blue
                    marked += 1
                } else {
                    target[out] = 0
                }
                at += 4
                out += 1
            }
        }
        return marked
    }
}
