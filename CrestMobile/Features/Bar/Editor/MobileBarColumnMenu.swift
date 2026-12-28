import SwiftUI

/// A button in a toolbar of the system's while the bar's editor is open. The
/// system has every touch there, so the button lists its moves instead.
struct MobileBarColumnMenu: View {
    // MARK: - Variables

    let piece: BarPiece
    let bar: MobileBarModel
    let toolbar: MobileBarMoves.Toolbar?

    // MARK: - Actions - Drawing

    var body: some View {
        Menu {
            MobileBarMoveButtons(piece: piece, bar: bar, showsUnavailable: true, toolbar: toolbar)
                .crestMenuActionLabelStyle()
        } label: {
            Label {
                Text(piece.title)
            } icon: {
                Image(systemName: piece.symbol)
            }
        }
        .menuOrder(.fixed)
        .modifier(MobileBarSpotMark(spot: MobileBarSpot(.column, piece), editing: bar.editing))
    }
}
