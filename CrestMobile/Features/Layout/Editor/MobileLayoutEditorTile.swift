import SwiftUI

/// One piece the layout can still take: carried from the tray to where it goes,
/// or added with a tap.
struct MobileLayoutEditorTile: View {
    // MARK: - Static Variables

    private static let plate = CGSize(width: 64, height: 46)
    private static let plateOpacity = 0.07

    // MARK: - Variables

    let piece: TouchLayoutPiece
    let session: MobileLayoutEditorSession
    let ground: MobileLayoutGround

    /// Where the plate is, as the system reports it. No drawing reads it.
    @State private var frame = CGRect.zero

    // MARK: - Actions - Drawing

    var body: some View {
        VStack(spacing: CrestSpacing.extraSmall + CrestSpacing.extraExtraSmall) {
            Image(systemName: piece.symbol)
                .font(.system(size: 20, weight: .medium))
                .frame(width: Self.plate.width, height: Self.plate.height)
                .background(
                    .primary.opacity(Self.plateOpacity),
                    in: .rect(cornerRadius: MobileLayoutPieceEditing.cornerRadius, style: .continuous)
                )
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .global)
                } action: {
                    frame = $0
                }
            Text(piece.title)
                .font(.caption)
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
        .onTapGesture { session.add(piece) }
        .gesture(
            MobileLayoutCarry(
                lift: { session.lift(piece, from: ground.reading(frame), at: ground.reading($0)) },
                move: { session.carry(to: ground.reading($0)) }, drop: session.drop, cancel: session.cancel)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Add \(String(localized: piece.title))"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { session.add(piece) }
    }
}
