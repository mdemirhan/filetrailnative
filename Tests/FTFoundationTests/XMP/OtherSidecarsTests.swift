// What other apps' sidecars say, each kind written here by hand as the app writes it
import Foundation
import Testing

@testable import FTFoundation

struct OtherSidecarsTests {
    /// A RawTherapee 5 profile's head, as it writes one beside a picture it opened.
    private let profile = """
        [Version]
        AppVersion=5.10
        Version=351

        [General]
        Rank=3
        ColorLabel=4
        InTrash=false

        [Exposure]
        Auto=false
        Compensation=0
        """

    // Rank is the stars, ColorLabel the label, read from [General] only.
    @Test func aRawTherapeeProfileGivesItsRankAndLabel() {
        let read = RawTherapeeProfile(profile)
        // A byte order mark before the first line changes nothing.
        #expect(RawTherapeeProfile("\u{FEFF}[General]\nRank=2\n").rating == .stars(2))
        #expect(read.rating == .stars(3))
        #expect(read.label == XMPLabel(color: .blue, name: "Blue"))
        // 0 is none; out of range is nothing; the keys of another section aren't read.
        let none = RawTherapeeProfile("[General]\nRank=0\nColorLabel=0\n")
        #expect(none.rating == nil && none.label == nil)
        let odd = RawTherapeeProfile("[General]\nRank=9\nColorLabel=6\n[Other]\nRank=2\n")
        #expect(odd.rating == nil && odd.label == nil)
        let elsewhere = RawTherapeeProfile("[Exposure]\nRank=4\n")
        #expect(elsewhere.rating == nil)
        // Each label number to its color, red first.
        let colors = (1...5).compactMap { RawTherapeeProfile("[General]\nColorLabel=\($0)\n").label?.color }
        #expect(colors == [.red, .yellow, .green, .blue, .purple])
        // Windows line ends and spaces round the equals sign.
        #expect(RawTherapeeProfile("[General]\r\nRank = 5\r\n").rating == .stars(5))
    }

    // The editing apps' files are named, not read: the app edited the picture.
    @Test func anEditingAppsFileSaysTheAppEditedIt() {
        let apps = ["IMG_0001.AAE", "a.dop", "a.on1", "a.cos", "a.acr"].map {
            OtherSidecars.fields(name: $0, text: nil)?.creatorTool
        }
        #expect(apps == ["Photos", "DxO PhotoLab", "ON1 Photo RAW", "Capture One", "Adobe Camera Raw"])
        #expect(OtherSidecars.fields(name: "a.aae", text: nil)?.hasDevelopSettings == true)
        #expect(OtherSidecars.fields(name: "a.thm", text: nil) == nil)
        #expect(OtherSidecars.fields(name: "a.pp3", text: "[General]\nRank=0\n") == nil)
        #expect(OtherSidecars.fields(name: "a.CR2.pp3", text: profile)?.rating == .stars(3))
    }

    // An XMP's rating and label come first; the profile's fill in where no XMP says one. The editing app is said too.
    @Test func otherSidecarsComeBelowAnXMPs() {
        var xmp = XMPFields()
        xmp.rating = .stars(5)
        let pp3 = OtherSidecars.fields(name: "IMG.CR2.pp3", text: profile)!
        let aae = OtherSidecars.fields(name: "IMG.AAE", text: nil)!
        let packets = [
            XMPPacket(origin: .sidecar("IMG.CR2.pp3"), fields: pp3),
            XMPPacket(origin: .sidecar("IMG.xmp"), fields: xmp),
            XMPPacket(origin: .sidecar("IMG.AAE"), fields: aae),
        ]
        let summary = XMPSummary(packets: packets, pictureName: "IMG.CR2", isRaw: true)
        #expect(summary.rating == .stars(5) && summary.origins[.rating] == .sidecar("IMG.xmp"))
        #expect(summary.disagreements.contains(.rating))
        #expect(summary.labels == [XMPLabel(color: .blue, name: "Blue")])
        #expect(summary.origins[.label] == .sidecar("IMG.CR2.pp3"))
        #expect(summary.editedWith == "Photos")
        #expect(summary.sources == [.sidecar("IMG.xmp"), .sidecar("IMG.CR2.pp3"), .sidecar("IMG.AAE")])
        // The profile alone gives the rating.
        let alone = XMPSummary(packets: [packets[0]], pictureName: "IMG.CR2", isRaw: true)
        #expect(alone.rating == .stars(3))
    }

