import SwiftUI

/// A piece's moves as buttons, for a menu or for VoiceOver's actions.
struct MobileBarMoveButtons: View {
    // MARK: - Variables

    let piece: BarPiece
    let bar: MobileBarModel
    /// Whether a move the piece can't make now shows as unavailable.
    var showsUnavailable = false
    /// The toolbar of the system's that a piece of the row stands in, if any.
    var toolbar: MobileBarMoves.Toolbar?

    @Environment(\.layoutDirection) private var layoutDirection

    private var moves: [MobileBarMove] {
        guard let shown = bar.shown else { return [] }
        let hasColumn = (bar.facts?.columnRoom ?? 0) > 0
        let moves = MobileBarMoves(
            piece: piece, shown: shown, hasColumn: hasColumn, layoutDirection: layoutDirection, toolbar: toolbar)
        return moves.all.filter { showsUnavailable || $0.edit != nil }
    }

    // MARK: - Actions - Drawing

    var body: some View {
        ForEach(moves) { move in
            Button(role: move.role) {
                if let edit = move.edit { bar.change(edit) }
            } label: {
                Label {
                    Text(move.title)
                } icon: {
                    Image(systemName: move.symbol)
                }
            }
            .disabled(move.edit == nil)
        }
    }
}
