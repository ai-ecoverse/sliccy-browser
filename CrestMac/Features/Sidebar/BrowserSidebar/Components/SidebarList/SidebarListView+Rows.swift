import SwiftUI

/// What the native sidebar list hosts: each row's SwiftUI view, and the
/// views between and over the rows, each in the environment SwiftUI gave the
/// list.
extension SidebarListView {
    // MARK: - Actions - Rows

    /// What `entry` draws, its top at `y` in the list's content.
    func row(
        for entry: SidebarListEntry, at y: CGFloat, _ configuration: Configuration, isMeasuring: Bool = false
    ) -> SidebarListRow {
        let id = entry.id
        return SidebarListRow(
            entry: entry, y: y, configuration: configuration, regionID: regionID,
            selectionStage: showsSeveralSelected || isMeasuring ? nil : selection.stage, isMeasuring: isMeasuring,
            didResize: !isMeasuring && entry.tracksSize
                ? { [weak self] height in self?.rowDidResize(id, to: height) } : nil)
    }

    /// The drop slot's fill, `height` tall, in a gap at the list's top level.
    func gapView(height: CGFloat, _ configuration: Configuration) -> SidebarListHostedView<BrowserSidebarReorderGap> {
        var environment = configuration.environment
        environment.sidebarLayerDepth = 0
        return SidebarListHostedView(content: BrowserSidebarReorderGap(height: height), environment: environment)
    }
}
