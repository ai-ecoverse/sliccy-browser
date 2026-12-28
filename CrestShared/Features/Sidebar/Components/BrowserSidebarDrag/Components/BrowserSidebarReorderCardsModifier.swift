import SwiftUI

/// Registers a list of cards as the place a lift moves among, all at once: the
/// zone it aims at, and where each card stands in it. The cards then measure
/// nothing themselves, and step aside where they are drawn.
///
/// It goes on what lays the cards out and nothing else, exactly as wide as a
/// line of them, inside a scroll view that names its content's coordinate
/// space and registers its scroll region.
private struct BrowserSidebarReorderCardsModifier: ViewModifier {
    // MARK: - Types

    /// What is registered, and where it scrolls.
    private struct Registration: Equatable {
        let cards: BrowserSidebarReorderCards
        let takesLifts: Bool
        let scrollRegionID: UUID?
        let sidebarViewportID: UUID?
    }

    // MARK: - Variables

    let cards: BrowserSidebarReorderCards
    let state: BrowserSidebarReorderState
    /// Whether a lift may aim at the cards.
    let isActive: Bool

    /// Identity for the registration: a pager keeps neighbouring pages alive,
    /// and the one that leaves must not take another's away.
    @State private var identity = UUID()
    /// Where the list last measured itself. A list that leaves the screen and
    /// comes back in the same place measures nothing new.
    @State private var frame: CGRect?
    @Environment(\.browserInteractionCapabilities) private var capabilities
    @Environment(\.browserSidebarScrollRegionID) private var scrollRegionID
    @Environment(\.browserSidebarScrollContentSpace) private var scrollContentSpace
    @Environment(\.browserSidebarDropViewportID) private var sidebarViewportID
    @Environment(\.sidebarSpaceIsSelected) private var isSelected

    private var registration: Registration {
        Registration(
            cards: cards, takesLifts: isActive && isSelected != false, scrollRegionID: scrollRegionID,
            sidebarViewportID: sidebarViewportID)
    }

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        let contentSpace = scrollContentSpace
        content
            .environment(\.browserSidebarUsesVirtualRowGeometry, true)
            .onGeometryChange(for: CGRect.self) { proxy in
                if let contentSpace {
                    proxy.frame(in: contentSpace)
                } else {
                    proxy.frame(in: BrowserSidebarReorderSpace.globalSpace)
                }
            } action: { frame in
                self.frame = frame
                register(registration, at: frame)
            }
            .onAppear { register(registration, at: frame) }
            .onChange(of: registration) { previous, registration in
                if previous.cards.space != registration.cards.space { remove(previous) }
                register(registration, at: frame)
            }
            .onDisappear { remove(registration) }
            .modifier(BrowserSidebarReorderCardsRoom(cards: cards, state: state))
    }

    // MARK: - Actions - Registering

    private func register(_ registration: Registration, at frame: CGRect?) {
        guard let frame else { return }
        let geometry = state.geometry
        geometry.register(
            virtualRun: registration.cards.run(
                id: identity, at: frame, scrollRegionID: registration.scrollRegionID,
                readsRightToLeft: CrestPlatformLayout.readsRightToLeft))
        guard registration.takesLifts else {
            geometry.removeZone(for: identity)
            return
        }
        geometry.register(
            zone: registration.cards.zone(at: frame, supportsTouch: capabilities.supportsTouch), for: identity,
            sidebarViewportID: registration.sidebarViewportID, scrollRegionID: registration.scrollRegionID,
            isContentRelative: true)
    }

    private func remove(_ registration: Registration) {
        state.geometry.removeVirtualRun(for: identity, in: registration.cards.space)
        state.geometry.removeZone(for: identity)
    }
}

/// Keeps room after the cards while a lift from elsewhere has a place open
/// that they have none for. It reads the lift itself, so the list is not laid
/// out anew for every place the lift passes.
private struct BrowserSidebarReorderCardsRoom: ViewModifier {
    let cards: BrowserSidebarReorderCards
    let state: BrowserSidebarReorderState

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let room = cards.roomNeeded(for: state.picture.openPlace, of: state.lift)
        content
            .padding(room)
            .animation(CrestMotion.dragReorder.unlessReducingMotion(reduceMotion), value: room)
    }
}

extension View {
    /// Has a lift move among the cards this view lays out for `items`, the
    /// list `section` of `space`, as `arrangement` gives way and `tiles`
    /// measures them, while the list `isActive`. The view is exactly as wide
    /// as a line of cards and holds nothing else.
    func browserSidebarReorderCards(
        _ items: [BrowserSidebarListItem], in section: BrowserSidebarReorderSection,
        of space: BrowserSpaceRuntimeAssignment, state: BrowserSidebarReorderState, arrangement: CarryArrangement,
        tiles: CarryTiles, isActive: Bool = true
    ) -> some View {
        modifier(
            BrowserSidebarReorderCardsModifier(
                cards: BrowserSidebarReorderCards(
                    items, in: section, of: space, arrangement: arrangement, tiles: tiles),
                state: state, isActive: isActive))
    }
}
