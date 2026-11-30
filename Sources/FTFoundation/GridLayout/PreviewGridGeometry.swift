// Where the Previews view puts its pictures and their captions, in Grid and in Rows, with the groups' headers
import Foundation

/// The places of the Previews view's items, worked out for the whole list at once from numbers alone: what a scroll,
/// the arrow keys, a drag-to-select and the items themselves all go by.
///
/// - Grid: square places of the chosen size, the columns sharing the pane's width; each picture whole inside its
///   square, in the middle of it, its caption right under it.
/// - Rows: every picture at the row's height, its width by its own shape; each row is filled to the pane's width by
///   growing its height a little (or, where that would grow it more than taking the next picture in would shrink it,
///   by shrinking it), and the last row of each group keeps the height chosen. A file whose shape isn't known yet is
///   a square.
///
/// A caption under the picture takes room below it in both layouts; one over its foot takes none. Each group starts
/// on a row of its own after its header. Positions are in the scrolling content, from its top left corner.
public struct PreviewPlaces: Equatable, Sendable {
    /// What the places are made from, besides the pictures' shapes.
    public struct Metrics: Equatable, Sendable {
        /// The height of a row in Rows, the side of a place in Grid.
        public var size: Double
        public var layout: PreviewsLayout
        public var caption: PreviewCaption
        public var captionPlace: PreviewCaptionPlace
        /// The room a group's header takes above its rows.
        public var headerExtent: Double

        public init(
            size: Double, layout: PreviewsLayout, caption: PreviewCaption, captionPlace: PreviewCaptionPlace,
            headerExtent: Double = 0
        ) {
            self.size = size
            self.layout = layout
            self.caption = caption
            self.captionPlace = captionPlace
            self.headerExtent = headerExtent
        }

        public init(size: Int, layout: PreviewsLayout, look: PreviewLook, headerExtent: Double = 0) {
            self.init(
                size: Double(size), layout: layout, caption: look.caption, captionPlace: look.captionPlace,
                headerExtent: headerExtent)
        }

        /// The room a caption under the picture takes below it: none over it, or with none.
        public var captionExtent: Double {
            guard captionPlace == .under, caption != .none else { return 0 }
            return PreviewPlaces.captionGap + PreviewPlaces.captionHeight(caption)
        }
    }

    /// The space between two places, across and down, and at the pane's sides, top and bottom.
    public static let gap = 6.0
    public static let paddingInline = 12.0
    public static let paddingTop = 6.0
    public static let paddingBottom = 12.0
    /// Between the picture and the caption under it.
    public static let captionGap = 4.0
    /// A caption's lines: the name, and the details under it.
    public static let nameLineHeight = 16.0
    public static let detailLineHeight = 14.0
    /// Where a caption over the picture sits in its fade: the fade's room above the text, and the text's from the
    /// picture's sides and foot.
    public static let overFadeRise = 14.0
    public static let overInset = 6.0
    /// The shapes a picture is laid out at in Rows, widest and tallest: one beyond is drawn whole inside a place of
    /// this shape, so a panorama or a strip doesn't make a row a few points tall.
    public static let aspectRange = 0.2...8.0

    /// The height of a caption's text.
    public static func captionHeight(_ caption: PreviewCaption) -> Double {
        switch caption {
        case .none: 0
        case .name: nameLineHeight
        case .details: nameLineHeight + detailLineHeight
        }
    }

    /// A row of places.
    public struct Row: Equatable, Sendable {
        public var top: Double
        /// The pictures' height in it.
        public var pictureHeight: Double
        public var items: Range<Int>
        /// The group it is in; 0 when nothing is grouped.
        public var group: Int
    }

    /// A group: where its header is, and its rows.
    public struct Group: Equatable, Sendable {
        public var headerTop: Double
        public var rows: Range<Int>
        public var items: Range<Int>
    }

