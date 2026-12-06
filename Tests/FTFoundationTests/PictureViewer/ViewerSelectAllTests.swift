import FTFoundation
import Testing

/// What Select All selects in the Viewer view: inside the one item shown, or every item.
struct ViewerSelectAllTests {
    private func picture(
        _ pointer: PointerTool, readsText: Bool = true, showsText: Bool = false, takesArea: Bool = true
    ) -> ViewerSelectAll.Shown {
        .one(.picture(.init(pointer: pointer, readsText: readsText, showsText: showsText, takesArea: takesArea)))
    }

    private func target(_ shown: ViewerSelectAll.Shown, hasItems: Bool = true) -> ViewerSelectAll {
        ViewerSelectAll.target(shown, hasItems: hasItems)
    }

    // Two or more shown together (Compare's two among them), or none selected: the large area shows the selection
    // itself, so every item, whatever the items are; with no item in the folder, nothing.
    @Test func severalOrNoneSelectEveryItem() {
        #expect(target(.several) == .items)
        #expect(target(.none) == .items)
        #expect(target(.several, hasItems: false) == .nothing)
        #expect(target(.none, hasItems: false) == .nothing)
    }

    // One item: its own text where it has some, nothing where it has none to select.
    @Test func oneItemSelectsInsideIt() {
        #expect(target(.one(.text)) == .text)
        #expect(target(.one(.other)) == .nothing)
        // The folder's other items don't change what one item selects.
        #expect(target(.one(.text), hasItems: false) == .text)
    }

    // A picture with Live Text chosen selects the text found, and only that: still finding it, or none found, there
    // is nothing to select, and Select Area isn't chosen in its place.
    @Test func liveTextSelectsTheTextFound() {
        #expect(target(picture(.liveText, showsText: true)) == .pictureText)
        #expect(target(picture(.liveText, showsText: false)) == .nothing)
        #expect(target(picture(.liveText, showsText: false, takesArea: false)) == .nothing)
    }

    // A Live Text kept from a Mac that reads text in pictures, on one that doesn't, is as no tool: the whole picture as
    // Select Area's area, Select Area chosen.
    @Test func liveTextWhereTheMacReadsNoTextIsAsNoTool() {
        #expect(target(picture(.liveText, readsText: false)) == .pictureArea(choosesTool: true))
        #expect(target(picture(.liveText, readsText: false, takesArea: false)) == .nothing)
    }

    // Select Area on: the whole picture as its area; from no tool or Zoom, Select Area is chosen first. A picture that
    // takes no area (not drawn yet, an animation) has nothing to select.
    @Test func otherwiseTheWholePictureIsTheArea() {
        #expect(target(picture(.selectArea)) == .pictureArea(choosesTool: false))
        #expect(target(picture(.none)) == .pictureArea(choosesTool: true))
        #expect(target(picture(.zoom)) == .pictureArea(choosesTool: true))
        for pointer in [PointerTool.none, .zoom, .selectArea] {
            #expect(target(picture(pointer, takesArea: false)) == .nothing)
        }
    }
}
