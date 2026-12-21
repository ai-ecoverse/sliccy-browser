import SwiftUI

/// One row of the native sidebar list, in the environment SwiftUI gave the
/// list, with what the list adds for its rows: where the row lies in the
/// list's content, what it draws of the selection, and the height it reports
/// as it opens or closes.
struct SidebarListRow: View {
    // MARK: - Variables

    let entry: SidebarListEntry
    /// Where the row's top lies in the list's content.
    let y: CGFloat
    let configuration: SidebarListView.Configuration
    let regionID: UUID
    /// What says how much of the selection each tab's row draws, or nil where
    /// each draws its own, as several selected do.
    let selectionStage: BrowserSidebarSelectionStage?
    /// Whether the list measures the row at the height it takes alone,
    /// rather than hosting it.
    let isMeasuring: Bool
    /// Told the height a folder, a split or the seam draws itself at, as it
    /// changes.
    let didResize: ((CGFloat) -> Void)?

    var body: some View {
        content
            // At the height it would take; a folder, a split or the seam
            // says when that changes.
            .fixedSize(horizontal: false, vertical: true)
            .modifier(SidebarListRowHeight(didResize: didResize))
            // At the top of its hosting view, which stands taller than the
            // row, or shorter for a row taller than any before it.
            .frame(minHeight: isMeasuring ? nil : 0, maxHeight: isMeasuring ? nil : .infinity, alignment: .top)
            .inListContent(at: y, regionID: regionID)
            .environment(\.browserSidebarSelectionStage, selectionStage)
            .environment(\.self, configuration.environment)
    }

    @ViewBuilder private var content: some View {
        let context = configuration.context
        switch entry.content {
        case .item(let item):
            if case .tab(let tab) = item.content {
                // Without an identity of the tab's own, so a cell handed to
                // the next tab updates the row rather than building it
                // again. The list registers where these rows lie.
                BrowserSidebarTabRow(tab: tab, context: context)
                    .equatable()
                    .environment(\.sidebarRecycledRowOffset, y)
                    .environment(\.sidebarLayerDepth, item.depth)
                    .environment(\.browserSidebarUsesVirtualRowGeometry, true)
            } else {
                // The cell shows a folder down to the rows below as it opens
                // and closes.
                BrowserSidebarListRow(item: item, context: context)
                    .equatable()
                    .environment(\.sidebarListClipsFolders, true)
            }
        case .seam(let isSavedTabsExpanded):
            BrowserCurrentTabsSeam(
                context: context, isSavedTabsExpanded: isSavedTabsExpanded, showsClearAction: false
            )
            .environment(\.browserSidebarTabListHover, configuration.tabListHover)
        case .newTab:
            BrowserNewTabRow(capabilities: context.capabilities, action: configuration.openNewTab)
        case .band(let height):
            Color.clear
                .frame(height: height)
                .contentShape(.rect)
                .accessibilityHidden(true)
                .browserSidebarReorderSectionIndicator(
                    entry.section ?? .tabs(placement: .current, folderID: nil),
                    state: configuration.interaction.sidebarReorderState)
        }
    }
}

/// Reports the height a row draws itself at, for a row that changes it.
private struct SidebarListRowHeight: ViewModifier {
    let didResize: ((CGFloat) -> Void)?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let didResize {
            content.onGeometryChange(for: CGFloat.self) {
                $0.size.height
            } action: { height in
                didResize(height)
            }
        } else {
            content
        }
    }
}

extension View {
    /// Lays the list's content space `y` above the row and draws the row
    /// back in place, so rows and zones measure themselves in the list's
    /// content, which runs from the top of the document.
    fileprivate func inListContent(at y: CGFloat, regionID: UUID) -> some View {
        offset(y: y)
            .coordinateSpace(BrowserSidebarReorderSpace.scrollContent)
            .offset(y: -y)
            .environment(\.browserSidebarScrollContentSpace, BrowserSidebarReorderSpace.scrollContent)
            .environment(\.browserSidebarScrollRegionID, regionID)
    }
}
