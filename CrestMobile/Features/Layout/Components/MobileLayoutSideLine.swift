import SwiftUI

/// One line of a side: a row of buttons, or a piece on its own. A rail stands
/// a row's buttons one over another.
struct MobileLayoutSideLine: View {
    // MARK: - Variables

    let item: LayoutItem
    let isRail: Bool
    var wearsGlass = false
    let context: MobileLayoutPieceContext

    /// Whether the line is a row of buttons, or one button. Spaces alone in a
    /// row fill it, as they do a line of their own.
    private var isRow: Bool {
        if item.pieces.count == 1, case .spaces = MobileLayoutPieceRole(item.pieces[0]) { return false }
        guard case .layoutPiece(let piece) = item else { return true }
        return piece.standsAsButton
    }

    var body: some View {
        if isRail {
            ForEach(item.pieces) { piece in
                // While the window is being arranged the wells of the pinned
                // and open tabs are as wide as the buttons' beside them.
                line(of: piece, in: .rail)
                    .frame(maxWidth: context.isArranging ? MobileLayoutButtonLook.size.width : nil)
            }
        } else if isRow {
            // A row its last button left takes no room.
            if !item.pieces.isEmpty {
                MobileLayoutRow(
                    id: item.lineID, pieces: item.pieces, form: .row, spacing: MobileLayoutSideLines.spacing,
                    wearsGlass: wearsGlass, context: context
                )
                .padding(.horizontal, MobileLayoutSideLines.inset)
            }
        } else {
            ForEach(item.pieces) { piece in
                line(of: piece, in: .line)
                    .padding(.horizontal, holdsItsOwnInset(piece) ? 0 : MobileLayoutSideLines.inset)
            }
        }
    }

    // MARK: - Actions - Drawing

    private func line(of piece: LayoutPiece, in form: MobileLayoutPieceForm) -> some View {
        MobileLayoutPieceView(piece: piece, form: form, context: context)
            .modifier(MobileLayoutPieceEditing(piece: piece, session: context.model.windowLayout.editing))
    }

    // MARK: - Actions - Reading

    /// Whether the piece holds itself off the side's edges, as the sidebar's
    /// switcher and its deck do. While the window is being arranged the well
    /// behind each stands as far off them as every other.
    private func holdsItsOwnInset(_ piece: LayoutPiece) -> Bool {
        !context.isArranging && (piece.kind == .spaceSwitcher || piece.kind == .widgets)
    }
}