    public let metrics: Metrics
    /// The width the places fill, the pane's.
    public let width: Double
    public private(set) var rows: [Row] = []
    public private(set) var groups: [Group] = []
    /// Each item's place across: its left edge and width, and its row.
    private var lefts: [Double] = []
    private var widths: [Double] = []
    private var rowOf: [Int32] = []
    /// Each item's shape (width over height) where known, held to `aspectRange` for Rows.
    private var aspects: [Double?]
    /// The shapes of pictures that came after their row was shown, and which their place, laid out by another shape,
    /// doesn't have (`settleLate`): each is drawn whole inside its place.
    private var lateShapes: [Int: Double] = [:]
    /// Whether the items are in groups, each with its header.
    private let isGrouped: Bool
    public private(set) var contentHeight = 0.0

    /// `aspects`: each item's picture's shape, width over height, nil where it isn't known. `groupCounts`: how many
    /// items each group holds, in order; nil when nothing is grouped.
    public init(metrics: Metrics, width: Double, aspects: [Double?], groupCounts: [Int]? = nil) {
        self.metrics = metrics
        self.width = max(1, width)
        self.aspects = aspects
        let count = aspects.count
        lefts = Array(repeating: 0, count: count)
        widths = Array(repeating: 0, count: count)
        rowOf = Array(repeating: 0, count: count)
        let counts = groupCounts ?? [count]
        let grouped = groupCounts != nil
        isGrouped = grouped
        var top = Self.paddingTop
        var first = 0
        for (number, groupCount) in counts.enumerated() {
            let items = first..<min(count, first + max(0, groupCount))
            first = items.upperBound
            let headerTop = top
            if grouped { top += metrics.headerExtent }
            let firstRow = rows.count
            switch metrics.layout {
            case .grid: top = placeGrid(items, group: number, top: top)
            case .rows: top = placeRows(items, group: number, top: top).top
            }
            groups.append(Group(headerTop: headerTop, rows: firstRow..<rows.count, items: items))
        }
        contentHeight = top - (rows.isEmpty ? 0 : Self.gap) + Self.paddingBottom
    }

    /// The room inside the pane's padding.
    private var room: Double { max(1, width - Self.paddingInline * 2) }

    /// The row's height with its caption under it.
    private func extent(_ pictureHeight: Double) -> Double { pictureHeight + metrics.captionExtent }

    // MARK: Grid

    /// How many places a row of the grid holds.
    public var gridColumns: Int { max(1, Int(((room + Self.gap) / (metrics.size + Self.gap)).rounded(.down))) }

    private mutating func placeGrid(_ items: Range<Int>, group: Int, top start: Double) -> Double {
        let columns = gridColumns
        // The columns share the pane's width, each place in the middle of its column.
        let pitch = (room + Self.gap) / Double(columns)
        let side = min(metrics.size, room)
        var top = start
        var index = items.lowerBound
        while index < items.upperBound {
            let end = min(items.upperBound, index + columns)
            for item in index..<end {
                let column = Double(item - index)
                lefts[item] = (Self.paddingInline + column * pitch + (pitch - Self.gap - side) / 2).rounded()
                widths[item] = side
                rowOf[item] = Int32(rows.count)
            }
            rows.append(Row(top: top, pictureHeight: side, items: index..<end, group: group))
            top += extent(side) + Self.gap
            index = end
        }
        return top
    }

    // MARK: Rows

    /// An item's shape as Rows lays it out: a square where it isn't known.
    private func rowAspect(_ index: Int) -> Double {
        let aspect = aspects[index] ?? 1
        guard aspect.isFinite, aspect > 0 else { return 1 }
        return min(Self.aspectRange.upperBound, max(Self.aspectRange.lowerBound, aspect))
    }

