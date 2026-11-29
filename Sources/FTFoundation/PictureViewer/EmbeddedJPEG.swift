// Finding the JPEGs a camera's RAW file holds, for a camera macOS can't read
import Foundation

/// The JPEG pictures inside a file, found by their own structure: every camera puts a JPEG of the whole picture in its
/// RAW files, and a camera newer than macOS is still shown by it. Each JPEG is walked marker by marker from its start
/// (FF D8) to its end (FF D9), past its segments by their lengths, so the bytes of a segment are never taken for a
/// marker, and stuffed bytes in its picture data are told from markers. Bytes that only look like a JPEG's start can
/// still walk to an end by chance, so every whole one is given, the largest first, for the caller to decode in turn.
public enum EmbeddedJPEG {
    /// The place in `data` of the largest whole JPEG it holds, if any; `smallest` bytes at least.
    public static func largest(in data: Data, smallest: Int = 1024) -> Range<Int>? {
        candidates(in: data, smallest: smallest).first
    }

    /// The places in `data` of the whole JPEGs it holds, `smallest` bytes at least, the largest first; one inside
    /// another (a thumbnail in a preview's EXIF) too.
    public static func candidates(in data: Data, smallest: Int = 1024) -> [Range<Int>] {
        data.withUnsafeBytes { raw -> [Range<Int>] in
            let bytes = raw.bindMemory(to: UInt8.self)
            var found: [Range<Int>] = []
            var at = 0
            let count = bytes.count
            while at + 3 < count {
                if bytes[at] == 0xFF, bytes[at + 1] == 0xD8, bytes[at + 2] == 0xFF, Self.opens(bytes[at + 3]),
                    let end = endOfJPEG(bytes, from: at), end - at >= smallest
                {
                    found.append(at..<end)
                }
                at += 1
            }
            return found.sorted { $0.count > $1.count }
        }
    }

    /// Whether a JPEG's first marker can be `marker`: an application segment, a table, a frame, a restart interval
    /// or a comment.
    private static func opens(_ marker: UInt8) -> Bool {
        (0xE0...0xEF).contains(marker) || (0xC0...0xCF).contains(marker) || [0xDB, 0xDD, 0xFE].contains(marker)
    }

    /// The frames no preview is made of: lossless (a RAW's sensor data is often one, and larger than its preview),
    /// hierarchical and arithmetic-coded, which ImageIO doesn't decode. A preview's frame is baseline, extended or
    /// progressive (C0, C1, C2); C4 and CC are tables, not frames.
    private static let refusedFrames: Set<UInt8> = [0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF]

    /// Where the JPEG starting at `start` ends (just past its FF D9), or nil when it isn't one whole or isn't a
    /// preview's (`refusedFrames`): one with no picture data (no start of scan) isn't a picture.
    static func endOfJPEG(_ bytes: UnsafeBufferPointer<UInt8>, from start: Int) -> Int? {
        let count = bytes.count
        var scanned = false
        var at = start + 2
        // The segments before the picture's data, each FF, its marker, and a length that counts itself.
        // The end may be the file's last two bytes.
        while at + 1 < count {
            guard bytes[at] == 0xFF else { return nil }
            let marker = bytes[at + 1]
            if marker == 0xFF {
                at += 1
                continue
            }
            if marker == 0xD9 { return scanned ? at + 2 : nil }
            // Markers without a length: the restarts, and TEM.
            if (0xD0...0xD7).contains(marker) || marker == 0x01 {
                at += 2
                continue
            }
            guard at + 3 < count else { return nil }
            // A frame ImageIO doesn't decode, a RAW's sensor data most often: not a preview.
            if refusedFrames.contains(marker) { return nil }
            let length = Int(bytes[at + 2]) << 8 | Int(bytes[at + 3])
            guard length >= 2 else { return nil }
            let next = at + 2 + length
            guard next <= count else { return nil }
            if marker == 0xDA {
                // The picture's data: on to the next marker that isn't a stuffed FF 00 or a restart.
                guard let end = endOfScan(bytes, from: next) else { return nil }
                scanned = true
                at = end
                continue
            }
            at = next
        }
        return nil
    }

    /// The place of the first marker after picture data starting at `start`.
    private static func endOfScan(_ bytes: UnsafeBufferPointer<UInt8>, from start: Int) -> Int? {
        var at = start
        let count = bytes.count
        while at + 1 < count {
            if bytes[at] == 0xFF {
                let next = bytes[at + 1]
                if next != 0x00 && next != 0xFF && !(0xD0...0xD7).contains(next) { return at }
            }
            at += 1
        }
        return nil
    }
}
