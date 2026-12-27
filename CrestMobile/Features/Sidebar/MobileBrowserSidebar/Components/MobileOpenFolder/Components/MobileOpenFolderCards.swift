import SwiftUI

/// What an open tab group holds, as cards in the order the core lists them:
/// the group's own list, laid out as the Space's open tabs are in a grid, and
/// a place a drag moves among as it does there.
struct MobileOpenFolderCards: View {
    // MARK: - Variables

    let items: [BrowserSidebarListItem]
    let folder: FolderStateModel
    let context: BrowserSidebarListContext
    let layout: MobileOpenFolderLayout
    /// What the cards come out of, or nil for a group that opens in place.
    let passage: MobileOpenFolderPassage?
    let isOpen: Bool
    /// How far the panel is scrolled as the cards start on their way.
    let scrollOffset: CGFloat

    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction
    @Environment(\.mobileFoldShowsCards) private var foldShowsCards

    // MARK: - Actions - Presentation

    var body: some View {
        LazyVGrid(
            columns: Array(
                repeating: GridItem(.fixed(layout.cards.cardWidth), spacing: layout.cards.spacing),
                count: layout.cards.columnCount),
            spacing: layout.cards.spacing
        ) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                BrowserSidebarListRow(item: item, context: context)
                    .equatable()
                    .environment(\.browserTabCard, layout.card)
                    .modifier(
                        BrowserTabCardFlick(
                            tabID: flickDirection != nil && item.isTabRow ? item.firstTabID : nil, context: context,
                            direction: flickDirection ?? .up,
                            length: flickDirection == .left ? layout.card.width : layout.card.faceHeight)
                    )
                    .modifier(flight(at: index))
            }
        }
        .frame(width: layout.cards.width)
        .modifier(
            MobileOpenFolderCardsDrop(
                items: items, folder: folder, space: context.space, cards: layout.cards,
                state: sidebarInteraction.sidebarReorderState, isActive: isOpen)
        )
        .crestCollectionMotion(ids: items.map(\.collectionMotionID))
        .environment(\.browserInteractionCapabilities, context.capabilities)
        .environment(\.browserOpenTabsCards, layout.cards)
    }

    /// The way a swipe closes a tab's card in the list the group stands over,
    /// which holds in the group too, or nil where no swipe does.
    private var flickDirection: BrowserTabCardFlick.Direction? {
        guard !foldShowsCards else { return nil }
        let look = BrowserDeviceAppearanceStore.shared.openTabsLook
        return look.movesSideways ? .up : look == .stack ? .left : nil
    }

    /// The way of the card at `index` from its small picture. The group's card
    /// shows the same cards in the same order.
    private func flight(at index: Int) -> MobileOpenFolderCardFlight {
        MobileOpenFolderCardFlight(
            isOpen: isOpen, picture: passage?.picture(at: index),
            showsPicture: passage?.showsPicture(at: index) ?? true,
            rest: layout.cardFrame(at: index, scrolledBy: scrollOffset), headHeight: layout.card.headHeight)
    }
}

/// Has a drag move among the group's cards while the group is open.
private struct MobileOpenFolderCardsDrop: ViewModifier {
    let items: [BrowserSidebarListItem]
    let folder: FolderStateModel
    let space: SpaceModel
    let cards: BrowserOpenTabsCards
    let state: BrowserSidebarReorderState
    let isActive: Bool

    func body(content: Content) -> some View {
        if let tiles = cards.carryTiles {
            content.browserSidebarReorderCards(
                items, in: .tabs(placement: folder.location, folderID: folder.id),
                of: BrowserSpaceRuntimeAssignment(space: space), state: state, arrangement: cards.carry, tiles: tiles,
                isActive: isActive)
        } else {
            content
        }
    }
}
