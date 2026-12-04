// A sidebar for a test of its own, whose Locations list no disk: none the Mac has mounted, nor one another test
// mounts or lists meanwhile, moves its rows or what its tree has room for
import FTFileSystem
import Testing

@testable import FTAppKit

extension SidebarVolumes {
    /// A list of disks of its own, for one test: `volumes`, never the Mac's.
    @MainActor static func listing(_ volumes: [Volume]) -> SidebarVolumes {
        let source = SidebarVolumes()
        source.override = volumes
        return source
    }
}

extension SidebarViewController {
    /// A sidebar whose Locations list no disk, before its view loads.
    @MainActor static func withoutDisks() -> SidebarViewController {
        let controller = SidebarViewController()
        controller.volumeSource = .listing([])
        return controller
    }
}

@MainActor
struct SidebarVolumesTests {
    // A list of disks of its own never watches the Mac's: read again (a window to the front, an eject returned), it
    // keeps what it lists.
    @Test func aListOfItsOwnNeverWatchesTheMacsDisks() {
        let source = SidebarVolumes.listing([])
        var told: [[Volume]] = []
        let token = source.observe { told.append($0) }
        source.refresh()
        #expect(!source.watchesDisks)
        #expect(source.volumes.isEmpty && !told.isEmpty && told.allSatisfy(\.isEmpty))
        token.cancel()
    }
}
