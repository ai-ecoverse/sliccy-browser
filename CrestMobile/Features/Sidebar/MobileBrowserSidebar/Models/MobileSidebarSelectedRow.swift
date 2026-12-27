import SwiftUI

/// How the list draws a tab's row, for the selection that leaves the row to
/// carry a picture of it that looks the same.
struct MobileSidebarSelectedRow: Equatable {
    // MARK: - Variables

    let tabID: UUID
    let isSplitMember: Bool
    /// The part of a split's one row the tab takes, or nil for a row of its
    /// own.
    let splitShare: BrowserSidebarSplitShare?
    /// How wide the row's surface is.
    let surfaceWidth: CGFloat
    /// How many layers hold the row, and how far they move its content in.
    let layerDepth: Int
    let contentIndent: CGFloat
    /// How far into the surface the favicon begins.
    let iconLead: CGFloat

    // MARK: - Initializers

    /// The row of `tab` in `space`, laid out `width` wide.
    @MainActor
    init(
        of tab: TabStateModel, in space: SpaceModel, width: CGFloat, sharesOneRow: Bool, iconSize: CGFloat,
        capabilities: BrowserInteractionCapabilities
    ) {
        let folderDepth = space.folderChain(from: tab.folderID).count
        tabID = tab.id
        isSplitMember = tab.splitGroupID != nil
        let controlPartWidth = capabilities.splitGroupRowMetrics.controlPartWidth
        splitShare =
            sharesOneRow
            ? BrowserSidebarSplitShare(fitsControl: controlPartWidth.map { width >= $0 } ?? false) : nil
        surfaceWidth = width - (isSplitMember ? 0 : BrowserSidebarMetrics.layerInset * 2)
        layerDepth = folderDepth + (isSplitMember ? 1 : 0)
        // A split's one row keeps the indent in the lane of its arrow, before
        // its first tab.
        contentIndent =
            sharesOneRow
            ? 0
            : BrowserFolderLayout.rowContentIndent(depth: folderDepth)
                + (isSplitMember ? BrowserFolderLayout.contentIndent : 0)
        let metrics = sharesOneRow ? BrowserSidebarTabRowMetrics.touchShare : capabilities.tabRowMetrics
        let slotWidth = metrics.faviconSlot?.width ?? iconSize
        iconLead = metrics.contentLeadingInset + contentIndent + (slotWidth - iconSize) / 2
    }

    // MARK: - Actions - Drawing

    /// The selection as it lies on the row, whose frame is `row`.
    @MainActor
    func restingPose(over row: CGRect) -> SidebarListSelectorPose {
        let hasBorders = BrowserDeviceAppearanceStore.shared.tabs.borders.bordersEveryTab
        let separation = CGFloat(BrowserSidebarDensity.current.rowSeparation(hasBorders: hasBorders))
        return SidebarListSelectorPose(
            frame: row.insetBy(dx: isSplitMember ? 0 : BrowserSidebarMetrics.layerInset, dy: separation / 2),
            cornerRadius: BrowserSidebarMetrics.layerCornerRadius(depth: layerDepth), lead: iconLead)
    }
}
