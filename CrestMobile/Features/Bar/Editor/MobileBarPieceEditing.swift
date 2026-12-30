import SwiftUI

/// What the bar's editor makes of a piece where it stands: it says
/// where that is, leaves its place open while a finger carries it, and gives
/// VoiceOver its moves.
struct MobileBarPieceEditing: ViewModifier {
    // MARK: - Variables

    let piece: BarPiece
    let bar: MobileBarModel
    /// Whether VoiceOver finds the piece here. The address has buttons of its
    /// own inside it, so it speaks for itself between them.
    var speaks = true
    /// Whether it stands in the bar or in the column.
    var place = MobileBarSpot.Place.bar

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        Group {
            if speaks {
                content.modifier(MobileBarPieceVoice(piece: piece, bar: bar))
            } else {
                content
            }
        }
        .opacity(bar.editing.isCarrying(piece) ? 0 : 1)
        .modifier(MobileBarSpotMark(spot: MobileBarSpot(place, piece), editing: bar.editing))
    }
}