    /// Lays out the rows of `items` from the first of them, at `start`. `meets`, asked of each row's first item past
    /// the first row, ends the laying out there (`reshape`): where the row it starts is one laid out before, all of it
    /// after is as it was. Gives where the next row goes, and the item it stopped at (the end of `items` unless `meets`
    /// stopped it).
    private mutating func placeRows(
        _ items: Range<Int>, group: Int, top start: Double, meets: ((Int) -> Bool)? = nil
    ) -> (top: Double, end: Int) {
        let target = metrics.size
        let room = self.room
        var top = start
        var rowStart = items.lowerBound
        var shapes = 0.0
        var index = items.lowerBound
        while index < items.upperBound {
            if index == rowStart, index > items.lowerBound, let meets, meets(index) { return (top, index) }
            let aspect = rowAspect(index)
            let count = index - rowStart + 1
            let natural = (shapes + aspect) * target + Self.gap * Double(count - 1)
            guard natural >= room else {
                shapes += aspect
                index += 1
                continue
            }
            // The row is full with this picture in it: it shrinks to take it, or grows to fill without it, whichever
            // is the nearer to the height chosen.
            let shrunk = (room - Self.gap * Double(count - 1)) / (shapes + aspect)
            let grown = count > 1 ? (room - Self.gap * Double(count - 2)) / shapes : .infinity
            if grown / target < target / shrunk {
                top = closeRow(rowStart..<index, height: grown, fills: true, group: group, top: top)
                rowStart = index
                shapes = 0
            } else {
                top = closeRow(rowStart..<(index + 1), height: shrunk, fills: true, group: group, top: top)
                rowStart = index + 1
                shapes = 0
                index += 1
            }
        }
        if rowStart < items.upperBound {
            top = closeRow(rowStart..<items.upperBound, height: target, fills: false, group: group, top: top)
        }
        return (top, items.upperBound)
    }

    /// Places a row's pictures at `height`, on whole points, each as wide as its shape says; a row that `fills` ends
    /// exactly at the pane's right padding, the points lost to rounding shared out along it.
    private mutating func closeRow(_ items: Range<Int>, height: Double, fills: Bool, group: Int, top: Double)
        -> Double
    {
        let pictureHeight = max(1, height.rounded(.down))
        let gaps = Self.gap * Double(items.count - 1)
        let natural = items.reduce(0.0) { $0 + rowAspect($1) * pictureHeight }
        // Rounding the height down left the row a little short of the pane's width: the widths make it up.
        let scale = fills && natural > 0 ? (room - gaps) / natural : 1
        var along = 0.0
        var left = Self.paddingInline
        for item in items {
            along += rowAspect(item) * pictureHeight * scale
            let right = (Self.paddingInline + along + Self.gap * Double(item - items.lowerBound)).rounded()
            lefts[item] = left
            widths[item] = max(1, right - left)
            rowOf[item] = Int32(rows.count)
            left = right + Self.gap
        }
        rows.append(Row(top: top, pictureHeight: pictureHeight, items: items, group: group))
        return top + extent(pictureHeight) + Self.gap
    }

    // MARK: New shapes

