import SwiftUI

extension BrowserLayoutPlan {
    /// A bar along the page's top or bottom: its rows, each a field tall,
    /// their cells a side's inset apart, in a row's band.
    struct Bar {
        /// A two-row bar's rows with the pieces that take both of them
        /// standing beside the rows, at the start and the end.
        struct Split {
            let leading: [LayoutPiece]
            let rows: [LayoutRow]
            let trailing: [LayoutPiece]
        }

        let region: LayoutRegion
        let rows: [LayoutRow]
        /// How the core stands the bar, where it has placed the window.
        var placement: LayoutEdgePlacement?

        /// Whether the bar hides for now, with the sidebar or for the page
        /// only, and whether it hides until the pointer reaches its edge.
        var isConcealed: Bool { placement?.isConcealed ?? false }
        var hides: Bool { placement?.hides ?? false }
        /// The window's buttons and the sidebar's button that the window's
        /// corner holds at the bar's start, lent from the head of the sidebar
        /// along that edge. They stand still as the sidebar comes and goes,
        /// and the bar's own pieces move up beside them.
        var lead: [LayoutPiece] { placement?.lead ?? [] }
        /// How far from the window's leading edge those pieces reach, with
        /// the gap before the bar's own, or nothing where it holds none.
        var leadWidth: CGFloat { CGFloat(placement?.leadWidth ?? 0) }

        /// The rows the bar stands its pieces in: its own, or its one row in
        /// two where the window is too narrow for it, as the core places
        /// them.
        var lines: [LayoutRow] {
            placement?.rows ?? rows
        }

        var height: CGFloat {
            placement.map { CGFloat($0.depth) } ?? BrowserLayoutPlan.barHeight(rows: rows.count)
        }

        /// How far presses reach the bar from its edge: all of it, unless
        /// it hides until pointed at and is hidden.
        func reach(revealed: Bool) -> CGFloat {
            hides && !revealed ? BrowserLayoutPlan.revealStrip : height
        }

        /// The bar's rows, as they wrap, split around the pieces that take
        /// both of them. Only a bar of two rows of its own has such pieces;
        /// anywhere else they stand in their row.
        @MainActor var split: Split {
            guard let parts = placement?.parts else { return unplacedSplit }
            return Split(
                leading: parts.leading.compactMap(BrowserLayoutPlan.piece),
                rows: parts.body.compactMap(BrowserLayoutPlan.row),
                trailing: parts.trailing.compactMap(BrowserLayoutPlan.piece))
        }

        /// Whether the bar starts with the window's buttons, its own or
        /// the ones its corner holds.
        @MainActor var holdsWindowButtons: Bool {
            lead.contains { $0.kind == .windowButtons } || BrowserLayoutPlan.startsWithWindowButtons(region.items)
        }

        @MainActor init(region: LayoutRegion) {
            self.region = region
            rows = region.items.compactMap(BrowserLayoutPlan.row)
        }
    }
}
