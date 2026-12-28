import SwiftUI

/// A piece of a row in one of two sizes: its full one where the row gives it
/// that much width, and a button where it doesn't. One that fills its row
/// also takes the room the rest of the row leaves.
///
/// It reads the width it was given instead of using `ViewThatFits`, which
/// keeps the size it left on screen behind the new one while a side's edge is
/// dragged.
struct MobileLayoutFoldingPiece<Full: View, Folded: View>: View {
    // MARK: - Variables

    let fullWidth: CGFloat
    var fillsRow = false
    @ViewBuilder let full: Full
    @ViewBuilder let folded: Folded

    // MARK: - Actions - Drawing

    var body: some View {
        GeometryReader { room in
            ZStack {
                // A row's shares come rounded to the screen's pixels.
                if room.size.width > fullWidth - 1 {
                    full
                        .frame(width: fillsRow ? room.size.width : fullWidth)
                        .transition(.identity)
                } else {
                    folded
                        .transition(.identity)
                }
            }
            .frame(width: room.size.width, height: room.size.height)
        }
        .frame(minWidth: MobileLayoutButtonLook.size.width, maxWidth: fillsRow ? .infinity : fullWidth)
        .frame(height: MobileLayoutRow.height)
    }
}
