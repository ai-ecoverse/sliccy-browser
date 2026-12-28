import SwiftUI

/// How a piece of the layout stands the pinned tabs: in the sidebar's grid,
/// as many rows as the pins need up to the rows its size holds, or in one
/// line, a cell each, as a bar, a row across a side or a rail holds them.
/// The tiles are the sidebar's own however they stand, and drawing and
/// dropping read the same arrangement.
struct BrowserPinnedTabArrangement: Equatable, Sendable {
    // MARK: - Types

    /// One line of tiles: each takes a cell of it, as a button there does,
    /// and the tiles stand a cell's gap apart, across or down. Across both
    /// rows of a bar, the line is as many rows as the bar has, the tiles
    /// filling the first before the next.
    struct Run: Equatable, Sendable {
        /// Whether the tiles run across, in one row, or down, in one column.
        let isAcross: Bool
        /// A tile's size: one cell of the line.
        let tile: CGSize
        /// The room between two tiles.
        let spacing: CGFloat
        /// How round a tile's corners are: a plate's, as the line's buttons are.
        let cornerRadius: CGFloat
        /// How many rows the line stands in across.
        var lines = 1
        /// The room between two rows of the line: a bar's, between its rows'
        /// cells.
        var lineSpacing: CGFloat = 0

        /// How far `count` tiles reach along the line.
        func length(of count: Int) -> CGFloat {
            let extent = isAcross ? tile.width : tile.height
            return CGFloat(count) * extent + CGFloat(max(0, count - 1)) * spacing
        }

        /// How many tiles each row of the line takes for `spots` places in
        /// a piece that holds `holds`: every place in one row, or across
        /// rows as many as the most of them need. One, down.
        func columns(for spots: Int, holds: Int?) -> Int {
            guard isAcross else { return 1 }
            guard lines > 1 else { return max(spots, 1) }
            return max(1, (max(spots, holds ?? 0) + lines - 1) / lines)
        }
    }

    // MARK: - Static Variables

    /// The sidebar's own grid, its rows as the pins' layout makes them.
    static let grid = BrowserPinnedTabArrangement()

    /// How many cells of a line across the drop zone takes, where a piece
    /// with no pins opens it for a carried tab.
    static let dropZoneCells = 3

    // MARK: - Variables

    /// The line the tiles stand in, or nil for rows.
    var run: Run?
    /// How much the piece holds: rows of the grid down a side, or cells of
    /// a line; nil where it holds any number.
    var holds: Int?
    /// Whether the piece stands at its whole size, a place showing for each
    /// pin it has room for that no pin fills, as the layout editor draws it.
    var showsPlaces = false
    /// Whether a line with room for another pin opens a place at its end
    /// for a tab carried from elsewhere and aimed into it, to be dropped
    /// there or to make room for where it is dropped.
    var opensPlace = false

    // MARK: - Actions - Layout

    /// How many cells a line stands `pins` in: one for each, as many as it
    /// holds besides while it shows its places, the drop zone's while a tab
    /// from elsewhere is carried where there are none, and one more where it
    /// has room while that tab is aimed into the pins. Pins from before the
    /// piece was made smaller take a cell each still.
    func cells(for pins: Int, carryingTab: Bool, aimingTab: Bool) -> Int {
        if showsPlaces { return max(pins, holds ?? 0) }
        if pins == 0 { return carryingTab ? run?.isAcross == false ? 1 : Self.dropZoneCells : 0 }
        return aimingTab && pins < holds ?? .max ? pins + 1 : pins
    }

    /// How the core orders the tiles a lift passes: in a grid, or in one
    /// line across or down.
    var carryArrangement: CarryArrangement {
        guard let run else { return .grid }
        return run.isAcross ? .stripAcross : .lineDown
    }

    /// The measures the core lays the tiles out by, in a piece `width` wide,
    /// sized for a finger where `touch`.
    @MainActor
    func carryTiles(width: CGFloat, touch: Bool) -> CarryTiles {
        let layout = arranging(BrowserPinnedTabReorderLayout(ids: []).applyingPreferences(width: width, touch: touch))
        return CarryTiles(
            preferredColumns: layout.preferredColumns, fillsLastLine: layout.fillsLastRow,
            scale: BrowserSidebarDensity(layout.tabScale).scale, tileHeight: layout.tileHeight,
            tileSpacing: layout.tileSpacing, minimumTileWidth: layout.minimumTileWidth,
            run: layout.run.map { run in
                CarryTileRun(
                    isAcross: run.isAcross, tileWidth: run.tile.width, tileHeight: run.tile.height,
                    spacing: run.spacing, lines: run.lines, lineSpacing: run.lineSpacing)
            }, holds: layout.holds, showsPlaces: layout.showsPlaces, opensPlace: layout.opensPlace)
    }

    /// `layout` with its tiles standing so.
    func arranging(_ layout: BrowserPinnedTabReorderLayout) -> BrowserPinnedTabReorderLayout {
        var value = layout
        value.holds = holds
        value.showsPlaces = showsPlaces
        value.opensPlace = opensPlace
        if showsPlaces { value.fillsLastRow = false }
        if let run {
            value.run = run
            value.fillsLastRow = false
            value.tileHeight = run.tile.height
            value.tileSpacing = run.spacing
        }
        return value
    }
}

extension EnvironmentValues {
    /// How the pinned tabs stand here.
    @Entry var browserPinnedTabArrangement = BrowserPinnedTabArrangement.grid
}
