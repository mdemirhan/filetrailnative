import FTFileSystem
import FTFoundation
import Foundation

public enum LaunchContext {
    /// `resolveStartupFolderPath`: the folder named in `argv` (the launch arguments, without the executable's path) by
    /// `--folder <p>`, `--folder=<p>`, or the first positional argument that is not the app's own path; `~` is expanded
    /// and the path must be a directory.
    public static func resolveStartupFolderPath(
        argv: [String], cwd: String, homePath: String = DiskPath.home.string, appPath: String? = nil,
        isDirectory: (String) -> Bool = LaunchContext.isDirectoryOnDisk
    ) -> String? {
        guard
            let rawPath = folderOption(argv)
                ?? positionalFolderArgument(argv, cwd: cwd, homePath: homePath, appPath: appPath)
        else { return nil }
        // A relative path from `/`, where `open` starts every app, was meant from elsewhere (`launchFlagPath`).
        if cwd == "/", !rawPath.hasPrefix("/"), !rawPath.hasPrefix("~") { return nil }
        let candidate = resolveLaunchPath(rawPath, cwd: cwd, homePath: homePath)
        return isDirectory(candidate) ? candidate : nil
    }

    /// `describeOpenedPath`: what File Trail does with an item macOS asks it to open: a disk image is opened, a folder is
    /// shown, and any other item is shown selected in its folder. Nil for one that isn't there. `isDirectory` answers nil
    /// for that too.
    public static func describeOpenedPath(
        _ path: String, isDirectory: (String) -> Bool? = LaunchContext.isDirectoryIfThere
    ) -> OpenRequest? {
        // Before the folder test: a sparse bundle is a folder.
        if DiskImageNames.isDiskImagePath(path) { return OpenRequest(path: path, kind: .diskImage) }
        return isDirectory(path).map { OpenRequest(path: path, kind: $0 ? .folder : .reveal) }
    }

    public static func isDirectoryIfThere(_ path: String) -> Bool? {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) ? isDirectory.boolValue : nil
    }

    /// A path a launch flag names (`--user-data-dir`, `--automation`, `--out`, `--elements`, `--snapshot`), whole: `~`
    /// expanded, and a relative path taken from the folder the app was started in. Nil for a relative path when that
    /// folder is `/`: `open` starts every app there, so the path was meant from the folder the command was typed in,
    /// which the app can't know, and taken from `/` it names a folder that can't be written.
    public static func launchFlagPath(_ given: String, currentDirectory: String) -> String? {
        let expanded = (given as NSString).expandingTildeInPath
        if expanded.hasPrefix("/") { return NodePath.resolve(expanded) }
        guard !expanded.isEmpty, currentDirectory.hasPrefix("/"), currentDirectory != "/" else { return nil }
        return NodePath.resolve(NodePath.join(currentDirectory, expanded))
    }

    public static func resolveWorkingDirectory(envPWD: String?, cwd: String) -> String {
        if !cwd.isEmpty, cwd.hasPrefix("/") { return cwd }
        if let envPWD, envPWD.hasPrefix("/") { return envPWD }
        return cwd
    }

    public static func isDirectoryOnDisk(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    private static func folderOption(_ argv: [String]) -> String? {
        for (index, value) in argv.enumerated() where !value.isEmpty {
            if value == "--folder" {
                return argv.indices.contains(index + 1) ? argv[index + 1] : nil
            }
            if value.hasPrefix("--folder=") {
                let folder = String(value.dropFirst("--folder=".count)).trimmingCharacters(in: .whitespacesAndNewlines)
                return folder.isEmpty ? nil : folder
            }
        }
        return nil
    }

    private static func positionalFolderArgument(_ argv: [String], cwd: String, homePath: String, appPath: String?)
        -> String?
    {
        for value in argv {
            if value.isEmpty || value.hasPrefix("-") { continue }
            if let appPath, resolveLaunchPath(value, cwd: cwd, homePath: homePath) == appPath { continue }
            return value
        }
        return nil
    }

    private static func resolveLaunchPath(_ rawPath: String, cwd: String, homePath: String) -> String {
        if rawPath == "~" { return homePath }
        if rawPath.hasPrefix("~/") { return NodePath.resolve(NodePath.join(homePath, String(rawPath.dropFirst(2)))) }
        return rawPath.hasPrefix("/") ? rawPath : NodePath.resolve(NodePath.join(cwd, rawPath))
    }
}
