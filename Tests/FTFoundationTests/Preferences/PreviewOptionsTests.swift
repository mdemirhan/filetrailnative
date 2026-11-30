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
        // Switch Layout gives the other layout, and back; captions stay.
        PreviewLook.apply(.togglePreviewLayout, to: &look)
        #expect(look.layout == .rows && look.caption == .details)
        PreviewLook.apply(.togglePreviewLayout, to: &look)
        #expect(look.layout == .grid)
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

    // MARK: Each layout's own size

    private static let gridAndRows = PreviewSizes(
        grid: DensitySizes(standard: 120, finder: 96), rows: DensitySizes(standard: 320, finder: 200))

    // Each layout's size is reached by its layout; one size from before is both layouts'.
    @Test func eachLayoutHasItsOwnSize() {
        var sizes = Self.gridAndRows
        #expect(sizes[.grid] == DensitySizes(standard: 120, finder: 96) && sizes[.rows].standard == 320)
        sizes[.rows][.finder] = 240
        #expect(sizes.rows.finder == 240 && sizes.grid.finder == 96)
        #expect(PreviewSizes.defaults == PreviewSizes(both: DensitySizes(standard: 160, finder: 160)))
        #expect(PreviewSizes(both: sizes.grid) == PreviewSizes(grid: sizes.grid, rows: sizes.grid))
    }

    // A new pane starts from the app's sizes of both layouts; a change of one layout's size in a pane goes to the
    // app's for that layout and density alone, so another pane's change of the other layout meanwhile stays.
    @Test func theAppsSizeOfEachLayoutIsTheOneSetLast() {
        var app = AppPreferences.defaults()
        app.previewPointSizes = Self.gridAndRows
        app.searchPreviewSizes = PreviewSizes(both: DensitySizes(standard: 400, finder: 400))
        let pane = PaneViewSizes(app)
        #expect(pane.previewSizes == Self.gridAndRows && pane.searchPreviewSizes == app.searchPreviewSizes)
        // Another pane set Grid's meanwhile.
        var meanwhile = app
        meanwhile.previewPointSizes.grid.standard = 480
        var changed = pane
        changed.previewSizes.rows.standard = 64
        changed.searchPreviewSizes.grid.finder = 72
        let next = changed.changes(from: pane, appliedTo: meanwhile)
        #expect(next.previewPointSizes.rows == DensitySizes(standard: 64, finder: 200))
        #expect(next.previewPointSizes.grid == DensitySizes(standard: 480, finder: 96))
        #expect(next.searchPreviewSizes.grid == DensitySizes(standard: 400, finder: 72))
        #expect(next.searchPreviewSizes.rows == DensitySizes(standard: 400, finder: 400))
        // Laid over the app's, the pane's both show.
        let shown = changed.applied(to: meanwhile)
        #expect(
            shown.previewPointSizes == changed.previewSizes && shown.searchPreviewSizes == changed.searchPreviewSizes)
    }

    // A tab view that keeps the Previews size keeps both layouts', applied in the pane's place; its results' own too.
    @Test func aTabViewKeepsBothLayoutsSizes() throws {
        var sizes = FolderViewSizes(
            iconSizes: .iconDefaults, compactListWidths: .compactListDefaults, previewSizes: Self.gridAndRows,
            previewLook: PreviewLook(layout: .rows, caption: .name, captionPlace: .under))
        let keeps = ViewSizesKeeps(sizes, only: [.previews])
        #expect(keeps.previewSizes == Self.gridAndRows && keeps.kept == [.previews])
        #expect(ViewSizesKeeps(sizes, only: [.icons]).previewSizes == nil)
        let pane = FolderViewSizes(
            iconSizes: .iconDefaults, compactListWidths: .compactListDefaults, previewSizes: .defaults)
        #expect(keeps.applied(to: pane).previewSizes == Self.gridAndRows)
        #expect(ViewSizesKeeps(iconSizes: .iconDefaults).applied(to: pane).previewSizes == .defaults)
        let written = try JSONEncoder().encode(keeps)
        #expect(try JSONDecoder().decode(ViewSizesKeeps.self, from: written) == keeps)
        // One size from before is both layouts'.
        let earlier = try JSONDecoder().decode(
            ViewSizesKeeps.self, from: Data(#"{"previewSizes": {"standard": 240, "finder": 96}}"#.utf8))
        #expect(earlier.previewSizes == PreviewSizes(both: DensitySizes(standard: 240, finder: 96)))
        // A view's size by its kind is the Previews view's of the layout it shows.
        #expect(sizes[.previews] == Self.gridAndRows.rows)
        sizes[.previews][.standard] = 400
        #expect(sizes.previewSizes.rows.standard == 400 && sizes.previewSizes.grid.standard == 120)

        var app = AppPreferences.defaults()
        app.searchPreviewSizes = Self.gridAndRows
        let results = SearchResultsKeeps(app, view: .previews, groupBy: .none, groupReversed: false)
        #expect(results.previewSizes == Self.gridAndRows)
        let read = try JSONDecoder().decode(SearchResultsKeeps.self, from: JSONEncoder().encode(results))
        #expect(read == results)
        #expect(results.applied(to: PaneViewSizes(.defaults())).searchPreviewSizes == Self.gridAndRows)
    }

    // Tab View Options sets the Previews size of the layout its Previews row shows.
    @Test func tabViewOptionsSetsTheSizeOfTheLayoutShown() {
        let sizes = FolderViewSizes(
            iconSizes: .iconDefaults, compactListWidths: .compactListDefaults, previewSizes: Self.gridAndRows,
            previewLook: PreviewLook(layout: .grid, caption: .name, captionPlace: .under))
        var draft = TabViewDraft.Pane(
            state: PaneState(folder: "/a", settings: FolderViewKeeps(size: sizes)), keeps: nil)
        draft.set(.previews, 200, at: .standard)
        #expect(draft.values.size?.previewSizes.grid.standard == 200)
        #expect(draft.values.size?.previewSizes.rows.standard == 320)
        draft.set(previewLook: PreviewLook(layout: .rows, caption: .name, captionPlace: .under))
        #expect(draft.values.size?[.previews].standard == 320)
        draft.set(.previews, 480, at: .standard)
        #expect(draft.keeps.sizes?.previewSizes?.rows.standard == 480)
        #expect(draft.keeps.sizes?.previewSizes?.grid.standard == 200)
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
