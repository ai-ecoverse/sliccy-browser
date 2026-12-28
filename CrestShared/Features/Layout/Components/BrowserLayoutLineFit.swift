import SwiftUI

/// Stands a line of a wide side's items side by side, each over the columns
/// it takes: from its first column, as wide as its columns with the side's
/// inset either side, which each item keeps in from its own edges as it does
/// across the whole side. The line is as tall as its tallest item, and an
/// item that grows takes the line's height.
struct BrowserLayoutLineFit: Layout {
    // MARK: - Variables

    let line: BrowserLayoutLine
    let grid: BrowserLayoutGrid

    // MARK: - Actions - Layout

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let height =
            zip(subviews, line.places).map { subview, place in
                subview.sizeThatFits(ProposedViewSize(width: width(of: place), height: proposal.height)).height
            }
            .max() ?? 0
        return CGSize(width: proposal.width ?? width(ofColumns: grid.count), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, place) in zip(subviews, line.places) {
            subview.place(
                at: CGPoint(x: bounds.minX + CGFloat(place.first) * grid.pitch, y: bounds.minY), anchor: .topLeading,
                proposal: ProposedViewSize(width: width(of: place), height: bounds.height))
        }
    }

    // MARK: - Actions - Measuring

    private func width(of place: BrowserLayoutLine.Place) -> CGFloat {
        width(ofColumns: place.columns)
    }

    /// How wide an item over `columns` columns stands, its inset included.
    private func width(ofColumns columns: Int) -> CGFloat {
        grid.span(columns) + 2 * BrowserLayoutGrid.inset
    }
}
