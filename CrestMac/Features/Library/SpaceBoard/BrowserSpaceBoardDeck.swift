import SwiftUI

/// What the Space manager's cards read as its stage lays them out: what
/// every card draws its Space with, the Spaces by their identifiers, and the
/// groups' cards as the board lays them out now. The stage keeps it, and
/// each card's hosting view reads it, so a change reaches only the cards
/// that read what changed.
@Observable
@MainActor
final class BrowserSpaceBoardDeck {
    // MARK: - Variables

    /// What every card draws its Space with, once the board knows its size.
    var context: BrowserSpaceBoardContext?
    var spaces: [UUID: SpaceModel] = [:]
    var trays: BrowserSpaceBoardTrays?
    /// The part of the board the cards show through, which the sidebar's
    /// drag clips their rows and columns to, as a sidebar's pager does its
    /// pages: a card scrolled out of view takes no drop.
    let dropViewportID: UUID

    // MARK: - Initializers

    init(dropViewportID: UUID) {
        self.dropViewportID = dropViewportID
    }
}

/// A Space's card as its hosting view on the stage draws it, standing in
/// from the hosting view's edges by `outset`, room for its shadow.
struct BrowserSpaceBoardCardRoot: View {
    let spaceID: UUID
    let deck: BrowserSpaceBoardDeck
    let outset: CGFloat

    var body: some View {
        if let context = deck.context, let space = deck.spaces[spaceID] {
            BrowserSpaceBoardCard(space: space, context: context)
                .environment(\.browserSidebarDropViewportID, deck.dropViewportID)
                .padding(outset)
        }
    }
}

/// The card that adds a Space, as its hosting view on the stage draws it.
struct BrowserSpaceBoardNewSpaceCardRoot: View {
    let deck: BrowserSpaceBoardDeck
    let outset: CGFloat

    var body: some View {
        if let context = deck.context {
            BrowserSpaceBoardNewSpaceCard(size: context.cardSize, addSpace: context.actions.addSpace)
                .padding(outset)
        }
    }
}

/// The card under a group's cards, as its hosting view on the stage draws
/// it: at its leading end, with room past it to grow by a card.
struct BrowserSpaceBoardTrayRoot: View {
    let primaryID: UUID
    let deck: BrowserSpaceBoardDeck
    let outset: CGFloat

    var body: some View {
        if let context = deck.context, let trays = deck.trays, let space = deck.spaces[primaryID],
            let members = trays.members(underPrimary: primaryID)
        {
            BrowserSpaceBoardGroupTray(
                space: space, members: members, strain: trays.strain(underPrimary: primaryID, drag: context.drag),
                stride: context.stride, cardSize: context.cardSize
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(outset)
        }
    }
}

/// The Space manager's ground: Settings' canvas, in the window's own
/// appearance.
struct BrowserSpaceManagerCanvas: View {
    var body: some View {
        CrestBrandTheme.canvas
            .modifier(BrowserSpaceBoardWindowScheme())
            .accessibilityHidden(true)
    }
}

/// Content standing in from its hosting view's edges by `outset`, room for
/// its shadow.
struct BrowserSpaceManagerOutset<Content: View>: View {
    let content: Content
    let outset: CGFloat

    var body: some View {
        content.padding(outset)
    }
}

/// Reads where the board shows its cards in the window, which the sidebar's
/// drag clips the cards' rows to and the board's drag scrolls at the edges
/// of.
struct BrowserSpaceBoardViewportProbe: View {
    let drag: BrowserSpaceBoardDrag
    let id: UUID

    var body: some View {
        Color.clear
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: BrowserSidebarReorderSpace.globalSpace)
            } action: { [geometry = drag.rows.sidebarReorderState.geometry] frame in
                geometry.register(sidebarViewport: frame, for: id)
                drag.viewport = frame
            }
            .accessibilityHidden(true)
    }
}