    /// Takes in the shapes of some items, `changes` giving each item's new shape (nil where it isn't known), and lays
    /// out again only what they move, as a new `PreviewPlaces` would lay it out. In Grid nothing moves: a picture
    /// sits whole in its square whatever its shape. In Rows each group with a change is laid out again from the row
    /// of its first change until a row starts at an item where one started before, past its last change: from there
    /// on its rows are as they were, and they and the groups after only move up or down. So shapes read a screen at a
    /// time cost what they move, not what the folder holds. Gives the items whose places or pictures may have
    /// changed besides moving: those to draw again.
    @discardableResult
    public mutating func reshape(_ changes: [(index: Int, aspect: Double?)]) -> Range<Int> {
        let count = aspects.count
        var changed: [Int] = []
        changed.reserveCapacity(changes.count)
        for (index, aspect) in changes where index >= 0 && index < count && aspects[index] != aspect {
            aspects[index] = aspect
            lateShapes[index] = nil
            changed.append(index)
        }
        guard let lowest = changed.min(), let highest = changed.max() else { return 0..<0 }
        guard metrics.layout == .rows, var firstRow = row(ofItem: lowest) else { return lowest..<(highest + 1) }
        changed.sort()
        var laidOut = lowest..<(highest + 1)
        let old = rows
        // A row looked at the picture after it, to choose between growing without it and shrinking to take it in:
        // the row before a change's own may change too.
        if firstRow > 0, old[firstRow - 1].group == old[firstRow].group { firstRow -= 1 }
        let oldGroups = groups
        rows.removeSubrange(firstRow...)
        groups.removeSubrange(old[firstRow].group...)
        var top = old[firstRow].top
        // The next change not yet laid out, and the next old row not yet placed again.
        var nextChange = changed.startIndex
        var nextOld = firstRow
        let firstGroup = old[firstRow].group
        for number in firstGroup..<oldGroups.count {
            let group = oldGroups[number]
            // The group where the changes begin keeps its header and its rows before them.
            let headerTop = number == firstGroup ? group.headerTop : top
            if number != firstGroup, isGrouped { top += metrics.headerExtent }
            let firstOfGroup = number == firstGroup ? group.rows.lowerBound : rows.count
            while nextOld < old.count, old[nextOld].group == number {
                let row = old[nextOld]
                // A change in the row, or in the picture after it in the group, which the row looked at.
                let hasChange =
                    nextChange < changed.endIndex
                    && (changed[nextChange] < row.items.upperBound
                        || changed[nextChange] == row.items.upperBound && row.items.upperBound < group.items.upperBound)
                guard hasChange else {
                    // As it was, moved.
                    let moved = Row(top: top, pictureHeight: row.pictureHeight, items: row.items, group: number)
                    if rows.count != nextOld { for item in row.items { rowOf[item] = Int32(rows.count) } }
                    rows.append(moved)
                    // Summed as a new layout sums it, so the two come out the same to the last bit.
                    top = top + extent(row.pictureHeight) + Self.gap
                    nextOld += 1
                    continue
                }
                // The group's last change: past it, a row that starts where an old one did is as it was.
                var last = nextChange
                while last + 1 < changed.endIndex, changed[last + 1] < group.items.upperBound { last += 1 }
                let lastChange = changed[last]
                nextChange = last + 1
                var pointer = nextOld + 1
                let start = row.items.lowerBound
                let placed = placeRows(start..<group.items.upperBound, group: number, top: top) { item in
                    guard item > lastChange else { return false }
                    while pointer < old.count, old[pointer].group == number, old[pointer].items.lowerBound < item {
                        pointer += 1
                    }
                    return pointer < old.count && old[pointer].group == number
                        && old[pointer].items.lowerBound == item
                }
                top = placed.top
                laidOut = min(laidOut.lowerBound, start)..<max(laidOut.upperBound, placed.end)
                // The old rows from where it stopped go on as they were.
                nextOld = pointer
                while nextOld < old.count, old[nextOld].group == number, old[nextOld].items.lowerBound < placed.end {
                    nextOld += 1
                }
            }
            groups.append(Group(headerTop: headerTop, rows: firstOfGroup..<rows.count, items: group.items))
        }
        contentHeight = top - (rows.isEmpty ? 0 : Self.gap) + Self.paddingBottom
        return laidOut
    }

    // MARK: Places

    public var itemCount: Int { lefts.count }

    /// The row an item is on.
    public func row(ofItem index: Int) -> Int? {
        guard lefts.indices.contains(index) else { return nil }
        return Int(rowOf[index])
    }

    /// The shape an item's picture is drawn by, width over height; nil where it isn't known.
    public func aspect(ofItem index: Int) -> Double? {
        if let late = lateShapes[index] { return late }
        return aspects.indices.contains(index) ? aspects[index] : nil
    }

    /// The whole of an item's place: its picture's room and the caption under it.
    public func place(ofItem index: Int) -> GridRect? {
        guard let number = row(ofItem: index) else { return nil }
        let row = rows[number]
        return GridRect(x: lefts[index], y: row.top, width: widths[index], height: extent(row.pictureHeight))
    }

    /// The room an item's picture is drawn in: the place but for the caption under it.
    public func pictureRoom(ofItem index: Int) -> GridRect? {
        guard let number = row(ofItem: index) else { return nil }
        let row = rows[number]
        return GridRect(x: lefts[index], y: row.top, width: widths[index], height: row.pictureHeight)
    }

    /// Where an item's picture is drawn: its place's picture room in Rows (the picture filling it, or whole inside it
    /// when its shape is beyond `aspectRange`); in Grid, the picture whole inside its square. Either way a picture
    /// that doesn't fill its room stands on the room's foot, in the middle across, as Finder sets icons on a line, so
    /// the captions of a row are on one line under them. A picture whose shape isn't known yet takes the whole room.
    public func picture(ofItem index: Int) -> GridRect? {
        guard let room = pictureRoom(ofItem: index) else { return nil }
        if let late = lateShapes[index] { return Self.fitted(aspect: late, in: room, onFoot: true) }
        guard let aspect = aspects[index], aspect.isFinite, aspect > 0 else { return room }
        if metrics.layout == .rows, Self.aspectRange.contains(aspect) { return room }
        return Self.fitted(aspect: aspect, in: room, onFoot: true)
    }

