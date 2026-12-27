import Foundation

/// A layout as its editor reads it: the lines each edge holds, in order, and
/// where a piece stands among them.
@MainActor
struct MobileLayoutMap {
    // MARK: - Types

    /// One thing a line holds: a piece, or what only a later Crest can name.
    struct Entry: Identifiable {
        let id: UUID
        let piece: LayoutPiece?
    }

    /// One line down a side, or one row of a bar.
    struct Line: Identifiable {
        let id: UUID
        /// Whether pieces stand beside each other in it, rather than one on
        /// its own.
        let isRow: Bool
        let entries: [Entry]

        /// Whether it holds anything but the piece `id`.
        func holdsOthers(than id: UUID) -> Bool {
            entries.contains { $0.id != id }
        }
    }

    /// Where a piece stands: its edge, the line there, and its place in it.
    struct Place {
        let piece: LayoutPiece
        let edge: LayoutEdge
        let line: Int
        let index: Int
    }

    private struct LineReader: LayoutItemVisitor {
        func layoutKeptItem(_ value: LayoutKeptItem) -> Line {
            Line(id: value.id, isRow: false, entries: [Entry(id: value.id, piece: nil)])
        }

        func layoutPiece(_ value: LayoutPiece) -> Line {
            Line(id: value.id, isRow: false, entries: [Entry(id: value.id, piece: value)])
        }

        func layoutRow(_ value: LayoutRow) -> Line {
            Line(id: value.id, isRow: true, entries: value.items.flatMap { $0.visit(with: self).entries })
        }
    }

    // MARK: - Variables

    let layout: DeviceLayout

    // MARK: - Actions - Reading

    /// How wide a side stands, or how many rows a bar has; nothing while it
    /// is closed.
    func extent(of edge: LayoutEdge) -> CGFloat {
        CGFloat(layout.regions.first { $0.edge == edge }?.extent ?? 0)
    }

    func isOpen(_ edge: LayoutEdge) -> Bool { extent(of: edge) > 0 }

    func isRail(_ edge: LayoutEdge) -> Bool {
        edge.isSide && extent(of: edge) <= CGFloat(LayoutEdge.railMaximumWidth)
    }

    /// What stands along `edge`, from its start.
    func lines(along edge: LayoutEdge) -> [Line] {
        layout.regions.first { $0.edge == edge }?.items.map { $0.visit(with: LineReader()) } ?? []
    }

    func place(of id: UUID) -> Place? {
        for edge in LayoutEdge.all {
            for (number, line) in lines(along: edge).enumerated() {
                guard let index = line.entries.firstIndex(where: { $0.id == id }),
                    let piece = line.entries[index].piece
                else { continue }
                return Place(piece: piece, edge: edge, line: number, index: index)
            }
        }
        return nil
    }
}
