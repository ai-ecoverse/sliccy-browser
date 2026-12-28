import CoreGraphics

/// The temporary pinned slots, shared by rendering and drop hit testing.
/// A lifted tile stays alive in the view tree but occupies no slot of its own.
struct BrowserPinnedTabReorderLayout: Equatable {
    // MARK: - Static Variables

    static let cellHeight: CGFloat = 47
    static let spacing = CrestSpacing.small

    // MARK: - Types

    enum Slot: Equatable {
        case tab(BrowserSidebarReorderItemID)
        case gap
    }

    // MARK: - Variables

    let ids: [BrowserSidebarReorderItemID]
    var liftedID: BrowserSidebarReorderItemID?
    var liftedIDs: Set<BrowserSidebarReorderItemID> = []
    var insertionIndex: Int?
    var availableWidth: CGFloat = BrowserChromeLayout.sidebarIdealWidth
    var preferredColumns = 0
    var fillsLastRow = false
    var tabScale = 1.0
    var tileHeight: CGFloat = Self.cellHeight
    var tileSpacing: CGFloat = Self.spacing
    var minimumTileWidth: CGFloat = BrowserSidebarDensity(1).pinMinimumWidth(touch: false)
    /// The line the tiles stand in, a cell each, or nil for rows.
    var run: BrowserPinnedTabArrangement.Run?
    /// How much the piece holds: rows of the grid, or cells of a line; nil
    /// where it holds any number.
    var holds: Int?
    /// Whether the piece stands at its whole size, a place showing for each
    /// pin it has room for that no tile fills.
    var showsPlaces = false
    /// Whether a place stands after the tiles for a tab carried from
    /// elsewhere, which a gap for it takes.
    var opensPlace = false

    var slots: [Slot] {
        var result = ids.filter { $0 != liftedID && !liftedIDs.contains($0) }.map(Slot.tab)
        if let insertionIndex {
            result.insert(.gap, at: min(max(0, insertionIndex), result.count))
        }
        return result
    }

    /// The most tiles a row of the grid holds: as many as the person
    /// chose, or as the automatic layout allows, as far as they fit.
    var rowCapacity: Int {
        let width =
            availableWidth.isFinite ? min(max(0, availableWidth), 10_000) : BrowserChromeLayout.sidebarIdealWidth
        let fitting = max(1, Int((width + tileSpacing) / (minimumTileWidth + tileSpacing)))
        return min(requestedColumns, fitting)
    }

    /// The most tiles a row asks for, however wide: as many as the person
    /// chose, or as the automatic layout allows.
    var requestedColumns: Int {
        let automaticCapacity = Int(
            (Double(PinnedTabGridLayout.maximumColumns) / BrowserSidebarDensity(tabScale).scale).rounded())
        return preferredColumns == 0 ? min(max(automaticCapacity, 1), 6) : min(max(preferredColumns, 1), 6)
    }

    /// The most pins the piece holds, no more than a Space may pin, or nil
    /// where it holds any number.
    var capacity: Int? {
        guard let holds, holds > 0 else { return nil }
        return min(run == nil ? holds * rowCapacity : holds, TabPlacement.pinnedCapacity)
    }

    /// How many places the tiles stand in: one for each, and while the piece
    /// shows its places, one for each pin it has room for besides.
    var spots: Int {
        if showsPlaces { return max(slots.count, capacity ?? 0) }
        return opensPlace ? max(slots.count, ids.count + 1) : slots.count
    }

    var columns: Int {
        // A line across holds every place in its one row; one down, one a row.
        if let run { return run.columns(for: spots, holds: holds) }
        let capacity = rowCapacity
        // A piece at its whole size stands every row full.
        if showsPlaces, holds != nil { return capacity }
        // A chosen count is what the person asked for, so rows fill to it.
        // Only the automatic layout balances rows, which can land below it.
        guard preferredColumns == 0 else { return min(max(slots.count, 1), capacity) }
        return PinnedTabGridLayout.columnCount(for: slots.count, maximumColumns: capacity)
    }

    /// How wide a line across stands, a cell for each place, or nil where
    /// the tiles take the width they are given.
    var width: CGFloat? {
        guard let run, run.isAcross else { return nil }
        return run.length(of: min(spots, columns))
    }

    /// A line across both rows of a bar stands both rows tall while it has
    /// any place, its first row on the bar's first.
    var height: CGFloat {
        let spots = spots
        guard spots > 0 else { return 0 }
        let rows = run.flatMap { $0.isAcross && $0.lines > 1 ? $0.lines : nil } ?? (spots + columns - 1) / columns
        return CGFloat(rows) * tileHeight + CGFloat(rows - 1) * rowSpacing
    }

    /// The room between two rows of tiles: a line's across a bar's rows,
    /// or the tiles' own.
    private var rowSpacing: CGFloat {
        run.map { $0.lines > 1 ? $0.lineSpacing : tileSpacing } ?? tileSpacing
    }

    // MARK: - Actions - Layout

    func frame(for slot: Slot, in bounds: CGRect) -> CGRect? {
        guard let index = slots.firstIndex(of: slot) else { return nil }
        return frame(at: index, in: bounds)
    }

    /// Where the places stand that no tile fills, in order.
    func placeFrames(in bounds: CGRect) -> [CGRect] {
        // The place opened for a carried tab keeps the line's last cell,
        // which a gap opened for it gives to the tile it moves along.
        if opensPlace { return [frame(at: ids.count, in: bounds)] }
        return (slots.count..<max(slots.count, spots)).map { frame(at: $0, in: bounds) }
    }

    private func frame(at index: Int, in bounds: CGRect) -> CGRect {
        let count = slots.count
        let columns = columns
        let lastRowFirstIndex = max(0, count - 1) / columns * columns
        // A short last row can share the full width instead of leaving empty cells.
        let tilesInRow = fillsLastRow && index >= lastRowFirstIndex ? count - lastRowFirstIndex : columns
        // A line's tiles each take a cell; a grid's share its rows' width.
        let width =
            run.map { $0.isAcross ? $0.tile.width : bounds.width }
            ?? max(0, (bounds.width - CGFloat(tilesInRow - 1) * tileSpacing) / CGFloat(tilesInRow))
        return CGRect(
            x: bounds.minX + CGFloat(index % columns) * (width + tileSpacing),
            y: bounds.minY + CGFloat(index / columns) * (tileHeight + rowSpacing),
            width: width, height: tileHeight)
    }

    // MARK: - Actions - Preferences

    @MainActor
    func applyingPreferences(width: CGFloat, touch: Bool) -> Self {
        var value = self
        value.availableWidth = width.isFinite ? max(0, width) : BrowserChromeLayout.sidebarIdealWidth
        let appearance = BrowserDeviceAppearanceStore.shared
        value.preferredColumns = appearance.pinLayout.preferredColumns
        value.fillsLastRow = appearance.pinsFillRow
        let scale = appearance.tabSize
        value.tabScale = scale
        value.tileHeight = BrowserSidebarDensity(scale).pinHeight(touch: touch)
        value.tileSpacing = BrowserSidebarDensity(scale, spacing: appearance.sidebarSpacing).pinSpacing
        value.minimumTileWidth = BrowserSidebarDensity(scale).pinMinimumWidth(touch: touch)
        return value
    }
}
