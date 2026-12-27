import SwiftUI

extension BrowserLayoutPlan {
    // MARK: - Actions - Corners

    /// The corner `corner` as the window draws it: its side's where its side
    /// or its bar is closed, as is one its bar would run across while the bar
    /// hides.
    @MainActor func corner(_ corner: LayoutCorner) -> LayoutCornerRegion {
        guard let placement else { return unplacedCorner(corner) }
        let placed = placement.corners.first { $0.corner == corner }
        return LayoutCornerRegion(corner: corner, owner: placed?.owner ?? .side, items: placed?.row?.items ?? [])
    }

    /// The open side along `edge`, if any.
    func side(along edge: LayoutEdge) -> Side? {
        [primary, secondary].compactMap { $0 }.first { $0.region.edge == edge }
    }

    /// The open region along `edge`, if any.
    func region(along edge: LayoutEdge) -> LayoutRegion? {
        edge.isSide ? side(along: edge)?.region : bar(along: edge)?.region
    }

    /// Whether the Space's pinned tabs stand above `piece`, one of the
    /// Space's own, in its side's page.
    func followsPinnedTabs(_ piece: LayoutPiece) -> Bool {
        let side = [primary, secondary].compactMap { $0 }.first { $0.spacePieces.contains { $0.id == piece.id } }
        return side?.spacePieces.prefix { $0.id != piece.id }.contains(where: \.kind.role.standsAsPins) == true
    }

    /// The bar along `edge`, if it is open.
    func bar(along edge: LayoutEdge) -> Bar? {
        edge == .top ? top : edge == .bottom ? bottom : nil
    }

    /// How far `side` stands back from the window's top and bottom, where
    /// its bar or a corner of its own takes the corner.
    @MainActor func insets(of side: Side) -> EdgeInsets {
        EdgeInsets(
            top: taken(by: side, along: .top), leading: 0, bottom: taken(by: side, along: .bottom), trailing: 0)
    }

    @MainActor private func taken(by side: Side, along edge: LayoutEdge) -> CGFloat {
        guard let bar = bar(along: edge),
            self.corner(LayoutCorner.at(side: side.region.edge, bar: edge)).owner.takesFromSide
        else { return 0 }
        return bar.height
    }

    /// The corner at `bar`'s `end` when the bar or a corner of its own
    /// stands over the side there, rather than the side running through it.
    @MainActor func reach(of bar: Bar, toward end: HorizontalEdge) -> LayoutCornerRegion? {
        let held = corner(LayoutCorner.at(side: end == .leading ? .leading : .trailing, bar: bar.region.edge))
        return held.owner.takesFromSide ? held : nil
    }

    /// How far below the window's top the sidebar hangs while it floats
    /// over the page: under the top bar, which runs over the side's place
    /// while the sidebar is hidden, so what the bar holds stays in reach;
    /// nil while there is no top bar, or it hides until pointed at.
    @MainActor var floatingSidebarTop: CGFloat? {
        top.flatMap { $0.hides ? nil : $0.height }
    }

    /// Whether either bar stands over the side at `end`, or the window's
    /// corner holds pieces at the top bar's start there.
    @MainActor func barsReach(toward end: HorizontalEdge) -> Bool {
        let leads = end == .leading && !(top?.lead.isEmpty ?? true)
        return leads || [top, bottom].compactMap { $0 }.contains { reach(of: $0, toward: end) != nil }
    }

    /// The corners where each bar reaches over a side, as the window's
    /// stage lays the bars out.
    @MainActor var stageReach: BrowserShellStageInsets.Reach {
        BrowserShellStageInsets.Reach(
            topLeading: top.map { reach(of: $0, toward: .leading) != nil } ?? false,
            topTrailing: top.map { reach(of: $0, toward: .trailing) != nil } ?? false,
            bottomLeading: bottom.map { reach(of: $0, toward: .leading) != nil } ?? false,
            bottomTrailing: bottom.map { reach(of: $0, toward: .trailing) != nil } ?? false)
    }

    /// The row a corner of its own draws its pieces in, with the identity
    /// the core gives the corner's row.
    @MainActor static func row(of corner: LayoutCornerRegion) -> LayoutRow {
        LayoutRow(id: corner.corner.rowID, items: corner.items)
    }

    /// Whether `row` holds anything but Flexible Spaces, which draw nothing
    /// outside the editor.
    @MainActor static func holdsPieces(_ row: LayoutRow) -> Bool {
        row.items.contains { piece($0)?.kind.role.isEmptyRoom == false }
    }
}

extension LayoutCorner {
    /// The corner where the side along `side` meets the bar along `bar`.
    static func at(side: LayoutEdge, bar: LayoutEdge) -> LayoutCorner {
        all.first { $0.side == side && $0.bar == bar } ?? .topLeading
    }
}
