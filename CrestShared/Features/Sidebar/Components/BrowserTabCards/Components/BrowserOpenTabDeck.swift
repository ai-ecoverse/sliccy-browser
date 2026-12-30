import SwiftUI

/// A Space's open tabs as a Deck: one line of large cards that scrolls
/// sideways, one card in the middle at a time with its neighbors showing at
/// the sides, and the first and the last one resting in the middle too.
///
/// The line is a list of its own inside the tab list: it has its own scroll
/// region, which a drag aims into and scrolls near its sides, and it follows
/// the shown tab by itself.
struct BrowserOpenTabDeck: View {
    // MARK: - Static Variables

    /// How far a card fades out where the Deck ends inside the window.
    private static let softEdge: CGFloat = 20

    // MARK: - Variables

    let items: [BrowserSidebarListItem]
    let context: BrowserSidebarListContext
    let cards: BrowserOpenTabsCards

    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction: BrowserSidebarInteractionState?
    @Environment(\.browserListInnerEdges) private var innerEdges
    @State private var place = BrowserOpenTabDeckPlace()

    private var state: BrowserSidebarReorderState? { sidebarInteraction?.sidebarReorderState }
    /// What stays free under the cards. The list keeps the rest itself.
    private var bottomInset: CGFloat { BrowserOpenTabsCards.lineInsets.bottom - CrestSpacing.small }

    /// The card that stands for the tab the window shows, its own, its split's
    /// or its group's, or nil while the Deck has none.
    private var shownItem: BrowserSidebarReorderItemID? {
        context.window.shownTabID(in: context.space.id).flatMap(card)
    }

    // MARK: - Actions - Finding cards

    /// The card the tab `tabID` shows in, its own, its split's or its group's,
    /// or nil while the Deck has none.
    private func card(of tabID: UUID) -> BrowserSidebarReorderItemID? {
        guard let tab = context.space.shownTab(tabID), tab.placement == .current else { return nil }
        let group = context.space.folderChain(from: tab.folderID).last
        let item =
            group.map { .folder($0.id) } ?? tab.splitGroupID.map { .splitGroup($0) }
            ?? BrowserSidebarReorderItemID.tab(tab.id)
        return items.contains { $0.id == item } ? item : nil
    }

    // MARK: - Actions - Presentation

    var body: some View {
        ScrollView(.horizontal) {
            line
                .padding(.top, BrowserOpenTabsCards.lineInsets.top)
                .padding(.bottom, bottomInset)
        }
        .contentMargins(.horizontal, cards.lineMargin, for: .scrollContent)
        .scrollTargetBehavior(BrowserOpenTabDeckStops(stride: cards.stride, count: items.count))
        .scrollBounceBehavior(.always, axes: .horizontal)
        .scrollIndicators(.never)
        .scrollClipDisabled()
        .frame(height: BrowserOpenTabsCards.lineInsets.top + cards.faceHeight + bottomInset)
        .mask { opening }
        .environment(\.browserSidebarScrollRegionID, place.scrollRegionID)
        .modifier(
            BrowserOpenTabDeckFollowing(
                items: items, shownItem: shownItem, card: card, context: context, cards: cards, place: place)
        )
        .modifier(BrowserOpenTabDeckTouch(scrollRegionID: place.scrollRegionID))
        .onGeometryChange(for: CGRect.self) { proxy in
            let frame = proxy.frame(in: BrowserSidebarReorderSpace.globalSpace)
            // Where the list around has scrolled part of the Deck away, no
            // drag aims at it.
            guard let shown = proxy.bounds(of: .scrollView(axis: .vertical)) else { return frame }
            let seen = CGRect(origin: .zero, size: frame.size).intersection(shown)
            guard !seen.isNull else { return CGRect(origin: frame.origin, size: .zero) }
            return seen.offsetBy(dx: frame.minX, dy: frame.minY)
        } action: { frame in
            place.deckDidMove(to: frame, in: state)
        }
        // The list around brings the cards into view by where they lie in it.
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: BrowserSidebarReorderSpace.scrollContent)
        } action: { frame in
            state?.geometry.register(
                deckFrame: CGRect(
                    x: frame.minX, y: frame.minY + BrowserOpenTabsCards.lineInsets.top, width: frame.width,
                    height: cards.faceHeight),
                in: context.assignment)
        }
        .onAppear { place.deckDidAppear(in: state) }
        .onDisappear { place.deckDidLeave(state) }
        // A cleared Deck still takes a drop. Touches go to what lies around it.
        .allowsHitTesting(!items.isEmpty)
    }

    /// What shows of the Deck: all of it upward, where a flicked card goes, and
    /// nothing beside it, where the next Space's page lies. Its cards fade out
    /// at a side that is not the window's own edge.
    private var opening: some View {
        HStack(spacing: 0) {
            if innerEdges.contains(.leading) { fade(from: .leading) }
            Color.black
            if innerEdges.contains(.trailing) { fade(from: .trailing) }
        }
        .padding(.vertical, -cards.faceHeight)
    }

    private func fade(from edge: HorizontalEdge) -> some View {
        LinearGradient(
            colors: edge == .leading ? [.clear, .black] : [.black, .clear], startPoint: .leading, endPoint: .trailing
        )
        .flipsForRightToLeftLayoutDirection(true)
        .frame(width: Self.softEdge)
    }

    /// The line of cards, which is the place a drag aims at too: the core lays
    /// the cards out in its frame, so nothing else may stand inside it.
    ///
    /// Each card brings the gap after it along. A lazy stack with a spacing of
    /// its own misses the place of a card far down the line by one gap.
    private var line: some View {
        LazyHStack(spacing: 0) {
            ForEach(items) { item in
                BrowserSidebarListRow(item: item, context: context)
                    .equatable()
                    .environment(\.browserTabCard, cards.card(isLast: true))
                    .modifier(
                        BrowserTabCardFlick(
                            tabID: item.isTabRow ? item.firstTabID : nil, context: context, direction: .up,
                            length: cards.faceHeight)
                    )
                    .frame(width: cards.cardWidth)
                    .frame(width: cards.stride, alignment: .leading)
                    .id(item.id)
            }
        }
        .frame(width: cards.lineWidth(of: items.count), height: cards.faceHeight, alignment: .leading)
        .modifier(BrowserOpenTabCardsDrop(items: items, space: context.space, cards: cards))
        .modifier(BrowserPlatformLineScrollModifier())
        .coordinateSpace(BrowserSidebarReorderSpace.lineContent)
        .environment(\.browserSidebarScrollContentSpace, BrowserSidebarReorderSpace.lineContent)
        .onGeometryChange(for: CGPoint.self) { proxy in
            proxy.frame(in: BrowserSidebarReorderSpace.globalSpace).origin
        } action: { origin in
            place.lineDidMove(to: origin, in: state)
        }
    }
}
