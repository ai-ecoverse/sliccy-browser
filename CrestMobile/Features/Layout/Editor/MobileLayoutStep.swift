import SwiftUI

/// One move a person makes without carrying the piece: from the menu of a
/// button in the system's column, or as an action of VoiceOver's.
struct MobileLayoutStep {
    // MARK: - Variables

    let title: LocalizedStringResource
    let symbol: String
    /// Where the piece might go, the likeliest first.
    let targets: [LayoutTarget]
}

extension MobileLayoutMap {
    // MARK: - Actions - Stepping

    /// Every step the piece `id` could take: along its row, between its
    /// edge's lines, and to each other edge. `joinsRows` is false in the
    /// system's column, where each button has a line to itself. The system
    /// draws that column, the edge `column`, on whichever side it likes, or
    /// across the top, so it goes by a name of its own.
    func steps(
        of id: UUID, joinsRows: Bool = true, column: LayoutEdge?, direction: LayoutDirection
    ) -> [MobileLayoutStep] {
        guard let place = place(of: id) else { return [] }
        let edges = LayoutEdge.all.filter { $0 != place.edge }
        return stepsAlong(place, direction: direction) + stepsBetweenLines(place, joinsRows: joinsRows)
            + edges.map { edge in
                let isColumn = edge == column
                return MobileLayoutStep(
                    title: isColumn ? "Move to Column" : "Move to \(String(localized: edge.seenTitle))",
                    symbol: isColumn ? "capsule.portrait" : edge.symbol,
                    targets: targets(for: place.piece, on: edge))
            }
    }

    /// A place before and after the piece in a row that runs across.
    private func stepsAlong(_ place: Place, direction: LayoutDirection) -> [MobileLayoutStep] {
        let row = lines(along: place.edge)[place.line]
        guard row.isRow, !isRail(place.edge) else { return [] }
        let back = step(place.index - 1, in: row, of: place)
        let on = step(place.index + 1, in: row, of: place)
        let (left, right) = direction == .leftToRight ? (back, on) : (on, back)
        return [
            left.map { MobileLayoutStep(title: "Move Left", symbol: "arrow.left", targets: [$0]) },
            right.map { MobileLayoutStep(title: "Move Right", symbol: "arrow.right", targets: [$0]) },
        ].compactMap(\.self)
    }

    /// The line before the piece's own and the one after it, or in a rail,
    /// whose rows run down it, the places beside it first.
    private func stepsBetweenLines(_ place: Place, joinsRows: Bool) -> [MobileLayoutStep] {
        let lines = lines(along: place.edge)
        let row = lines[place.line]
        let runsDown = row.isRow && isRail(place.edge)
        let up =
            (runsDown ? step(place.index - 1, in: row, of: place) : nil).map { [$0] }
            ?? line(before: place, in: lines, joinsRows: joinsRows)
        let down =
            (runsDown ? step(place.index + 1, in: row, of: place) : nil).map { [$0] }
            ?? line(after: place, in: lines, joinsRows: joinsRows)
        return [
            MobileLayoutStep(title: "Move Up", symbol: "arrow.up", targets: up),
            MobileLayoutStep(title: "Move Down", symbol: "arrow.down", targets: down),
        ].filter { !$0.targets.isEmpty }
    }

    private func step(_ index: Int, in row: Line, of place: Place) -> LayoutTarget? {
        guard row.entries.indices.contains(index) else { return nil }
        return .layoutRowTarget(LayoutRowTarget(edge: place.edge, rowID: row.id, index: index))
    }

    private func line(before place: Place, in lines: [Line], joinsRows: Bool) -> [LayoutTarget] {
        let sharesLine = lines[place.line].holdsOthers(than: place.piece.id)
        if place.edge.isSide, sharesLine { return [alone(place.line, on: place.edge)] }
        guard place.line > 0 else { return [] }
        let before = lines[place.line - 1]
        return joined(place.piece, to: before, on: place.edge, at: before.entries.count, joinsRows: joinsRows)
            + (place.edge.isSide ? [alone(place.line - 1, on: place.edge)] : [])
    }

    private func line(after place: Place, in lines: [Line], joinsRows: Bool) -> [LayoutTarget] {
        let row = lines[place.line]
        if place.edge.isSide, row.holdsOthers(than: place.piece.id) { return [alone(place.line + 1, on: place.edge)] }
        guard place.line + 1 < lines.count else { return [] }
        // A row its last piece leaves still counts as a line; a piece on a
        // line of its own takes that line with it.
        let index = place.line + (row.isRow ? 2 : 1)
        return joined(place.piece, to: lines[place.line + 1], on: place.edge, at: 0, joinsRows: joinsRows)
            + (place.edge.isSide ? [alone(index, on: place.edge)] : [])
    }

    private func joined(_ piece: LayoutPiece, to line: Line, on edge: LayoutEdge, at index: Int, joinsRows: Bool)
        -> [LayoutTarget]
    {
        guard joinsRows, line.isRow, piece.kind.sharesRows || !edge.isSide else { return [] }
        return [.layoutRowTarget(LayoutRowTarget(edge: edge, rowID: line.id, index: index))]
    }

    private func alone(_ index: Int, on edge: LayoutEdge) -> LayoutTarget {
        .layoutColumnTarget(LayoutColumnTarget(edge: edge, index: index, column: nil))
    }

    /// Where a piece lands on an edge it is sent to: at the end of a side's
    /// first row or of a bar's last, or on a line of its own.
    private func targets(for piece: LayoutPiece, on edge: LayoutEdge) -> [LayoutTarget] {
        guard isOpen(edge) else { return [.layoutOpenEdgeTarget(LayoutOpenEdgeTarget(edge: edge))] }
        let lines = lines(along: edge)
        let row = edge.isSide ? lines.first { $0.isRow } : lines.last
        let joined = row.map { self.joined(piece, to: $0, on: edge, at: $0.entries.count, joinsRows: true) } ?? []
        return joined + (edge.isSide ? [alone(lines.count, on: edge)] : [])
    }
}

extension LayoutEdge {
    // MARK: - Actions - Naming

    /// What a person sees at this edge. The layout's sides are the window's left
    /// and right, whichever way it reads.
    var seenTitle: LocalizedStringResource {
        guard isSide else { return title }
        return inward.x > 0 ? "Left Side" : "Right Side"
    }
}
