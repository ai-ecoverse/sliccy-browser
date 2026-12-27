import SwiftUI

/// What a cell of the layout editor's canvas draws for one piece: the piece
/// as it stands where it is placed, on the Space's colors, standing for its
/// control rather than acting. The cell draws the plate under it, and the
/// canvas takes every press over it, so the piece answers the pointer as
/// one. A group's buttons draw on cells of their own, so the group itself
/// draws only the plus where a first one goes, which its cell outlines.
struct BrowserLayoutEditorPieceContent: View {
    // MARK: - Variables

    let piece: LayoutPiece
    /// Whether the piece is a button of a group.
    var isMember = false
    let form: BrowserLayoutPieceForm
    /// The columns of the row the piece stands across, nil anywhere else.
    let line: BrowserLayoutGrid?
    /// How many of a bar's rows the piece stands across.
    let lines: Int
    /// The band the piece stands in.
    let band: BrowserLayoutBand
    /// The size the piece lays itself out at, scaled down whole to fit the
    /// cell, as a picture of it carried under the pointer is; nil, the
    /// cell's own size.
    var laidOut: CGSize?
    /// The buttons carried out of or into a field, which it leaves a gap for.
    /// Handed in, so the piece draws again the moment they change.
    var carried: Set<UUID> = []
    /// What the piece draws from, outside the editor's own editing.
    let context: BrowserLayoutPieceContext
    let session: BrowserLayoutEditorSession
    /// The environment SwiftUI gave the canvas.
    let environment: EnvironmentValues

    /// Whether the piece is one button.
    private var isButton: Bool { piece.actions != nil && !piece.isGroup }

    // MARK: - Actions - Presentation

    var body: some View {
        drawn
            .allowsHitTesting(false)
            .environment(\.browserLayoutIsPicture, true)
            .environment(\.browserLayoutCarried, carried)
            .modifier(
                SpaceForegroundBlend(
                    spaces: context.sidebar.availableSpaces, selectedSpaceID: context.model.browser.selectedSpaceID)
            )
            .modifier(
                SpacePagerColorScheme(spaces: context.sidebar.availableSpaces, shown: context.model.browser.shownSpace)
            )
            .modifier(BrowserLayoutEditorPieceAccessibility(piece: piece, isMember: isMember, session: session))
            .environment(\.self, environment)
    }

    @ViewBuilder private var drawn: some View {
        if piece.isGroup {
            BrowserLayoutEditorGroupMark()
        } else {
            GeometryReader { proxy in
                if isSqueezed(to: proxy.size.width) {
                    Image(systemName: piece.part.symbol)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                } else {
                    placed(in: proxy.size)
                }
            }
        }
    }

    /// The piece as it stands in a cell `room` large.
    private func placed(in room: CGSize) -> some View {
        let size = laidOut ?? room
        let scale = min(1, room.width / max(size.width, 1), room.height / max(size.height, 1))
        return BrowserLayoutPieceView(piece: piece, form: form, context: context)
            .frame(width: size.width, height: size.height)
            // The cell is as wide as the piece's columns where it stands.
            .environment(\.browserLayoutGrid, grid(across: size.width))
            .environment(\.browserLayoutSpansRows, form.isAcross && lines > 1)
            .environment(\.browserLayoutBand, band)
            .scaleEffect(scale)
            .modifier(
                BrowserLayoutEditorButtonFit(
                    size: room, hides: isButton && piece.hides, scale: fit(in: room)))
    }

    // MARK: - Actions - Measuring

    /// Whether the piece's row holds more than the window would show, which
    /// leaves the piece no more than `width`, too narrow for what it draws, so
    /// its symbol stands for it.
    private func isSqueezed(to width: CGFloat) -> Bool {
        laidOut == nil && !isButton && form.isAcross && width < BrowserLayoutPlan.leastWidth(of: piece.kind) - 0.5
    }

    /// How much smaller a button draws in a cell `size` large.
    private func fit(in size: CGSize) -> CGFloat {
        isButton ? BrowserLayoutEditorButtonFit.scale(of: size, hides: piece.hides) : 1
    }

    /// The columns a control's cell `width` wide stands on, measured from
    /// the cell; for any other piece across a row, the row's own, so pins
    /// there take the cells the piece is given; a standard sidebar's
    /// elsewhere.
    private func grid(across width: CGFloat) -> BrowserLayoutGrid {
        guard form.isAcross, let columns = piece.controlColumns else { return line ?? .standard }
        return BrowserLayoutGrid(piece: width, across: columns)
    }
}

/// What VoiceOver reads of a piece on the canvas and may do with it: a piece
/// moves along its row or to another edge, and a button of a group among the
/// others or out of it.
private struct BrowserLayoutEditorPieceAccessibility: ViewModifier {
    // MARK: - Variables

    let piece: LayoutPiece
    let isMember: Bool
    let session: BrowserLayoutEditorSession

    private var isPicked: Bool {
        guard !isMember else { return session.selection != nil && session.button == piece.id }
        return session.selection == piece.id && session.pickedButton(in: piece) == nil
    }

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        let element =
            content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(piece.title))
            .accessibilityValue(piece.hides ? Text(LayoutPieceSetting.hidesButton.title) : Text(""))
            .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { session.pick(piece.id) }
        if isMember {
            element
                .accessibilityAction(named: Text("Move Earlier")) { session.reorder(piece.id, by: -1) }
                .accessibilityAction(named: Text("Move Later")) { session.reorder(piece.id, by: 1) }
                .accessibilityAction(named: Text("Take Out of Group")) { session.takeOut(piece.id) }
                .accessibilityAction(named: Text("Remove")) { session.remove(id: piece.id) }
        } else {
            element
                .accessibilityActions {
                    ForEach(LayoutEdge.all, id: \.tag) { edge in
                        Button("Move to \(Text(edge.seen.title))") { session.move(piece, to: edge) }
                    }
                }
                .accessibilityAction(named: Text("Move Earlier")) { session.step(piece, backwards: true) }
                .accessibilityAction(named: Text("Move Later")) { session.step(piece, backwards: false) }
                .accessibilityAction(named: Text("Remove")) { session.remove(piece) }
        }
    }
}
