import Foundation

extension BatchRename {
    // Past this many, a number is given without looking further (a folder can't hold that many names like it in
    // practice).
    private static let maxAddedNumber = 100_000

    /// Every item's new name, with clashes settled as the setting says: a number added (" 2", " 3"), the item left as
    /// it is, or the rename held until the name is changed. A name is taken when another item in its folder has it,
    /// or will have it once the rename is done; an item in the batch that changes its name gives its old one up, so
    /// names can be swapped. Items keep their order: the first to ask for a name gets it. A picture's sidecars
    /// (`BatchRenameItem.sidecars`) take its new name with it, so their names are asked for with its own: it is given
    /// a name only where theirs are free too, a number goes to all of them, and one left as it is keeps them as they
    /// are. A sidecar two pictures share (a RAW's and its JPEG's `IMG_0138.xmp`) is among the sidecars of each: the name
    /// one of them gives it is no clash for the other giving it the same, so the two take one name, or one number,
    /// together. A copy of a sidecar a picture takes (`BatchRenameItem.copiedSidecars`) asks for its name with the
    /// picture's too, but gives up no name, and finds taken any name the folder has now.
    public static func planBatchRename(_ input: BatchRenamePlanInput) -> BatchRenamePlan {
        let proposed = proposeNames(settings: input.settings, items: input.items, now: input.now)
        var plan = [BatchRenamePlanItem](repeating: .unchanged, count: input.items.count)
        var takenSidecars: [Int: [Int]] = [:]
        // The names an item has now and gives up, and would have as `name`: its own, then its sidecars' in their own
        // form, then its copies'.
        func oldNames(_ item: BatchRenameItem) -> [String] { [item.name] + item.sidecars }
        func newNames(_ item: BatchRenameItem, _ name: String, caseSensitive: Bool) -> [String] {
            [name]
                + (item.sidecars + item.copiedSidecars).map {
                    SidecarNames.renamed($0, picture: item.name, to: name, caseSensitive: caseSensitive)
                }
        }
        // Each item's place in the batch, grouped by the folder it is in, in the order the folders first appear. A
        // folder is told from another by its path's bytes.
        var folderOrder: [DiskPath] = []
        var byFolder: [DiskPath: [Int]] = [:]
        for (index, item) in input.items.enumerated() {
            let key = DiskPath(parentPath(of: item.path))
            if byFolder[key] == nil { folderOrder.append(key) }
            byFolder[key, default: []].append(index)
        }

        for folderKey in folderOrder {
            let entries = byFolder[folderKey] ?? []
            let folder = input.folders[folderKey]
            let caseSensitive = folder?.caseSensitive ?? false
            func key(_ name: String) -> NameKeys.Exact {
                NameKeys.Exact(NameKeys.nameKey(name, caseSensitive: caseSensitive))
            }
            // Items that stay as they are, whatever happens: their names stay taken.
            var leftAsIs = Set<Int>()
            for index in entries {
                let item = input.items[index]
                guard case .renamed(let name, let segments, _, let emptyName) = proposed.names[index] else {
                    leftAsIs.insert(index)
                    continue
                }
                let invalid = emptyName ? "The name can\u{2019}t be only an extension." : ItemNames.error(for: name)
                let locked = input.cannotRename[DiskPath(item.path)]
                if invalid != nil || locked != nil {
                    plan[index] = .problem(
                        proposedName: name, segments: segments,
                        problem: invalid.map { .invalid(message: $0) } ?? .cannotRename(message: locked ?? ""))
                    leftAsIs.insert(index)
                }
            }
            var taken = Set((folder?.names ?? []).map(key))
            // What the folder has now: a copy is made before any name is given up.
            let there = taken
            // The number to try first for each name wanted more than once: names are only ever added to `taken`,
            // so the numbers below the last one given stay taken.
            var nextNumber: [NameKeys.Exact: Int] = [:]
            // The names given to items of the batch so far, and the items given each: one, or the pictures that gave
            // the sidecar they share that name.
            var given: [NameKeys.Exact: [Int]] = [:]
            // The sidecar, by its old name, each name given to a sidecar so far was given for.
            var givenSidecar: [NameKeys.Exact: NameKeys.Exact] = [:]
            // Whether the name at `place` among `item`'s new names (`names`) is taken: a name given already to the
            // same sidecar, by another picture sharing it, isn't.
            func isTaken(_ names: [NameKeys.Exact], _ place: Int, of item: BatchRenameItem) -> Bool {
                let name = names[place]
                if place > item.sidecars.count {
                    // A copy under the sidecar's own name, as the disk compares names, is none: nothing is asked.
                    if name == key((item.sidecars + item.copiedSidecars)[place - 1]) { return false }
                    if there.contains(name) { return true }
                }
                guard taken.contains(name) else { return false }
                guard place > 0, let sidecar = givenSidecar[name] else { return true }
                return sidecar != key((item.sidecars + item.copiedSidecars)[place - 1])
            }
            func clashes(_ item: BatchRenameItem, _ name: String) -> Bool {
                let names = newNames(item, name, caseSensitive: caseSensitive).map(key)
                return names.indices.contains { isTaken(names, $0, of: item) }
            }
            func give(_ item: BatchRenameItem, _ name: String, to index: Int) {
                for (place, name) in newNames(item, name, caseSensitive: caseSensitive).map(key).enumerated() {
                    taken.insert(name)
                    given[name, default: []].append(index)
                    if place > 0 { givenSidecar[name] = key((item.sidecars + item.copiedSidecars)[place - 1]) }
                }
            }
            // Items skipped for a clash: they keep their old names.
            var skipped: [Int] = []
            // The old names of the items renamed are given up, and those of the items left as they are stay taken, a
            // sidecar shared by one of each among them.
            for index in entries where !leftAsIs.contains(index) {
                for name in oldNames(input.items[index]) { taken.remove(key(name)) }
            }
            for index in entries where leftAsIs.contains(index) {
                for name in oldNames(input.items[index]) { taken.insert(key(name)) }
            }
            for index in entries {
                let item = input.items[index]
                guard !leftAsIs.contains(index),
                    case .renamed(let name, let segments, let usedCreated, _) = proposed.names[index]
                else { continue }
                let wanted = key(name)
                let group = newNames(item, name, caseSensitive: caseSensitive).map(key)
                if !clashes(item, name) {
                    give(item, name, to: index)
                    plan[index] = renamed(
                        item, name: name, segments: segments, usedCreatedForTaken: usedCreated, addedNumber: nil,
                        numberedForItemInBatch: false)
                    continue
                }
                if !taken.contains(wanted) {
                    takenSidecars[index] = group.indices.dropFirst().filter { isTaken(group, $0, of: item) }.map {
                        $0 - 1
                    }
                }
                let byItemInBatch = group.indices.contains { isTaken(group, $0, of: item) && given[group[$0]] != nil }
                switch input.settings.onConflict {
                case .number:
                    let numbered = findNumberedName(
                        name: name, segments: segments, item: item, settings: input.settings,
                        firstNumber: nextNumber[wanted] ?? 2, isTaken: { clashes(item, $0) })
                    give(item, numbered.name, to: index)
                    nextNumber[wanted] = numbered.number + 1
                    let tooLong = ItemNames.error(for: numbered.name)
                    // "File 1 2.jpg" asking for the taken "File 1.jpg" is numbered back to its own name: it stays
                    // as it is.
                    if sameAfterNFC(numbered.name, item.name) {
                        plan[index] = .unchanged
                        continue
                    }
                    plan[index] =
                        tooLong == nil
                        ? renamed(
                            item, name: numbered.name, segments: numbered.segments, usedCreatedForTaken: usedCreated,
                            addedNumber: numbered.number, numberedForItemInBatch: byItemInBatch)
                        : .problem(
                            proposedName: numbered.name, segments: numbered.segments,
                            problem: .invalid(message: tooLong ?? ""))
                case .skip, .block:
                    let skip = input.settings.onConflict == .skip
                    plan[index] = .problem(
                        proposedName: name, segments: segments,
                        problem: skip
                            ? .skippedTaken(byItemInBatch: byItemInBatch) : .taken(byItemInBatch: byItemInBatch)
                    )
                    if skip { skipped.append(index) }
                }
            }
            // An item skipped for a clash keeps its old name, so the items given that name find it taken and are
            // skipped too, keeping their own old names in turn, and so on along the chain. Nothing else changes: the
            // other items' names stay free. A picture skipped keeps its sidecars' old names too, and the pictures that
            // gave a sidecar they share the name kept are skipped together, so neither goes without it.
            var leftInChain = Set(skipped)
            while let next = skipped.popLast() {
                for old in oldNames(input.items[next]) {
                    for holder in given[key(old)] ?? [] {
                        guard holder != next, leftInChain.insert(holder).inserted,
                            case .renamed(let name, let segments, _, _) = proposed.names[holder]
                        else { continue }
                        plan[holder] = .problem(
                            proposedName: name, segments: segments, problem: .skippedTaken(byItemInBatch: false))
                        skipped.append(holder)
                    }
                }
            }
        }

        var renameCount = 0
        var unchangedCount = 0
        var skippedCount = 0
        var blockingCount = 0
        for item in plan {
            switch item {
            case .rename: renameCount += 1
            case .unchanged: unchangedCount += 1
            case .problem(_, _, let problem):
                switch problem {
                case .skippedTaken, .cannotRename: skippedCount += 1
                case .invalid, .taken: blockingCount += 1
                }
            }
        }
        return BatchRenamePlan(
            settingsError: proposed.settingsError, items: plan, renameCount: renameCount,
            unchangedCount: unchangedCount, skippedCount: skippedCount, blockingCount: blockingCount,
            takenSidecars: takenSidecars)
    }