    /// Where an item's caption is: under its picture's room, on one line with the rest of its row, as wide as the
    /// place; or over the picture's foot, as wide as the picture. Nil with no captions.
    public func caption(ofItem index: Int) -> GridRect? {
        guard metrics.caption != .none, let place = place(ofItem: index), let picture = picture(ofItem: index),
            let room = pictureRoom(ofItem: index)
        else {
            return nil
        }
        let height = Self.captionHeight(metrics.caption)
        switch metrics.captionPlace {
        case .under:
            return GridRect(x: place.x, y: room.maxY + Self.captionGap, width: place.width, height: height)
        case .over:
            let inset = Self.overInset
            return GridRect(
                x: picture.x + inset, y: picture.maxY - inset - height, width: max(0, picture.width - inset * 2),
                height: height)
        }
    }

    /// `room` with a picture of `aspect` whole inside it, in its middle, or standing on its foot (`onFoot`). A picture
    /// thinner than the room can show (a strip 1 by 500) is still `thinnest` points across, where the room has them,
    /// rather than none.
    public static func fitted(aspect: Double, in room: GridRect, onFoot: Bool = false) -> GridRect {
        let width = max(min(thinnest, room.width), min(room.width, room.height * aspect).rounded())
        let height = max(min(thinnest, room.height), min(room.height, room.width / aspect).rounded())
        let y = onFoot ? room.y + room.height - height : (room.y + (room.height - height) / 2).rounded()
        return GridRect(x: (room.x + (room.width - width) / 2).rounded(), y: y, width: width, height: height)
    }

    /// The fewest points across a picture is drawn.
    public static let thinnest = 2.0

    // MARK: Rows settled

    /// Where the rows shown end while the shapes of some pictures are still to come, the first of them `waiting`: the
    /// first item of the first row not settled. A row in Rows is settled once the shapes of its pictures are known,
    /// and that of the picture after it in its group, which it looked at to choose between growing without it and
    /// shrinking to take it in; every row after one that isn't may move with it, so none is. `itemCount` where nothing
    /// waits, and in Grid, where no shape moves a place.
    public func settledEnd(firstWaiting waiting: Int?) -> Int {
        guard metrics.layout == .rows, let waiting, let number = row(ofItem: waiting) else { return itemCount }
        let row = rows[number]
        // The row before looked at this picture, the first of its row.
        if waiting == row.items.lowerBound, number > 0, rows[number - 1].group == row.group {
            return rows[number - 1].items.lowerBound
        }
        return row.items.lowerBound
    }

    /// The shape of a picture that came after its row was shown, `aspect`: its row stays as it is but for it, so
    /// nothing shown moves but in its own row. Narrower than its place in Rows, it takes its own width, and the
    /// pictures after it in the row move left by what it gave up, the row ending short of the pane's edge; as wide or
    /// wider, it keeps its place and is drawn whole inside it, standing on its foot. The rows and groups after it
    /// don't move. Gives the items whose places or pictures changed.
    @discardableResult
    public mutating func settleLate(_ index: Int, aspect: Double) -> Range<Int> {
        guard aspect.isFinite, aspect > 0, let number = row(ofItem: index) else { return 0..<0 }
        guard metrics.layout == .rows else {
            aspects[index] = aspect
            return index..<(index + 1)
        }
        let row = rows[number]
        let shape = min(Self.aspectRange.upperBound, max(Self.aspectRange.lowerBound, aspect))
        // Against the shape its place was laid out by, its row's widths scaled to fill the pane as they are.
        let laid = rowAspect(index)
        let width = max(1, (widths[index] * shape / laid).rounded())
        let given = widths[index] - width
        guard given >= 1 else {
            lateShapes[index] = abs(shape - laid) < 0.01 ? nil : aspect
            return index..<(index + 1)
        }
        widths[index] = width
        for item in (index + 1)..<row.items.upperBound { lefts[item] -= given }
        aspects[index] = aspect
        lateShapes[index] = nil
        return index..<row.items.upperBound
    }

