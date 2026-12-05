import AppKit
import FTTestSupport
import ImageIO
import Testing

@testable import FTAppKit

/// Live Text's parts that need no Viewer: the turn the analyzer is told, the size it takes, the text it finds and the
/// menus kept to what is done on the Mac.
@MainActor
struct PictureTextTests {
    // A picture turned right shows its top at the right: the analyzer is told it is turned so, for each quarter turn,
    // either way round.
    @Test func eachTurnIsTheOrientationItShowsAt() {
        #expect(PictureTextReader.orientation(0) == .up)
        #expect(PictureTextReader.orientation(1) == .right)
        #expect(PictureTextReader.orientation(2) == .down)
        #expect(PictureTextReader.orientation(3) == .left)
        #expect(PictureTextReader.orientation(-1) == .left && PictureTextReader.orientation(5) == .right)
    }

    // The analyzer refuses a picture longer than 8,192 pixels on a side: one larger is analyzed from a copy that size,
    // its shape kept; one within it is analyzed as it is, not copied.
    @Test func aPictureLargerThanTheAnalyzerTakesIsMadeSmaller() throws {
        let large = try #require(TestPictures.picture(width: 9000, height: 3000))
        let fitted = PictureTextReader.fittedForAnalysis(large)
        #expect(fitted.width == 8192 && fitted.height == 2730)
        let small = try #require(TestPictures.picture(width: 4000, height: 3000))
        #expect(PictureTextReader.fittedForAnalysis(small) === small)
    }

    // The text in a picture is found on the Mac, every line in reading order, the same turned as upright.
    @Test func theTextInAPictureIsFound() async throws {
        guard PictureTextReader.isSupported else { return }
        let image = try #require(TestPictures.textPicture(lines: ["HARBOR STREET MARKET", "OPEN EVERY SATURDAY"]))
        let upright = try #require(await PictureTextReader.analyze(image, quarters: 0))
        #expect(
            upright.transcript.contains("HARBOR STREET MARKET") && upright.transcript.contains("OPEN EVERY SATURDAY"))
        let turned = try #require(await PictureTextReader.analyze(image, quarters: 1))
        #expect(turned.transcript.contains("HARBOR STREET MARKET"))
        let plain = try #require(TestPictures.picture(width: 800, height: 600))
        let none = await PictureTextReader.analyze(plain, quarters: 0)
        #expect(none.map { !$0.hasResults(for: .text) } ?? true)
    }

    // A picture drawn for an HDR screen (extended linear Display P3, 16-bit floats) has its text found as an ordinary
    // one's is.
    @Test func theTextInAnHDRPictureIsFound() async throws {
        guard PictureTextReader.isSupported else { return }
        let plain = try #require(TestPictures.textPicture(lines: ["HARBOR STREET MARKET"]))
        let space = try #require(CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3))
        let context = try #require(
            CGContext(
                data: nil, width: plain.width, height: plain.height, bitsPerComponent: 16, bytesPerRow: 0,
                space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.floatComponents.rawValue
                    | CGBitmapInfo.byteOrder16Little.rawValue))
        context.draw(plain, in: CGRect(x: 0, y: 0, width: plain.width, height: plain.height))
        let hdr = try #require(context.makeImage())
        let found = try #require(await PictureTextReader.analyze(hdr, quarters: 0))
        #expect(found.transcript.contains("HARBOR STREET MARKET"))
    }

    // The overlay's menus lose Look Up and Translate, which may ask Apple's servers, whether named by their action,
    // their identifier or their title, in submenus too; Copy and Share stay, and no separator is left doubled or at an
    // end.
    @Test func theMenusLoseWhatAsksApplesServers() {
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Look Up “Harbor”", action: NSSelectorFromString("_lookUp:"), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: ""))
        let translate = NSMenuItem(title: "Translate “Harbor”", action: nil, keyEquivalent: "")
        menu.addItem(translate)
        let named = NSMenuItem(title: "Ask", action: nil, keyEquivalent: "")
        named.identifier = NSUserInterfaceItemIdentifier("com.apple.visionkit.translateText")
        menu.addItem(named)
        menu.addItem(.separator())
        menu.addItem(.separator())
        let share = NSMenuItem(title: "Share…", action: nil, keyEquivalent: "")
        share.submenu = NSMenu()
        share.submenu?.addItem(NSMenuItem(title: "Mail", action: nil, keyEquivalent: ""))
        share.submenu?.addItem(
            NSMenuItem(title: "Look Up", action: NSSelectorFromString("showDefinitionFor:"), keyEquivalent: ""))
        menu.addItem(share)
        menu.addItem(.separator())
        let kept = PictureTextMenu.withoutNetwork(menu)
        #expect(kept.items.map(\.title) == ["Copy", "", "Share…"])
        #expect(kept.items[1].isSeparatorItem)
        #expect(share.submenu?.items.map(\.title) == ["Mail"])
        #expect(
            !PictureTextMenu.asksServers(
                NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "")))
        // As macOS 26 names them: Look Up and Translate by their action whatever their title's language, Quick Look
        // Link by its own; Open Link, a quoted "translate" in a title, and the system's other actions stay.
        func item(_ title: String, _ action: String) -> NSMenuItem {
            NSMenuItem(title: title, action: NSSelectorFromString(action), keyEquivalent: "")
        }
        #expect(PictureTextMenu.asksServers(item("Nachschlagen: „Hafen“", "_rvMenuItemAction")))
        #expect(PictureTextMenu.asksServers(item("Übersetzen: „Hafen“", "_rvMenuItemAction")))
        #expect(PictureTextMenu.asksServers(item("Quick Look-Link", "_openPreview")))
        #expect(PictureTextMenu.asksServers(item("Quick Look Link", "someLaterAction:")))
        #expect(!PictureTextMenu.asksServers(item("Open Link", "runActionForDictionary:")))
        #expect(!PictureTextMenu.asksServers(item("Open “translate.example.com”", "runActionForDictionary:")))
        #expect(!PictureTextMenu.asksServers(item("Copy Text", "_copyText:")))
    }
}