/// The card under a group of Spaces, behind its primary's card and every
/// Sub-Space's after it: drawn in the primary's own colours, as its card is,
/// standing out past the group's cards by the same padding on every side,
/// its corners following theirs. It shows why the group moves as one when
/// its primary is carried, carried along with the primary's card. A rim in
/// the primary's colour shows as a carried Sub-Space is pulled past it, and
/// it draws in to the rest once the Sub-Space comes out.
struct BrowserSpaceBoardGroupTray: View {
    /// The group's primary.
    let space: SpaceModel
    /// How many cards it lies under.
    let members: Int
    /// How far a carried Sub-Space is pulled past the group, from 0 to 1.
    let strain: CGFloat
    let stride: CGFloat
    let cardSize: CGSize

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let padding = BrowserSpaceBoardMetrics.groupTrayPadding
        let shape = RoundedRectangle(
            cornerRadius: BrowserSidebarPresentation.floatingCardCornerRadius + padding, style: .continuous)
        BrowserFloatingSidebarCardBackground(space: space)
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(space.settings.paint.primary.color.opacity(strain), lineWidth: 2)
            }
            .background {
                if !reduceTransparency {
                    shape.fill(CrestColor.windowBackground).padding(1).crestElevation(.floatingSidebar, scale: 1)
                }
            }
            .frame(
                width: CGFloat(members) * stride - BrowserSpaceBoardMetrics.gap + 2 * padding,
                height: cardSize.height + 2 * padding
            )
            .animation(CrestMotion.collection.unlessReducingMotion(reduceMotion), value: members)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Which cards lie on a group's card, as the board lays them out now: every
/// group of more than one Space, less a carried Sub-Space that came out of
/// it, and with a carried Space that stands among its cards to join it. A
/// group's card lies behind its primary's card, so each Sub-Space's card
/// stacks just above its primary's and lies on it.
struct BrowserSpaceBoardTrays: Equatable {
    /// The groups as they stand, each primary first.
    private let groups: [[UUID]]
    /// Where each Space stands in the order the board lays out.
    private let places: [UUID: Int]
    /// The primary of the group the carried card is still in, or nil.
    private let holding: UUID?
    /// The primary of the group the carried Space would join, or nil.
    private let joining: UUID?

    init(groups: [[UUID]], aim: SpaceCardAim?, order: [UUID]) {
        let carried = aim?.carried.first
        self.groups = groups.map { group in
            guard let aim, let carried else { return group }
            if group.first == aim.joins { return group + [carried] }
            return aim.isOut ? group.filter { $0 != carried } : group
        }
        places = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        holding = carried.flatMap { carried in
            aim?.isOut == true ? nil : groups.first { $0.contains(carried) }?.first
        }
        joining = aim?.joins
    }

    /// How many cards lie on the group's card behind `spaceID`, its own
    /// included, or nil when `spaceID` is no primary of a group of more.
    func members(underPrimary spaceID: UUID) -> Int? {
        guard let group = groups.first(where: { $0.first == spaceID }), group.count > 1 else { return nil }
        return group.count
    }

    /// How far a carried Sub-Space is pulled past the group of `spaceID`, or
    /// all the way where a carried Space would join it.
    @MainActor
    func strain(underPrimary spaceID: UUID, drag: BrowserSpaceBoardDrag) -> CGFloat {
        if joining == spaceID { return 1 }
        return holding == spaceID ? drag.groupStrain : 0
    }

    /// Where the card of `spaceID` stacks while it lies in its place: each
    /// card below the one before it, so the first lies on top as the cards
    /// are dealt, and a Sub-Space just above its primary, on its group's
    /// card.
    func restingZIndex(of spaceID: UUID) -> Double {
        let own = Double(places[spaceID] ?? 0)
        guard let group = groups.first(where: { $0.contains(spaceID) }), let primary = group.first,
            primary != spaceID, let place = places[primary]
        else { return -own }
        return -Double(place) + 0.5
    }
}

/// Where each of the Space manager's cards starts as the cards are dealt:
/// stacked just past the board's trailing edge, so each slides in from there
/// to its own place, the nearer places travelling farther. Every card, the
/// one that adds a Space too, is as wide as the window's sidebar.
struct BrowserSpaceBoardDealPath {
    let boardWidth: CGFloat
    let cardWidth: CGFloat

    /// How far the card at `index` starts from its place: wholly past the
    /// edge, its shadow too.
    func distance(forCardAt index: Int) -> CGFloat {
        let slot = BrowserSpaceBoardMetrics.margin + CGFloat(index) * (cardWidth + BrowserSpaceBoardMetrics.gap)
        return max(boardWidth - slot, 0) + BrowserSpaceBoardMetrics.dealClearance
    }
}