    // MARK: Finding

    /// The rows that meet the stretch from `top` to `bottom`.
    public func rows(from top: Double, to bottom: Double) -> Range<Int> {
        guard !rows.isEmpty, bottom > top else { return 0..<0 }
        var low = 0
        var high = rows.count
        // The first row that ends below `top`.
        while low < high {
            let middle = (low + high) / 2
            if rows[middle].top + extent(rows[middle].pictureHeight) <= top { low = middle + 1 } else { high = middle }
        }
        var end = low
        while end < rows.count, rows[end].top < bottom { end += 1 }
        return low..<end
    }

    /// The items whose places may meet the stretch from `top` to `bottom`.
    public func items(from top: Double, to bottom: Double) -> Range<Int> {
        let found = rows(from: top, to: bottom)
        guard let first = found.first, let last = found.last else { return 0..<0 }
        return rows[first].items.lowerBound..<rows[last].items.upperBound
    }

    /// The group whose header or rows meet `top` first: the one whose title is held at the top of the pane.
    public func group(at top: Double) -> Int? {
        guard !groups.isEmpty else { return nil }
        return groups.lastIndex { $0.headerTop <= top } ?? 0
    }

    /// Where a group's rows end, its last caption included.
    public func groupEnd(_ number: Int) -> Double {
        guard groups.indices.contains(number) else { return contentHeight }
        let group = groups[number]
        guard let last = group.rows.last else { return group.headerTop + metrics.headerExtent }
        return rows[last].top + extent(rows[last].pictureHeight)
    }

    /// What a drag-to-select's box touches: an item is touched on its picture or on its caption under it. `box` is in
    /// the scrolling content.
    public func hits(box: DragSelectionBox, entryPaths: [String]) -> [DragSelectionHit] {
        var hits: [DragSelectionHit] = []
        for index in items(from: box.top, to: box.bottom) where entryPaths.indices.contains(index) {
            guard let picture = picture(ofItem: index) else { continue }
            var touched = picture
            if metrics.captionPlace == .under, let caption = caption(ofItem: index) {
                touched = GridRect(
                    x: min(picture.x, caption.x), y: picture.y,
                    width: max(picture.maxX, caption.maxX) - min(picture.x, caption.x), height: caption.maxY - picture.y
                )
            }
            let rect = DragSelectionBox(left: touched.x, top: touched.y, right: touched.maxX, bottom: touched.maxY)
            if box.intersects(rect) { hits.append(DragSelectionHit(path: entryPaths[index], rect: rect)) }
        }
        return hits
    }
}

extension PreviewPlaces: GroupNavigation {
    /// The item an arrow key moves to: across, the next or the previous item; by a row (↑ ↓), the item of the next or
    /// the previous row, which may be another group's, whose middle is nearest across to this one's. Nil where there
    /// is none, so the key does nothing.
    public func neighbor(of index: Int, byLine: Bool, forward: Bool) -> Int? {
        guard let number = row(ofItem: index) else { return nil }
        if !byLine {
            let next = index + (forward ? 1 : -1)
            return next >= 0 && next < itemCount ? next : nil
        }
        return item(rows: 1, from: index, forward: forward, row: number)
    }

    /// The item `count` rows on from `index`, the way `forward` says, nearest across to it: where a page key goes.
    /// The first or the last row when there are fewer rows that way; nil from the first row up or the last down.
    public func item(rows count: Int, from index: Int, forward: Bool) -> Int? {
        guard let number = row(ofItem: index) else { return nil }
        return item(rows: count, from: index, forward: forward, row: number)
    }

    private func item(rows count: Int, from index: Int, forward: Bool, row number: Int) -> Int? {
        let target = forward ? min(rows.count - 1, number + count) : max(0, number - count)
        guard target != number else { return nil }
        let middle = lefts[index] + widths[index] / 2
        let candidates = rows[target].items
        return candidates.min { abs(lefts[$0] + widths[$0] / 2 - middle) < abs(lefts[$1] + widths[$1] / 2 - middle) }
    }
}

// MARK: Rows' steps

