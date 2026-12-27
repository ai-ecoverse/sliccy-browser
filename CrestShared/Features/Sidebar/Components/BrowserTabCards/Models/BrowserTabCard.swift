import SwiftUI

/// One card of a Space's open tabs, as large as it draws: a head with an icon
/// and a name, over a picture that hangs below it. A pile covers all but the
/// top of a card with the next one, so a card can be taller than the part of
/// it that shows.
struct BrowserTabCard: Equatable, Sendable {
    // MARK: - Static Variables

    /// How round a card's corners are, unless its look draws it larger.
    static let cornerRadius: CGFloat = 16
    /// How wide the ring around the shown tab's card is, all of it outside the
    /// card.
    static let ringWidth: CGFloat = 2.5
    /// How far the shade under the next card of a pile takes to come in, and
    /// how much of that lies below the card's upper edge.
    static let shadeReach: CGFloat = 18
    static let shadeOverlap: CGFloat = 6
    /// How large a tab's icon draws on a card that has no picture.
    static let blankIconSize: CGFloat = 40
    /// How far under the head the blur behind it takes to clear.
    static let headFade: CGFloat = 24
    /// How much of the ground lies over the page behind the head.
    static let veilOpacity: CGFloat = 0.3
    /// Where a head's icon starts.
    static let headLeadingInset: CGFloat = 11
    /// The narrowest a card may be and still show a tab's icon beside its name.
    /// On a narrower one, as in a group open in a narrow sidebar, the name has
    /// the room.
    private static let leastWidthForIcon: CGFloat = 120
    private static let headLeadingInsetWithoutIcon: CGFloat = 3

    // MARK: - Variables

    let width: CGFloat
    /// The least a head takes. It is a tab row's height, so it grows with the
    /// person's text and tab sizes.
    let headHeight: CGFloat
    /// The whole card's height.
    let faceHeight: CGFloat
    /// The height the card takes in its list: all of it, or the strip that
    /// shows above the next card of a pile.
    let shownHeight: CGFloat
    /// How many points a name is larger than a row's, or smaller where it is
    /// negative.
    let titleSizeStep: CGFloat
    var cornerRadius = BrowserTabCard.cornerRadius

    var pictureSize: CGSize { CGSize(width: width, height: faceHeight - headHeight) }
    /// Whether the next card of a pile covers part of this one.
    var isCovered: Bool { shownHeight < faceHeight }

    /// The card with nothing over it, as above its menu.
    var whole: BrowserTabCard {
        BrowserTabCard(
            width: width, headHeight: headHeight, faceHeight: faceHeight, shownHeight: faceHeight,
            titleSizeStep: titleSizeStep, cornerRadius: cornerRadius)
    }

    /// A tab's row as the head of this card draws it.
    var headMetrics: BrowserSidebarTabRowMetrics {
        let showsIcon = width >= Self.leastWidthForIcon
        return BrowserSidebarTabRowMetrics(
            contentSpacing: 0,
            contentLeadingInset: showsIcon ? Self.headLeadingInset : Self.headLeadingInsetWithoutIcon,
            contentTrailingInset: 0,
            faviconSlot: showsIcon ? .touch : .hidden,
            fillsRowHeight: false,
            titleSizeStep: titleSizeStep,
            shownTitleWeight: .semibold,
            restingTitleWeight: .semibold)
    }

    // MARK: - Actions - Colors

    /// What a card stands on: paper, or near black on a dark card, whatever
    /// the Space's colors are.
    static func ground(in scheme: ColorScheme) -> Color {
        scheme == .dark ? DesignBrandTheme.canvas.dark.color : DesignBrandTheme.surface.light.color
    }

    /// The color a Space's cards mark the shown tab with, as its rows do: the
    /// color the person chose for tabs, or the Space's own.
    @MainActor
    static func accent(of space: SpaceModel, shownAs presentation: SidebarSpacePresentation?) -> Color {
        (BrowserDeviceAppearanceStore.shared.tabs.color ?? presentation?.accent ?? space.settings.paint.primary).color
    }
}
