import SwiftUI

/// The button at the picked piece's leading corner that takes it out of the layout.
/// Nothing shows it on a piece every layout keeps.
struct MobileLayoutRemoveBadge: View {
    // MARK: - Static Variables

    private static let diameter: CGFloat = 24

    // MARK: - Variables

    let session: MobileLayoutEditorSession
    let ground: MobileLayoutGround

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.spaceChromeAccent) private var spaceAccent

    // MARK: - Actions - Drawing

    var body: some View {
        if let place = Self.place(in: session), let corner = Self.corner(in: session, on: ground) {
            badge(of: place.piece)
                .position(corner)
                .animation(CrestMotion.dragReorder.unlessReducingMotion(reduceMotion), value: corner)
                .transition(
                    .scale(scale: CrestMotion.entranceScale, anchor: ground.anchor(at: corner)).combined(with: .opacity)
                )
                .id(place.piece.id)
        }
    }

    private func badge(of piece: LayoutPiece) -> some View {
        let accent = spaceAccent ?? CrestBrandTheme.accent
        // A tap rather than a button, which would still act once a finger that
        // came down beside it had dragged the piece's grabber away.
        return Image(systemName: "minus")
            .font(CrestTypography.compactControlGlyph)
            .foregroundStyle(accent.perceptualForeground(in: colorScheme))
            .frame(width: Self.diameter, height: Self.diameter)
            .background(accent, in: .circle)
            .frame(width: CrestLayout.touchHitTarget, height: CrestLayout.touchHitTarget)
            .contentShape(.circle)
            .onTapGesture { session.remove(piece.id) }
            .allowsHitTesting(session.hold == nil)
            .accessibilityElement()
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { session.remove(piece.id) }
            .accessibilityLabel(Text("Remove \(String(localized: MobileLayoutPieceSummary(piece).title))"))
    }

    // MARK: - Actions - Placing

    /// Whether a touch at `point` means the badge.
    static func isPressed(at point: CGPoint, in session: MobileLayoutEditorSession, on ground: MobileLayoutGround)
        -> Bool
    {
        corner(in: session, on: ground).map {
            hypot($0.x - point.x, $0.y - point.y) <= CrestLayout.touchHitTarget / 2
        } ?? false
    }

    private static func place(in session: MobileLayoutEditorSession) -> MobileLayoutMap.Place? {
        session.carried == nil ? session.picked.flatMap { $0.piece.kind.isRequiredByTouch ? nil : $0 } : nil
    }

    /// The piece's leading corner, away from the edges that size it: the top
    /// one, or the bottom one of a piece so close to the top of the display
    /// that the system would take the touch.
    private static func corner(in session: MobileLayoutEditorSession, on ground: MobileLayoutGround) -> CGPoint? {
        guard let place = place(in: session),
            let frame = ground.frame(among: session.pickedFrames, along: place.edge)
        else { return nil }
        let (inset, reach) = (diameter / 4, CrestLayout.touchHitTarget / 2)
        let top = frame.minY + inset
        return CGPoint(
            x: max(frame.minX + inset, reach),
            y: top >= reach ? top : min(frame.maxY - inset, ground.size.height - reach))
    }
}
