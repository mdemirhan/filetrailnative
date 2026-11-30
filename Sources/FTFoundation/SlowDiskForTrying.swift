// A slow disk to try the app on by hand, in a debug build: the reads of files wait as a share's or an external disk's
import Foundation

/// A disk that is slow to answer, for trying by hand how the app does on one, in a debug build only:
/// `FILETRAIL_SLOW_DISK_MS` makes each read of a file's header or picture wait that many milliseconds, and the files
/// named in `FILETRAIL_STUCK_FILES` (comma-separated names) wait three seconds, as a share that stopped answering does.
/// What is kept on this Mac (the previews' and the facts' caches) isn't slowed. A release build reads at once.
public enum SlowDiskForTrying {
    #if DEBUG
        static let delay: TimeInterval =
            (ProcessInfo.processInfo.environment["FILETRAIL_SLOW_DISK_MS"].flatMap(Double.init) ?? 0) / 1000
        static let stuck = Set(
            (ProcessInfo.processInfo.environment["FILETRAIL_STUCK_FILES"] ?? "").split(separator: ",").map {
                $0.trimmingCharacters(in: .whitespaces)
            })
    #endif

    /// Waits before `path` is read, as the slow disk would.
    public static func wait(before path: String) {
        #if DEBUG
            if !stuck.isEmpty, stuck.contains(NodePath.basename(path)) { Thread.sleep(forTimeInterval: 3) }
            if delay > 0 { Thread.sleep(forTimeInterval: delay) }
        #endif
    }
}
