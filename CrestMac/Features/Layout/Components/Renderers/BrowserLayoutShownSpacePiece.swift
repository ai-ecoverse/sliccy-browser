import SwiftUI

/// The shown Space's own down a wide side, as the sidebar draws them, or the
/// room they keep while the Space is locked.
struct BrowserLayoutShownSpacePiece: View {
    // MARK: - Variables

    let slot: BrowserLayoutComponentSlot

    // MARK: - Actions - Presentation

    var body: some View {
        let context = slot.context
        if context.isSpaceLocked {
            BrowserLayoutBrowsingStandIn(kind: slot.piece.kind, form: slot.form, isLocked: true)
        } else {
            BrowserLayoutSpacePiece(piece: slot.piece, context: context, takesInput: !context.isInEditor)
        }
    }
}
