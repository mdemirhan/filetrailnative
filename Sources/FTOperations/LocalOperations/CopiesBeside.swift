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
