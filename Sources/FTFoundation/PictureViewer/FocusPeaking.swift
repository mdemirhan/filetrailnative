// Focus peaking: the edges in focus marked over a picture
import Foundation

/// The edges sharp enough to be in focus, marked in a color over the picture: where the light changes steeply from one
/// pixel to the next, as it does only where the picture is sharp. A missed focus has no steep edges, so nothing on its
/// subject is marked, which shows at fit without zooming.
public enum FocusPeaking {
    /// How steep the light's change across a pixel must be to be marked: the Sobel operator's |x| + |y| on the
    /// luminance, 0 to 255, out of 2,040. Tuned by hand on sharp and missed pictures: the edges of a sharp subject
    /// pass it at the screen's size, those of a subject out of focus, and a picture's noise, don't.
    public static let edgeLevel = 180
    /// The mark: a bright green, unlike Exposure Warnings' red and blue, opaque, premultiplied RGBA in memory order.
    public static let mark = UInt32(littleEndian: 0xFF40_FF20)

    /// Writes into `marks` (4 bytes a pixel, premultiplied RGBA, `width * 4` a row) the marks of `width` by `height`
    /// pixels of `rgba`, `bytesPerRow` apart: `mark` on each edge at `edgeLevel` or steeper, clear elsewhere. The
    /// picture's outermost pixels, which have no neighbors on one side, are never marked. Returns how many were.
    @discardableResult
    public static func draw(
        rgba: UnsafeRawBufferPointer, width: Int, height: Int, bytesPerRow: Int,
        into marks: UnsafeMutableRawBufferPointer, level: Int = edgeLevel
    ) -> Int {
        guard width > 0, height > 0, marks.count >= width * height * 4,
            rgba.count >= bytesPerRow * (height - 1) + width * 4
        else { return 0 }
        let source = rgba.bindMemory(to: UInt8.self)
        // Written a pixel at a time by unaligned stores: a few pixels' marks may be held where a UInt32 can't be bound.
        func setMark(_ index: Int, _ value: UInt32) {
            marks.storeBytes(of: value, toByteOffset: index * 4, as: UInt32.self)
        }
        // The luminance of each pixel, read once, a byte each.
        var light = [UInt8](repeating: 0, count: width * height)
        for row in 0..<height {
            var at = row * bytesPerRow
            let start = row * width
            for column in 0..<width {
                light[start + column] = UInt8(
                    (77 * Int32(source[at]) + 150 * Int32(source[at + 1]) + 29 * Int32(source[at + 2])) >> 8)
                at += 4
            }
        }
        for index in 0..<(width * height) { setMark(index, 0) }
        guard width > 2, height > 2 else { return 0 }
        let threshold = Int32(level)
        var marked = 0
        light.withUnsafeBufferPointer { bytes in
            func lum(_ index: Int) -> Int32 { Int32(bytes[index]) }
            for row in 1..<(height - 1) {
                let above = (row - 1) * width
                let here = row * width
                let below = (row + 1) * width
                for column in 1..<(width - 1) {
                    let left = column - 1
                    let right = column + 1
                    let x =
                        (lum(above + right) + 2 * lum(here + right) + lum(below + right))
                        - (lum(above + left) + 2 * lum(here + left) + lum(below + left))
                    let y =
                        (lum(below + left) + 2 * lum(below + column) + lum(below + right))
                        - (lum(above + left) + 2 * lum(above + column) + lum(above + right))
                    if abs(x) + abs(y) >= threshold {
                        setMark(here + column, mark)
                        marked += 1
                    }
                }
            }
        }
        return marked
    }
}
