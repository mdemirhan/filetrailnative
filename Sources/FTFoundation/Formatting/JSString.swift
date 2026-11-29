import Foundation

/// Strings compared, searched and measured in UTF-16 code units, with no Unicode equivalence; Swift's
/// `String` does it by characters and takes NFC and NFD as equal. Name ranges and which names contain a
/// text depend on the code units, so the code goes through these helpers.
public enum JSString {
    /// Whether the code unit is white space, as trimming and splitting on white space count it: tab to carriage
    /// return, the space and no-break space, the other Unicode spaces, the line and paragraph separators, and the
    /// byte-order mark.
    static func isWhitespace(_ unit: UInt16) -> Bool {
        switch unit {
        case 0x09...0x0D, 0x20, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF:
            return true
        default:
            return false
        }
    }

    static func string(_ units: some Collection<UInt16>) -> String {
        String(decoding: units, as: UTF16.self)
    }

    /// The text without white space at either end.
    static func trimmed(_ text: String) -> String {
        trimmedUnits(Array(text.utf16), start: true, end: true)
    }

    /// The text without white space at its end.
    static func trimmedEnd(_ text: String) -> String {
        trimmedUnits(Array(text.utf16), start: false, end: true)
    }

    /// The text without white space at its start.
    static func trimmedStart(_ text: String) -> String {
        trimmedUnits(Array(text.utf16), start: true, end: false)
    }

    private static func trimmedUnits(_ units: [UInt16], start: Bool, end: Bool) -> String {
        var lower = 0
        var upper = units.count
        if start {
            while lower < upper, isWhitespace(units[lower]) { lower += 1 }
        }
        if end {
            while upper > lower, isWhitespace(units[upper - 1]) { upper -= 1 }
        }
        return string(units[lower..<upper])
    }

    /// The runs of text between white space, none empty.
    static func words(_ text: String) -> [String] {
        var words: [String] = []
        var current: [UInt16] = []
        for unit in text.utf16 {
            if isWhitespace(unit) {
                if !current.isEmpty {
                    words.append(string(current))
                    current.removeAll()
                }
            } else {
                current.append(unit)
            }
        }
        if !current.isEmpty { words.append(string(current)) }
        return words
    }

    /// The parts of `text` between separators, by code unit, none empty: unlike Swift's `split` on characters, a
    /// combining mark after the separator does not glue to it.
    static func components(_ text: String, separator: UInt16) -> [String] {
        text.utf16.split(separator: separator, omittingEmptySubsequences: true).map { string($0) }
    }

    /// Whether the two are the same code units; Swift's `==` takes the NFC and NFD spellings as equal.
    public static func equals(_ left: String, _ right: String) -> Bool {
        left.utf8.elementsEqual(right.utf8)
    }

    /// Where `needle` first starts in `haystack` at or after `start`, in UTF-16 units; nil when it doesn't.
    static func index(of needle: [UInt16], in haystack: [UInt16], from start: Int = 0) -> Int? {
        let count = needle.count
        guard start >= 0, count <= haystack.count else { return nil }
        if count == 0 { return min(start, haystack.count) }
        guard start <= haystack.count - count else { return nil }
        var position = start
        while position <= haystack.count - count {
            if haystack[position] == needle[0], haystack[position..<position + count].elementsEqual(needle) {
                return position
            }
            position += 1
        }
        return nil
    }

    /// Whether `needle`'s code units are somewhere in `haystack`'s.
    static func includes(_ haystack: String, _ needle: String) -> Bool {
        index(of: Array(needle.utf16), in: Array(haystack.utf16)) != nil
    }

    /// Whether `text` starts with `prefix`'s code units.
    static func hasPrefix(_ text: String, _ prefix: String) -> Bool {
        text.utf16.starts(with: prefix.utf16)
    }

    /// Whether `text` ends with `suffix`'s code units.
    static func hasSuffix(_ text: String, _ suffix: String) -> Bool {
        let units = Array(text.utf16)
        let tail = Array(suffix.utf16)
        return tail.count <= units.count && units[(units.count - tail.count)...].elementsEqual(tail)
    }

    /// Where `unit` last is, in UTF-16 units; nil when it isn't there.
    static func lastIndex(of unit: UInt16, in units: [UInt16]) -> Int? {
        units.lastIndex(of: unit)
    }

