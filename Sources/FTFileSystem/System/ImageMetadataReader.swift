// Every field ImageIO reads of a picture, for the Info panel's All Metadata…
import FTFoundation
import Foundation
import ImageIO

public enum ImageMetadataReader {
    /// The metadata of the picture at `path`, from its header; nil where ImageIO can't read it. It is read when asked
    /// for, for the one picture, off the main thread.
    public static func read(_ path: String, dates: DateText = .shared) -> ImageMetadata? {
        guard let (properties, source) = header(path) else { return nil }
        // Its XMP, its own then its sidecars', by namespace. A sidecar that says it is for another extension
        // (`photoshop:SidecarForExtension`, the RAW's beside its JPEG) is that picture's, as everywhere else.
        var xmp: [(origin: XMPOrigin, properties: [XMPProperty])] = []
        if let own = XMPReader.embeddedProperties(in: source) { xmp.append((.file, own)) }
        let ownExtension = NodePath.extname(path).dropFirst().lowercased()
        for sidecar in XMPLookup.sidecars(ofPicture: path) {
            guard let read = XMPReader.sidecarProperties(at: sidecar) else { continue }
            if let named = XMPFields(read).sidecarForExtension, !named.isEmpty, named != ownExtension { continue }
            xmp.append((.sidecar(NodePath.basename(sidecar)), read))
        }
        return ImageMetadata(properties: properties, xmp: xmp, dates: dates)
    }

    /// ImageIO's properties of the picture's first image, as plain values, and its source, open; nil for a file whose
    /// data is in iCloud only, which reading would download.
    private static func header(_ path: String) -> (properties: [String: MetadataValue], source: CGImageSource)? {
        var info = stat()
        guard stat(path, &info) == 0, info.st_flags & UInt32(SF_DATALESS) == 0 else { return nil }
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, options),
            CGImageSourceGetCount(source) > 0,
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, options) as? [String: Any]
        else { return nil }
        return (properties.compactMapValues(value), source)
    }

    /// A value of ImageIO's as a plain one; nil for a kind of value it never gives.
    static func value(_ any: Any) -> MetadataValue? {
        switch any {
        case let text as String: return .text(text)
        case let number as NSNumber:
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return .flag(number.boolValue) }
            return CFNumberIsFloatType(number as CFNumber) ? .number(number.doubleValue) : .integer(number.intValue)
        case let list as [Any]: return .list(list.compactMap(value))
        case let dictionary as [String: Any]: return .group(dictionary.compactMapValues(value))
        case let data as Data: return .bytes(data.count)
        default: return nil
        }
    }
}
