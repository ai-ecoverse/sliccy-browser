import SwiftUI

/// Takes one card of an open tab group between its place in the panel and the
/// small picture of its tab on the group's card. The card's own picture lies
/// over the small one there, and its head unrolls above the picture on the
/// way.
struct MobileOpenFolderCardFlight: ViewModifier {
    // MARK: - Variables

    /// Whether the group is open, with the card in its place.
    let isOpen: Bool
    /// The small picture, or nil for a group that opens and closes in place.
    let picture: CGRect?
    /// Whether the group's card shows that picture. Another tab's card comes
    /// out of the last one as it appears.
    let showsPicture: Bool
    /// The card's place in the panel.
    let rest: CGRect
    let headHeight: CGFloat

    private var scale: CGFloat {
        guard let picture, rest.width > 0 else { return 1 }
        return picture.width / rest.width
    }

    /// How far the card stands from its place with its picture on the small
    /// one. It shrinks about its middle, which half a head parts from the
    /// picture's.
    private var offset: CGSize {
        guard let picture else { return .zero }
        return CGSize(
            width: picture.midX - rest.midX, height: picture.midY - headHeight / 2 * scale - rest.midY)
    }

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        let isAway = !isOpen && picture != nil
        content
            .clipShape(
                MobileOpenFolderCardShape(
                    progress: isAway ? 0 : 1, headHeight: headHeight,
                    pictureCornerRadius: BrowserFolderCardPlateLayout.cornerRadius / max(scale, .ulpOfOne))
            )
            .scaleEffect(isAway ? scale : 1)
            .offset(isAway ? offset : .zero)
            .opacity(isAway && !showsPicture ? 0 : 1)
    }
}

/// What shows of a card on its way between a small picture and its place: its
/// picture alone at first, then more and more of its head, its ring and its
/// shadow. A card in its place is not cut at all, as a drag moves it aside.
private struct MobileOpenFolderCardShape: Shape {
    // MARK: - Static Variables

    /// How far outside a card its ring and its shadow are drawn.
    private static let reach: CGFloat = 32
    /// How far outside its place a drag can move a card.
    private static let openReach: CGFloat = 4000

    // MARK: - Variables

    /// How far the card has come, from 0 as a small picture to 1 in its place.
    var progress: CGFloat
    let headHeight: CGFloat
    let pictureCornerRadius: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    // MARK: - Actions - Drawing

    func path(in rect: CGRect) -> Path {
        guard progress < 1 else { return Path(rect.insetBy(dx: -Self.openReach, dy: -Self.openReach)) }
        let progress = max(progress, 0)
        let hiddenHead = headHeight * (1 - progress)
        let reach = Self.reach * progress
        let shown = CGRect(
            x: rect.minX, y: rect.minY + hiddenHead, width: rect.width, height: rect.height - hiddenHead)
        let cornerRadius = pictureCornerRadius + (BrowserTabCard.cornerRadius - pictureCornerRadius) * progress
        return Path(
            roundedRect: shown.insetBy(dx: -reach, dy: -reach), cornerRadius: cornerRadius + reach, style: .continuous)
    }
}
