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
    /// Pictures share it and part on it: the picture takes a copy under this name, and the one named `keptBy` (by its
    /// name once renamed) keeps the sidecar itself.
    case copied(String, keptBy: String)
    /// Another picture of it in the sheet shows it, where they take it along together, or take one copy of it.
    case withAnother
}

struct BatchRenameTarget: Equatable, Sendable {
    /// A sidecar the Previews view folds into the picture, which takes the picture's new name in its own form.
    struct Sidecar: Equatable, Sendable {
        var path: String
        var name: String
        /// The sheet's other pictures it belongs to (a RAW's and its JPEG's `IMG_0138.xmp`), each listing it too: it
        /// is renamed when they all give it one name, shown under the last of them; where they part on it, each takes
        /// one (`SidecarParting`).
        var sharedWith: [String] = []
        /// Its pictures outside the sheet: they keep it, and the pictures renamed each take a copy.
        var keptBy: [String] = []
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
    /// The sidecars their pictures part on, of which the pictures renamed take copies: one a picture outside the sheet
    /// keeps, or one the plan would give two names or leaves with a picture of it.
    private var cachedParted: Set<DiskPath> = []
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
        // A sidecar a picture outside the sheet keeps is copied by those in it. One their new names would give two
        // names, or that a picture of it left as it is keeps, is parted on too: planned again with it copied, its old
        // name stays taken and each copy's new name is asked for.
        var parted = Set(
            sheet.targets.flatMap { $0.sidecars.filter { !$0.keptBy.isEmpty }.map { DiskPath($0.path) } })
        var made = makePlan(sheet, parted: parted)
        // Planned again until no more part: a plan with some copied may number another apart. Each round parts one
        // more at least, so it ends.
        while true {
            let apart = sharedApart(sheet, made, parted: parted)
            if apart.isEmpty { break }
            parted.formUnion(apart)
            made = makePlan(sheet, parted: parted)
        }
        cachedParted = parted
        cachedPlan = made
        return made
    }