extension PreviewPlaces {
    /// The shape of the pictures `aspects` on average, width over height, as Rows lays them out: each held to
    /// `aspectRange`, a square where it isn't known yet.
    public static func meanRowsAspect(_ aspects: [Double?]) -> Double {
        guard !aspects.isEmpty else { return 1 }
        let sum = aspects.reduce(0.0) { sum, aspect in
            sum + min(max(aspect ?? 1, aspectRange.lowerBound), aspectRange.upperBound)
        }
        return sum / Double(aspects.count)
    }

    /// How many pictures of the shape `aspect` a full row holds at a row height of `size` in a pane `width` wide.
    static func picturesPerRow(size: Double, aspect: Double, width: Double) -> Double {
        let room = max(0, width - 2 * paddingInline)
        return (room + gap) / (size * aspect + gap)
    }

    /// Rows' sizes, from the smallest up, as Photos steps its grid: for each number of pictures a full row holds, from
    /// the most at the smallest size down to one, the row height at which pictures of the folder's shape on average
    /// (`aspect`) fill the pane's width, on whole steps of `step`, from the smallest size. A count that would need more
    /// than the largest size isn't a step: a row at the largest would still hold one picture more, filled to the width
    /// at the height of the step before, so the steps end where the pictures a row holds stop changing.
    /// Worked out from the whole folder's shapes and the pane's width, so the steps don't change as the pane scrolls,
    /// and every step takes about one picture out of each full row, or puts one back.
    public static func rowsSizes(aspect: Double, width: Double, sizes: ClosedRange<Int>, step: Int) -> [Int] {
        let room = max(0, width - 2 * paddingInline)
        let smallest = Double(sizes.lowerBound)
        let most = max(1, Int(picturesPerRow(size: smallest, aspect: aspect, width: width)))
        var found: Set<Int> = [sizes.lowerBound]
        for count in 1...most {
            let height = (room - Double(count - 1) * gap) / (Double(count) * aspect)
            let stepped = Int((height / Double(step)).rounded()) * step
            if sizes.contains(stepped) { found.insert(stepped) }
        }
        return found.sorted()
    }

    /// The size Make Bigger or Make Smaller goes to in Rows from `size`: the next of `rowsSizes` either way, for the
    /// folder's pictures `aspects`; `size` itself when there is none. Pictures that all fit in one row, which keeps the
    /// size chosen, go a step of points at a time.
    public static func rowsSize(
        after size: Int, bigger: Bool, aspects: [Double?], width: Double, sizes: ClosedRange<Int>, step: Int
    ) -> Int {
        let aspect = meanRowsAspect(aspects)
        if Double(aspects.count) <= picturesPerRow(size: Double(size), aspect: aspect, width: width) {
            return min(max(size + (bigger ? step : -step), sizes.lowerBound), sizes.upperBound)
        }
        var ladder = rowsSizes(aspect: aspect, width: width, sizes: sizes, step: step)
        // Mixed shapes may still hold fewer a row at the largest size than at the last step: then it is one too.
        if let last = ladder.last, last < sizes.upperBound,
            laidOutPerRow(aspects, size: sizes.upperBound, width: width)
                < laidOutPerRow(aspects, size: last, width: width) - 0.25
        {
            ladder.append(sizes.upperBound)
        }
        let next = bigger ? ladder.first { $0 > size } : ladder.last { $0 < size }
        return next ?? size
    }

    /// How many pictures a full row holds on average at `size`, laid out, for a few hundred of `aspects` taken evenly
    /// across the folder, so the answer doesn't change as the pane scrolls.
    static func laidOutPerRow(_ aspects: [Double?], size: Int, width: Double) -> Double {
        let stride = max(1, aspects.count / 300)
        let sample = Swift.stride(from: 0, to: aspects.count, by: stride).map { aspects[$0] }
        let metrics = Metrics(size: Double(size), layout: .rows, caption: .none, captionPlace: .under)
        let full = PreviewPlaces(metrics: metrics, width: width, aspects: sample).rows.dropLast()
        guard !full.isEmpty else { return Double(sample.count) }
        return Double(full.reduce(0) { $0 + $1.items.count }) / Double(full.count)
    }
}
