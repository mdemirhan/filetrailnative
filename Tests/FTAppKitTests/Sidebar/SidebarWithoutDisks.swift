// A sidebar for a test of its own, whose Locations list no disk: none the Mac has mounted, nor one another test
// mounts or lists meanwhile, moves its rows or what its tree has room for
import FTFileSystem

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