    /// The plan with each picture's sidecars: those `parted` as copies, whose names the planner then asks for but
    /// doesn't give up, the others renamed with it. A sidecar pictures share is asked for by each, so they take one
    /// name for it, or one number, together. What held a picture back is told by its place among its sidecars.
    private func makePlan(_ sheet: Sheet, parted: Set<DiskPath>) -> BatchRenamePlan {
        let answer = sheet.inspect
        var itemsByPath: [DiskPath: BatchRenameInspection.Item] = [:]
        for item in answer?.items ?? [] { itemsByPath[DiskPath(item.path)] = item }
        var kept: [[Int]] = []
        let items = sheet.targets.map { target in
            let inspected = itemsByPath[DiskPath(target.path)]
            let renamed = target.sidecars.indices.filter { !parted.contains(DiskPath(target.sidecars[$0].path)) }
            let copied = target.sidecars.indices.filter { parted.contains(DiskPath(target.sidecars[$0].path)) }
            // The planner's places, the renamed ones then the copies, as places among the target's sidecars.
            kept.append(renamed + copied)
            return BatchRenameItem(
                path: target.path, name: target.name, isFolder: target.isFolder, createdAt: inspected?.createdAt,
                modifiedAt: inspected?.modifiedAt, takenAt: inspected?.takenAt,
                sidecars: renamed.map { target.sidecars[$0].name },
                copiedSidecars: copied.map { target.sidecars[$0].name })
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
        // Each picture's sidecars, after the items, under the names the preview shows them taking, and the copies.
        var sidecars: [BatchRenameRequest.Item] = []
        var copies: [BatchRenameRequest.Copy] = []
        let folders = folders
        for index in sheet.targets.indices {
            let caseSensitive =
                folders[DiskPath(NodePath.dirname(sheet.targets[index].path))]?.caseSensitive ?? false
            for (sidecar, outcome) in zip(sheet.targets[index].sidecars, sidecarNames(index)) {
                switch outcome {
                case .renamed(let name):
                    sidecars.append(.init(sourcePath: sidecar.path, destinationName: name, isFolder: false))
                case .copied(let name, _):
                    // Kept once any of the pictures giving it this name is renamed: each of them needs it.
                    let pictures = owners(of: sidecar, index).filter {
                        Self.nameGiven(to: sidecar, by: $0, sheet, plan, caseSensitive: caseSensitive)
                            .map { $0.utf8.elementsEqual(name.utf8) } ?? false
                    }
                    copies.append(
                        .init(
                            sourcePath: sidecar.path, destinationName: name,
                            picturePaths: pictures.map { sheet.targets[$0].path }))
                case .held, .keeps, .withAnother:
                    break
                }
            }
        }
        let separator = settings.mode == .format ? settings.separator : .space
        return BatchRenameRequest(
            items: items + sidecars, onConflict: settings.onConflict,
            numberSeparator: separator == .hyphen || separator == .underscore ? separator.rawValue : " ",
            copies: copies)
    }

    var canRename: Bool { request != nil }

    /// What becomes of each sidecar of the target at `index`, in its order (`BatchRenameSidecarName`). One its pictures
    /// take along together is shown under the last of them in the sheet; where they part on it, each picture renamed
    /// shows what it takes, a copy or the sidecar itself, and one name two of them give it is shown once, under the
    /// last.
    func sidecarNames(_ index: Int) -> [BatchRenameSidecarName] {
        guard let sheet, let plan, sheet.targets.indices.contains(index) else { return [] }
        let target = sheet.targets[index]
        guard !target.sidecars.isEmpty else { return [] }
        let caseSensitive = folders[DiskPath(NodePath.dirname(target.path))]?.caseSensitive ?? false
        return target.sidecars.map { sidecar in
            let owners = owners(of: sidecar, index)
            func given(by at: Int) -> String? {
                Self.nameGiven(to: sidecar, by: at, sheet, plan, caseSensitive: caseSensitive)
            }
            let parted = cachedParted.contains(DiskPath(sidecar.path))
            // Taken along together, or left with them: shown once, under the last of its pictures.
            if !parted && owners.last != index { return .withAnother }
            switch plan.items.indices.contains(index) ? plan.items[index] : .unchanged {
            case .unchanged:
                return .keeps
            case .problem(let wanted, _, _):
                return .held(
                    SidecarNames.renamed(sidecar.name, picture: target.name, to: wanted, caseSensitive: caseSensitive))
            case .rename:
                guard let mine = given(by: index) else { return .keeps }
                let same = { (left: String, right: String) in left.utf8.elementsEqual(right.utf8) }
                // A name the rename leaves as it is, byte for byte (only the picture's extension changed).
                if same(mine, sidecar.name) { return .keeps }
                // Shown under the last picture giving it this name.
                if owners.last(where: { given(by: $0).map { same($0, mine) } ?? false }) != index {
                    return .withAnother
                }
                guard parted else { return .renamed(mine) }
                // Only its case changed, on a disk that ignores case: the sidecar still matches the picture.
                if !caseSensitive && NameKeys.namesMatchIgnoringCase(mine, sidecar.name) { return .keeps }
                let renamed = owners.filter { given(by: $0) != nil }
                let parting = SidecarParting.of(
                    current: sidecar.name, newNames: renamed.compactMap(given(by:)),
                    kept: !sidecar.keptBy.isEmpty || renamed.count < owners.count, caseSensitive: caseSensitive)
                if let itself = parting.renamedTo, same(itself, mine) { return .renamed(mine) }
                return .copied(mine, keptBy: keeper(of: sidecar, owners: owners, parting, plan, sheet))
            }
        }
    }

    /// The places in the sheet of the pictures `sidecar` of the target at `index` belongs to, in order.
    private func owners(of sidecar: BatchRenameTarget.Sidecar, _ index: Int) -> [Int] {
        let targetIndex = targetIndex
        return ([index] + sidecar.sharedWith.compactMap { targetIndex[DiskPath($0)] }).sorted()
    }

    /// The name `sidecar` takes from the picture at `at` under `plan`; nil while that picture isn't renamed.
    nonisolated private static func nameGiven(
        to sidecar: BatchRenameTarget.Sidecar, by at: Int, _ sheet: Sheet, _ plan: BatchRenamePlan,
        caseSensitive: Bool
    ) -> String? {
        guard plan.items.indices.contains(at), case .rename(let new, _, _, _, _, _) = plan.items[at] else { return nil }
        return SidecarNames.renamed(
            sidecar.name, picture: sheet.targets[at].name, to: new, caseSensitive: caseSensitive)
    }

    /// The name of the picture that keeps a sidecar its pictures part on: the one whose new name it takes, else one
    /// left as it is (in the sheet, then outside it), else one whose new name leaves it its own.
    private func keeper(
        of sidecar: BatchRenameTarget.Sidecar, owners: [Int], _ parting: SidecarParting, _ plan: BatchRenamePlan,
        _ sheet: Sheet
    ) -> String {
        func newName(_ at: Int) -> String? {
            guard plan.items.indices.contains(at), case .rename(let new, _, _, _, _, _) = plan.items[at] else {
                return nil
            }
            return new
        }
        let caseSensitive = folders[DiskPath(NodePath.dirname(sidecar.path))]?.caseSensitive ?? false
        let renaming = owners.compactMap { at in newName(at).map { (at, $0) } }
        if let itself = parting.renamedTo,
            let (_, new) = renaming.last(where: { at, new in
                SidecarNames.renamed(
                    sidecar.name, picture: sheet.targets[at].name, to: new, caseSensitive: caseSensitive
                )
                .utf8.elementsEqual(itself.utf8)
            })
        {
            return new
        }
        if let staying = owners.first(where: { newName($0) == nil }) { return sheet.targets[staying].name }
        if let outside = sidecar.keptBy.first { return NodePath.basename(outside) }
        return renaming.first(where: { at, new in
            let given = SidecarNames.renamed(
                sidecar.name, picture: sheet.targets[at].name, to: new, caseSensitive: caseSensitive)
            return given.utf8.elementsEqual(sidecar.name.utf8)
                || (!caseSensitive && NameKeys.namesMatchIgnoringCase(given, sidecar.name))
        }).map(\.1) ?? sidecar.name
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

    /// The shared sidecars not `parted` already that `plan` would give two names, or that a picture of theirs left as
    /// it is keeps.
    private func sharedApart(_ sheet: Sheet, _ plan: BatchRenamePlan, parted: Set<DiskPath>) -> Set<DiskPath> {
        let targetIndex = targetIndex
        var apart = Set<DiskPath>()
        for (index, target) in sheet.targets.enumerated() {
            guard plan.items.indices.contains(index), case .rename = plan.items[index] else { continue }
            let caseSensitive = folders[DiskPath(NodePath.dirname(target.path))]?.caseSensitive ?? false
            for sidecar in target.sidecars where !sidecar.sharedWith.isEmpty && !parted.contains(DiskPath(sidecar.path))
            {
                if Self.sharedName(sidecar, of: target, sheet, plan, targetIndex, caseSensitive) == nil {
                    apart.insert(DiskPath(sidecar.path))
                }
            }
        }
        return apart
    }

    /// How many sidecars the rename takes along, renamed or copied, as the request asks for them.
    var sidecarRenameCount: Int {
        guard let sheet else { return 0 }
        return sheet.targets.indices.reduce(0) { count, index in
            guard !sheet.targets[index].sidecars.isEmpty else { return count }
            return count
                + sidecarNames(index).filter {
                    switch $0 {
                    case .renamed, .copied: true
                    case .held, .keeps, .withAnother: false
                    }
                }.count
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