    // Lightroom Classic writes an `.acr` beside its `.xmp`: two files of one edit, not two apps that disagree on who
    // edited the picture. The XMP names the app, and the `.acr` says otherwise on nothing; alone, it names the app.
    // Two XMPs naming two apps still disagree.
    @Test func anEditingAppsFileBesideAnXMPDoesNotDisagreeOnWhoEdited() throws {
        let lightroom = XMPFields([
            XMPProperty(
                namespace: XMPNamespace.xmp, name: "CreatorTool",
                value: "Adobe Photoshop Lightroom Classic 14.0 (Macintosh)"),
            XMPProperty(namespace: XMPNamespace.cameraRaw, name: "HasSettings", value: "True"),
        ])
        #expect(lightroom.hasDevelopSettings)
        let acr = try #require(OtherSidecars.fields(name: "IMG.acr", text: nil))
        let packets = [
            XMPPacket(origin: .sidecar("IMG.xmp"), fields: lightroom),
            XMPPacket(origin: .sidecar("IMG.acr"), fields: acr),
        ]
        let summary = XMPSummary(packets: packets, pictureName: "IMG.CR2", isRaw: true)
        #expect(summary.editedWith == "Adobe Photoshop Lightroom Classic")
        #expect(!summary.disagreements.contains(.edited) && summary.dissenters.isEmpty)
        #expect(summary.sources == [.sidecar("IMG.xmp"), .sidecar("IMG.acr")])
        let alone = XMPSummary(packets: [packets[1]], pictureName: "IMG.CR2", isRaw: true)
        #expect(alone.editedWith == "Adobe Camera Raw" && alone.dissenters.isEmpty)
        // With a `.dop` too: still no disagreement.
        let dop = try #require(OtherSidecars.fields(name: "IMG.dop", text: nil))
        let three = packets + [XMPPacket(origin: .sidecar("IMG.dop"), fields: dop)]
        #expect(XMPSummary(packets: three, pictureName: "IMG.CR2", isRaw: true).dissenters.isEmpty)
        // The picture's own XMP from Capture One, older, against the sidecar's Lightroom: a disagreement.
        let captureOne = XMPFields([
            XMPProperty(namespace: XMPNamespace.xmp, name: "CreatorTool", value: "Capture One 23"),
            XMPProperty(namespace: XMPNamespace.cameraRaw, name: "HasSettings", value: "True"),
        ])
        let two = [packets[0], XMPPacket(origin: .file, fields: captureOne)]
        let disagreeing = XMPSummary(packets: two, pictureName: "IMG.CR2", isRaw: true)
        #expect(disagreeing.disagreements.contains(.edited) && disagreeing.dissenters == [.file])
    }

    // A sidecar's turn takes the place of a RAW's own, unless the RAW's own XMP is the newer (a DNG turned since, in
    // itself): its own orientation is applied then, as ImageIO applies it.
    @Test func aRAWsNewerOwnXMPKeepsItsOwnTurn() {
        var sidecar = XMPFields()
        sidecar.orientation = 6
        sidecar.metadataDate = Date(timeIntervalSince1970: 1_000)
        var own = XMPFields()
        own.orientation = 1
        own.metadataDate = Date(timeIntervalSince1970: 2_000)
        let packets = [XMPPacket(origin: .sidecar("IMG.xmp"), fields: sidecar), XMPPacket(origin: .file, fields: own)]
        #expect(XMPSummary(packets: packets, pictureName: "IMG.DNG", isRaw: true).orientation == nil)
        // The sidecar the newer: its turn.
        own.metadataDate = Date(timeIntervalSince1970: 500)
        let older = [packets[0], XMPPacket(origin: .file, fields: own)]
        #expect(XMPSummary(packets: older, pictureName: "IMG.DNG", isRaw: true).orientation == 6)
        // No date on one of them: the sidecar's, for a RAW.
        own.metadataDate = nil
        let undated = [packets[0], XMPPacket(origin: .file, fields: own)]
        #expect(XMPSummary(packets: undated, pictureName: "IMG.DNG", isRaw: true).orientation == 6)
    }

    // DJI's flight logs in the forms its drones write, the first position taken.
    @Test func aFlightLogGivesItsFirstPlace() {
        let mini = """
            1
            00:00:00,000 --> 00:00:00,033
            <font size="28">FrameCnt: 1, DiffTime: 33ms
            2023-06-01 10:02:03.123
            [iso: 100] [shutter: 1/640.0] [fnum: 1.7] [ev: 0] [focal_len: 24.00] [latitude: 22.543096] \
            [longitude: 113.958712] [rel_alt: 1.300 abs_alt: 34.120] </font>

            2
            00:00:00,033 --> 00:00:00,066
            [latitude: 22.543100] [longitude: 113.958720]
            """
        let mini2 = "[iso : 110] [latitude : 47.37] [longtitude : 8.54] [altitude: 410.1]"
        let phantom = "HOME(113.9581,22.5430) 2017.08.05 14:11:51\nGPS(113.9583,22.5432,16) BAROMETER:64.3"
        let mavic = "F/2.8, SS 1000, ISO 100, EV 0, GPS: 22.5434, 113.9585, 34"
        let first = FlightLog.firstPlace(mini)
        #expect(first?.latitude == 22.543096 && first?.longitude == 113.958712)
        #expect(FlightLog.firstPlace(mini2).map { [$0.latitude, $0.longitude] } == [47.37, 8.54])
        #expect(FlightLog.firstPlace(phantom).map { [$0.latitude, $0.longitude] } == [22.5432, 113.9583])
        #expect(FlightLog.firstPlace(mavic).map { [$0.latitude, $0.longitude] } == [22.5434, 113.9585])
        // Before a position is found, 0 and 0; then the first real one. Nothing at all: none.
        let late = "[latitude: 0.000000] [longitude: 0.000000]\n[latitude: -33.8568] [longitude: 151.2153]"
        #expect(FlightLog.firstPlace(late).map { [$0.latitude, $0.longitude] } == [-33.8568, 151.2153])
        #expect(FlightLog.firstPlace("1\n00:00:00,000 --> 00:00:01,000\nHello") == nil)
        #expect(FlightLog.firstPlace("[latitude: 95.0] [longitude: 10.0]") == nil)
        // A sign before a number, and a unit or a bracket after it, are passed over.
        #expect(
            FlightLog.firstPlace("[latitude: +47.37] [longitude: +8.54]").map { [$0.latitude, $0.longitude] } == [
                47.37, 8.54,
            ])
        #expect(FlightLog.firstPlace("GPS: 47.37, 8.54 m").map { [$0.latitude, $0.longitude] } == [47.37, 8.54])
    }
}
