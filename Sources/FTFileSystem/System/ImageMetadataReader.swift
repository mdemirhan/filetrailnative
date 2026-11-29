// Every field ImageIO reads of a picture, for the Info panel's All Metadata…
import FTFoundation
import Foundation
import ImageIO

public enum ImageMetadataReader {
    /// The metadata of the picture at `path`, from its header; nil where ImageIO can't read it. It is read when asked
    /// for, for the one picture, off the main thread.
    public static func read(_ path: String, dates: DateText = .shared) -> ImageMetadata? {
        properties(path).map { ImageMetadata(properties: $0, dates: dates) }
    }

    /// ImageIO's properties of the picture's first image, as plain values.
    static func properties(_ path: String) -> [String: MetadataValue]? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, options),
            CGImageSourceGetCount(source) > 0,
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, options) as? [String: Any]
        else { return nil }
        return properties.compactMapValues(value)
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