    /// Lowercased with no rule of a language: Unicode's full case mappings, and the Greek capital sigma lowered to
    /// the final form at the end of a word.
    static func lowercased(_ text: String) -> String {
        // ASCII lowers only A to Z, by itself: most text, and much faster than asking each scalar's mapping.
        if text.utf8.allSatisfy({ $0 < 0x80 }) {
            return String(decoding: text.utf8.map { (0x41...0x5A).contains($0) ? $0 + 0x20 : $0 }, as: UTF8.self)
        }
        var result = String.UnicodeScalarView()
        let scalars = Array(text.unicodeScalars)
        for (index, scalar) in scalars.enumerated() {
            if scalar.isASCII {
                let isUpper = (0x41...0x5A).contains(scalar.value)
                result.append(isUpper ? Unicode.Scalar(UInt8(scalar.value) + 0x20) : scalar)
            } else if scalar == "\u{03A3}" {
                result.append(isFinalSigma(scalars, at: index) ? "\u{03C2}" : "\u{03C3}")
            } else {
                result.append(contentsOf: scalar.properties.lowercaseMapping.unicodeScalars)
            }
        }
        return String(result)
    }

    // Unicode's Final_Sigma: after a cased letter (case-ignorable marks skipped), and not before one.
    private static func isFinalSigma(_ scalars: [Unicode.Scalar], at index: Int) -> Bool {
        var before = index - 1
        while before >= 0, scalars[before].properties.isCaseIgnorable { before -= 1 }
        guard before >= 0, scalars[before].properties.isCased else { return false }
        var after = index + 1
        while after < scalars.count, scalars[after].properties.isCaseIgnorable { after += 1 }
        return after >= scalars.count || !scalars[after].properties.isCased
    }

    /// `value` with `digits` decimals, as JavaScript's `toFixed` writes it. The exact decimal expansion is rounded half
    /// up (away from zero), where C's `printf` rounds a tie to even: 2.25 gives "2.3", -9.96 to one decimal "-10.0";
    /// infinity and not-a-number are written as JavaScript writes them.
    static func toFixed(_ value: Double, _ digits: Int) -> String {
        // JavaScript refuses fewer than none; here they are none.
        let digits = max(0, digits)
        guard value.isFinite else { return value.isNaN ? "NaN" : value < 0 ? "-Infinity" : "Infinity" }
        // The sign apart, so a carry from rounding never reaches it; -0 is written as 0, as JavaScript writes it.
        if value < 0 { return "-" + toFixed(-value, digits) }
        if value == 0, value.sign == .minus { return toFixed(0, digits) }
        let exact = String(format: "%.60f", value)
        let parts = exact.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let integerDigits = Array(parts[0].utf8)
        let fractionDigits = parts.count > 1 ? Array(parts[1].utf8) : []
        var kept = integerDigits + fractionDigits.prefix(digits)
        if fractionDigits.count > digits, fractionDigits[digits] >= UInt8(ascii: "5") {
            var position = kept.count - 1
            while position >= 0 {
                if kept[position] == UInt8(ascii: "9") {
                    kept[position] = UInt8(ascii: "0")
                    position -= 1
                } else {
                    kept[position] += 1
                    break
                }
            }
            if position < 0 { kept.insert(UInt8(ascii: "1"), at: 0) }
        }
        let integerCount = kept.count - digits
        let integerPart = String(decoding: kept[..<integerCount], as: UTF8.self)
        return digits == 0 ? integerPart : "\(integerPart).\(String(decoding: kept[integerCount...], as: UTF8.self))"
    }

    /// The string as a JSON string literal: in quotes, with quotes, backslashes, control characters and lone
    /// surrogates escaped.
    static func jsonQuoted(_ text: String) -> String {
        var out = "\""
        let units = Array(text.utf16)
        var index = 0
        while index < units.count {
            let unit = units[index]
            index += 1
            switch unit {
            case 0x22: out += "\\\""
            case 0x5C: out += "\\\\"
            case 0x08: out += "\\b"
            case 0x0C: out += "\\f"
            case 0x0A: out += "\\n"
            case 0x0D: out += "\\r"
            case 0x09: out += "\\t"
            case 0..<0x20: out += String(format: "\\u%04x", unit)
            case 0xD800...0xDBFF where index < units.count && (0xDC00...0xDFFF).contains(units[index]):
                out += String(decoding: [unit, units[index]], as: UTF16.self)
                index += 1
            case 0xD800...0xDFFF: out += String(format: "\\u%04x", unit)
            default: out += String(decoding: [unit], as: UTF16.self)
            }
        }
        return out + "\""
    }
}

/// A path used as a key by its exact bytes, so the NFC and NFD spellings of a name are two keys.
typealias ExactKey = DiskPath

extension Date {
    /// Milliseconds since 1970, rounded to the nearest whole one.
    public var epochMilliseconds: Double {
        (timeIntervalSince1970 * 1000).rounded()
    }

    public init(epochMilliseconds: Double) {
        self.init(timeIntervalSince1970: epochMilliseconds / 1000)
    }
}
