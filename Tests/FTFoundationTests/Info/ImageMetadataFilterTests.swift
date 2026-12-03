import Testing

@testable import FTFoundation

struct ImageMetadataFilterTests {
    static let metadata = ImageMetadata(groups: [
        .init(
            name: "EXIF",
            fields: [
                .init(key: "ExposureTime", name: "Exposure Time", value: "1/250 s"),
                .init(key: "FNumber", name: "F-Number", value: "f/8"),
                .init(key: "LensModel", name: "Lens Model", value: "XF16-55mmF2.8 R LM WR"),
            ]),
        .init(name: "TIFF", fields: [.init(key: "Model", name: "Model", value: "X-T5")]),
        .init(name: "IPTC", fields: [.init(key: "City", name: "City", value: "Setúbal")]),
    ])

    private func names(_ query: String) -> [String] {
        Self.metadata.matching(query).groups.flatMap { $0.fields.map(\.name) }
    }

    // A word is found in a field's name, ImageIO's name or its value, case aside; groups with nothing found go.
    @Test func aWordIsFoundInTheNameTheKeyOrTheValue() {
        #expect(names("lens") == ["Lens Model"])
        #expect(names("FNUMBER") == ["F-Number"])
        #expect(names("x-t5") == ["Model"])
        #expect(Self.metadata.matching("lens").groups.map(\.name) == ["EXIF"])
    }

    // Every word must be found, each anywhere in the field or its group's name.
    @Test func everyWordMustBeFound() {
        #expect(names("model x-t5") == ["Model"])
        #expect(names("model lens") == ["Lens Model"])
        #expect(names("exif model") == ["Lens Model"])
        #expect(names("tiff lens").isEmpty)
    }

    // Accents aside: setubal finds Setúbal.
    @Test func accentsAreAside() {
        #expect(names("setubal") == ["City"])
        #expect(names("SETÚBAL") == ["City"])
    }

    // No words: every field, in its group and order.
    @Test func noWordsFindsEverything() {
        #expect(Self.metadata.matching("") == Self.metadata)
        #expect(Self.metadata.matching("   ") == Self.metadata)
    }

    // A group's name finds its fields.
    @Test func aGroupsNameFindsItsFields() {
        #expect(names("tiff") == ["Model"])
        #expect(names("nothing like this").isEmpty)
    }
}
