import FTFoundation
import FTOperations
import Foundation

/// An item the sheet renames, as the list knows it (`BatchRenameTarget`).
/// What becomes of a sidecar in the Rename sheet.
enum BatchRenameSidecarName: Equatable {
    /// It takes its picture's new name, in its own form.
    case renamed(String)
    /// Its picture is held or left as it is for a problem: the name it would have taken.
    case held(String)
    /// Its name stays: its picture's does, or the new one gives it the same.
    case keeps
    /// Two pictures share it and their new names would give it two, or one of them keeps its name: it stays.
    case sharedApart
}

struct BatchRenameTarget: Equatable, Sendable {
    /// A sidecar the Previews view folds into the picture, which takes the picture's new name in its own form.
    struct Sidecar: Equatable, Sendable {
        var path: String
        var name: String
        /// The sheet's other pictures it belongs to (a RAW's and its JPEG's `IMG_0138.xmp`): it is renamed only when
        /// they all give it one name, and is listed under the last of them.
        var sharedWith: [String] = []
    }

    var path: String
    var name: String
    /// A folder (or a link to one) has no extension: its whole name is its name.
    var isFolder: Bool
    var sidecars: [Sidecar] = []
}

/// The Rename sheet for several items: what is shown, its settings (as last used) and saved presets, and the plan
/// built from them. Settings and presets are read when the sheet opens and saved with the app's preferences.
@MainActor
final class BatchRenameSheetModel {
    struct Sheet: Equatable {
        var targets: [BatchRenameTarget]
        /// When the sheet opened, for Today.
        var now: LocalDateTime
        /// What the items' checks found; nil while they are being asked.
        var inspect: BatchRenameInspection?
        /// Whether `inspect` includes the dates taken (asked for only when they are used).
        var inspectHasDatesTaken: Bool
        /// Why nothing can be renamed, whatever the settings: the checks couldn't be made, or they found the items
        /// on more than one disk.
        var inspectError: String?
    }

    /// What was saved: the settings and presets as the preferences hold them.
    struct Saved: Equatable {
        var settings: BatchRenameSettings
        var presets: [BatchRenamePreset]
    }

    /// What the sheet keeps with the app's preferences.
    enum Saving: Equatable {
        case settings(BatchRenameSettings)
        case presets([BatchRenamePreset])
    }

    typealias Inspector = @Sendable (BatchRenameInspectRequest) async throws -> BatchRenameInspection

    private let inspector: Inspector
    private let readSaved: @MainActor () throws -> Saved
    private let save: @MainActor (Saving) -> Void
    private let log: @MainActor (String) -> Void

    private(set) var sheet: Sheet? { didSet { changed() } }
    private(set) var settings = BatchRenameSettings.defaults { didSet { changed() } }
    private(set) var presets: [BatchRenamePreset] = [] { didSet { changed() } }
    private var inspectRequest = 0
    private var cachedPlan: BatchRenamePlan?
    private var cachedTargetIndex: [DiskPath: Int]?
    /// The sidecars two pictures share that the plan leaves as they are, their pictures getting two names.
    private var cachedApart: Set<DiskPath> = []
    /// Told after every change of what the sheet shows.
    var onChange: () -> Void = {}

    init(
        inspector: @escaping Inspector, readSaved: @escaping @MainActor () throws -> Saved,
        save: @escaping @MainActor (Saving) -> Void, log: @escaping @MainActor (String) -> Void = { _ in }
    ) {
        self.inspector = inspector
        self.readSaved = readSaved
        self.save = save
        self.log = log
    }

    private func changed() {
        cachedPlan = nil
        cachedTargetIndex = nil
        onChange()
    }

    /// Whether the settings use the dates taken (Format, Name and Date, Date Taken).
    static func needsDatesTaken(_ settings: BatchRenameSettings) -> Bool {
        settings.mode == .format && settings.nameFormat == .date && settings.dateSource == .taken
    }

    // MARK: Opening and closing

