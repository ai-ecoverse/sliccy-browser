import SwiftUI

/// One move the editor offers for a piece by name, in a menu or to VoiceOver.
struct MobileBarMove: Identifiable {
    // MARK: - Variables

    let title: LocalizedStringResource
    let symbol: String
    /// The change it makes, or nil while it can't.
    let edit: BarEdit?
    var role: ButtonRole?

    var id: String { title.key }
}

/// The moves a piece can make from where the screen shows it.
struct MobileBarMoves {
    // MARK: - Types

    /// The buttons a toolbar of the system's shows together, which leaves out
    /// the address between them.
    struct Toolbar {
        let pieces: [BarPiece]
        /// Whether they stand one below the other.
        let runsDown: Bool
    }

    // MARK: - Variables

    let piece: BarPiece
    let shown: BarFitted
    /// Whether the screen has a column of the bar's own.
    let hasColumn: Bool
    let layoutDirection: LayoutDirection
    /// The toolbar of the system's that a piece of the row stands in, if any.
    var toolbar: Toolbar?

    private var row: [BarPiece] { shown.before + [.address] + shown.after }

    /// Every move for the piece, those it can't make now included.
    var all: [MobileBarMove] { shown.column.contains(piece) ? inColumn : inBar }

    private var inColumn: [MobileBarMove] {
        let steps = steps(in: shown.column) { .putInColumn(PutInColumn(piece: piece, before: $0, glass: nil)) }
        return upAndDown(steps) + sharing + [
            MobileBarMove(
                title: "Move to Bar",
                symbol: shown.edge == .top ? "rectangle.topthird.inset.filled" : "rectangle.bottomthird.inset.filled",
                edit: shown.freeInRow > 0 ? .addToBar(AddToBar(piece: piece)) : nil),
            removal,
        ]
    }

    /// Onto the glass of the button above, and onto glass of its own.
    private var sharing: [MobileBarMove] {
        let group = shown.columnGroups.first { $0.contains(piece) } ?? []
        let next = shown.column.drop { $0 != piece }.dropFirst().first
        func onto(_ glass: BarColumnGlass) -> BarEdit {
            .putInColumn(PutInColumn(piece: piece, before: next, glass: glass))
        }
        return [
            MobileBarMove(
                title: "Group with Button Above", symbol: "rectangle.stack",
                edit: group.first == piece && shown.column.first != piece ? onto(.above) : nil),
            MobileBarMove(title: "Separate", symbol: "rectangle.split.1x2", edit: group.count > 1 ? onto(.own) : nil),
        ]
    }

    private var inBar: [MobileBarMove] {
        let steps = toolbar.map { steps(in: $0) } ?? barSteps
        let alongBar = toolbar?.runsDown == true ? upAndDown(steps) : sideways(steps)
        guard piece != .address else { return alongBar + [Self.toOtherEdge(from: shown.edge)] }
        let intoAddress = MobileBarMove(
            title: "Move into Address", symbol: BarPiece.address.symbol, edit: addressEnd)
        let toColumn = MobileBarMove(
            title: "Move to Column", symbol: "sidebar.right",
            edit: shown.freeInColumn > 0 ? .putInColumn(PutInColumn(piece: piece, before: nil, glass: nil)) : nil)
        return alongBar + [intoAddress] + (hasColumn ? [toColumn] : []) + [removal]
    }

    private var removal: MobileBarMove {
        MobileBarMove(
            title: "Remove", symbol: "minus.circle", edit: .takeOutOfBar(TakeOutOfBar(piece: piece)), role: .destructive
        )
    }

    /// The end of the address that is free, or the last one, whose button
    /// changes places with the piece.
    private var addressEnd: BarEdit? {
        guard row.contains(piece) else { return nil }
        return .putInAddress(PutInAddress(piece: piece, end: shown.lead == nil ? .lead : .trail))
    }

    /// One place toward the bar's start and one toward its end. The ends of
    /// the address are places on the way.
    private var barSteps: (back: BarEdit?, on: BarEdit?) {
        if shown.lead == piece {
            return (
                .putInRow(PutInRow(piece: piece, before: .address)),
                .putInAddress(PutInAddress(piece: piece, end: .trail))
            )
        }
        if shown.trail == piece {
            return (
                .putInAddress(PutInAddress(piece: piece, end: .lead)),
                .putInRow(PutInRow(piece: piece, before: shown.after.first))
            )
        }
        return steps(in: row) { .putInRow(PutInRow(piece: piece, before: $0)) }
    }

    // MARK: - Actions

    /// The bar on the edge it isn't on.
    static func toOtherEdge(from edge: BarEdge) -> MobileBarMove {
        edge == .top
            ? MobileBarMove(
                title: "Move Bar to Bottom", symbol: "arrow.down.to.line", edit: .moveBar(MoveBar(edge: .bottom)))
            : MobileBarMove(title: "Move Bar to Top", symbol: "arrow.up.to.line", edit: .moveBar(MoveBar(edge: .top)))
    }

    private func upAndDown(_ steps: (back: BarEdit?, on: BarEdit?)) -> [MobileBarMove] {
        [
            MobileBarMove(title: "Move Up", symbol: "arrow.up", edit: steps.back),
            MobileBarMove(title: "Move Down", symbol: "arrow.down", edit: steps.on),
        ]
    }

    private func sideways(_ steps: (back: BarEdit?, on: BarEdit?)) -> [MobileBarMove] {
        let readsRightToLeft = layoutDirection == .rightToLeft
        return [
            MobileBarMove(
                title: "Move Left", symbol: "arrow.left", edit: readsRightToLeft ? steps.on : steps.back),
            MobileBarMove(
                title: "Move Right", symbol: "arrow.right", edit: readsRightToLeft ? steps.back : steps.on),
        ]
    }

    /// Past the button on either side of the piece in the system's toolbar,
    /// wherever in the row that one is.
    private func steps(in toolbar: Toolbar) -> (back: BarEdit?, on: BarEdit?) {
        let ahead = toolbar.pieces.prefix { $0 != piece }
        let following = toolbar.pieces.dropFirst(ahead.count + 1).first
        let others = row.filter { $0 != piece }
        return (
            ahead.last.map { .putInRow(PutInRow(piece: piece, before: $0)) },
            following.map { following in
                let next = others.drop { $0 != following }.dropFirst().first
                return .putInRow(PutInRow(piece: piece, before: next))
            }
        )
    }

    /// The piece put before the one ahead of it in `pieces`, and after the one
    /// that follows it.
    private func steps(
        in pieces: [BarPiece], putting: (BarPiece?) -> BarEdit
    ) -> (back: BarEdit?, on: BarEdit?) {
        let ahead = pieces.prefix { $0 != piece }
        let following = pieces.dropFirst(ahead.count + 1)
        return (
            ahead.last.flatMap { putting($0) },
            following.isEmpty ? nil : putting(following.dropFirst().first)
        )
    }
}
