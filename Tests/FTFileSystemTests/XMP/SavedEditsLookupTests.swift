// Where a RAW's saved edits are found: Capture One's session folders first, then Lightroom's sidecars
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTFileSystem

struct SavedEditsLookupTests {
    private func lightroom(_ url: URL, exposure: String) throws {
        let packet = """
            <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
            <rdf:Description rdf:about="" xmlns:crs="http://ns.adobe.com/camera-raw-settings/1.0/"
             crs:Version="15.4" crs:HasSettings="True" crs:Exposure2012="\(exposure)"/>
            </rdf:RDF></x:xmpmeta>
            """
        try Data(packet.utf8).write(to: url)
    }

    private func captureOne(_ url: URL, exposure: String?) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let adjusted = exposure.map { "<AL><E K=\"Exposure\" V=\"\($0)\" /></AL>" } ?? "<AL />"
        let text = """
            <?xml version="1.0"?>
            <IMG><VAR Engine="1300"><DL><E K="Exposure" V="0" /></DL>\(adjusted)</VAR></IMG>
            """
        try Data(text.utf8).write(to: url)
    }

    private func date(_ url: URL, _ seconds: TimeInterval) throws {
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: seconds)], ofItemAtPath: url.path)
    }

    // A settings folder's name is read as a version: 17.0 comes after 16.9 although 170 is less than 1690.
    @Test func aSettingsFolderIsReadAsAVersion() throws {
        let versions = [
            "Settings80", "Settings90", "Settings100", "Settings153", "Settings1680", "Settings1690", "Settings170",
        ].map { CaptureOneVersion(folderName: $0) }
        let read = versions.compactMap { $0 }
        #expect(read.count == versions.count)
        #expect(read == read.sorted())
        #expect(CaptureOneVersion(folderName: "Settings") != nil)
        #expect(CaptureOneVersion(folderName: "Settings16a") == nil)
        #expect(CaptureOneVersion(folderName: "Cache") == nil)
    }

    // The settings file of the latest version that has one for the picture; one only an earlier version has is
    // that one's.
    @Test func theLatestVersionsSettingsFileIsTheOne() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let raw = root.appending("IMG_1.ARW")
        try Data("raw".utf8).write(to: raw)
        let session = root.appending("CaptureOne")
        #expect(SavedEditsLookup.captureOneSettings(ofPicture: raw.path) == nil)
        try captureOne(session.appending(path: "Settings1680/IMG_1.ARW.cos"), exposure: "1")
        try captureOne(session.appending(path: "Settings1690/IMG_1.ARW.cos"), exposure: "2")
        try captureOne(session.appending(path: "Settings153/IMG_1.ARW.cos"), exposure: "3")
        // Newer on disk, but an earlier version's: the latest version's wins.
        try date(session.appending(path: "Settings153/IMG_1.ARW.cos"), 2_000_000_000)
        #expect(
            SavedEditsLookup.captureOneSettings(ofPicture: raw.path).map { NodePath.basename(NodePath.dirname($0)) }
                == "Settings1690")
        let other = root.appending("IMG_2.ARW")
        try Data("raw".utf8).write(to: other)
        try captureOne(session.appending(path: "Settings1680/IMG_2.ARW.cos"), exposure: "1")
        #expect(
            SavedEditsLookup.captureOneSettings(ofPicture: other.path).map { NodePath.basename(NodePath.dirname($0)) }
                == "Settings1680")
        #expect(SavedEditsLookup.edits(ofPicture: raw.path)?.edits.exposure == 2)
    }

    // Capture One's file for a picture it was given no adjustments has no edits, and Lightroom's beside it is used.
    @Test func noAdjustmentsInCaptureOneLeaveLightroomsEdits() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let raw = root.appending("IMG_1.NEF")
        try Data("raw".utf8).write(to: raw)
        try captureOne(root.appending("CaptureOne/Settings1690/IMG_1.NEF.cos"), exposure: nil)
        #expect(SavedEditsLookup.edits(ofPicture: raw.path) == nil)
        try lightroom(root.appending("IMG_1.xmp"), exposure: "-1.00")
        let found = try #require(SavedEditsLookup.edits(ofPicture: raw.path))
        #expect(found.edits.app == .lightroom && found.edits.exposure == -1)
        #expect(NodePath.basename(found.source) == "IMG_1.xmp")
        #expect(found.modified == SavedEditsLookup.modified(found.source))
    }

    // Where both apps saved edits, Capture One's are applied, whichever file was written last: a sidecar's date moves
    // with any metadata written to it. Lightroom's are applied once Capture One's settings hold no adjustments.
    @Test func captureOnesEditsComeBeforeLightrooms() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let raw = root.appending("IMG_1.NEF")
        try Data("raw".utf8).write(to: raw)
        let sidecar = root.appending("IMG_1.xmp")
        let settings = root.appending("CaptureOne/Settings1690/IMG_1.NEF.cos")
        try lightroom(sidecar, exposure: "+1.00")
        try captureOne(settings, exposure: "-2")
        for (sidecarDate, settingsDate) in [(1_800_000_000.0, 1_700_000_000.0), (1_700_000_000, 1_900_000_000)] {
            try date(sidecar, sidecarDate)
            try date(settings, settingsDate)
            let found = try #require(SavedEditsLookup.edits(ofPicture: raw.path))
            #expect(found.edits.app == .captureOne && found.edits.exposure == -2)
            #expect(found.source == settings.path && found.modified == SavedEditsLookup.modified(settings.path))
        }
        try captureOne(settings, exposure: nil)
        #expect(SavedEditsLookup.edits(ofPicture: raw.path)?.edits.app == .lightroom)
    }

    // Of Lightroom's edits in two sidecars (by the picture's whole name and by its name without its extension), those
    // saved last are applied.
    @Test func ofTwoSidecarsTheOneSavedLastIsApplied() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let raw = root.appending("IMG_1.NEF")
        try Data("raw".utf8).write(to: raw)
        let whole = root.appending("IMG_1.NEF.xmp")
        let stem = root.appending("IMG_1.xmp")
        try lightroom(whole, exposure: "+1.00")
        try lightroom(stem, exposure: "-1.00")
        try date(whole, 1_800_000_000)
        try date(stem, 1_700_000_000)
        #expect(SavedEditsLookup.edits(ofPicture: raw.path)?.edits.exposure == 1)
        try date(stem, 1_900_000_000)
        #expect(SavedEditsLookup.edits(ofPicture: raw.path)?.edits.exposure == -1)
    }
}
