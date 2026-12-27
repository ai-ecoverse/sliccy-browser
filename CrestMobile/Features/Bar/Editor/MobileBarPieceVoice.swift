import SwiftUI

/// Gives VoiceOver a piece of the bar to arrange in place of the button it is,
/// while the bar's editor is open.
struct MobileBarPieceVoice: ViewModifier {
    // MARK: - Variables

    let piece: BarPiece
    /// The bar the piece belongs to, or nil where it can't be arranged.
    let bar: MobileBarModel?

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        content
            .accessibilityHidden(bar?.editing.isActive == true)
            .overlay {
                if let bar, bar.editing.isActive {
                    Color.clear
                        .accessibilityElement()
                        .accessibilityLabel(Text(piece.title))
                        .accessibilityActions { MobileBarMoveButtons(piece: piece, bar: bar) }
                        .accessibilityIdentifier("bar-piece-" + piece.name)
                }
            }
    }
}
