// Which of a picture's XMP packets says each field: its sidecars' and its own
import Foundation

/// Where a field shown came from.
public enum XMPOrigin: Equatable, Hashable, Sendable {
    /// A sidecar, by its name.
    case sidecar(String)
    /// The picture's own XMP.
    case file

    /// What the Info panel says: "Sidecar IMG_0138.xmp", "In the file".
    public var title: String {
        switch self {
        case .sidecar(let name): "Sidecar \(name)"
        case .file: "In the file"
        }
    }

    /// The same within a sentence: "sidecar IMG_0138.xmp", "the file".
    public var phrase: String {
        switch self {
        case .sidecar(let name): "sidecar \(name)"
        case .file: "the file"
        }
    }
}

/// One packet read, and where from.
public struct XMPPacket: Equatable, Sendable {
    public var origin: XMPOrigin
    public var fields: XMPFields

    public init(origin: XMPOrigin, fields: XMPFields) {
        self.origin = origin
        self.fields = fields
    }
}

/// What a picture's XMP says once its packets are put together, each field from the packet that wins it, with where it
/// came from.
public struct XMPSummary: Equatable, Sendable {
    public var rating: XMPRating?
    public var labels: [XMPLabel] = []
    /// The turn a sidecar gives a RAW, which takes the place of the RAW's own; nil for any other picture, whose own
    /// orientation is applied as ever.
    public var orientation: UInt8?
    public var keywords: [String] = []
    public var hierarchicalKeywords: [String] = []
    public var title: String?
    public var caption: String?
    public var creators: [String] = []
    public var copyright: String?
    /// The app whose develop settings it carries, as the Info panel names it ("Adobe Lightroom Classic"); nil for none.
    public var editedWith: String?
    /// Where each field shown came from, by the field.
    public var origins: [Field: XMPOrigin] = [:]
    /// Fields whose packets say different things.
    public var disagreements: Set<Field> = []
    /// The packets that say otherwise than the one shown on any of those fields, in the order they win.
    public var dissenters: [XMPOrigin] = []
    /// Every packet read, in the order they win.
    public var sources: [XMPOrigin] = []

    public enum Field: String, Hashable, Sendable, CaseIterable {
        case rating, label, orientation, keywords, title, caption, creator, copyright, edited
    }

    public init() {}

    public var isEmpty: Bool {
        rating == nil && labels.isEmpty && orientation == nil && keywords.isEmpty && hierarchicalKeywords.isEmpty
            && title == nil && caption == nil && creators.isEmpty && copyright == nil && editedWith == nil
    }

    /// The packets of the picture named `pictureName`, put together. A sidecar that names another picture's extension
    /// (`photoshop:SidecarForExtension`) is left out; of the rest, one that names this picture's comes first, then the
    /// newer. Between the sidecars and the picture's own XMP, the newer `xmp:MetadataDate` wins. The picture's own with
    /// no date (what its camera wrote) gives way to a sidecar, whatever the picture; a dated one beside a sidecar with
    /// none wins for a picture that isn't a RAW, as the app that wrote it meant, and gives way for a RAW. The sidecars of
    /// other apps (`OtherSidecars`: a `.pp3`, a `.aae`…) come after all of those, in the order given. Each field is the
    /// first packet's, in that order, that says it.
    public init(packets: [XMPPacket], pictureName: String, isRaw: Bool) {
        let ownExtension = (pictureName as NSString).pathExtension.lowercased()
        var sidecars: [XMPPacket] = []
        var others: [XMPPacket] = []
        var own: XMPPacket?
        for packet in packets {
            switch packet.origin {
            case .file: own = packet
            case .sidecar(let name):
                guard (name as NSString).pathExtension.lowercased() == "xmp" else {
                    others.append(packet)
                    continue
                }
                if let named = packet.fields.sidecarForExtension, !named.isEmpty, named != ownExtension { continue }
                sidecars.append(packet)
            }
        }
        sidecars.sort { a, b in
            let aNames = a.fields.sidecarForExtension == ownExtension
            let bNames = b.fields.sidecarForExtension == ownExtension
            if aNames != bNames { return aNames }
            return (a.fields.metadataDate ?? .distantPast) > (b.fields.metadataDate ?? .distantPast)
        }
        var ordered = sidecars
        var turnedSince = false
        if let own {
            let sidecarDate = sidecars.first?.fields.metadataDate
            let ownDate = own.fields.metadataDate
            let ownFirst: Bool =
                if let sidecarDate, let ownDate {
                    ownDate > sidecarDate
                } else if ownDate == nil {
                    false
                } else {
                    !isRaw
                }
            if ownFirst { ordered.insert(own, at: 0) } else { ordered.append(own) }
            turnedSince = ownFirst
        }
        self.init(ordered: ordered + others, isRaw: isRaw, ownIsNewer: turnedSince)
    }

