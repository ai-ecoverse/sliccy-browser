import SwiftUI

/// A Space's open tabs as cards, in the order the core lists them. A tab, a
/// Split View and a tab group are each one card of the same size, as every
/// app and folder is one icon on a Home Screen.
///
/// A grid, a pile and a line all make their cards as they scroll into view.
/// Every card is as tall as the next, so the places of those not made yet are
/// right and the list settles in one pass.
struct BrowserOpenTabCards: View {
    // MARK: - Variables

    let list: SidebarListModel
    let context: BrowserSidebarListContext
    let cards: BrowserOpenTabsCards

    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction: BrowserSidebarInteractionState?

    // MARK: - Actions - Presentation

    var body: some View {
        let items = BrowserSidebarListItem.items(of: list, in: context.space)
        Group {
            if cards.movesSideways {
                BrowserOpenTabDeck(items: items, context: context, cards: cards)
            } else {
                column(of: items)
            }
        }
        .frame(maxWidth: .infinity)
        .crestCollectionMotion(ids: items.map(\.collectionMotionID))
        .environment(\.browserInteractionCapabilities, context.capabilities)
        // Another look takes this one's place in one step, so no tab ever has
        // two cards for its page to zoom out of.
        .id(cards.look)
        .transition(.identity)
    }

    /// The cards that follow one another down the list.
    private func column(of items: [BrowserSidebarListItem]) -> some View {
        Group {
            if cards.piles {
                pile(of: items)
            } else {
                grid(of: items)
            }
        }
        .padding(.top, items.isEmpty ? 0 : CrestSpacing.small)
        .padding(.bottom, items.isEmpty ? 0 : BrowserOpenTabsCards.gap)
    }

    /// The grid, which is the place a drag aims at too: the core lays the
    /// cards out in its frame, so nothing else may stand inside it.
    private func grid(of items: [BrowserSidebarListItem]) -> some View {
        LazyVGrid(
            columns: Array(
                repeating: GridItem(.fixed(cards.cardWidth), spacing: cards.spacing),
                count: cards.columnCount),
            spacing: cards.spacing
        ) {
            ForEach(items) { item in
                BrowserSidebarListRow(item: item, context: context)
                    .equatable()
                    .environment(\.browserTabCard, cards.card(isLast: true))
            }
        }
        .frame(width: cards.width)
        .modifier(BrowserOpenTabCardsDrop(items: items, space: context.space, cards: cards))
    }

    /// The pile, each card over the one before it. A tab's card swiped left
    /// closes the tab, and the Space stays. The pile keeps its whole height
    /// while its cards are still being made, except while a drag opens a gap
    /// in it.
    private func pile(of items: [BrowserSidebarListItem]) -> some View {
        let isOpening = sidebarInteraction?.sidebarReorderState.picture.isLayoutActive == true
        let last = items.last?.id
        return LazyVStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                BrowserSidebarListRow(item: item, context: context)
                    .equatable()
                    .environment(\.browserTabCard, cards.card(isLast: item.id == last))
                    .modifier(
                        BrowserTabCardFlick(
                            tabID: item.isTabRow ? item.firstTabID : nil, context: context, direction: .left,
                            length: cards.cardWidth)
                    )
                    .zIndex(Double(index))
            }
        }
        .frame(width: cards.cardWidth)
        .frame(height: isOpening ? nil : cards.pileHeight(of: items.count), alignment: .top)
    }
}

extension BrowserOpenTabCards: @MainActor Equatable {
    /// Cards are equal when they stand the same list the same way, as SwiftUI
    /// compares a view's inputs, so a section that redraws leaves them alone.
    static func == (lhs: BrowserOpenTabCards, rhs: BrowserOpenTabCards) -> Bool {
        lhs.list === rhs.list && lhs.context == rhs.context && lhs.cards == rhs.cards
    }
}

/// Has a drag move among the cards of a grid or a line, as the core lays them
/// out in it. One that was cleared keeps the room of its first card for it,
/// right under the New Tab row.
struct BrowserOpenTabCardsDrop: ViewModifier {
    let items: [BrowserSidebarListItem]
    let space: SpaceModel
    let cards: BrowserOpenTabsCards

    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction: BrowserSidebarInteractionState?

    func body(content: Content) -> some View {
        if let state = sidebarInteraction?.sidebarReorderState, let tiles = cards.carryTiles {
            content.browserSidebarReorderCards(
                items, in: .tabs(placement: .current, folderID: nil), of: BrowserSpaceRuntimeAssignment(space: space),
                state: state, arrangement: cards.carry, tiles: tiles)
        } else {
            content
        }
    }
}
