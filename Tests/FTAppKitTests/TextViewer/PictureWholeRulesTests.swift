// When a picture is made whole at its own pixels: by its kind, its size, the light above white and the Mac's memory
import CoreGraphics
import FTFoundation
import Testing

@testable import FTAppKit

@Suite struct PictureWholeRulesTests {
    private let rules = PictureWholeRules()
    private static let gigabyte: UInt64 = 1 << 30
    private static let eight = 8 * gigabyte
    private static let sixteen = 16 * gigabyte
    private static let thirtyTwo = 32 * gigabyte

    private func raw(_ width: CGFloat, _ height: CGFloat, proRaw: Bool = false) -> PictureHeader {
        PictureHeader(pixelSize: CGSize(width: width, height: height), isRaw: true, isProRaw: proRaw)
    }

    private func picture(_ width: CGFloat, _ height: CGFloat, frames: Int = 1, gainMap: Bool = false) -> PictureHeader {
        PictureHeader(pixelSize: CGSize(width: width, height: height), hasGainMap: gainMap, frames: frames)
    }

    // A RAW up to 37 MP is made whole on any Mac; a larger one only from 16 GB, as its rendering whole took 2 to 3.4 GB
    // while it ran, and past 50 MP, as measured, with memory in proportion to its pixels.
    @Test(arguments: [
        (6000.0, 4000.0, eight, true),  // 24 MP Sony A9
        (7360.0, 4912.0, eight, true),  // 36 MP Nikon D810
        (8256.0, 5504.0, eight, false),  // 45 MP Nikon D850
        (8640.0, 5760.0, eight, false),  // 50 MP Sony A1
        (8256.0, 5504.0, sixteen, true),
        (8640.0, 5760.0, sixteen, true),
        // Past 50 MP, memory in proportion: a 102 MP RAW needs 32.6 GB.
        (11648.0, 8736.0, thirtyTwo, false),
        (11648.0, 8736.0, 64 * gigabyte, true),
        (9504.0, 6336.0, sixteen, false),  // 60 MP: 19.3 GB
        (9504.0, 6336.0, 24 * gigabyte, true),
    ])
    func aRawIsMadeWholeByItsSizeAndTheMacsMemory(width: Double, height: Double, memory: UInt64, allowed: Bool) {
        #expect(rules.allows(raw(width, height), hdr: false, physicalMemory: memory) == allowed)
    }

    // A RAW holding light above white, made so, counts as twice its pixels: a 24 MP ProRAW is large.
    @Test func aRawWithLightAboveWhiteCountsTwice() {
        let proRaw = raw(6000, 4000, proRaw: true)
        #expect(rules.allows(proRaw, hdr: false, physicalMemory: Self.eight))
        #expect(!rules.allows(proRaw, hdr: true, physicalMemory: Self.eight))
        #expect(rules.allows(proRaw, hdr: true, physicalMemory: Self.sixteen))
        #expect(proRaw.madeHDR(true) && !proRaw.madeHDR(false) && !raw(6000, 4000).madeHDR(true))
    }

    // Any other picture is made whole up to 50 MP, on any Mac; an animation, a side past what the GPU draws as one, or
    // a RAW macOS can't render, never.
    @Test func otherPicturesAndWhatIsNeverMadeWhole() {
        #expect(rules.allows(picture(5760, 8640), hdr: false, physicalMemory: Self.eight))
        #expect(!rules.allows(picture(10_000, 5_200), hdr: false, physicalMemory: Self.thirtyTwo))
        #expect(!rules.allows(picture(800, 600, frames: 2), hdr: false, physicalMemory: Self.thirtyTwo))
        #expect(!rules.allows(raw(16_385, 1000), hdr: false, physicalMemory: Self.thirtyTwo))
        #expect(rules.allows(raw(16_384, 1000), hdr: false, physicalMemory: Self.thirtyTwo))
        var unknown = raw(6000, 4000)
        unknown.readsInImageIO = false
        #expect(!rules.allows(unknown, hdr: false, physicalMemory: Self.thirtyTwo))
        #expect(!rules.allows(picture(0, 0), hdr: false, physicalMemory: Self.thirtyTwo))
    }

    // A whole adds to the picture made at the screen's size only where it is larger by more than a twentieth.
    @Test func aWholeAddsOnlyWhereLargerThanThePictureMade() {
        let header = picture(4000, 3000)
        #expect(PictureWholeRules.addsToScreen(header, longestSide: 2000))
        #expect(!PictureWholeRules.addsToScreen(header, longestSide: 4000))
        #expect(!PictureWholeRules.addsToScreen(header, longestSide: 3900))
    }

    // A large RAW zoomed in to half its pixels or more has the area shown made first; zoomed out further, or any
    // other picture, its whole at once.
    @Test func theAreaGoesFirstOnlyForALargeRawZoomedIn() {
        let large = raw(8640, 5760)
        #expect(rules.areaFirst(large, hdr: false, shown: 1))
        #expect(rules.areaFirst(large, hdr: false, shown: 0.5))
        #expect(!rules.areaFirst(large, hdr: false, shown: 0.35))
        #expect(!rules.areaFirst(raw(6000, 4000), hdr: false, shown: 1))
        #expect(rules.areaFirst(raw(6000, 4000, proRaw: true), hdr: true, shown: 1))
        #expect(!rules.areaFirst(picture(8640, 5760), hdr: false, shown: 1))
    }

    // The viewer's pictures: a thirty-second of the Mac's memory at Standard, from 256 MB to 1 GB; a sixteenth with
    // More, from 512 MB to 2 GB. What is on screen, a whole among it, is outside it.
    @Test(arguments: [
        (eight, MemoryForSpeed.standard, 256), (sixteen, .standard, 512), (thirtyTwo, .standard, 1024),
        (128 * gigabyte, .standard, 1024), (eight, .more, 512), (sixteen, .more, 1024), (24 * gigabyte, .more, 1536),
        (thirtyTwo, .more, 2048), (128 * gigabyte, .more, 2048),
    ])
    func thePicturesMemoryFollowsTheSetting(memory: UInt64, level: MemoryForSpeed, megabytes: Int) {
        #expect(PictureLoader.memoryLimit(physicalMemory: memory, level) == megabytes * MemoryBudget.megabyte)
    }
}