    /// `ownIsNewer`: the picture's own XMP is newer than its XMP sidecars', whose turn then gives way to its own.
    private init(ordered packets: [XMPPacket], isRaw: Bool, ownIsNewer: Bool) {
        sources = packets.map(\.origin)
        func pick<Value: Equatable>(_ field: Field, _ value: (XMPFields) -> Value?) -> Value? {
            let said = packets.compactMap { packet in value(packet.fields).map { (packet.origin, $0) } }
            guard let first = said.first else { return nil }
            origins[field] = first.0
            for (origin, other) in said.dropFirst() where other != first.1 {
                disagreements.insert(field)
                if !dissenters.contains(origin) { dissenters.append(origin) }
            }
            return first.1
        }
        func nonEmpty<Item>(_ list: [Item]) -> [Item]? { list.isEmpty ? nil : list }
        // An unrating is said as a rating is, and wins as one: the picture then has none. Not the 0 a camera writes into
        // a picture of its own, with no date of an app's since, which says only that nothing rated it yet.
        let unrates = Set(
            packets.indices.filter { index in
                let packet = packets[index]
                guard packet.fields.saysUnrated else { return false }
                if case .file = packet.origin { return packet.fields.metadataDate != nil }
                return true
            })
        var ratings = packets.enumerated().compactMap { index, packet -> (XMPOrigin, XMPRating?)? in
            if let rating = packet.fields.rating { return (packet.origin, rating) }
            return unrates.contains(index) ? (packet.origin, nil) : nil
        }
        if let first = ratings.first {
            origins[.rating] = first.0
            ratings.removeFirst()
            for (origin, other) in ratings where other != first.1 {
                disagreements.insert(.rating)
                if !dissenters.contains(origin) { dissenters.append(origin) }
            }
            rating = first.1
        }
        labels = pick(.label) { nonEmpty($0.labels) } ?? []
        // Only a sidecar turns a picture, and only a RAW: a JPEG's or a HEIC's own orientation is applied as ever, and
        // so is a RAW's own where its XMP is newer than the sidecar's (a DNG turned since, in itself).
        if isRaw {
            let turning = packets.filter { packet in
                guard case .sidecar(let name) = packet.origin else { return false }
                return !ownIsNewer || (name as NSString).pathExtension.lowercased() != "xmp"
            }
            if let turned = turning.first(where: { $0.fields.orientation != nil }) {
                orientation = turned.fields.orientation
                origins[.orientation] = turned.origin
            }
        }
        keywords = pick(.keywords) { nonEmpty($0.keywords) } ?? []
        if let hierarchy = packets.first(where: { !$0.fields.hierarchicalKeywords.isEmpty }) {
            hierarchicalKeywords = hierarchy.fields.hierarchicalKeywords
            // Shown as the keywords where no packet has plain ones: where they came from is the keywords'.
            if keywords.isEmpty { origins[.keywords] = hierarchy.origin }
        }
        title = pick(.title) { $0.title }
        caption = pick(.caption) { $0.caption }
        creators = pick(.creator) { nonEmpty($0.creators) } ?? []
        copyright = pick(.copyright) { $0.copyright }
        // The editing apps' files (a `.acr`, a `.dop`…) name the app where no XMP does. Beside an XMP that names
        // another, or beside each other, they are several apps' files, not a disagreement about who edited it.
        let edits = packets.filter(\.fields.hasDevelopSettings)
        if let first = edits.first {
            let app = Self.appName(first.fields.creatorTool)
            editedWith = app
            origins[.edited] = first.origin
            for packet in edits.dropFirst()
            where !Self.isEditingAppsFile(packet.origin) && Self.appName(packet.fields.creatorTool) != app {
                disagreements.insert(.edited)
                if !dissenters.contains(packet.origin) { dissenters.append(packet.origin) }
            }
        }
    }

    /// Whether `origin` is an editing app's own file beside the picture (`OtherSidecars.editingApp`), which says only
    /// that the app edited it.
    private static func isEditingAppsFile(_ origin: XMPOrigin) -> Bool {
        guard case .sidecar(let name) = origin else { return false }
        return OtherSidecars.editingApp(extension: (name as NSString).pathExtension) != nil
    }

    /// The app that wrote develop settings, as the Info panel names it: its own name without its version or the
    /// system it ran on ("Adobe Photoshop Lightroom Classic 13.0 (Macintosh)" is "Adobe Photoshop Lightroom Classic");
    /// "Camera Raw" where it doesn't say.
    static func appName(_ creatorTool: String?) -> String {
        guard var name = creatorTool?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { return "Camera Raw" }
        if let open = name.firstIndex(of: "(") { name = String(name[..<open]) }
        var words = name.split(separator: " ").map(String.init)
        while let last = words.last,
            last.first?.isNumber == true || last.lowercased().hasPrefix("v") && last.dropFirst().first?.isNumber == true
        {
            words.removeLast()
        }
        let cleaned = words.joined(separator: " ")
        return cleaned.isEmpty ? "Camera Raw" : cleaned
    }
}
