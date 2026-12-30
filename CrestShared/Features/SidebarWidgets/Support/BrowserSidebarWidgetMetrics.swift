import SwiftUI

/// The drawn geometry of a widget's compact face and how its controls come
/// into view, resolved once per shell rather than spelled out by the face.
///
/// A pointer shell draws one field-tall capsule whose controls wait for the
/// pointer. A touch shell draws a taller row whose controls always stand
/// there, since a finger can't ask for them, and stacks the rows as it does
/// the cards, so a drag flips between them.
struct BrowserSidebarWidgetMetrics: Equatable, Sendable {
    // MARK: - Static Variables

    /// How far a pointer shell's artwork and controls stand in from the
    /// face's edges.
    private static let pointerInset: CGFloat = 4
    private static let pointerContentHeight = CGFloat(WidgetLook.compact.points) - 2 * pointerInset

    /// A pointer shell: the height of a layout field, with every control over
    /// the title's end while the pointer is on the face.
    static let pointer = BrowserSidebarWidgetMetrics(
        height: CGFloat(WidgetLook.compact.points),
        growsWithText: false,
        artworkSize: pointerContentHeight,
        leadingInset: pointerInset,
        trailingInset: pointerInset,
        artworkSpacing: CrestSpacing.small,
        controlSpacing: CrestSpacing.small,
        cornerRadius: 10,
        controlSize: CGSize(width: pointerContentHeight, height: pointerContentHeight),
        titleFont: .callout.weight(.medium),
        detailFont: CrestTypography.compactMetadata,
        controlFont: .body,
        chevronFont: .body,
        keepsControlsShown: false,
        offersTrackSteps: true,
        stacksFaces: false
    )

    /// A touch shell: a row with touch targets for play and the chevron, which
    /// hold the trailing edge clear of the deck's page dots. The other
    /// controls stay on the card.
    static let touch = BrowserSidebarWidgetMetrics(
        height: 48,
        growsWithText: true,
        artworkSize: 36,
        leadingInset: 6,
        trailingInset: CrestSpacing.small,
        artworkSpacing: BrowserSidebarWidgetDeckStyle.contentSpacing,
        controlSpacing: 0,
        cornerRadius: nil,
        controlSize: CGSize(width: CrestLayout.touchHitTarget, height: CrestLayout.touchHitTarget),
        titleFont: .subheadline.weight(.semibold),
        detailFont: CrestTypography.metadata,
        controlFont: CrestTypography.touchControlGlyph,
        chevronFont: CrestTypography.compactControlGlyph,
        keepsControlsShown: true,
        offersTrackSteps: false,
        stacksFaces: true
    )

    // MARK: - Variables

    /// The face's height, read together with `growsWithText`.
    let height: CGFloat
    /// Whether `height` is a floor the face grows past at larger text sizes,
    /// rather than the one height that lines it up with the layout's fields.
    let growsWithText: Bool
    let artworkSize: CGFloat
    let leadingInset: CGFloat
    let trailingInset: CGFloat
    /// The gap between the artwork and the title.
    let artworkSpacing: CGFloat
    /// The gap between the title and the controls, and between one control
    /// and the next.
    let controlSpacing: CGFloat
    /// The face's own corners, or nil to be cornered as a card is.
    let cornerRadius: CGFloat?
    /// The hit target each control claims.
    let controlSize: CGSize
    let titleFont: Font
    /// The font of the playing tab's title.
    let detailFont: Font
    /// The font of the player's glyphs.
    let controlFont: Font
    /// The font of the chevron that opens the card.
    let chevronFont: Font
    /// Whether a widget's controls, and the chevron that changes the deck's
    /// look, stay on screen regardless of hover, on a card too.
    let keepsControlsShown: Bool
    /// Whether the compact face offers the tracks before and after this one.
    let offersTrackSteps: Bool
    /// Whether the compact faces stand in the deck one behind another, to be
    /// dragged between as the cards are, rather than the front one alone.
    let stacksFaces: Bool

    /// The face's outline.
    @MainActor
    var shape: RoundedRectangle {
        guard let cornerRadius else { return BrowserSidebarWidgetDeckStyle.cardShape }
        return RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    // MARK: - Actions - Controls

    /// Whether a widget's controls show while the pointer is over it or not.
    func showsControls(isHovering: Bool) -> Bool {
        keepsControlsShown || isHovering
    }
}
