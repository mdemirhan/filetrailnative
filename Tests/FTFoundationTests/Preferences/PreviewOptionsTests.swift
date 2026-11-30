// The Previews view's options, its caption's text and format badge, and Date Taken's days
import Foundation
import Testing

@testable import FTFoundation

struct PreviewOptionsTests {
    // View ▸ Layout and Captions each change one part of the look; any other command none.
    @Test func eachCommandChangesItsPartOfTheLook() {
        var look = PreviewLook.defaults
        #expect(look == PreviewLook(layout: .grid, caption: .name, captionPlace: .under))
        PreviewLook.apply(.previewLayoutGrid, to: &look)
        PreviewLook.apply(.previewCaptionDetails, to: &look)
        PreviewLook.apply(.previewCaptionsOver, to: &look)
        #expect(look == PreviewLook(layout: .grid, caption: .details, captionPlace: .over))
        PreviewLook.apply(.viewAsIcons, to: &look)
        #expect(look == PreviewLook(layout: .grid, caption: .details, captionPlace: .over))
        #expect(look.summary == "Grid, details over")
        PreviewLook.apply(.previewCaptionNone, to: &look)
        #expect(look.summary == "Grid, no captions")
        // Every command names its choice back.
        for layout in PreviewsLayout.allCases {
            #expect(PreviewsLayout.allCases.first { $0.command == layout.command } == layout)
        }
        #expect(Set(PreviewCaption.allCases.map(\.command)).count == 3)
        #expect(PreviewCaption.allCases.map(\.lineCount) == [0, 1, 2])
    }

    // The background: the window's, an 18% grey card's 118 of 255 alike in light and dark, or black; light text over
    // the two.
    @Test func theBackgroundIsTheWindowsAGreyCardsOrBlack() {
        #expect(PictureBackground.window.white == nil && !PictureBackground.window.wantsLightText)
        #expect(PictureBackground.neutralGrey.white == 118.0 / 255 && PictureBackground.neutralGrey.wantsLightText)
        #expect(PictureBackground.black.white == 0 && PictureBackground.black.wantsLightText)
        #expect(PictureBackground.allCases.map(\.rawValue) == ["window", "neutralGrey", "black"])
    }

    // The size: from 64 to 512 in steps of 8.
    @Test func theSizeIsHeldToItsRangeAtWholeSteps() {
        #expect(AppPreferenceLimits.clampPreviewSize(163) == 160)
        #expect(AppPreferenceLimits.clampPreviewSize(165) == 168)
        #expect(AppPreferenceLimits.clampPreviewSize(10) == 64)
        #expect(AppPreferenceLimits.clampPreviewSize(.infinity) == 512)
        let size = ViewSize.of(
            .previews, density: .standard, iconSizes: .iconDefaults, compactListWidths: .compactListDefaults,
            previewSizes: DensitySizes(standard: 504, finder: 160))
        #expect(size?.bigger == 512 && size?.smaller == 496 && size?.defaultValue == 160)
    }

    // A caption's details: the exposure a picture has, else the size and a PDF's pages.
    @Test func aCaptionsDetailsAreTheExposureElseTheSizeAndPages() {
        #expect(PreviewCaptionText.exposure(seconds: 1.0 / 250, fNumber: 8, iso: 100) == "1/250 s · f/8 · ISO 100")
        #expect(PreviewCaptionText.exposure(seconds: 2, fNumber: 5.6, iso: nil) == "2 s · f/5.6")
        #expect(PreviewCaptionText.exposure(seconds: nil, fNumber: nil, iso: nil) == nil)
        #expect(PreviewCaptionText.details(exposure: "1/60", sizeBytes: 5, pages: 3) == "1/60")
        #expect(PreviewCaptionText.details(exposure: nil, sizeBytes: 1_400_000, pages: 12) == "12 pages · 1.4 MB")
        #expect(PreviewCaptionText.details(exposure: nil, sizeBytes: 900, pages: 1) == "1 page · 900 B")
        #expect(PreviewCaptionText.details(exposure: nil, sizeBytes: nil, pages: nil) == nil)
    }

