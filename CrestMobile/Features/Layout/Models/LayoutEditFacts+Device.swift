import Foundation

extension LayoutEditFacts {
    // MARK: - Actions - Reading

    /// What the core's layout edits need of this device: how its pinned tiles
    /// fill their rows, and the gap between a side's columns, which touch
    /// leaves as designed. Each window keeps its sidebar's width to itself, so
    /// none is named.
    @MainActor static var current: LayoutEditFacts {
        let pins = BrowserPinnedTabReorderLayout(ids: []).applyingPreferences(width: .infinity, touch: true)
        return LayoutEditFacts(
            columnGap: LayoutGrid.designedGap,
            pinRows: LayoutPinRows(
                requested: pins.requestedColumns, minimumTileWidth: Double(pins.minimumTileWidth),
                tileSpacing: Double(pins.tileSpacing), tileInset: 0))
    }
}
