import SwiftUI

/// The piece in a person's hand, which stays where the finger took hold of it.
struct MobileLayoutCarriedPiece: View {
    // MARK: - Static Variables

    private static let liftedScale: CGFloat = 1.03
    private static let fill = 0.08

    // MARK: - Variables

    let carried: MobileLayoutEditorSession.Carried
    let session: MobileLayoutEditorSession
    let space: SpaceModel?

    // MARK: - Actions - Drawing

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MobileLayoutPieceEditing.cornerRadius, style: .continuous)
        MobileLayoutStandIn(piece: carried.piece)
            .frame(width: carried.size.width, height: carried.size.height)
            .background {
                BrowserWindowAtmosphere(space: space)
                    .overlay { Rectangle().fill(.primary.opacity(Self.fill)) }
                    .clipShape(shape)
            }
            .crestElevation(.liftedPiece)
            .scaleEffect(Self.liftedScale, anchor: carried.grip)
            .position(
                x: session.finger.x + (0.5 - carried.grip.x) * carried.size.width,
                y: session.finger.y + (0.5 - carried.grip.y) * carried.size.height
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
