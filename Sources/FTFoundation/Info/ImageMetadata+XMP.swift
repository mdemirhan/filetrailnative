// A picture's XMP in All Metadata…: its own packet's fields and each XMP sidecar's, by namespace
import Foundation

extension ImageMetadata {
    /// The metadata of `properties` (ImageIO's dictionary), then the fields of the picture's XMP packets (`xmp`, its
    /// own and its sidecars', as `XMPLookup` finds them), a group for each namespace of each packet.
    public init(
        properties: [String: MetadataValue], xmp: [(origin: XMPOrigin, properties: [XMPProperty])],
        dates: DateText = .shared
    ) {
        self.init(properties: properties, dates: dates)
        groups += xmp.flatMap { Self.xmpGroups($0.properties, from: $0.origin) }
    }

    /// The namespaces of XMP the app names, by URI: the name of the group, and the prefix apps write them with, which
    /// a field's tooltip shows ("dc:subject").
    static let xmpNamespaces: [String: (name: String, prefix: String)] = [
        XMPNamespace.xmp: ("Basic", "xmp"),
        XMPNamespace.dublinCore: ("Dublin Core", "dc"),
        XMPNamespace.photoshop: ("Photoshop", "photoshop"),
        XMPNamespace.lightroom: ("Lightroom", "lr"),
        XMPNamespace.cameraRaw: ("Camera Raw", "crs"),
        XMPNamespace.tiff: ("TIFF", "tiff"),
        "http://ns.adobe.com/exif/1.0/": ("EXIF", "exif"),
        "http://cipa.jp/exif/1.0/": ("EXIF Extended", "exifEX"),
        "http://ns.adobe.com/exif/1.0/aux/": ("EXIF Aux", "aux"),
        "http://ns.adobe.com/xap/1.0/mm/": ("Media Management", "xmpMM"),
        "http://ns.adobe.com/xap/1.0/rights/": ("Rights", "xmpRights"),
        "http://iptc.org/std/Iptc4xmpCore/1.0/xmlns/": ("IPTC Core", "Iptc4xmpCore"),
        "http://iptc.org/std/Iptc4xmpExt/2008-02-29/": ("IPTC Extension", "Iptc4xmpExt"),
        "http://ns.camerabits.com/photomechanic/1.0/": ("Photo Mechanic", "photomechanic"),
        XMPNamespace.microsoftPhoto: ("Microsoft Photo", "MicrosoftPhoto"),
        // As some apps write it, without its last slash, which the rating is read from too.
        String(XMPNamespace.microsoftPhoto.dropLast()): ("Microsoft Photo", "MicrosoftPhoto"),
        XMPNamespace.darktable: ("darktable", "darktable"),
        XMPNamespace.digiKam: ("digiKam", "digiKam"),
    ]

    /// The namespaces ImageIO fills in a picture's own metadata from its EXIF and TIFF, which the groups of the same
    /// names show already: left out of the picture's own XMP, kept in a sidecar's, which ImageIO adds nothing to.
    static let mirroredNamespaces: Set<String> = [
        XMPNamespace.tiff, "http://ns.adobe.com/exif/1.0/", "http://cipa.jp/exif/1.0/",
        "http://ns.adobe.com/exif/1.0/aux/",
    ]

    /// ImageIO's own namespace, which it adds to every packet it reads ("hasXMP"): no file holds it.
    static let imageIONamespace = "http://ns.apple.com/ImageIO/1.0/"

    /// An XMP property's name in words, capitalized as ImageIO's fields are: Dublin Core's "creator" reads "Creator".
    static func xmpFieldName(_ name: String) -> String {
        let words = fieldName(name)
        return words.prefix(1).uppercased() + words.dropFirst()
    }

    /// The groups of one packet: "XMP · Dublin Core" for the picture's own, "IMG_0138.xmp · Camera Raw" for a sidecar's
    /// ("XMP · Basic" for the namespace of the rating and the dates),
    /// the namespaces the app names in that order, then the rest by their URI, each group's fields A to Z.
    static func xmpGroups(_ properties: [XMPProperty], from origin: XMPOrigin) -> [Group] {
        let source: String
        switch origin {
        case .file: source = "XMP"
        case .sidecar(let name): source = name
        }
        var byNamespace: [String: [Field]] = [:]
        for property in properties {
            if property.namespace == imageIONamespace { continue }
            if case .file = origin, mirroredNamespaces.contains(property.namespace) { continue }
            let value = property.values.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter {
                !$0.isEmpty
            }
            .joined(separator: ", ")
            guard !value.isEmpty else { continue }
            let prefix = xmpNamespaces[property.namespace]?.prefix
            let key = prefix.map { "\($0):\(property.name)" } ?? property.namespace + property.name
            byNamespace[property.namespace, default: []].append(
                Field(key: key, name: Self.xmpFieldName(property.name), value: value))
        }
        let known = Array(xmpNamespaces.keys)
        func rank(_ namespace: String) -> Int {
            let order = [
                XMPNamespace.xmp, XMPNamespace.dublinCore, XMPNamespace.photoshop, XMPNamespace.lightroom,
                XMPNamespace.cameraRaw,
            ]
            return order.firstIndex(of: namespace) ?? (known.contains(namespace) ? order.count : order.count + 1)
        }
        let namespaces = byNamespace.keys.sorted { a, b in
            let (ra, rb) = (rank(a), rank(b))
            if ra != rb { return ra < rb }
            let (na, nb) = (xmpNamespaces[a]?.name ?? a, xmpNamespaces[b]?.name ?? b)
            // Two of one name (a namespace written two ways) in the order of their URIs, the same every time.
            let order = na.localizedStandardCompare(nb)
            return order == .orderedSame ? a < b : order == .orderedAscending
        }
        return namespaces.map { namespace in
            let fields = (byNamespace[namespace] ?? []).sorted {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
            return Group(name: "\(source) \u{00B7} \(xmpNamespaces[namespace]?.name ?? namespace)", fields: fields)
        }
    }
}
