import Observation
import SwiftUI

/// What the person drags across the Space manager that is not a sidebar row:
/// a Space's card to a new place in the order. Tabs and folders drag with the
/// sidebar's own drag, card to card, which this keeps too. The Space manager
/// keeps one and lends it to the window while it shows. Every location is in
/// global coordinates.
///
/// A card carried along the board is the card itself, following the pointer
/// as it was, while the others make room. Cards stand a fixed stride apart,
/// so this only measures how many cards it has travelled toward the board's
/// end, the board's scrolling included; the core answers where the card stands
/// and would land; see ``AimSpaceCard``.
@Observable
@MainActor
final class BrowserSpaceBoardDrag {
    // MARK: - Types

    /// A card in the person's hand: what its travel is measured from, and the
    /// core that aims it.
    private struct Carry {
        let spaceID: UUID
        let workspaceID: UUID
        let core: CrestCore
        /// Where the pointer was across the window, and how far the board had
        /// scrolled.
        let startX: CGFloat
        let startScroll: CGFloat
        /// How far apart one card's place is from the next's.
        let stride: CGFloat
        /// Which way across the window the board runs toward its end: 1
        /// where it runs left to right, -1 where right to left.
        let direction: CGFloat
        /// Where the carried cards' first place was in the order.
        var startIndex = 0

        /// Where the card stands and would land with the pointer at `x` and
        /// the board scrolled by `scroll`, from the answer `previous`; nil
        /// when the core has no such card.
        func aim(x: CGFloat, scroll: CGFloat, from previous: SpaceCardAim?) -> SpaceCardAim? {
            let travel = direction * (x - startX + scroll - startScroll) / stride
            return try? core.query(
                AimSpaceCard(
                    workspaceID: workspaceID, spaceID: spaceID, travel: Double(travel), isOut: previous?.isOut ?? false)
            )
        }
    }

    // MARK: - Variables

    /// The sidebar's own drag the cards' rows lift with, apart from the
    /// window's sidebar: a lift reorders within its card or lands in
    /// another's.
    let rows = BrowserSidebarInteractionState.detached()
    /// Where the pointer is in the window, read by the edge-scroll loop rather
    /// than SwiftUI `body` so pointer motion does not invalidate every card.
    @ObservationIgnored private(set) var location = CGPoint.zero
    @ObservationIgnored private var carry: Carry?
    /// Where the carried card stands and would land, while one is carried. It
    /// changes with every move, so only the stage reads it.
    private(set) var aim: SpaceCardAim?
    /// How far a carried Sub-Space is pulled past its group, from 0 to 1,
    /// where it comes out.
    private(set) var groupStrain: CGFloat = 0

    /// The change to a Space's group that a card let go of waits on the
    /// person to confirm.
    var pendingGroupChange: BrowserSpaceGroupChange?

    /// How far the board's content has scrolled to the left, as it last
    /// reported.
    @ObservationIgnored private(set) var scroll: CGFloat = 0
    /// Where the board shows its cards in the window.
    @ObservationIgnored var viewport = CGRect.zero

    var isDragging: Bool { aim != nil }

    // MARK: - Actions - Dragging

    /// Picks up the card of `spaceID`, one of `browser`'s workspace, with the
    /// pointer at `location`, where `stride` is how far apart the cards stand,
    /// on a board that runs right to left or not.
    func carry(
        _ spaceID: UUID, in browser: BrowserStore, at location: CGPoint, stride: CGFloat, isRightToLeft: Bool
    ) {
        var carry = Carry(
            spaceID: spaceID, workspaceID: browser.family.workspaceID, core: browser.core, startX: location.x,
            startScroll: scroll, stride: stride, direction: isRightToLeft ? -1 : 1)
        guard let aim = carry.aim(x: location.x, scroll: scroll, from: nil),
            let startIndex = aim.order.firstIndex(of: aim.carried[0])
        else { return }
        carry.startIndex = startIndex
        self.location = location
        self.carry = carry
        show(aim)
    }

    /// Follows the pointer to `location`, and lets the card go where it was
    /// picked up once the core has no such card.
    func move(to location: CGPoint) {
        guard let carry else { return }
        self.location = location
        guard let aim = carry.aim(x: location.x, scroll: scroll, from: aim) else { return cancel() }
        show(aim)
    }

    /// Takes how far the board has scrolled, which carries a card along with
    /// it and moves what lies under the pointer.
    func scrolled(to scroll: CGFloat) {
        guard scroll != self.scroll else { return }
        self.scroll = scroll
        move(to: location)
    }

    /// Lets the carried card go and answers where it landed.
    func end() -> SpaceCardAim? {
        defer { cancel() }
        return aim
    }

    func cancel() {
        carry = nil
        aim = nil
        groupStrain = 0
    }

    /// How far each carried card stands from its place in the order the board
    /// lays out now, toward the board's end.
    func carriedOffset() -> CGFloat {
        guard let carry, let aim, let index = aim.order.firstIndex(of: aim.carried[0]) else { return 0 }
        return (CGFloat(aim.shownTravel) - CGFloat(index - carry.startIndex)) * carry.stride
    }

    private func show(_ aim: SpaceCardAim) {
        if self.aim != aim { self.aim = aim }
        let strain = CGFloat(aim.strain)
        if groupStrain != strain { groupStrain = strain }
    }
}