    // The badge: RAW for a camera's RAW, JPG for a JPEG, the extension in capitals for the rest.
    @Test func aFormatsBadgeIsRawJpgOrTheExtension() {
        #expect(PreviewCaptionText.format(ofExtension: "CR3") == "RAW")
        #expect(PreviewCaptionText.format(ofExtension: "arw") == "RAW")
        #expect(PreviewCaptionText.format(ofExtension: "jpeg") == "JPG")
        #expect(PreviewCaptionText.format(ofExtension: "heic") == "HEIC")
        #expect(PreviewCaptionText.format(ofExtension: "pdf") == "PDF")
        #expect(PreviewCaptionText.format(ofExtension: "") == nil)
    }

    // The date groups are counted in the Gregorian calendar their names are, in the Mac's time zone, whatever calendar
    // the Mac uses: in the Hebrew one, two days of different Gregorian months share a day number and a month number
    // these names would mix up.
    @Test func theDateGroupsAreCountedInTheGregorianCalendar() throws {
        let calendar = DateGroups.gregorian
        #expect(calendar.identifier == .gregorian)
        #expect(calendar.timeZone == TimeZone.autoupdatingCurrent)
        #expect(calendar.firstWeekday == Calendar.autoupdatingCurrent.firstWeekday)
        var hebrew = Calendar(identifier: .hebrew)
        hebrew.timeZone = calendar.timeZone
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 12)))
        let october = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 14, hour: 12)))
        let ms = Int64(october.timeIntervalSince1970 * 1000)
        let us = Locale(identifier: "en_US")
        #expect(DayGroups(now: now, locale: us).key(milliseconds: ms).group.title == "Wed, Oct 14")
        #expect(DayGroups(now: now, calendar: hebrew, locale: us).key(milliseconds: ms).group.title != "Wed, Oct 14")
    }

    // Date Taken's groups are days by their own dates, the latest first, the year said only when it isn't this one;
    // each day's header counts its items, and what has no date comes last.
    @Test func dateTakensGroupsAreDaysWithTheirCounts() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Istanbul"))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 12)))
        let days = DayGroups(now: now, calendar: calendar, locale: Locale(identifier: "en_US"))
        func ms(_ year: Int, _ month: Int, _ day: Int, _ hour: Int) throws -> Int64 {
            let date = try #require(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)))
            return Int64(date.timeIntervalSince1970 * 1000)
        }
        let morning = days.key(milliseconds: try ms(2026, 10, 14, 7))
        let evening = days.key(milliseconds: try ms(2026, 10, 14, 23))
        #expect(morning.group == evening.group && morning.group.title == "Wed, Oct 14")
        #expect(days.key(milliseconds: try ms(2025, 3, 2, 9)).group.title == "Sun, Mar 2, 2025")
        #expect(days.key(milliseconds: nil).isLast && days.key(milliseconds: nil).group.title == "No Date")
        let dayFirst = DayGroups(now: now, calendar: calendar, locale: Locale(identifier: "en_GB"))
        #expect(dayFirst.key(milliseconds: try ms(2025, 3, 2, 9)).group.title == "Sun 2 Mar 2025")

        let keys = [
            days.key(milliseconds: try ms(2026, 10, 14, 7)), days.key(milliseconds: nil),
            days.key(milliseconds: try ms(2026, 11, 2, 7)), days.key(milliseconds: try ms(2026, 10, 14, 9)),
        ]
        let spans = EntryGroups.make(keys: keys, groupBy: .dateTaken, foldersFirst: false)
        #expect(spans.map(\.group.title) == ["Mon, Nov 2", "Wed, Oct 14", "No Date"])
        #expect(spans.map(\.positions) == [[2], [0, 3], [1]])
        #expect(spans.map(\.group.countText) == ["1 item", "2 items", nil])
        // Other groups have no count.
        let other = EntryGroups.make(keys: keys, groupBy: .modified, foldersFirst: false)
        #expect(other.allSatisfy { $0.group.count == nil })
    }
}
