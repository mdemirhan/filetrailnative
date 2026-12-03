import Testing

@testable import FTFoundation

struct CompareMoveTests {
    private let pictures = ["/s/1.jpg", "/s/2.jpg", "/s/3.jpg", "/s/4.jpg", "/s/5.jpg"]
    private func same(_ left: String, _ right: String) -> Bool { left.lowercased() == right.lowercased() }

    private func makeSelect(_ select: String, _ candidate: String, in pictures: [String]? = nil)
        -> (select: String, candidate: String?)?
    {
        CompareMove.makeSelect.apply(
            select: select, candidate: candidate, pictures: pictures ?? self.pictures, same: same)
    }

    // The candidate becomes the select, and the picture after it the candidate.
    @Test func makeSelectGoesOnToThePictureAfterTheNewSelect() throws {
        let moved = try #require(makeSelect("/s/1.jpg", "/s/2.jpg"))
        #expect(moved.select == "/s/2.jpg" && moved.candidate == "/s/3.jpg")
        // The select anywhere: the candidate is the picture after the new select still.
        let later = try #require(makeSelect("/s/4.jpg", "/s/2.jpg"))
        #expect(later.select == "/s/2.jpg" && later.candidate == "/s/3.jpg")
    }

    // The old select leaves Compare: a step after the new select passes over it.
    @Test func makeSelectPassesOverTheOldSelect() throws {
        let moved = try #require(makeSelect("/s/3.jpg", "/s/2.jpg"))
        #expect(moved.select == "/s/2.jpg" && moved.candidate == "/s/4.jpg")
    }

    // From the last picture, the one before it, passing over the old select there too.
    @Test func fromTheLastTheCandidateIsThePictureBefore() throws {
        let moved = try #require(makeSelect("/s/1.jpg", "/s/5.jpg"))
        #expect(moved.select == "/s/5.jpg" && moved.candidate == "/s/4.jpg")
        let past = try #require(makeSelect("/s/4.jpg", "/s/5.jpg"))
        #expect(past.select == "/s/5.jpg" && past.candidate == "/s/3.jpg")
        // After it only the old select: the one before the new select.
        let tail = try #require(makeSelect("/s/5.jpg", "/s/4.jpg"))
        #expect(tail.select == "/s/4.jpg" && tail.candidate == "/s/3.jpg")
    }

    // With no other picture left, the candidate is nil: Compare ends on the new select.
    @Test func withTwoPicturesNoCandidateIsLeft() throws {
        let moved = try #require(makeSelect("/s/1.jpg", "/s/2.jpg", in: ["/s/1.jpg", "/s/2.jpg"]))
        #expect(moved.select == "/s/2.jpg" && moved.candidate == nil)
    }

    // A candidate not among the pictures (gone from the list) has nothing to step from.
    @Test func aCandidateGoneFromTheListMovesNothing() {
        #expect(makeSelect("/s/1.jpg", "/s/9.jpg") == nil)
    }

    // Paths are compared as the disk compares them.
    @Test func pathsAreComparedAsTheDiskDoes() throws {
        let moved = try #require(makeSelect("/S/1.JPG", "/S/2.JPG"))
        #expect(moved.select == "/S/2.JPG" && moved.candidate == "/s/3.jpg")
    }

    // Swap changes the two round, wherever they are.
    @Test func swapChangesTheTwoRound() throws {
        let swapped = try #require(
            CompareMove.swap.apply(select: "/s/4.jpg", candidate: "/s/2.jpg", pictures: [], same: same))
        #expect(swapped.select == "/s/2.jpg" && swapped.candidate == "/s/4.jpg")
    }
}
