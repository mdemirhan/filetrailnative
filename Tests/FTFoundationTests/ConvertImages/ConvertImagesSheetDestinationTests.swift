import Testing

@testable import FTFoundation

struct ConvertImagesSheetDestinationTests {
    private func sheet(folder: String? = nil) -> ConvertImagesSheet {
        var settings = ConvertImagesSettings()
        settings.destinationFolder = folder
        return ConvertImagesSheet(
            settings: settings, count: 2, infos: [ImageInfo(size: PixelSize(width: 100, height: 80)), nil])
    }

    // Beside the originals at first; with no folder chosen, In another folder can't be picked.
    @Test func offAtFirstAndNoFolderKeepsItOff() {
        var sheet = sheet()
        #expect(!sheet.savesElsewhere && sheet.destinationForConversion == nil)
        sheet.set(savesElsewhere: true)
        #expect(!sheet.savesElsewhere)
        #expect(sheet.notes.last == ConvertImagesSheet.whereTheyGo)
    }

    // A folder chosen is saved into and remembered; Convert waits for it to be looked at.
    @Test func aFolderChosenWaitsToBeLookedAt() {
        var sheet = sheet()
        sheet.choose(destination: "/Users/demo/Converted")
        #expect(sheet.savesElsewhere && sheet.destinationName == "Converted")
        #expect(!sheet.canConvert)
        // A look at a folder chosen before another is passed over.
        sheet.destinationLooked(nil, at: "/Users/demo/Old")
        #expect(!sheet.canConvert)
        sheet.destinationLooked(nil, at: "/Users/demo/Converted")
        #expect(sheet.canConvert)
        #expect(sheet.destinationForConversion == "/Users/demo/Converted")
        #expect(sheet.notes.last == ConvertImagesSheet.whereTheyGo)
        #expect(sheet.settingsToRemember.destinationFolder == "/Users/demo/Converted")
    }

    // A folder that can't take the files is said, and Convert can't be pressed; unchecked, it can.
    @Test func aFolderThatCantTakeTheFilesIsSaid() {
        var sheet = sheet(folder: "/Volumes/Card/Out")
        sheet.set(savesElsewhere: true)
        #expect(sheet.savesElsewhere)
        for (problem, text) in [
            (
                ConvertImagesSheet.DestinationProblem.gone,
                "The folder \u{201C}Out\u{201D} isn\u{2019}t there, or its disk isn\u{2019}t connected"
            ),
            (.notWritable, "Files can\u{2019}t be saved in \u{201C}Out\u{201D}"),
            (.inTrash, "Files can\u{2019}t be saved in the Trash"),
        ] {
            sheet.set(savesElsewhere: false)
            sheet.set(savesElsewhere: true)
            sheet.destinationLooked(problem, at: "/Volumes/Card/Out")
            #expect(sheet.warnings.contains(text))
            #expect(!sheet.canConvert)
            #expect(sheet.notes.last == ConvertImagesSheet.whereTheyGo)
        }
        sheet.set(savesElsewhere: false)
        #expect(sheet.canConvert && sheet.destinationForConversion == nil)
        #expect(!sheet.warnings.contains { $0.contains("Out") })
    }

    // The folder is read back from the preferences only as an absolute path.
    @Test func theFolderIsReadBackOnlyAsAPath() {
        func read(_ value: JSONNode) -> String? {
            ConvertImagesSettings.sanitize(.object(["destinationFolder": value])).destinationFolder
        }
        #expect(read(.string("/Users/demo/Out")) == "/Users/demo/Out")
        #expect(read(.string("relative/Out")) == nil)
        #expect(read(.number(3)) == nil)
    }
}
