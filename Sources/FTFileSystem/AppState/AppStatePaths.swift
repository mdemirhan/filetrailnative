import FTFoundation
import Foundation

/// Where the app keeps its own files: one folder under Application Support, named for the bundle id.
public enum AppStatePaths {
    /// The same in every build, development and release.
    public static let bundleID = "com.filetrail.native"

    /// `~/Library/Application Support/<bundle id>`.
    public static func userDataDirectory(
        bundleID: String = bundleID, applicationSupport: URL? = nil
    ) -> URL {
        let base =
            applicationSupport
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? DiskPath.home.url(isDirectory: true).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent(bundleID, isDirectory: true)
    }

    /// `~/Library/Caches/<bundle id>/Previews`: the Previews view's pictures kept on disk (`PreviewDiskCache`).
    public static func previewsCache(bundleID: String = bundleID, caches: DiskPath? = nil) -> DiskPath {
        let base =
            caches
            ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first.flatMap {
                DiskPath(urlSpelling: $0)
            } ?? DiskPath.home.appending("Library/Caches")
        return base.appending(bundleID).appending("Previews")
    }

    /// `app-state.json` in the user data folder.
    public static func appState(in userData: URL) -> URL {
        userData.appendingPathComponent("app-state.json")
    }

    /// The opened folders for the Go To box, next to the state file.
    public static func visitedFolders(besideAppState appState: URL) -> URL {
        appState.deletingLastPathComponent().appendingPathComponent("visited-folders.json")
    }

    /// The folders chosen in Move To and Extract To, next to the state file.
    public static func destinationFolders(besideAppState appState: URL) -> URL {
        appState.deletingLastPathComponent().appendingPathComponent("destination-folders.json")
    }

    /// The commands run from the command palette, the last first, next to the state file.
    public static func recentCommands(besideAppState appState: URL) -> URL {
        appState.deletingLastPathComponent().appendingPathComponent("recent-commands.json")
    }

    /// `Templates` in the user data folder: the files File ▸ New File makes new files from.
    public static func templates(in userData: URL) -> URL {
        userData.appendingPathComponent("Templates", isDirectory: true)
    }

    /// The folders' views (View ▸ Folder View), next to the state file.
    public static func folderViews(besideAppState appState: URL) -> URL {
        appState.deletingLastPathComponent().appendingPathComponent("folder-views.json")
    }

    /// `logs/app.log` in the user data folder.
    public static func appLog(in userData: URL) -> URL {
        userData.appendingPathComponent("logs", isDirectory: true).appendingPathComponent("app.log")
    }
}