    private static func renamed(
        _ item: BatchRenameItem, name: String, segments: [NameSegment], usedCreatedForTaken: Bool, addedNumber: Int?,
        numberedForItemInBatch: Bool
    ) -> BatchRenamePlanItem {
        .rename(
            name: name, segments: segments, addedNumber: addedNumber, numberedForItemInBatch: numberedForItemInBatch,
            usedCreatedForTaken: usedCreatedForTaken,
            becomesHidden: name.utf8.first == 0x2E && item.name.utf8.first != 0x2E)
    }

    // The name with the first free number added before its extension: "Lisbon 2.jpg". Format numbers with the
    // separator it uses; other modes with a space, as macOS numbers copies.
    private static func findNumberedName(
        name: String, segments: [NameSegment], item: BatchRenameItem, settings: BatchRenameSettings,
        firstNumber: Int, isTaken: (String) -> Bool
    ) -> (name: String, segments: [NameSegment], number: Int) {
        let separator = settings.mode == .format && settings.separator != .none ? settings.separator.rawValue : " "
        func candidate(_ number: Int) -> NumberedNames.Numbered {
            NumberedNames.addNumberToName(name, isFolder: item.isFolder, separator: separator, number: number)
        }
        var number = firstNumber
        while isTaken(candidate(number).name) && number < maxAddedNumber {
            number += 1
        }
        let numbered = candidate(number)
        return (
            numbered.name,
            mergeSegments(
                splitSegments(segments, at: numbered.keptStemLength).before
                    + [NameSegment(text: "\(separator)\(number)", changed: true)]
                    + splitSegments(segments, at: numbered.stemLength).after),
            number
        )
    }

    private static func splitSegments(_ segments: [NameSegment], at offset: Int) -> (
        before: [NameSegment], after: [NameSegment]
    ) {
        var before: [NameSegment] = []
        var after: [NameSegment] = []
        var position = 0
        for segment in segments {
            let units = Array(segment.text.utf16)
            let end = position + units.count
            if end <= offset {
                before.append(segment)
            } else if position >= offset {
                after.append(segment)
            } else {
                let cut = offset - position
                before.append(NameSegment(text: JSString.string(units[..<cut]), changed: segment.changed))
                after.append(NameSegment(text: JSString.string(units[cut...]), changed: segment.changed))
            }
            position = end
        }
        return (before, after)
    }
}
