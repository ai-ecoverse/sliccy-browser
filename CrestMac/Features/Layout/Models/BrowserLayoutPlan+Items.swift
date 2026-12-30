import SwiftUI

extension BrowserLayoutPlan {
    // MARK: - Actions - Items

    /// Every piece `item` is or holds.
    @MainActor static func pieces(in item: LayoutItem) -> [LayoutPiece] {
        item.visit(with: PieceCollector())
    }

    @MainActor static func bar(in layout: DeviceLayout, edge: LayoutEdge) -> Bar? {
        guard let region = layout.regions.first(where: { $0.edge == edge }), region.extent > 0 else { return nil }
        let bar = Bar(region: region)
        return bar.rows.isEmpty ? nil : bar
    }

    @MainActor static func spacePiece(_ item: LayoutItem) -> LayoutPiece? {
        piece(item).flatMap { $0.kind.isPerSpace ? $0 : nil }
    }

    /// The piece `item` is, when it is one.
    @MainActor static func piece(_ item: LayoutItem) -> LayoutPiece? {
        item.piece
    }

    /// The row `item` is, when it is one.
    @MainActor static func row(_ item: LayoutItem) -> LayoutRow? {
        item.row
    }

    @MainActor static func startsWithWindowButtons(_ items: [LayoutItem]) -> Bool {
        guard let first = items.first, let row = row(first), let lead = row.items.first else { return false }
        return pieces(in: lead).first?.kind == .windowButtons
    }

    /// An item with the identity it keeps wherever it moves, so a list of
    /// them animates each item to its new place.
    struct Placed: Identifiable {
        let item: LayoutItem
        let id: UUID
    }

    /// The identity `item` keeps wherever it moves.
    @MainActor static func identity(_ item: LayoutItem) -> UUID {
        item.lineID
    }

    /// `items`, each with its identity.
    @MainActor static func placed(_ items: [LayoutItem]) -> [Placed] {
        items.map { Placed(item: $0, id: identity($0)) }
    }

    // MARK: - Types - Visitors

    @MainActor
    private struct PieceCollector: LayoutItemVisitor {
        func layoutKeptItem(_ value: LayoutKeptItem) -> [LayoutPiece] { [] }
        func layoutPiece(_ value: LayoutPiece) -> [LayoutPiece] { [value] }
        func layoutRow(_ value: LayoutRow) -> [LayoutPiece] { value.items.flatMap { $0.visit(with: self) } }
    }
}
