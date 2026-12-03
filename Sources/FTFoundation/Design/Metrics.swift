import Foundation

/// Every metric and font size the UI uses, in points.
public struct Metrics: Equatable, Sendable {
    public let typeScale: TypeScale
    public let radii: Radii
    public let controlHeights: ControlHeights
    public let explorer: ExplorerLayout
    public let iconGrid: IconGridLayout
    public let details: DetailsLayout
    public let flowList: FlowListLayout
    public let sidebar: SidebarLayout
    public let toolbar: ToolbarLayout
    public let scrollbarWidth: Double
    public let paneHeaderHeight: Double
    public let breadcrumbRowHeight: Double
    public let focusRingWidth: Double

    public init() {
        typeScale = .make()
        radii = .make()
        controlHeights = .make()
        explorer = .make()
        iconGrid = .make()
        details = .make()
        flowList = .make()
        sidebar = SidebarLayout()
        toolbar = .make()
        scrollbarWidth = DesignTokens.scrollbarWidth
        paneHeaderHeight = DesignTokens.paneHeaderHeight
        breadcrumbRowHeight = DesignTokens.breadcrumbRowHeight
        focusRingWidth = DesignTokens.focusRingWidth
    }

    /// Width of a List column.
    public func columnWidths(_ column: DetailColumn, search: Bool = false) -> ColumnWidths {
        .make(column, search: search)
    }
}
