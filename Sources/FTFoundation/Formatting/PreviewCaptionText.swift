// What the Previews view writes on and under its pictures: the details line of a caption, and the format's badge
import Foundation
import UniformTypeIdentifiers

public enum PreviewCaptionText {
    /// "1/250 · f/8 · ISO 100": the parts a picture's EXIF has, in that order; nil with none of them.
    public static func exposure(seconds: Double?, fNumber: Double?, iso: Int?) -> String? {
        var parts: [String] = []
        if let seconds, seconds > 0 {
            parts.append(
                seconds < 1
                    ? "1/\(Int((1 / seconds).rounded()))"
                    : "\(JSString.toFixed(seconds, seconds.rounded() == seconds ? 0 : 1))s")
        }
        if let fNumber, fNumber > 0 {
            parts.append("f/\(JSString.toFixed(fNumber, fNumber.rounded() == fNumber ? 0 : 1))")
        }
        if let iso, iso > 0 { parts.append("ISO \(iso)") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// A caption's second line: the exposure where the picture has it, otherwise the file's size and, for a PDF, its
    /// pages ("12 pages · 1.4 MB"). Nil with nothing to say (a folder).
    public static func details(exposure: String?, sizeBytes: Int64?, pages: Int?) -> String? {
        if let exposure { return exposure }
        var parts: [String] = []
        if let pages, pages > 0 { parts.append(pages == 1 ? "1 page" : "\(FormatLocale.count(pages)) pages") }
        if let sizeBytes { parts.append(SizeText.size(sizeBytes)) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The badge of a file's format: RAW for a camera's RAW, JPG for a JPEG, and the extension in capitals for the
    /// rest; nil for a file without an extension.
    public static func format(ofExtension fileExtension: String) -> String? {
        let lowered = fileExtension.lowercased()
        guard !lowered.isEmpty else { return nil }
        if let known = formats[lowered] { return known }
        if let type = UTType(filenameExtension: lowered), type.conforms(to: .rawImage) { return "RAW" }
        return lowered.uppercased()
    }

    /// The formats known by another name than their extension's.
    private static let formats = ["jpg": "JPG", "jpeg": "JPG", "jpe": "JPG", "tif": "TIFF", "tiff": "TIFF"]
}
