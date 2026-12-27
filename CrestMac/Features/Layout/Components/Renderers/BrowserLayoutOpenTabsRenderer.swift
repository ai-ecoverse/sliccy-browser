import SwiftUI

/// The shown Space's open tabs, folders and Split Views: a strip of chips
/// across a bar or a row, and down a wide side as the sidebar draws them.
/// While the Space is locked, the room they keep.
struct BrowserLayoutOpenTabsRenderer: BrowserLayoutComponentRenderer {
    // MARK: - Variables

    let slot: BrowserLayoutComponentSlot

    // MARK: - Actions - Presentation

    var body: some View {
        if slot.form != .column {
            // In a strip, each Space in a swipe's view shows its own, and a
            // locked one the room they keep.
            BrowserLayoutTabStrip(pieces: slot.context, form: slot.form)
        } else {
            BrowserLayoutShownSpacePiece(slot: slot)
        }
    }

    // MARK: - Actions - Outside a Piece

    /// Tabs side by side across a row.
    static func rowMark() -> some View {
        HStack(spacing: 1.5) {
            ForEach(0..<3, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 1).fill(.tertiary).frame(height: BrowserLayoutDiagramDot.stroke + 1)
            }
        }
        .frame(minWidth: 10, maxWidth: .infinity)
    }

    /// A list of tabs down the side.
    static func columnMark() -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(0..<4, id: \.self) { index in
                Capsule().fill(.tertiary)
                    .frame(height: BrowserLayoutDiagramDot.stroke)
                    .padding(.trailing, index.isMultiple(of: 2) ? 1 : 5)
            }
        }
    }
}
