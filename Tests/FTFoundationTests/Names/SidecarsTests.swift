import Foundation
import Testing

@testable import FTFoundation

struct SidecarsTests {
    /// The sidecars of a folder of `names` (a name ending in "/" is a folder), by name: each sidecar's pictures.
    func pictures(_ names: [String], caseSensitive: Bool = false) -> [String: [String]] {
        let folders = names.map { $0.hasSuffix("/") }
        let plain = names.map { $0.hasSuffix("/") ? String($0.dropLast()) : $0 }
        let index = SidecarIndex(names: plain, isFolder: folders, caseSensitive: caseSensitive)
        var found: [String: [String]] = [:]
        for (sidecar, pictures) in index.picturesOf { found[plain[sidecar]] = pictures.map { plain[$0] } }
        // Each picture lists its sidecars back, in the folder's order.
        for (picture, sidecars) in index.sidecarsOf {
            #expect(sidecars == sidecars.sorted())
            for sidecar in sidecars { #expect(index.picturesOf[sidecar]?.contains(picture) == true) }
        }
        return found
    }

    @Test func aSidecarNamedAfterThePictureBelongsToIt() {
        #expect(pictures(["IMG_0138.ARW", "IMG_0138.xmp"]) == ["IMG_0138.xmp": ["IMG_0138.ARW"]])
        // darktable's names the whole name.
        #expect(pictures(["IMG_0138.ARW", "IMG_0138.ARW.xmp"]) == ["IMG_0138.ARW.xmp": ["IMG_0138.ARW"]])
    }

    @Test func everySidecarExtensionIsOne() {
        for ext in ["xmp", "acr", "aae", "thm", "dop", "pp3", "on1", "cos", "lrv"] {
            #expect(pictures(["IMG_1.JPG", "IMG_1.\(ext)"]) == ["IMG_1.\(ext)": ["IMG_1.JPG"]], "\(ext)")
        }
        #expect(SidecarIndex.extensions == ["xmp", "acr", "aae", "thm", "lrv", "dop", "pp3", "on1", "srt", "cos"])
    }

    @Test func lightroomsTwoSidecarsBothBelongToTheRaw() {
        // Lightroom Classic 15 keeps heavy edits in an ACR beside the XMP.
        let found = pictures(["IMG_0138.ARW", "IMG_0138.acr", "IMG_0138.xmp"])
        #expect(found == ["IMG_0138.acr": ["IMG_0138.ARW"], "IMG_0138.xmp": ["IMG_0138.ARW"]])
    }

    @Test func aSidecarWithoutItsPictureIsAnItem() {
        #expect(pictures(["IMG_0138.xmp"]).isEmpty)
        #expect(pictures(["IMG_0139.ARW", "IMG_0138.xmp"]).isEmpty)
        // Named after a whole name that isn't there: not another picture of the stem.
        #expect(pictures(["IMG_0138.ARW.JPG", "IMG_0138.ARW.xmp"]).isEmpty)
        // Beside a file that is neither a picture nor a movie.
        #expect(pictures(["notes.txt", "notes.xmp"]).isEmpty)
        #expect(pictures(["notes.txt", "notes.txt.xmp"]).isEmpty)
        // A folder of that name has none.
        #expect(pictures(["IMG_0138.JPG/", "IMG_0138.xmp"]).isEmpty)
        // Nor is a folder named as a sidecar one.
        #expect(pictures(["IMG_0138.JPG", "IMG_0138.xmp/"]).isEmpty)
        // A name that is only the extension.
        #expect(pictures([".xmp", ".jpg"]).isEmpty)
    }

    @Test func aSharedSidecarBelongsToEveryPictureOfItsName() {
        let found = pictures(["IMG_0138.ARW", "IMG_0138.JPG", "IMG_0138.xmp", "IMG_0139.JPG"])
        #expect(found == ["IMG_0138.xmp": ["IMG_0138.ARW", "IMG_0138.JPG"]])
        // The whole name's own belongs to that file alone, the shared one to both.
        let both = pictures(["IMG_0138.ARW", "IMG_0138.JPG", "IMG_0138.ARW.xmp", "IMG_0138.xmp"])
        #expect(both == ["IMG_0138.ARW.xmp": ["IMG_0138.ARW"], "IMG_0138.xmp": ["IMG_0138.ARW", "IMG_0138.JPG"]])
    }

    @Test func aPictureCanHaveSeveralSidecars() {
        let index = SidecarIndex(
            names: ["IMG_1.HEIC", "IMG_1.AAE", "IMG_1.xmp"], isFolder: [false, false, false], caseSensitive: false)
        #expect(index.sidecarsOf == [0: [1, 2]])
    }

    @Test func subtitlesGoBesideAMovieOnly() {
        #expect(pictures(["DJI_0001.MP4", "DJI_0001.SRT"]) == ["DJI_0001.SRT": ["DJI_0001.MP4"]])
        #expect(pictures(["DJI_0001.JPG", "DJI_0001.SRT"]).isEmpty)
        // A GoPro's thumbnail and low-resolution video go with its movie.
        #expect(
            pictures(["GX010001.MP4", "GX010001.THM", "GX010001.LRV"])
                == ["GX010001.THM": ["GX010001.MP4"], "GX010001.LRV": ["GX010001.MP4"]])
    }

