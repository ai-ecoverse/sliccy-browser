import Foundation

extension LayoutEditFacts {
    // MARK: - Actions - Reading

    /// What the core's layout edits need of this Mac: the gap the person's
    /// columns stand apart, their pinned tiles' rows, and how wide the window
    /// keeps its sidebar, `sidebarWidth`.
    @MainActor static func current(sidebarWidth: CGFloat) -> LayoutEditFacts {
        LayoutEditFacts(
            columnGap: Double(BrowserLayoutGrid.spacedGap), pinRows: .current, sidebarWidth: Double(sidebarWidth))
    }
}

extension LayoutPinRows {
    // MARK: - Static Variables

    /// How the person's pinned tiles fill their rows at their sizes.
    @MainActor static var current: LayoutPinRows {
        let pins = BrowserPinnedTabReorderLayout(ids: []).applyingPreferences(width: .infinity, touch: false)
        return LayoutPinRows(
            requested: pins.requestedColumns, minimumTileWidth: Double(pins.minimumTileWidth),
            tileSpacing: Double(pins.tileSpacing), tileInset: Double(BrowserLayoutPlan.tileInset))
    }
}
