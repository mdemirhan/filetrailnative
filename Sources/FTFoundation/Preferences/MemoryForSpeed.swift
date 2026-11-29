import Foundation

/// Settings → General ▸ Use more memory, disk and processor for speed: how much the viewer makes ready around the file
/// shown, how much the viewer's pictures and the Previews view's previews may keep in memory, how far ahead the
/// Previews view reads, the folders just left it keeps, and how much of the disk its previews may take. Standard at
/// first; More for a Mac with memory and disk to spare, stepping fast through a folder of large pictures. Under
/// either, a RAW is rendered one at a time (a 24-megapixel rendering takes near 1 GB while it runs), work ahead never
/// holds back the file shown, and what is kept in memory is given back when macOS says memory is short.
public enum MemoryForSpeed: String, Codable, CaseIterable, Sendable, Hashable {
    case standard, more

    /// The name in Settings.
    public var label: String {
        switch self {
        case .standard: "Standard"
        case .more: "More"
        }
    }

    /// The files the viewer makes ready beyond the one shown, in the direction the last step went: each one's embedded
    /// JPEG, or its picture for one that isn't a RAW.
    public var filesAhead: Int {
        switch self {
        case .standard: 3
        case .more: 6
        }
    }

    /// The files it keeps ready on the other side, for a step back.
    public var filesBehind: Int {
        switch self {
        case .standard: 1
        case .more: 2
        }
    }

    /// How many of the files ahead, nearest first, have their RAW rendered too: the next one, so a step usually lands
    /// on the RAW rendered, or every one.
    public var rawsRenderedAhead: Int {
        switch self {
        case .standard: 1
        case .more: filesAhead
        }
    }

    /// The file stepped away from keeps the part of it made at its own pixels, so a step back and Z show it at once.
    public var keepsPartBehind: Bool { self == .more }

    /// How many pictures are made at once, the file shown's first; RAWs are rendered one at a time whatever this is.
    public var picturesAtOnce: Int {
        switch self {
        case .standard: 2
        case .more: 3
        }
    }

    /// The viewer's pictures: a share of the Mac's memory (its divisor), kept between a floor and a cap. Standard is a
    /// thirty-second, from 256 MB to 1 GB; More a sixteenth, from 512 MB to 2 GB.
    public var pictureMemoryDivisor: UInt64 {
        switch self {
        case .standard: 32
        case .more: 16
        }
    }

    public var pictureMemoryFloor: Int {
        switch self {
        case .standard: 256 * MemoryBudget.megabyte
        case .more: 512 * MemoryBudget.megabyte
        }
    }

    public var pictureMemoryCap: Int {
        switch self {
        case .standard: 1024 * MemoryBudget.megabyte
        case .more: 2048 * MemoryBudget.megabyte
        }
    }

    /// The Previews view's previews in memory: a thirty-second of the Mac's memory as today, or a sixteenth with
    /// More, from 128 MB, and at most 1 GB either way.
    public var previewMemoryDivisor: UInt64 {
        switch self {
        case .standard: 32
        case .more: 16
        }
    }

    public var previewMemoryFloor: Int { 128 * MemoryBudget.megabyte }

    public var previewMemoryCap: Int { 1024 * MemoryBudget.megabyte }

    /// The Previews view's pages read ahead of the screen the way it last scrolled: two at Standard, four with More.
    /// One only where a page holds more than `PreviewsViewController.pagesAheadItems` either way, as the pictures
    /// coming in then held a scroll's frames up.
    public var previewPagesAhead: Int {
        switch self {
        case .standard: 2
        case .more: 4
        }
    }

    /// The pages read the other way: one at Standard, two with More.
    public var previewPagesBehind: Int {
        switch self {
        case .standard: 1
        case .more: 2
        }
    }

    /// The folders a Previews pane left whose previews stay in memory, apart from the folder on screen, so Back
    /// shows them at once: none at Standard (the others' previews push theirs out, least recently used first), the last
    /// three with More, in half its memory at most.
    public var previewFoldersKept: Int {
        switch self {
        case .standard: 0
        case .more: 3
        }
    }

    /// The disk the Previews view's previews may take (`PreviewDiskCache`): 1 GB at Standard, about 25,000 pictures
    /// at its default size, and 2 GB with More.
    public var previewDiskLimit: Int {
        switch self {
        case .standard: 1024 * MemoryBudget.megabyte
        case .more: 2048 * MemoryBudget.megabyte
        }
    }
}
