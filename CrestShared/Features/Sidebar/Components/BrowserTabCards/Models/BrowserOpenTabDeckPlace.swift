import CoreGraphics
import Foundation

/// Where a Deck and its line of cards lie in the window, as the registry a
/// drag aims by keeps them. Both change on every scroll frame, so they are
/// kept by reference and nothing redraws for them.
@MainActor
final class BrowserOpenTabDeckPlace {
    // MARK: - Static Variables

    /// How far from the middle of the Deck a card still counts as there.
    private static let tolerance: CGFloat = 1

    // MARK: - Variables

    /// The region the cards scroll in, which also names the Deck.
    let scrollRegionID = UUID()
    /// What shows of the Deck.
    private var frame: CGRect?
    /// Where the line starts, however far it has scrolled.
    private var lineOrigin: CGPoint?

    // MARK: - Actions - Measuring

    /// The Deck is on screen. One that comes back where it was is not measured
    /// again.
    func deckDidAppear(in state: BrowserSidebarReorderState?) {
        if let frame { deckDidMove(to: frame, in: state) }
        if let lineOrigin { lineDidMove(to: lineOrigin, in: state) }
    }

    func deckDidMove(to frame: CGRect, in state: BrowserSidebarReorderState?) {
        self.frame = frame
        state?.geometry.register(scrollRegionFrame: frame, for: scrollRegionID)
    }

    /// The line scrolled, or the list around it did. A drag holds the cards
    /// where they were as it began, so it is told how far they went since.
    func lineDidMove(to origin: CGPoint, in state: BrowserSidebarReorderState?) {
        let previous = lineOrigin ?? origin
        lineOrigin = origin
        guard let state else { return }
        state.geometry.register(scrollContentOrigin: origin, for: scrollRegionID)
        guard state.isDragging else { return }
        state.geometry.scrollableContentDidMove(
            in: scrollRegionID, by: CGSize(width: origin.x - previous.x, height: origin.y - previous.y))
    }

    func deckDidLeave(_ state: BrowserSidebarReorderState?) {
        state?.geometry.removeScrollRegion(for: scrollRegionID)
    }

    // MARK: - Actions - Finding cards

    /// Whether any of the card `item` of `space` shows.
    func shows(
        _ item: BrowserSidebarReorderItemID, of space: BrowserSpaceRuntimeAssignment,
        in state: BrowserSidebarReorderState?
    ) -> Bool {
        guard let frame, let card = state?.geometry.frame(ofRow: item, in: space, scrollRegionID: scrollRegionID)
        else { return false }
        return card.intersects(frame)
    }

    /// The card among `items` of `space` nearest the middle of the Deck.
    func middleItem(
        among items: [BrowserSidebarListItem], of space: BrowserSpaceRuntimeAssignment,
        in state: BrowserSidebarReorderState?
    ) -> BrowserSidebarReorderItemID? {
        nearestCard(among: items, of: space, in: state)?.item
    }

    /// The card among `items` of `space` that belongs in the middle of the
    /// Deck, or nil where one rests there.
    func strayItem(
        among items: [BrowserSidebarListItem], of space: BrowserSpaceRuntimeAssignment,
        in state: BrowserSidebarReorderState?
    ) -> BrowserSidebarReorderItemID? {
        guard let nearest = nearestCard(among: items, of: space, in: state), nearest.distance > Self.tolerance
        else { return nil }
        return nearest.item
    }

    /// The card nearest the middle of the Deck, and how far from it.
    private func nearestCard(
        among items: [BrowserSidebarListItem], of space: BrowserSpaceRuntimeAssignment,
        in state: BrowserSidebarReorderState?
    ) -> (item: BrowserSidebarReorderItemID, distance: CGFloat)? {
        guard let state, let frame else { return nil }
        let distances = items.compactMap { item in
            state.geometry.frame(ofRow: item.id, in: space, scrollRegionID: scrollRegionID)
                .map { (item: item.id, distance: abs($0.midX - frame.midX)) }
        }
        return distances.min { $0.distance < $1.distance }
    }
}
