import FTTestSupport
import Foundation
import ImageIO
import Testing

@testable import FTFileSystem

@Suite struct DatesTakenTests {
    private func write(_ data: Data, _ url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    }

    /// taken.jpg with its DateTimeOriginal (its only date) replaced by `date`.
    private func photoDated(_ date: String, at url: URL) throws {
        var data = DatesTakenFixtures.taken
        let original = Data("2021:07:04 09:15:30".utf8)
        let range = try #require(data.range(of: original))
        data.replaceSubrange(range, with: Data(date.utf8))
        try write(data, url)
    }

    @Test func readsTheDateAPhotoWasTakenOnePerPath() async throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        try write(Data("not a photo".utf8), root.appending("notes.txt"))
        // A photo's extension with something else in it.
        try write(Data("not really a photo".utf8), root.appending("broken.jpg"))
        try write(DatesTakenFixtures.taken, root.appending("taken.jpg"))
        try write(DatesTakenFixtures.digitized, root.appending("digitized.jpg"))
        try write(DatesTakenFixtures.undated, root.appending("undated.jpg"))
        // Only photos: a video has no date taken here, though it has a creation date.
        try write(DatesTakenFixtures.clip, root.appending("clip.mov"))
        let names = [
            "taken.jpg", "digitized.jpg", "undated.jpg", "clip.mov", "notes.txt", "broken.jpg", "missing.jpg",
            "no extension",
        ]
        let answers = await DatesTaken.read(names.map { root.appending($0).path })
        #expect(
            answers == [
                "2021-07-04T09:15:30", "2019-12-31T23:59:58", nil, nil, nil, nil, nil, nil,
            ])
        #expect(await DatesTaken.read([]).isEmpty)
    }

    // Date Taken, as an order, groups and the List's column go by it: a photo's EXIF date, on this Mac's clock or in
    // the offset the camera wrote; anything else, or a photo without one, its creation date.
    @Test func dateTakenIsThePhotosOwnElseTheCreationDate() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        try write(DatesTakenFixtures.taken, root.appending("taken.jpg"))
        try write(DatesTakenFixtures.undated, root.appending("undated.jpg"))
        try write(Data("text".utf8), root.appending("notes.txt"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let local = try #require(
            calendar.date(from: DateComponents(year: 2021, month: 7, day: 4, hour: 9, minute: 15, second: 30)))
        let expected = Int64(local.timeIntervalSince1970 * 1000)
        #expect(DatesTaken.takenMilliseconds(root.appending("taken.jpg").path) == expected)
        #expect(DatesTaken.milliseconds(of: root.appending("taken.jpg").path, createdMs: 5) == expected)
        #expect(DatesTaken.milliseconds(of: root.appending("undated.jpg").path, createdMs: 5) == 5)
        #expect(DatesTaken.milliseconds(of: root.appending("notes.txt").path, createdMs: 7) == 7)
        #expect(DatesTaken.milliseconds(of: root.appending("missing.jpg").path, createdMs: nil) == nil)
        // The camera's clock is read on this Mac's, whatever offset it wrote: 09:15 abroad is 09:15 here. The offset is
        // kept beside it for the Info panel, a malformed one dropped.
        #expect(DatesTaken.milliseconds(local: "2021-07-04T09:15:30") == expected)
        // A date no clock shows is no date, not rolled into another.
        #expect(DatesTaken.milliseconds(local: "2024-13-45T25:61:61") == nil)
        #expect(DatesTaken.milliseconds(local: "2023-02-31T10:00:00") == nil)
        #expect(DatesTaken.milliseconds(local: "2024-02-29T10:00:00") != nil)
        let taken = DatesTaken.taken(fromExif: [
            kCGImagePropertyExifDateTimeOriginal: "2021:07:04 09:15:30",
            kCGImagePropertyExifOffsetTimeOriginal: "-05:30",
        ])
        #expect(taken?.local == "2021-07-04T09:15:30" && taken?.offset == "-05:30")
        let digitized = DatesTaken.taken(fromExif: [
            kCGImagePropertyExifDateTimeDigitized: "2021:07:04 09:15:30",
            kCGImagePropertyExifOffsetTimeDigitized: "3:00",
        ])
        #expect(digitized?.local == "2021-07-04T09:15:30" && digitized?.offset == nil)
        #expect(DatesTaken.taken(fromExif: [:]) == nil)
        #expect(DatesTaken.timeZone(offset: "03:00") == nil && DatesTaken.timeZone(offset: "+3:00") == nil)
    }

    // Sorted or grouped by Date Taken, a listing reads each photo's header: the photos by when they were taken, the
    // other files by when they were made; with neither, nothing is read.
    @Test func aListingSortedOrGroupedByDateTakenReadsEachItemsDate() async throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        try write(DatesTakenFixtures.undated, root.appending("a undated.jpg"))
        try write(DatesTakenFixtures.taken, root.appending("b taken.jpg"))
        try write(DatesTakenFixtures.digitized, root.appending("c digitized.jpg"))
        let service = DirectoryService(
            fileSystem: NativeFileSystem(), cache: ResponseCache(), kinds: KindLabeler(describer: nil))
        let sorted = try await service.snapshot(
            path: root.url.path, sortBy: .dateTaken, sortDirection: .ascending, foldersFirst: false)
        #expect(sorted.entries.map(\.name) == ["c digitized.jpg", "b taken.jpg", "a undated.jpg"])
        #expect(sorted.entries.allSatisfy { $0.dateTakenMs != nil })
        #expect(sorted.entries[2].dateTakenMs == sorted.entries[2].createdMs)
        let grouped = try await service.snapshot(path: root.url.path, groupRead: .dateTaken)
        let taken = try #require(grouped.entries.first { $0.name == "b taken.jpg" })
        #expect(taken.groupTimeMs == DatesTaken.takenMilliseconds(taken.path) && taken.groupTimeMs != nil)
        let plain = try await service.snapshot(path: root.url.path)
        #expect(plain.entries.allSatisfy { $0.dateTakenMs == nil && $0.groupTimeMs == nil })
    }

    // A photo's header is read once a version: asked again as its folder is listed again, its date comes without the
    // file being opened; saved again with another date (a new modification time and size), it is read again.
    @Test func aPhotosDateIsReadOnceForEachVersionOfIt() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let url = root.appending("shot.jpg")
        try photoDated("2021:07:04 09:15:30", at: url)
        let first = DatesTaken.takenMilliseconds(url.path)
        #expect(first != nil)
        // Kept: a thousand more asks open nothing, and take no time to speak of.
        let (same, seconds) = CPUTime.measureThread {
            (0..<1_000).allSatisfy { _ in DatesTaken.takenMilliseconds(url.path) == first }
        }
        #expect(same)
        #expect(seconds < 0.5)
        // Another version of the file: another date.
        try photoDated("2023:01:02 03:04:05", at: url)
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSinceNow: 60)], ofItemAtPath: url.path)
        let second = try #require(DatesTaken.takenMilliseconds(url.path))
        #expect(second != first)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let expected = try #require(
            calendar.date(from: DateComponents(year: 2023, month: 1, day: 2, hour: 3, minute: 4, second: 5)))
        #expect(second == Int64(expected.timeIntervalSince1970 * 1000))
        // Gone: no date, and nothing kept answers for it.
        try FileManager.default.removeItem(at: url)
        #expect(DatesTaken.takenMilliseconds(url.path) == nil)
    }

    // Read ahead a few at a time, the photos' dates are those read one by one, and what isn't a photo is left alone.
    @Test func datesReadAheadAreThoseReadOneByOne() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        var paths: [String] = []
        for index in 0..<24 {
            let url = root.appending(String(format: "p%02d.jpg", index))
            try photoDated(String(format: "2022:03:%02d 10:00:00", index + 1), at: url)
            paths.append(url.path)
        }
        try write(Data("text".utf8), root.appending("notes.txt"))
        DatesTaken.readAhead(paths + [root.appending("notes.txt").path])
        let ahead = paths.map(DatesTaken.takenMilliseconds)
        #expect(ahead.allSatisfy { $0 != nil })
        #expect(Set(ahead.compactMap { $0 }).count == paths.count)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let first = try #require(calendar.date(from: DateComponents(year: 2022, month: 3, day: 1, hour: 10)))
        #expect(ahead[0] == Int64(first.timeIntervalSince1970 * 1000))
    }

    @Test func exifDatesAreStrictlyDigits() {
        #expect(DatesTaken.localDate(fromExif: "2026:05:14 18:02:11") == "2026-05-14T18:02:11")
        #expect(DatesTaken.localDate(fromExif: "2026:05:14 18:02:1x") == nil)
        #expect(DatesTaken.localDate(fromExif: "2026:05:14 18:02") == nil)
        #expect(DatesTaken.localDate(fromExif: 5) == nil)
        #expect(DatesTaken.localDate(fromExif: nil) == nil)
    }

    @Test func readsAPhotoWhoseExtensionIsInCapitals() async throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let path = root.appending("IMG_0001.JPG")
        try write(DatesTakenFixtures.taken, path)
        #expect(await DatesTaken.read([path.path]) == ["2021-07-04T09:15:30"])
    }

    @Test func readsAPhotoWhoseFolderAndNameHaveAccents() async throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let path = root.appending("Café").appendingPathComponent("été.jpg")
        try write(DatesTakenFixtures.taken, path)
        #expect(await DatesTaken.read([path.path]) == ["2021-07-04T09:15:30"])
    }

    @Test func readsTheDateAHeicPhotoWasTaken() async throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let path = root.appending("taken.heic")
        try write(DatesTakenFixtures.takenHeic, path)
        #expect(await DatesTaken.read([path.path]) == ["2021-07-04T09:15:30"])
    }

    @Test func findsNoDateInAPhotoWhoseCameraWroteZerosOrSpaces() async throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let zeros = root.appending("zeros.jpg")
        let spaces = root.appending("spaces.jpg")
        try photoDated("0000:00:00 00:00:00", at: zeros)
        try photoDated("    :  :     :  :  ", at: spaces)
        #expect(await DatesTaken.read([zeros.path, spaces.path]) == [nil, nil])
    }
}