    /// Opens the sheet on `targets` (none: no sheet), with the settings last used and the presets saved; a failed read
    /// opens it with the defaults and is only logged. The items are checked at once.
    func open(_ targets: [BatchRenameTarget], now: Date = AppClock.now) {
        guard !targets.isEmpty else { return }
        var loaded = BatchRenameSettings.defaults
        do {
            let saved = try readSaved()
            loaded = saved.settings
            presets = saved.presets
        } catch {
            log("batch rename settings could not be read: \(error)")
        }
        settings = loaded
        sheet = Sheet(
            targets: targets, now: BatchRename.toLocalDateTime(now), inspect: nil, inspectHasDatesTaken: false,
            inspectError: nil)
        inspect(targets, includeDateTaken: Self.needsDatesTaken(loaded))
    }

    /// Closes the sheet: what was typed is kept for next time, whether or not anything was renamed; an answer still
    /// on its way is dropped.
    func close() {
        inspectRequest += 1
        saveSettings(settings)
        sheet = nil
    }

    // MARK: Settings

    func setSettings(_ next: BatchRenameSettings) {
        guard next != settings else { return }
        settings = next
        askForDatesTakenIfUsed()
    }

    /// Dates taken are read from the files, so only once they are used: the answer in hand is dropped and the items
    /// are asked again, once (not while an answer is awaited).
    private func askForDatesTakenIfUsed() {
        guard var current = sheet, Self.needsDatesTaken(settings), !current.inspectHasDatesTaken,
            current.inspect != nil
        else { return }
        current.inspect = nil
        sheet = current
        inspect(current.targets, includeDateTaken: true)
    }

    private func inspect(_ targets: [BatchRenameTarget], includeDateTaken: Bool) {
        inspectRequest += 1
        let requestId = inspectRequest
        let request = BatchRenameInspectRequest(paths: targets.map(\.path), includeDateTaken: includeDateTaken)
        let inspector = inspector
        Task { @MainActor [weak self] in
            let outcome: Result<BatchRenameInspection, any Error>
            do {
                outcome = .success(try await inspector(request))
            } catch {
                outcome = .failure(error)
            }
            guard let self, self.inspectRequest == requestId, var current = self.sheet else { return }
            switch outcome {
            case .success(let answer):
                current.inspect = answer
                current.inspectHasDatesTaken = includeDateTaken
                // A rename of several is of one disk: said at once, in the words the rename itself would refuse with.
                current.inspectError = answer.severalDisks ? BatchRenameExecution.severalDisksRefusal : nil
                self.sheet = current
                self.askForDatesTakenIfUsed()
            case .failure(let error):
                self.log("batch rename inspection failed: \(error)")
                current.inspectError = BatchRenameSheetText.inspectFailure
                self.sheet = current
            }
        }
    }

    private func saveSettings(_ next: BatchRenameSettings) {
        save(.settings(next))
    }

    // MARK: Presets

    /// Saves the settings as they are under `name`, replacing a preset of that name. Presets are saved at once.
    func savePreset(_ name: String) {
        guard let next = BatchRenamePresetList.saving(name, settings: settings, in: presets) else { return }
        savePresets(next)
    }

    func deletePreset(_ name: String) {
        savePresets(BatchRenamePresetList.deleting(name, from: presets))
    }

    private func savePresets(_ next: [BatchRenamePreset]) {
        presets = next
        save(.presets(next))
    }

    // MARK: The plan

    /// The items are being read (their dates, their folders' names).
    var checking: Bool { sheet.map { $0.inspect == nil && $0.inspectError == nil } ?? false }

    /// The new names, rebuilt from the settings and what the checks found (the names alone until they answer).
    var plan: BatchRenamePlan? {
        if let cachedPlan { return cachedPlan }
        guard let sheet else { return nil }
        // A sidecar two pictures share that their new names would give two names stays as it is: planned again
        // without it, its old name stays taken and its new one is asked for by no one.
        var made = makePlan(sheet, leaving: [])
        let apart = sharedApart(sheet, made)
        if !apart.isEmpty { made = makePlan(sheet, leaving: apart) }
        cachedApart = apart
        cachedPlan = made
        return made
    }

