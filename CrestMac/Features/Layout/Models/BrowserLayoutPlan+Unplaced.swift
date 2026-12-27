import SwiftUI

/// How a plan stands that the core has not placed in a window: the one the
/// layout editor draws, and the window's own before it has a size. Nothing
/// hides in it, and each edge keeps its own pieces.
extension BrowserLayoutPlan {
    // MARK: - Actions - Measuring

    /// How wide `side` stands where `width` is kept for it: a rail's own
    /// width, or `width`, though never narrower than its rows need.
    func unplacedWidth(of side: Side, keeping width: CGFloat) -> CGFloat {
        side.isRail ? CGFloat(side.region.extent) : max(width, leastWideWidth(of: side))
    }

    /// The columns the bars carry across the page: a wide sidebar's, where
    /// `sidebarWidth` is kept for it, or a standard sidebar's.
    @MainActor func unplacedBarGrid(sidebarWidth: CGFloat) -> BrowserLayoutGrid {
        guard let primary, !primary.isRail else { return .standard }
        return BrowserLayoutGrid(width: unplacedWidth(of: primary, keeping: sidebarWidth))
    }

    // MARK: - Actions - Corners

    /// The corner `corner` as the layout gives it, or its side's where its
    /// side or its bar is closed.
    @MainActor func unplacedCorner(_ corner: LayoutCorner) -> LayoutCornerRegion {
        let held = layout.corners.first { $0.corner == corner }
        guard let held, side(along: corner.side) != nil, bar(along: corner.bar) != nil else {
            return LayoutCornerRegion(corner: corner, owner: .side, items: [])
        }
        return held
    }
}

extension BrowserLayoutPlan.Bar {
    /// The bar's own rows split around the pieces that take both of them:
    /// the run of them that starts the first row, and the run that ends it.
    @MainActor var unplacedSplit: Split {
        guard rows.count == LayoutEdge.maximumBarRows, let first = rows.first else {
            return Split(leading: [], rows: rows, trailing: [])
        }
        func spanning(_ item: LayoutItem) -> Bool {
            BrowserLayoutPlan.piece(item).map(BrowserLayoutPlan.spansRows) ?? false
        }
        let leading = first.items.prefix(while: spanning)
        let rest = first.items.dropFirst(leading.count)
        let trailing = rest.reversed().prefix(while: spanning).reversed()
        let middle = rest.dropLast(trailing.count)
        return Split(
            leading: leading.compactMap(BrowserLayoutPlan.piece),
            rows: [LayoutRow(id: first.id, items: Array(middle))] + rows.dropFirst(),
            trailing: trailing.compactMap(BrowserLayoutPlan.piece))
    }
}

extension BrowserLayoutPlan.Side {
    /// Splits the side's items round the Space's own pieces, as `core` lines
    /// them, or each on a line of its own without one: what stands among them
    /// stays among them, and pages with the Space, as does what stands beside
    /// them across a wide side.
    @MainActor mutating func split(by core: CrestCore?) {
        let items = region.items
        let isSpaceItem = { BrowserLayoutPlan.spacePiece($0) != nil }
        guard var first = items.firstIndex(where: isSpaceItem), var last = items.lastIndex(where: isSpaceItem) else {
            return stand(head: items, spaceItems: [], foot: [])
        }
        if !isRail, let core {
            let columns = BrowserLayoutGrid(width: CGFloat(region.extent)).count
            var start = 0
            for line in BrowserLayoutLine.lines(of: items, columns: columns, inRail: false, core: core) {
                let end = start + line.places.count - 1
                if (start...end).contains(first) { first = start }
                if (start...end).contains(last) { last = end }
                start = end + 1
            }
        }
        stand(
            head: Array(items[..<first]), spaceItems: Array(items[first...last]), foot: Array(items[(last + 1)...]))
    }
}