    @Test func namesCompareAsTheDiskComparesThem() {
        // A disk that ignores case: any case is the picture's.
        #expect(pictures(["img_0138.arw", "IMG_0138.XMP"]) == ["IMG_0138.XMP": ["img_0138.arw"]])
        #expect(pictures(["IMG_0138.ARW", "img_0138.ARW.xmp"]) == ["img_0138.ARW.xmp": ["IMG_0138.ARW"]])
        // A disk that minds it: another name.
        #expect(pictures(["img_0138.arw", "IMG_0138.XMP"], caseSensitive: true).isEmpty)
        #expect(
            pictures(["IMG_0138.arw", "IMG_0138.XMP"], caseSensitive: true) == ["IMG_0138.XMP": ["IMG_0138.arw"]])
        // An accent encoded either way is one name, on either disk.
        let composed = "Caf\u{E9}.jpg"
        let decomposed = "Cafe\u{301}.xmp"
        #expect(pictures([composed, decomposed]) == [decomposed: [composed]])
        #expect(pictures([composed, decomposed], caseSensitive: true) == [decomposed: [composed]])
        #expect(pictures(["CAF\u{C9}.JPG", decomposed]) == [decomposed: ["CAF\u{C9}.JPG"]])
    }

    @Test func dotsInTheNameAreItsOwn() {
        #expect(pictures(["2026.01.01.jpg", "2026.01.01.xmp"]) == ["2026.01.01.xmp": ["2026.01.01.jpg"]])
    }

    @Test func aFolderWithoutSidecarsHasNone() {
        let names = (0..<1_000).map { "IMG_\($0).JPG" }
        #expect(SidecarIndex(names: names, isFolder: names.map { _ in false }, caseSensitive: false).isEmpty)
        #expect(SidecarIndex.none.isEmpty)
    }

    @Test func aSidecarTakesItsPicturesNewName() {
        #expect(SidecarNames.renamed("IMG_0138.xmp", picture: "IMG_0138.ARW", to: "Trip.ARW") == "Trip.xmp")
        #expect(SidecarNames.renamed("IMG_0138.ARW.xmp", picture: "IMG_0138.ARW", to: "Trip.ARW") == "Trip.ARW.xmp")
        // The sidecar's extension stays as it is spelled; the picture's new extension goes with a whole name.
        #expect(SidecarNames.renamed("IMG_0138.XMP", picture: "IMG_0138.ARW", to: "Trip.dng") == "Trip.XMP")
        #expect(SidecarNames.renamed("img_0138.arw.xmp", picture: "IMG_0138.ARW", to: "Trip.dng") == "Trip.dng.xmp")
        // A new name without an extension is the stem.
        #expect(SidecarNames.renamed("IMG_0138.xmp", picture: "IMG_0138.ARW", to: "Trip") == "Trip.xmp")
        // On a disk that minds case, the whole name as the picture spells it.
        #expect(
            SidecarNames.renamed("IMG_0138.ARW.xmp", picture: "IMG_0138.ARW", to: "Trip.ARW", caseSensitive: true)
                == "Trip.ARW.xmp")
    }

    // Pictures that part on a sidecar each keep one: with one keeping its name, every new name is a copy; with none,
    // the last new name takes the sidecar itself and the others a copy; names alike are one, and a new name that
    // leaves the sidecar its own counts as keeping it.
    @Test func picturesThatPartOnASidecarEachKeepOne() {
        #expect(
            SidecarParting.of(current: "IMG_1.xmp", newNames: ["Trip.xmp"], kept: false)
                == SidecarParting(renamedTo: "Trip.xmp", copiedTo: []))
        #expect(
            SidecarParting.of(current: "IMG_1.xmp", newNames: ["Trip.xmp"], kept: true)
                == SidecarParting(renamedTo: nil, copiedTo: ["Trip.xmp"]))
        #expect(
            SidecarParting.of(current: "IMG_1.xmp", newNames: ["A.xmp", "B.xmp"], kept: false)
                == SidecarParting(renamedTo: "B.xmp", copiedTo: ["A.xmp"]))
        #expect(
            SidecarParting.of(current: "IMG_1.xmp", newNames: ["Trip.xmp", "Trip.xmp"], kept: false)
                == SidecarParting(renamedTo: "Trip.xmp", copiedTo: []))
        #expect(
            SidecarParting.of(current: "IMG_1.xmp", newNames: ["IMG_1.xmp", "Trip.xmp"], kept: false)
                == SidecarParting(renamedTo: nil, copiedTo: ["Trip.xmp"]))
        #expect(
            SidecarParting.of(current: "IMG_1.xmp", newNames: [], kept: true)
                == SidecarParting(renamedTo: nil, copiedTo: []))
    }

    // On a disk that ignores case, a new name that changes only the sidecar's case still matches it: the picture
    // keeps it, and needs no copy; all of its pictures changing only its case take it along. Where case counts, such
    // a name is a name of its own.
    @Test func aCaseOnlyChangeKeepsTheSidecarWhereCaseIsIgnored() {
        #expect(
            SidecarParting.of(current: "IMG_1.xmp", newNames: ["img_1.xmp"], kept: true, caseSensitive: false)
                == SidecarParting(renamedTo: nil, copiedTo: []))
        #expect(
            SidecarParting.of(
                current: "IMG_1.xmp", newNames: ["img_1.xmp", "Trip.xmp"], kept: false, caseSensitive: false)
                == SidecarParting(renamedTo: nil, copiedTo: ["Trip.xmp"]))
        #expect(
            SidecarParting.of(
                current: "IMG_1.xmp", newNames: ["img_1.xmp", "img_1.xmp"], kept: false, caseSensitive: false)
                == SidecarParting(renamedTo: "img_1.xmp", copiedTo: []))
        #expect(
            SidecarParting.of(current: "IMG_1.xmp", newNames: ["img_1.xmp"], kept: true, caseSensitive: true)
                == SidecarParting(renamedTo: nil, copiedTo: ["img_1.xmp"]))
    }

    @Test func theMarkAndTheWords() {
        #expect(SidecarNames.mark("IMG_0138.xmp") == "XMP")
        #expect(SidecarNames.mark("IMG_0138.ARW.aae") == "AAE")
        #expect(SidecarNames.statusCount(6) == "6 with sidecars")
        #expect(SidecarMode.allCases.map(\.title) == ["Show as Files", "Fold into Pictures"])
        #expect(SidecarMode.allCases.map(\.command) == [.sidecarsAsFiles, .sidecarsFolded])
    }

    @Test func theStatusCountsThePicturesWithSidecars() {
        #expect(
            StatusSummary.content(itemCount: 7, selectedCount: 0, withSidecars: 6)
                == "7 items · 6 with sidecars")
        #expect(StatusSummary.content(itemCount: 7, selectedCount: 2, withSidecars: 6) == "2 of 7 selected")
        #expect(StatusSummary.content(itemCount: 13, selectedCount: 0) == "13 items")
    }

    // A write's report counts every file it did, the sidecars carried among them, as a paste of them from the
    // clipboard does.
    @Test func aWritesReportCountsEveryFile() {
        func summary(_ count: Int) -> String? {
            let write = WriteEndSummary(
                action: .moveTo, status: .completed, targetPath: "/b", topLevelItemCount: count,
                completedItemCount: count, failedItemCount: 0, skippedItemCount: 0, cancelledItemCount: 0,
                items: [.init(sourcePath: "/a/IMG_1.ARW", destinationPath: "/b/IMG_1.ARW", status: .completed)])
            return WriteEndNotices.itemSummary(write)
        }
        #expect(summary(24) == "\u{201C}IMG_1.ARW\u{201D} and 23 more")
        #expect(summary(2) == "\u{201C}IMG_1.ARW\u{201D} and 1 more")
        #expect(summary(1) == "\u{201C}IMG_1.ARW\u{201D}")
    }

    // MARK: Kept with each preview view's size

    // A folder's view keeps how each preview view shows sidecars with its sizes and captions; written only when one
    // folds, so a view saved before reads as showing them as files. The one Previews view's choice of an earlier file
    // is both views'.
    @Test func aFoldersViewKeepsEachPreviewViewsSidecars() throws {
        var size = FolderViewSizes(
            iconSize: AppPreferenceLimits.iconSizeDefault,
            compactListWidth: AppPreferenceLimits.compactListWidthDefault, previewSizes: .defaults)
        #expect(size.previewSidecars == .defaults)
        let plain = try JSONEncoder().encode(size)
        #expect(!String(decoding: plain, as: UTF8.self).contains("previewSidecars"))
        size.previewSidecars.rows = .fold
        let folded = try JSONEncoder().encode(size)
        #expect(String(decoding: folded, as: UTF8.self).contains(#""previewSidecars":{"#))
        let read = try JSONDecoder().decode(FolderViewSizes.self, from: folded)
        #expect(read == size && read.previewSidecars.grid == .files && read.previewSidecars.rows == .fold)
        let earlier = Data(#"{"sidecars":"fold"}"#.utf8)
        #expect(
            try JSONDecoder().decode(FolderViewSizes.self, from: earlier).previewSidecars
                == PreviewSidecars(both: .fold))
        let unknown = Data(#"{"sidecars":"stacked"}"#.utf8)
        #expect(try JSONDecoder().decode(FolderViewSizes.self, from: unknown).previewSidecars == .defaults)
    }

    // A tab view keeps a preview view's choice with that view's size, and only with it; applied, it takes the pane's
    // place for that view alone. An earlier file's one Previews choice is both views'.
    @Test func aTabViewKeepsEachPreviewViewsSidecarsWithItsSize() throws {
        var sizes = FolderViewSizes(
            iconSize: AppPreferenceLimits.iconSizeDefault,
            compactListWidth: AppPreferenceLimits.compactListWidthDefault, previewSizes: .defaults)
        sizes.previewSidecars.grid = .fold
        #expect(ViewSizesKeeps(sizes, only: [.previewGrid]).previewGrid?.sidecars == .fold)
        #expect(ViewSizesKeeps(sizes, only: [.previewGrid]).previewRows == nil)
        #expect(ViewSizesKeeps(sizes, only: [.icons]).previewGrid == nil)
        let keeps = ViewSizesKeeps(sizes, only: [.previewGrid])
        var shown = sizes
        shown.previewSidecars = .defaults
        #expect(keeps.applied(to: shown).previewSidecars == PreviewSidecars(grid: .fold, rows: .files))
        #expect(
            ViewSizesKeeps(iconSize: AppPreferenceLimits.iconSizeDefault).applied(to: shown).previewSidecars
                == .defaults)
        let written = try JSONEncoder().encode(keeps)
        #expect(try JSONDecoder().decode(ViewSizesKeeps.self, from: written) == keeps)
        let iconsOnly = try JSONEncoder().encode(ViewSizesKeeps(sizes, only: [.icons]))
        #expect(!String(decoding: iconsOnly, as: UTF8.self).contains("sidecars"))
        let earlier = Data(#"{"previewSizes":{"grid":{"standard":160,"finder":160}},"sidecars":"fold"}"#.utf8)
        let read = try JSONDecoder().decode(ViewSizesKeeps.self, from: earlier)
        #expect(read.previewGrid?.sidecars == .fold && read.previewRows?.sidecars == .fold)
    }

    // View > Sidecar Files is the preview views': dimmed in the other views, as their captions are; over search results
    // it chooses theirs.
    @Test func theMenusChoiceIsThePreviewsViewsOwn() {
        var context = CommandAvailabilityContext()
        context.previewsShown = false
        #expect(!CommandAvailability.canRun(.sidecarsFolded, context))
        #expect(!CommandAvailability.canRun(.sidecarsAsFiles, context))
        context.previewsShown = true
        #expect(CommandAvailability.canRun(.sidecarsFolded, context))
        #expect(CommandAvailability.canRun(.sidecarsAsFiles, context))
        #expect(CommandAvailability.canRun(.sidecarsFolded, CommandAvailabilityContext(isSearchMode: true)))
    }
}