    /// The plan with each picture's sidecars but those `leaving`, whose names the planner then neither gives up nor
    /// asks for. A sidecar two pictures share is listed under the last of them, and asked for by each, so they take
    /// one name for it, or one number, together. What held a picture back is told by its place among all its
    /// sidecars, as the preview lists them, those it shares but another lists after them.
    private func makePlan(_ sheet: Sheet, leaving: Set<DiskPath>) -> BatchRenamePlan {
        let answer = sheet.inspect
        var itemsByPath: [DiskPath: BatchRenameInspection.Item] = [:]
        for item in answer?.items ?? [] { itemsByPath[DiskPath(item.path)] = item }
        // The shared sidecars each picture has that another lists.
        var sharing: [DiskPath: [BatchRenameTarget.Sidecar]] = [:]
        for target in sheet.targets {
            for sidecar in target.sidecars where !leaving.contains(DiskPath(sidecar.path)) {
                for other in sidecar.sharedWith { sharing[DiskPath(other), default: []].append(sidecar) }
            }
        }
        var kept: [[Int]] = []
        let items = sheet.targets.map { target in
            let inspected = itemsByPath[DiskPath(target.path)]
            let going = target.sidecars.indices.filter { !leaving.contains(DiskPath(target.sidecars[$0].path)) }
            let shared = sharing[DiskPath(target.path)] ?? []
            // The shared ones another lists take places after the picture's own.
            kept.append(going + shared.indices.map { target.sidecars.count + $0 })
            return BatchRenameItem(
                path: target.path, name: target.name, isFolder: target.isFolder, createdAt: inspected?.createdAt,
                modifiedAt: inspected?.modifiedAt, takenAt: inspected?.takenAt,
                sidecars: going.map { target.sidecars[$0].name } + shared.map(\.name))
        }
        var cannotRename: [DiskPath: String] = [:]
        for item in answer?.items ?? [] {
            if let reason = item.cannotRename { cannotRename[DiskPath(item.path)] = reason }
        }
        var made = BatchRename.planBatchRename(
            BatchRenamePlanInput(
                settings: settings, items: items, folders: folders, cannotRename: cannotRename, now: sheet.now))
        for (index, places) in made.takenSidecars where kept.indices.contains(index) {
            made.takenSidecars[index] = places.compactMap { kept[index].indices.contains($0) ? kept[index][$0] : nil }
        }
        return made
    }

    /// The folders the checks listed, by their paths.
    private var folders: [DiskPath: BatchRenameFolder] {
        var folders: [DiskPath: BatchRenameFolder] = [:]
        for listed in sheet?.inspect?.folders ?? [] {
            folders[DiskPath(listed.path)] = BatchRenameFolder(
                names: listed.names, caseSensitive: listed.caseSensitive)
        }
        return folders
    }

    /// What to ask the file operations to do, when the plan can be carried out: only the items to rename, with their
    /// final names and whether each is a folder, the conflict choice, and the separator a number added later takes.
    var request: BatchRenameRequest? {
        guard let sheet, let plan, sheet.inspect != nil, sheet.inspectError == nil, plan.settingsError == nil,
            plan.blockingCount == 0, plan.renameCount > 0
        else { return nil }
        let items = plan.items.enumerated().compactMap { index, item -> BatchRenameRequest.Item? in
            guard case .rename(let name, _, _, _, _, _) = item, sheet.targets.indices.contains(index) else {
                return nil
            }
            let target = sheet.targets[index]
            return BatchRenameRequest.Item(sourcePath: target.path, destinationName: name, isFolder: target.isFolder)
        }
        // Each picture's sidecars, after the items, under the names the preview shows them taking.
        let sidecars = sheet.targets.indices.flatMap { index in
            zip(sheet.targets[index].sidecars, sidecarNames(index)).compactMap {
                sidecar, outcome -> BatchRenameRequest.Item? in
                guard case .renamed(let name) = outcome else { return nil }
                return BatchRenameRequest.Item(sourcePath: sidecar.path, destinationName: name, isFolder: false)
            }
        }
        let separator = settings.mode == .format ? settings.separator : .space
        return BatchRenameRequest(
            items: items + sidecars, onConflict: settings.onConflict,
            numberSeparator: separator == .hyphen || separator == .underscore ? separator.rawValue : " ")
    }

