import SwiftUI

/// A piece of the bar in a toolbar of the system's: its button, or while the
/// bar's editor is open the menu that moves it.
struct MobileBarToolbarPiece: View {
    // MARK: - Variables

    let piece: BarPiece
    let context: MobileBarContext
    /// The buttons it stands among, for a piece of the bar's row.
    var toolbar: MobileBarMoves.Toolbar?

    // MARK: - Actions - Drawing

    var body: some View {
        if context.bar.editing.isActive {
            MobileBarColumnMenu(piece: piece, bar: context.bar, toolbar: toolbar)
        } else {
            MobileBarPieceView(piece: piece, context: context, place: .toolbar)
        }
    }
}
