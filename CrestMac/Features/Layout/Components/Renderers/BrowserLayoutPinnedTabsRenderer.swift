import SwiftUI

/// The shown Space's pinned tabs: tiles in a line across a bar or a row, or
/// down a rail, and down a wide side as the sidebar draws them.
struct BrowserLayoutPinnedTabsRenderer: BrowserLayoutComponentRenderer {
    // MARK: - Variables

    let slot: BrowserLayoutComponentSlot

    // MARK: - Actions - Presentation

    var body: some View {
        if slot.form != .column {
            // In a line, each Space in a swipe's view shows its own, and
            // a locked one the room they keep.
            BrowserLayoutPinStrip(
                pieces: slot.context, piece: slot.piece, form: slot.form, lines: slot.lines)
        } else {
            BrowserLayoutShownSpacePiece(slot: slot)
        }
    }

    // MARK: - Actions - Outside a Piece

    /// The shown Space's pins, each showing its page.
    static func foldedItem(_ folded: BrowserLayoutFoldedPiece) -> BrowserLayoutPinsMenu {
        BrowserLayoutPinsMenu(folded: folded)
    }

    /// Tiles across the side.
    static func columnMark() -> some View {
        HStack(spacing: 1.5) {
            ForEach(0..<3, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 1).fill(.tertiary).frame(height: 4)
            }
        }
    }
}