    var canRename: Bool { request != nil }

    /// What becomes of each sidecar of the target at `index`, in its order (`BatchRenameSidecarName`).
    func sidecarNames(_ index: Int) -> [BatchRenameSidecarName] {
        guard let sheet, let plan, sheet.targets.indices.contains(index) else { return [] }
        let target = sheet.targets[index]
        guard !target.sidecars.isEmpty else { return [] }
        let caseSensitive = folders[DiskPath(NodePath.dirname(target.path))]?.caseSensitive ?? false
        return target.sidecars.map { sidecar in
            if cachedApart.contains(DiskPath(sidecar.path)) { return .sharedApart }
            switch plan.items.indices.contains(index) ? plan.items[index] : .unchanged {
            case .unchanged:
                return .keeps
            case .problem(let wanted, _, _):
                return .held(
                    SidecarNames.renamed(sidecar.name, picture: target.name, to: wanted, caseSensitive: caseSensitive))
            case .rename:
                guard let name = Self.sharedName(sidecar, of: target, sheet, plan, targetIndex, caseSensitive) else {
                    return .sharedApart
                }
                // A name the rename leaves as it is, byte for byte (only the picture's extension changed).
                return Array(name.utf8) == Array(sidecar.name.utf8) ? .keeps : .renamed(name)
            }
        }
    }

    /// The new name `sidecar` of `target` takes from its pictures' new names under `plan`: nil where one of them isn't
    /// renamed or would give it another.
    private static func sharedName(
        _ sidecar: BatchRenameTarget.Sidecar, of target: BatchRenameTarget, _ sheet: Sheet, _ plan: BatchRenamePlan,
        _ targetIndex: [DiskPath: Int], _ caseSensitive: Bool
    ) -> String? {
        func renamed(by path: String, named name: String) -> String? {
            guard let at = targetIndex[DiskPath(path)], plan.items.indices.contains(at),
                case .rename(let new, _, _, _, _, _) = plan.items[at]
            else { return nil }
            return SidecarNames.renamed(sidecar.name, picture: name, to: new, caseSensitive: caseSensitive)
        }
        guard let name = renamed(by: target.path, named: target.name) else { return nil }
        for other in sidecar.sharedWith {
            guard let at = targetIndex[DiskPath(other)], renamed(by: other, named: sheet.targets[at].name) == name
            else { return nil }
        }
        return name
    }

    /// The shared sidecars `plan` would give two names, or that a picture of theirs left as it is keeps.
    private func sharedApart(_ sheet: Sheet, _ plan: BatchRenamePlan) -> Set<DiskPath> {
        let targetIndex = targetIndex
        var apart = Set<DiskPath>()
        for (index, target) in sheet.targets.enumerated() {
            guard plan.items.indices.contains(index), case .rename = plan.items[index] else { continue }
            let caseSensitive = folders[DiskPath(NodePath.dirname(target.path))]?.caseSensitive ?? false
            for sidecar in target.sidecars where !sidecar.sharedWith.isEmpty {
                if Self.sharedName(sidecar, of: target, sheet, plan, targetIndex, caseSensitive) == nil {
                    apart.insert(DiskPath(sidecar.path))
                }
            }
        }
        return apart
    }

    /// How many sidecars the rename takes along, as the request asks for them.
    var sidecarRenameCount: Int {
        guard let sheet else { return 0 }
        return sheet.targets.indices.reduce(0) { count, index in
            guard !sheet.targets[index].sidecars.isEmpty else { return count }
            return count + sidecarNames(index).filter { if case .renamed = $0 { true } else { false } }.count
        }
    }

    /// Each target's place, by its path.
    private var targetIndex: [DiskPath: Int] {
        if let cachedTargetIndex { return cachedTargetIndex }
        var made: [DiskPath: Int] = [:]
        for (index, target) in (sheet?.targets ?? []).enumerated() { made[DiskPath(target.path)] = index }
        cachedTargetIndex = made
        return made
    }
}
