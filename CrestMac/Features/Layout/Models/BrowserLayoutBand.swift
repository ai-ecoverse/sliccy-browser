import SwiftUI

/// The band a run of buttons stands in: how deep it is across the run, all of
/// which a button's press reaches over, and whether it is one of a bar's two
/// rows, which holds no buttons one over another.
struct BrowserLayoutBand: Equatable, Sendable {
    // MARK: - Static Variables

    /// Nowhere a press reaches past its button.
    static let none = BrowserLayoutBand(depth: 0)

    // MARK: - Variables

    let depth: CGFloat
    var sharesBar = false

    // MARK: - Actions - Making

    /// The band of a bar's row where the bar stands `rows` of them.
    static func row(of rows: Int) -> BrowserLayoutBand {
        rows > 1
            ? BrowserLayoutBand(depth: CGFloat(LayoutEdge.barRowPitch), sharesBar: true)
            : BrowserLayoutBand(depth: BrowserLayoutPlan.titleBarHeight)
    }
}

// MARK: - Environment

extension EnvironmentValues {
    /// The columns the rows here stand on: their side's, or the sidebar's
    /// carried across a bar.
    @Entry var browserLayoutGrid = BrowserLayoutGrid.designed
    /// How many of a wide side's columns the piece here takes, or nil where
    /// it takes the whole side.
    @Entry var browserLayoutColumns: Int?
    /// Whether the piece here takes both rows of a two-row bar.
    @Entry var browserLayoutSpansRows = false
    /// The band the run of the pieces here stands in.
    @Entry var browserLayoutBand = BrowserLayoutBand.none
}
