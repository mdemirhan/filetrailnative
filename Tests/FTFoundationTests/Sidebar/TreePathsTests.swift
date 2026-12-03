import Foundation
import Testing

@testable import FTFoundation

struct TreePathsTests {
    private static let composed = "/Users/demo/Caf\u{E9}"
    private static let decomposed = "/Users/demo/Cafe\u{301}"
    /// Paths that begin alike: a folder and the one inside it, a name that only starts like another, a name's two
    /// spellings, the top of the disk, a path ending in "/", and the empty path.
    private static let paths = [
        "", "/", "/Users", "/Users/", "/Users/demo", "/Users/demo2", "/Users/de", "/Users/demo/a", "/Users/demo/a/b",
        "/Users/demo/a b", composed, decomposed, composed + "/x", decomposed + "/x", "/Volumes/Backup",
        "/Volumes/Backup 2", "/Volumes/Backup/Photos",
    ]

    /// `isWithinRoot`'s rule, written out plainly: the folder itself, or the folder then "/", by UTF-8 code units;
    /// everything is within "/".
    private static func within(_ path: String, _ root: String) -> Bool {
        let path = Array(path.utf8)
        let root = Array(root.utf8)
        if root == Array("/".utf8) { return true }
        return path == root
            || (path.count > root.count && Array(path[..<root.count]) == root && path[root.count] == 0x2F)
    }

    @Test func aPathIsWithinAFolderByCodeUnitsTheFolderOrTheFolderThenASlash() {
        for path in Self.paths {
            for root in Self.paths {
                #expect(TreePaths.isWithinRoot(path, root) == Self.within(path, root), "\(path) in \(root)")
            }
        }
        // A path that came through Foundation, held as UTF-16, is compared by the same code units.
        let bridged = NSString(string: Self.decomposed + "/x") as String
        #expect(TreePaths.isWithinRoot(bridged, Self.decomposed))
        #expect(!TreePaths.isWithinRoot(bridged, Self.composed))
        #expect(TreePaths.same(bridged, Self.decomposed + "/x"))
        #expect(!TreePaths.same(Self.composed, Self.decomposed))
    }

