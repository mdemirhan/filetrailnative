import Foundation
import Testing

@testable import FTFoundation

/// Every metric is typed out here apart from the code under test.
@Suite struct MetricsTests {
    typealias Table = [String: Double]

    // MARK: Base values, in points

    static let typeScale: Table = [
        "mini": 10, "small": 11, "callout": 12, "body": 13, "name": 14, "title3": 15, "title2": 17, "title1": 20,
        "mono": 12,
    ]
    static let radii: Table = ["xs": 4, "control": 6, "menu": 10, "dialog": 14, "capsule": 999]
    static let controlHeights: Table = ["small": 22, "regular": 24, "large": 28, "toolbar": 32]

    static let explorer: Table = [
        "treeMinWidth": 220, "treeMaxWidth": 520, "inspectorMinWidth": 260, "inspectorMaxWidth": 480,
        "resizerWidth": 8, "paneResizeStep": 12, "paneResizeStepLarge": 24, "minContentWidth": 420,
        "defaultTreeWidth": 280, "defaultInspectorWidth": 320,
    ]

    static let iconGrid: Table = [
        "iconSize": 64, "iconBoxSize": 72, "cellMinWidth": 104, "rowHeight": 116, "itemPaddingTop": 5,
        "labelGap": 4, "labelWidth": 102, "paddingTop": 10, "paddingBottom": 10, "paddingInline": 16,
        "labelFontSize": 13, "labelLineHeight": 16,
        "labelPaddingVertical": 1, "labelPaddingHorizontal": 4, "labelRadius": 4, "clipboardBadgeSize": 18,
        "clipboardBadgeOffset": -4,
    ]

    static let details: Table = [
        "rowHeight": 28, "columnGap": 12, "rowPadding": 24, "rowInset": 10,
        "rowRadius": 6, "cellFontSize": 14,
        "headerHeight": 28, "headerFontSize": 11, "sortChevronWidth": 9, "sortChevronHeight": 6,
        "separatorWidth": 1, "separatorHeight": 14, "separatorHitWidth": 12, "columnKeyboardStep": 12,
        "iconSize": 18, "nameIconGap": 8, "rowPaddingInline": 12, "headerButtonGap": 6,
        "sortChevronTrailingMargin": 6,
        "headerBorderWidth": 1, "separatorHitOverhang": 6, "sizeBarInsetVertical": 3,
        "sizeBarOverhang": 4, "sizeBarMinWidth": 2, "sizeBarAlpha": 0.2, "sizeBarSelectedAlpha": 0.28,
        "fitSlack": 2,
    ]

    static let flowList: Table = [
        "rowHeight": 28, "rowGap": 0, "itemWidth": 292,
        "columnGap": 18, "paddingTop": 10, "paddingBottom": 4, "paddingInline": 10,
        "fontSize": 14, "iconSize": 18, "iconGap": 8,
    ]

    static let toolbar: Table = [
        "titleMinWidth": 96, "searchWidth": 200, "searchFocusedWidth": 380, "searchMinWidth": 110, "minHeight": 52,
        "titlePaddingLeading": 8,
        "titlePaddingTrailing": 4, "titleFontSize": 15,
    ]

    /// default, min, max
    static let columns: [DetailColumn: [Double]] = [
        .name: [320, 140, 1000], .modified: [152, 80, 280], .size: [108, 60, 240], .kind: [148, 60, 320],
        .category: [120, 60, 240], .created: [152, 80, 280], .added: [152, 80, 280], .lastOpened: [152, 80, 280],
        .dateTaken: [152, 80, 280],
        .permissions: [108, 36, 260], .tags: [190, 60, 600], .folder: [240, 80, 1000],
    ]

    // MARK: Checking

    /// Every stored Double of `value` must be in `base`, and every `base` entry must exist.
    static func mismatches(_ value: Any, base: Table, label: String) -> [String] {
        var seen = Set<String>()
        var problems: [String] = []
        for child in Mirror(reflecting: value).children {
            guard let name = child.label, let actual = child.value as? Double else { continue }
            seen.insert(name)
            guard let expected = base[name] else {
                problems.append("\(label).\(name) has no base value")
                continue
            }
            if abs(actual - expected) > 1e-9 {
                problems.append("\(label).\(name): expected \(expected), got \(actual)")
            }
        }
        for name in base.keys where !seen.contains(name) { problems.append("\(label).\(name) missing in Swift") }
        return problems
    }

    @Test func everyMetricHasItsSetValue() {
        let metrics = Metrics()
        var problems: [String] = []
        problems += Self.mismatches(metrics.typeScale, base: Self.typeScale, label: "typeScale")
        problems += Self.mismatches(metrics.radii, base: Self.radii, label: "radii")
        problems += Self.mismatches(metrics.controlHeights, base: Self.controlHeights, label: "heights")
        problems += Self.mismatches(metrics.explorer, base: Self.explorer, label: "explorer")
        problems += Self.mismatches(metrics.iconGrid, base: Self.iconGrid, label: "iconGrid")
        problems += Self.mismatches(metrics.details, base: Self.details, label: "details")
        problems += Self.mismatches(metrics.flowList, base: Self.flowList, label: "flowList")
        problems += Self.mismatches(metrics.toolbar, base: Self.toolbar, label: "toolbar")
        #expect(problems.isEmpty, "\(problems.count) problems: \(problems.prefix(8))")

        #expect(metrics.scrollbarWidth == 8)
        #expect(metrics.paneHeaderHeight == 30)
        #expect(metrics.breadcrumbRowHeight == 33)
        #expect(metrics.focusRingWidth == 3)
        #expect(metrics.details.rowHeight == Self.details["rowHeight"])
        #expect(metrics.flowList.columnStep == (Self.flowList["itemWidth"] ?? 0) + 18)
    }

    @Test func columnWidthsHaveTheirSetValues() {
        let metrics = Metrics()
        for column in DetailColumn.allCases {
            let widths = metrics.columnWidths(column)
            let base = Self.columns[column] ?? []
            #expect(widths.defaultWidth == base[0])
            #expect(widths.min == base[1])
            #expect(widths.max == base[2])
        }
        // Search results start Name at 300.
        #expect(metrics.columnWidths(.name, search: true).defaultWidth == 300)
    }

    // The sidebar's lengths are tokens too: its rows, indents, icons and labels.
    @Test func sidebarMetricsAreTokens() {
        let sidebar = DesignTokens.sidebar
        #expect(
            [
                sidebar.rowHeight, sidebar.indent, sidebar.chevronBox, sidebar.iconSize, sidebar.symbolPointSize,
                sidebar.labelGap, sidebar.labelFontSize, sidebar.treeListPaddingTop, sidebar.treeListPaddingBottom,
            ] == [26, 14, 14, 16, 16, 6, 14, 6, 16])
        #expect(sidebar.titlebarHeight == DesignTokens.toolbar.minHeight)
        #expect(sidebar.rowRadius == DesignTokens.radii.control)
        #expect(sidebar.foldersTitlePadding == SidebarInsets(top: 14, right: 12, bottom: 0, left: 20))
        #expect(Metrics().sidebar == sidebar)
    }
}
