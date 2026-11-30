// Which files the viewer shows the content of, and which it shows a card for, with the card's button and line
import Foundation
import Testing

@testable import FTFoundation

@Suite struct ViewerContentTests {
    // Pictures (camera RAWs, DNG and HEIC among them), PDFs, text and code, Markdown, movies and sound, fonts and the
    // documents Quick Look draws are shown, whatever the case of their names.
    @Test func whatIsLookedAtIsShown() {
        let shown = [
            "photo.JPG", "shot.cr3", "shot.NEF", "scan.dng", "phone.heic", "drawing.svg", "paper.pdf", "notes.txt",
            "README.md", "main.swift", "build.sh", "tool.py", "page.html", "data.json", "movie.mov", "clip.mp4",
            "song.mp3", "voice.m4a", "letter.docx", "budget.xlsx", "slides.pptx", "report.pages", "sheet.numbers",
            "deck.key", "old.rtf", "font.ttf", "model.usdz", "table.csv",
        ]
        for name in shown {
            #expect(ViewerContent.of(name: name, isPackage: false) == .shows, "\(name)")
        }
        // Documents saved as packages, as Pages and TextEdit can.
        for name in ["report.pages", "deck.key", "Notes.rtfd"] {
            #expect(ViewerContent.of(name: name, isPackage: true) == .shows, "\(name)")
        }
    }

    // What is opened to be run, mounted or taken apart has a card, each kind its own.
    @Test func whatIsRunOrTakenApartHasACard() {
        let cards: [(String, Bool, ViewerCard)] = [
            ("Safari.app", true, .app), ("Old.app", false, .app),
            ("Setup.pkg", false, .installer), ("Suite.mpkg", true, .installer), ("Setup.PKG", false, .installer),
            ("Disk.dmg", false, .diskImage), ("Linux.iso", false, .diskImage), ("Disk.sparseimage", false, .diskImage),
            ("Disk.sparsebundle", true, .diskImage),
            ("Photos.zip", false, .archive), ("site.tar.gz", false, .archive), ("x.tgz", false, .archive),
            ("x.7z", false, .archive), ("x.rar", false, .archive), ("log.gz", false, .archive),
            ("Apple.webloc", false, .webLink), ("Site.url", false, .webLink), ("Old.inetloc", false, .webLink),
            ("Run.command", false, .other), ("Run.tool", false, .other), ("Script.scpt", false, .other),
            ("Library.photoslibrary", true, .other), ("Project.xcodeproj", true, .other),
        ]
        for (name, isPackage, card) in cards {
            #expect(ViewerContent.of(name: name, isPackage: isPackage) == .card(card), "\(name)")
        }
    }

    // A name the rule doesn't know is shown when the file holds text, and has a card otherwise.
    @Test func anUnknownNameIsShownWhenItHoldsText() {
        for name in ["Makefile", "LICENSE", ".gitignore", "data.unknownkind", "binary"] {
            #expect(ViewerContent.of(name: name, isPackage: false) == .showsIfText, "\(name)")
        }
        #expect(ViewerContent.shows(name: "Makefile", isPackage: false) { Data("all:\n\tmake\n".utf8) })
        #expect(!ViewerContent.shows(name: "binary", isPackage: false) { Data([0xCF, 0xFA, 0xED, 0xFE, 0, 0, 0, 0]) })
        #expect(!ViewerContent.shows(name: "gone", isPackage: false) { nil })
        #expect(!ViewerContent.shows(name: "Photos.zip", isPackage: false) { Data("text".utf8) })
        #expect(ViewerContent.shows(name: "photo.jpg", isPackage: false) { nil })
    }

    // Each card's button names what it does, with the app it opens the file in where it has one.
    @Test func eachCardsButtonNamesWhatItDoes() {
        #expect(ViewerCard.app.buttonTitle(appName: "Safari") == "Open")
        #expect(ViewerCard.archive.buttonTitle(appName: nil) == "Extract")
        #expect(ViewerCard.diskImage.buttonTitle(appName: nil) == "Mount")
        #expect(ViewerCard.installer.buttonTitle(appName: nil) == "Open with Installer")
        #expect(ViewerCard.installer.buttonTitle(appName: "Installer") == "Open with Installer")
        #expect(ViewerCard.link.buttonTitle(appName: nil) == "Show Original")
        #expect(ViewerCard.webLink.buttonTitle(appName: "Safari") == "Open in Safari")
        #expect(ViewerCard.webLink.buttonTitle(appName: nil) == "Open")
        #expect(ViewerCard.other.buttonTitle(appName: "Terminal") == "Open with Terminal")
        #expect(ViewerCard.other.buttonTitle(appName: nil) == "Open")
    }

    // The line under the details: an app's version, where a link leads, a web link's address; none for the rest.
    @Test func eachCardsLine() {
        #expect(ViewerCard.extraLine(.app, version: "2.1", original: nil, address: nil) == "Version 2.1")
        #expect(ViewerCard.extraLine(.app, version: nil, original: nil, address: nil) == nil)
        #expect(
            ViewerCard.extraLine(.link, version: nil, original: "/Applications/X.app", address: nil)
                == "/Applications/X.app")
        #expect(ViewerCard.extraLine(.webLink, version: nil, original: nil, address: "https://a.b/") == "https://a.b/")
        for card in [ViewerCard.archive, .diskImage, .installer, .other] {
            #expect(ViewerCard.extraLine(card, version: "1", original: "/x", address: "y") == nil)
        }
    }

    // The viewer's steps stop at every file: an app or a package too, and an alias not known to lead to a folder;
    // folders are passed over.
    @Test func theViewersStopsAreEveryFile() {
        for kind in [EntryKind.file, .symlinkFile, .bundle, .alias] { #expect(kind.isViewerFile, "\(kind)") }
        for kind in [EntryKind.directory, .symlinkDirectory, .aliasDirectory, .other] {
            #expect(!kind.isViewerFile, "\(kind)")
        }
    }
}
