import SwiftUI

/// Gives a Deck the sideways drags that start on it. While a finger moves its
/// cards the Space pager around it holds still, at the first and the last card
/// too, and every other sideways drag over the list still changes Space.
struct BrowserOpenTabDeckTouch: ViewModifier {
    /// The Deck, by its scroll region.
    let scrollRegionID: UUID

    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction: BrowserSidebarInteractionState?

    func body(content: Content) -> some View {
        content
            // The pager that holds still turns off all scrolling inside it,
            // this Deck's included, which only a lifted card may do.
            .environment(\.isScrollEnabled, sidebarInteraction?.sidebarReorderState.hasLiftInFlight != true)
            .onScrollPhaseChange { _, phase in
                if phase == .tracking { sidebarInteraction?.forgetRowMenu() }
                if phase == .interacting {
                    sidebarInteraction?.beginMovingCards(in: scrollRegionID)
                } else {
                    sidebarInteraction?.endMovingCards(in: scrollRegionID)
                }
            }
            .onDisappear { sidebarInteraction?.endMovingCards(in: scrollRegionID) }
    }
}
