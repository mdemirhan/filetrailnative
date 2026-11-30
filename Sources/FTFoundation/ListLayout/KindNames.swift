// The words the app gives an item's kind itself, where the system's own (`FileKind`) aren't asked or there are none
import Foundation

/// The app's own words for an item's kind, beside the system's: one place, so the Kind column, the Info panel and
/// search say the same. The system names files and most packages ("JPEG image", "Keynote Presentation"); these name
/// what it isn't asked about, and stand in where it gives nothing or hasn't been asked yet.
public enum KindNames {
    /// The fixed name of an item the system isn't asked about: a folder, a link, an alias, and the packages named by
    /// what they are. Nil for a file or another package, which the system names.
    public static func fixed(_ kind: EntryKind, fileExtension: String) -> String? {
        switch kind {
        case .directory: "Folder"
        case .symlinkDirectory, .symlinkFile: "Symbolic Link"
        case .alias, .aliasDirectory: "Alias"
        case .bundle:
            switch fileExtension.lowercased() {
            case "app": "Application"
            case "framework": "Framework"
            case "xcodeproj": "Xcode Project"
            case "playground": "Playground"
            default: nil
            }
        case .other: "Item"
        case .file: nil
        }
    }

    /// The name shown where the system gives none, or before it is asked: "MD File", "File", "Bundle".
    public static func fallback(_ kind: EntryKind, fileExtension: String) -> String {
        if let fixed = fixed(kind, fileExtension: fileExtension) { return fixed }
        if kind == .bundle { return "Bundle" }
        return fileExtension.isEmpty ? "File" : "\(fileExtension.uppercased()) File"
    }
}
