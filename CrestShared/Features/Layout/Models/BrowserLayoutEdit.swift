import SwiftUI

/// What the editor reads of a layout: its pieces in reading order, where
/// each stands. The core makes every change to it.
@MainActor
enum BrowserLayoutEdit {
    // MARK: - Types

    /// Where a piece stands: its place in the run that holds it, a row, a
    /// side's column or a corner, which way that run lies, and the target
    /// that puts a piece at another place in it.
    struct Place {
        let piece: LayoutPiece
        /// What holds it: a side, a bar or a corner.
        let holder: LocalizedStringResource
        let index: Int
        let count: Int
        let isAcross: Bool
        let target: (Int) -> LayoutTarget
    }

    // MARK: - Actions - Reading

    /// Every piece of `layout` in the order the eye reads the window: the
    /// top corners and bar, the sides, then the bottom bar and corners.
    static func readingOrder(of layout: DeviceLayout) -> [LayoutPiece] {
        func pieces(in items: [LayoutItem]) -> [LayoutPiece] {
            items.flatMap { item in
                item.row.map { pieces(in: $0.items) } ?? item.piece.map { [$0] } ?? []
            }
        }
        func corner(_ corner: LayoutCorner) -> [LayoutPiece] {
            pieces(in: layout.corners.first { $0.corner == corner }?.items ?? [])
        }
        func region(_ edge: LayoutEdge) -> [LayoutPiece] {
            pieces(in: layout.regions.first { $0.edge == edge }?.items ?? [])
        }
        return corner(.topLeading) + corner(.topTrailing) + region(.top) + region(.leading) + region(.trailing)
            + region(.bottom) + corner(.bottomLeading) + corner(.bottomTrailing)
    }

    /// Where the piece `id` stands in `layout`, or nil where it doesn't.
    static func place(of id: UUID, in layout: DeviceLayout) -> Place? {
        for held in layout.corners {
            let pieces = held.items.compactMap(\.piece)
            if let index = pieces.firstIndex(where: { $0.id == id }) {
                return Place(
                    piece: pieces[index], holder: held.corner.seen.title, index: index, count: pieces.count,
                    isAcross: true, target: { .corner(held.corner, index: $0) })
            }
        }
        for region in layout.regions {
            for (index, item) in region.items.enumerated() {
                if let piece = item.piece, piece.id == id {
                    return Place(
                        piece: piece, holder: region.edge.seen.title, index: index, count: region.items.count,
                        isAcross: !region.edge.isSide, target: { .column(region.edge, index: $0) })
                }
                guard let row = item.row else { continue }
                let pieces = row.items.compactMap(\.piece)
                if let inner = pieces.firstIndex(where: { $0.id == id }) {
                    return Place(
                        piece: pieces[inner], holder: region.edge.seen.title, index: inner, count: pieces.count,
                        isAcross: true, target: { .row(region.edge, rowID: row.id, index: $0) })
                }
            }
        }
        return nil
    }

    // MARK: - Actions - Mirroring

    /// The side across the window from `edge`, or a bar itself.
    static func mirrored(_ edge: LayoutEdge) -> LayoutEdge {
        guard edge.isSide else { return edge }
        return LayoutEdge.all.first { $0.isSide && $0 != edge } ?? edge
    }

    /// The corner across the window from `corner`, at the same bar.
    static func mirrored(_ corner: LayoutCorner) -> LayoutCorner {
        LayoutCorner.all.first { $0.bar == corner.bar && $0.side != corner.side } ?? corner
    }

    // MARK: - Actions - Measuring

    /// Whether `layout` holds the piece `id`, or a group or a field holds it
    /// among its buttons.
    static func holds(_ id: UUID, in layout: DeviceLayout) -> Bool {
        readingOrder(of: layout).contains { $0.includes(id) }
    }

    /// Whether the side along `edge` of `layout` stands as a rail.
    static func isRail(_ edge: LayoutEdge, in layout: DeviceLayout) -> Bool {
        guard edge.isSide, let region = layout.regions.first(where: { $0.edge == edge }) else { return false }
        return region.extent > 0 && region.extent <= Double(LayoutEdge.railMaximumWidth)
    }
}

extension LayoutPieceKind {
    /// Whether the piece is a button, which stands in a row.
    var isControl: Bool { controlUnits != nil }
}

extension LayoutPiece {
    /// Whether the piece grows down a wide side into what the side has left.
    var growsDownSide: Bool {
        !kind.isControl && grows && kind.side?.grows == true
    }

    /// The piece with what it is given changed and the rest of its size
    /// kept: its units along its region, whether it grows, the columns it
    /// takes across a side and those it leaves empty before it.
    func sized(
        units: Int? = nil, grows: Bool? = nil, breadth: Int? = nil, lead: Int? = nil
    ) -> LayoutPiece {
        LayoutPiece(
            id: id, kind: kind, units: units ?? self.units, grows: grows ?? self.grows,
            breadth: breadth ?? self.breadth,
            weight: weight, holds: holds, lead: lead ?? self.lead, startsLine: startsLine,
            hidesTitle: hidesTitle, keepsRoom: keepsRoom, limitsPins: limitsPins, iconSize: iconSize,
            actions: actions, isSized: isSized)
    }

    /// How large the piece draws a Space's crest where its own size is
    /// `standard`: at the size the person gave its icons, in even points so
    /// it centres on a whole one.
    func crestSize(from standard: CGFloat) -> CGFloat {
        2 * (standard * CGFloat(iconSize?.scale ?? 1) / 2).rounded()
    }
}