    /// The folders holding a few paths are those each path is within, the paths themselves too: one lookup tells
    /// whether a folder is on the way to any of them.
    @Test func theFoldersHoldingPathsAreThoseEachIsWithin() {
        for ways in [
            ["/Users/demo/a/b"], [Self.decomposed + "/x", "/Volumes/Backup"], ["/Users/", "/Users/demo2"], [],
        ] {
            let holding = TreePaths.foldersHolding(ways)
            for root in Self.paths where root != "/" {
                #expect(
                    holding.contains(DiskPath(root)) == ways.contains { TreePaths.isWithinRoot($0, root) },
                    "\(root) holding \(ways)")
            }
        }
    }

    @Test func rootsTheTreeAtHomeForPathsInsideHome() {
        #expect(
            TreePaths.resolveRootPath(for: "/Users/demo/projects/filetrail", homePath: "/Users/demo") == "/Users/demo")
        #expect(TreePaths.resolveRootPath(for: "/Users/demo", homePath: "/Users/demo") == "/Users/demo")
    }

    @Test func rootsTheTreeAtSlashForPathsAboveHome() {
        #expect(TreePaths.resolveRootPath(for: "/Users", homePath: "/Users/demo") == "/")
        #expect(TreePaths.resolveRootPath(for: "/Applications", homePath: "/Users/demo") == "/")
        // Without a known home, everything is on the startup disk.
        #expect(TreePaths.resolveRootPath(for: "/Users/demo", homePath: "") == "/")
    }

    @Test func rootsTheTreeAtTheDiskForAFolderOnAnotherDisk() {
        #expect(
            TreePaths.resolveRootPath(for: "/Volumes/Backup/Photos", homePath: "/Users/demo") == "/Volumes/Backup")
        #expect(TreePaths.resolveRootPath(for: "/Volumes/Backup", homePath: "/Users/demo") == "/Volumes/Backup")
        // /Volumes itself is a folder of Macintosh HD.
        #expect(TreePaths.resolveRootPath(for: "/Volumes", homePath: "/Users/demo") == "/")
    }

    @Test func keepsOtherDisksOutOfATreeRootedAtMacintoshHD() {
        #expect(TreePaths.isWithinTreeRoot("/Applications/Utilities", "/"))
        #expect(TreePaths.isWithinTreeRoot("/Volumes", "/"))
        #expect(!TreePaths.isWithinTreeRoot("/Volumes/Backup/Photos", "/"))
        // A tree rooted on a disk, or at /Volumes by hand, holds what is inside it.
        #expect(TreePaths.isWithinTreeRoot("/Volumes/Backup/Photos", "/Volumes/Backup"))
        #expect(TreePaths.isWithinTreeRoot("/Volumes/Backup/Photos", "/Volumes"))
        #expect(!TreePaths.isWithinTreeRoot("/Volumes/Backup 2", "/Volumes/Backup"))
    }

    @Test func buildsTheChainFromTheRootDownToAPath() {
        #expect(
            TreePaths.ancestorChain(from: "/Users/demo", to: "/Users/demo/a/b") == [
                "/Users/demo", "/Users/demo/a", "/Users/demo/a/b",
            ])
        #expect(TreePaths.ancestorChain(from: "/Users/demo", to: "/Users/demo") == ["/Users/demo"])
        // Outside the root: just the root.
        #expect(TreePaths.ancestorChain(from: "/Users/demo", to: "/etc") == ["/Users/demo"])
        #expect(TreePaths.ancestorChain(from: "/", to: "/a") == ["/", "/a"])
        let seed = TreePaths.seedChain(from: "/", to: "/a/b")
        #expect(seed.map(\.path) == ["/", "/a", "/a/b"])
        #expect(seed.map(\.childPath) == ["/a", "/a/b", nil])
    }

    @Test func keepsTheOneHiddenChildOnTheWayToTheFolderOnScreen() {
        #expect(
            TreePaths.forcedVisibleHiddenChild(of: "/Users/demo", activePath: "/Users/demo/.config/app")
                == "/Users/demo/.config")
        #expect(
            TreePaths.forcedVisibleHiddenChild(of: "/Users/demo/.config", activePath: "/Users/demo/.config/app")
                == nil)
        #expect(TreePaths.forcedVisibleHiddenChild(of: "/Users/demo", activePath: "/Users/demo/src") == nil)
        #expect(TreePaths.forcedVisibleHiddenChild(of: "/", activePath: "/.hidden/a") == "/.hidden")
        #expect(TreePaths.hasHiddenSegment("/Users/demo/.Trash", withinRoot: "/Users/demo"))
        #expect(!TreePaths.hasHiddenSegment("/Users/demo/src", withinRoot: "/Users/demo"))
        #expect(TreePaths.hasHiddenSegment("/Users/demo/.x", withinRoot: "/Users/demo/.x"))
        #expect(!TreePaths.hasHiddenSegment("/etc/.x", withinRoot: "/Users/demo"))
    }

    @Test func addsAnOpenPackageToItsParentsChildrenInNameOrder() {
        #expect(
            TreePaths.forcedVisiblePackageChild(of: "/Applications", activePath: "/Applications/Safari.app/Contents")
                == "/Applications/Safari.app")
        #expect(
            TreePaths.forcedVisiblePackageChild(
                of: "/Applications/Safari.app", activePath: "/Applications/Safari.app/Contents") == nil)
        #expect(
            TreePaths.forcedVisiblePackageChild(of: "/Applications", activePath: "/Applications/Utilities") == nil)
        // A package the system names (a virtual machine), as any folder with an extension on the way may be one: the
        // tree's read tells, as it is added only when the read left it out.
        #expect(
            TreePaths.forcedVisiblePackageChild(of: "/Users/demo", activePath: "/Users/demo/Machine.utm/Data")
                == "/Users/demo/Machine.utm")
        let children = [
            TreePaths.Child(path: "/Applications/Alpha", name: "Alpha", isHidden: false, isSymlink: false),
            TreePaths.Child(path: "/Applications/Zed", name: "Zed", isHidden: false, isSymlink: false),
        ]
        let withApp = TreePaths.withPackageChild(children, packagePath: "/Applications/Mail.app")
        #expect(withApp.map(\.name) == ["Alpha", "Mail.app", "Zed"])
        #expect(TreePaths.withPackageChild(withApp, packagePath: "/Applications/Mail.app") == withApp)
        // A folder the read listed stays once.
        #expect(TreePaths.withPackageChild(children, packagePath: "/Applications/Alpha") == children)
        #expect(
            TreePaths.withPackageChild(children, packagePath: "/Applications/Zz.app").map(\.name) == [
                "Alpha", "Zed", "Zz.app",
            ])
    }
}
