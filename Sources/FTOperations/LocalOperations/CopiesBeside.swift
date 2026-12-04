// The copies a rename or New Folder with Selection makes along the way: a sidecar two pictures share, when only one of
// them goes, so each keeps one
import FTFileSystem
import FTFoundation
import Foundation

extension LocalOperations {
    /// What copying one file came to: its item for the result, a copy (`mode` `.copy`, so no window follows it as a
    /// move), and when it was made, the step Undo takes it back by.
    struct MadeCopy: Sendable {
        var item: WriteOperationItem
        var step: UndoStep?
    }

    /// Copies the file at `source` to `destination` with its metadata, never over an item there; a name taken is
    /// said, never numbered. Blocks on the disk: call it off the main thread.
    static func copyFile(_ source: String, to destination: String, _ fileSystem: any LocalWriteFileSystem) -> MadeCopy {
        do {
            try fileSystem.copyFile(source, destination, stop: nil, onProgress: nil)
        } catch {
            return MadeCopy(
                item: WriteOperationItem(
                    sourcePath: source, destinationPath: destination, status: .failed,
                    error: describeWriteError(
                        error, missing: NodePath.basename(source), existing: NodePath.basename(destination)),
                    mode: .copy),
                step: nil)
        }
        let step = UndoStep.created(
            path: destination, id: readItemId({ try fileSystem.lstat($0) }, destination),
            stamp: readItemStamp(StampReader(fileSystem), destination))
        return MadeCopy(
            item: WriteOperationItem(
                sourcePath: source, destinationPath: destination, status: .completed, mode: .copy),
            step: step)
    }

    /// What the write does to the pictures a copy is made for, in the words that say a copy left out because none of
    /// them did it.
    enum CopiedFor: Sendable {
        /// The pictures are renamed.
        case rename
        /// The pictures go into a new folder.
        case move

        /// Why a copy made for `pictures` was left out: none of them was renamed, or went.
        func notMade(_ pictures: [String]) -> String {
            let names = pictures.map { "\u{201C}\(NodePath.basename($0))\u{201D}" }.joined(separator: ", ")
            switch self {
            case .rename:
                if pictures.isEmpty { return "Not made: nothing was renamed." }
                return "Not made: \(names) \(pictures.count == 1 ? "wasn\u{2019}t" : "weren\u{2019}t") renamed."
            case .move:
                if pictures.isEmpty { return "Not made: nothing went in." }
                return "Not made: \(names) didn\u{2019}t go."
            }
        }
    }

    /// `copy`, made for `pictures`, kept where one of them was done (`done`: renamed, or gone), or where it was made
    /// for none of them in particular; otherwise the copy is removed again, which was made in this write and is its
    /// source's twin, and said not made in the words of `write`, with no step of Undo. One that can't be removed is
    /// kept, with its step. Blocks on the disk.
    static func keptCopy(
        _ copy: MadeCopy, for pictures: [String], done: Set<NameKeys.Exact>, _ write: CopiedFor,
        _ fileSystem: any LocalWriteFileSystem
    ) -> MadeCopy {
        guard copy.step != nil, !pictures.isEmpty, !pictures.contains(where: { done.contains(NameKeys.Exact($0)) }),
            let destination = copy.item.destinationPath,
            (try? fileSystem.rm(destination, recursive: false, force: false)) != nil
        else { return copy }
        var item = copy.item
        item.status = .skipped
        item.error = write.notMade(pictures)
        return MadeCopy(item: item, step: nil)
    }

    /// Each of `copies` (a source and the path of its copy) made in turn, until `signal` stops them; those not begun
    /// are said so.
    static func copyFiles(
        _ copies: [(source: String, destination: String)], _ fileSystem: any LocalWriteFileSystem, signal: StopSignal
    ) -> [MadeCopy] {
        var made: [MadeCopy] = []
        for (index, copy) in copies.enumerated() {
            if signal.isStopped {
                made += LocalWriteResults.notStartedItems(copies[index...].map(\.source)).map {
                    var item = $0
                    item.mode = .copy
                    return MadeCopy(item: item, step: nil)
                }
                break
            }
            made.append(copyFile(copy.source, to: copy.destination, fileSystem))
        }
        return made
    }
}
