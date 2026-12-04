// Whether the viewer can show a file's content, or shows a card for it
import Foundation

/// What the viewer does with a file, by its name: shows what is in it, or shows a card (its icon, name, kind, size and
/// date, and one button) for a file whose content it has nothing meaningful to show for.
///
/// Content is what a person opens a file to look at: pictures (camera RAWs, DNG and HEIC among them), PDFs, text and
/// source code, Markdown, movies and sound, fonts and 3D models, and the documents Quick Look draws (Word, Excel and
/// PowerPoint, Pages, Numbers and Keynote, RTF): every kind Settings → Previews names (`PreviewKind`) but "Everything
/// else". What isn't content is what is opened to be run or taken apart: apps, installers, disk images, archives,
/// scripts that run when opened (`.command`, `.tool`, compiled AppleScript), web links, and other packages. A name the
/// rule doesn't know is content when the file holds text (a README, a Makefile), which only its bytes can tell.
///
/// Double-click and Return set to Show in Viewer go by the same rule: what isn't content always opens.
public enum ViewerContent: Equatable, Sendable {
    /// The viewer shows what is in it.
    case shows
    /// A name the rule doesn't know: shown when the file holds text, a card otherwise.
    case showsIfText
    /// A card, with the button the kind has.
    case card(ViewerCard)

    /// What the viewer does with the item called `name`. `isPackage`: a folder macOS shows as one file (an app, an
    /// RTFD, a Pages document saved as a package).
    public static func of(name: String, isPackage: Bool) -> ViewerContent {
        let lowered = name.lowercased()
        let fileExtension = Self.fileExtension(of: lowered)
        if webLinkExtensions.contains(fileExtension) { return .card(.webLink) }
        if installerExtensions.contains(fileExtension) { return .card(.installer) }
        if DiskImageTypes.extensions.contains(fileExtension) { return .card(.diskImage) }
        if appExtensions.contains(fileExtension) { return .card(.app) }
        if !isPackage, ArchiveNames.isArchive(name) { return .card(.archive) }
        if scriptExtensions.contains(fileExtension) { return .card(.other) }
        let kind = PreviewKind.of(fileExtension: fileExtension)
        if isPackage {
            return kind == .other && !documentPackageExtensions.contains(fileExtension) ? .card(.other) : .shows
        }
        return kind == .other ? .showsIfText : .shows
    }

    /// Whether a file called `name` holding `prefix` (its first bytes, `TextDecoding.sniffLength` of them) is shown.
    public static func shows(name: String, isPackage: Bool, prefix: () -> Data?) -> Bool {
        switch of(name: name, isPackage: isPackage) {
        case .shows: true
        case .card: false
        case .showsIfText: prefix().map(TextDecoding.looksLikeText) ?? false
        }
    }

    /// The extension of a lowercased name, after its last dot; empty for none, and for a name that only starts with
    /// one (`.gitignore`).
    private static func fileExtension(of name: String) -> String {
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return "" }
        return String(name[name.index(after: dot)...])
    }

    /// An internet location: Safari's and Finder's `.webloc`, Windows' `.url`, the older `.inetloc`.
    static let webLinkExtensions: Set<String> = ["webloc", "url", "inetloc"]
    static let installerExtensions: Set<String> = ["pkg", "mpkg"]
    static let appExtensions: Set<String> = ["app"]
    /// Documents saved as packages that Quick Look draws, past those `PreviewKind` names (Pages, Keynote, Numbers).
    static let documentPackageExtensions: Set<String> = ["rtfd"]
    /// Run when opened, or compiled: Terminal runs a `.command` or a `.tool`, Script Editor opens a compiled script.
    /// A shell script (`.sh`) or a Python one is source code, shown as text.
    static let scriptExtensions: Set<String> = ["command", "tool", "scpt", "scptd", "workflow", "action"]
}

/// The kinds of card, each with its own button and the line under its details.
public enum ViewerCard: String, CaseIterable, Sendable, Hashable {
    /// Open; the line is its version.
    case app
    /// Extract, as File ▸ Extract.
    case archive
    /// Mount, as opening it does.
    case diskImage
    /// Open with Installer.
    case installer
    /// A symbolic link or an alias whose original isn't shown: Show Original; the line is where it leads.
    case link
    /// Open in the browser; the line is its address.
    case webLink
    /// Open with its app.
    case other
    /// A folder selected in the Viewer view: Open goes into it, staying in the Viewer; the line is how many items it
    /// holds.
    case folder

    /// The button's title. `appName`: the app the file opens in (the browser, for a web link); nil when none is known.
    public func buttonTitle(appName: String?) -> String {
        switch self {
        case .app: "Open"
        case .archive: "Extract"
        case .diskImage: "Mount"
        case .installer: "Open with \(appName ?? "Installer")"
        case .link: MakeAlias.showOriginalLabel
        case .webLink: appName.map { "Open in \($0)" } ?? "Open"
        case .other: appName.map { "Open with \($0)" } ?? "Open"
        case .folder: "Open"
        }
    }

    /// The line under the details: an app's version, where a link leads, a web link's address, how many items a
    /// folder holds; nil for none.
    public static func extraLine(
        _ card: ViewerCard, version: String?, original: String?, address: String?, items: Int? = nil
    ) -> String? {
        switch card {
        case .app: version.map { "Version \($0)" }
        case .link: original
        case .webLink: address
        case .folder: items.map { $0 == 1 ? "1 item" : "\(FormatLocale.count($0)) items" }
        case .archive, .diskImage, .installer, .other: nil
        }
    }
}
