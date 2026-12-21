import Observation
import SwiftUI

/// What the person drags across the Space manager that is not a sidebar row,
/// and where it would land: a Space's card to a new place in the order. Tabs
/// and folders drag with the sidebar's own drag, card to card, which this
/// keeps too. The Space manager keeps one and lends it to the window while it
/// shows. Every location is in global coordinates.
///
/// A card carried along the board is the card itself, following the pointer
/// as it was, while the others make room. Cards stand a fixed `stride` apart,
/// so where it would land follows from how far it has travelled, the board's
/// scrolling included. A group's primary carries its whole group. A Sub-Space
/// stays among its group's Sub-Spaces, held back as it is pulled past them,
/// until pulled far enough to come out, and a Sub-Space let go outside its
/// group asks to be separated first. A Space on its own, or a Sub-Space that
/// came out, let go between another group's cards asks to join that group.
@Observable
@MainActor
final class BrowserSpaceBoardDrag {
    // MARK: - Types

    /// A card carried along the board, with the cards that go with it.
    struct Carry: Equatable {
        /// The Spaces carried together, in order: a whole group, or one Space.
        let ids: [UUID]
        /// The Space whose card was picked up.
        let liftedID: UUID
        /// The group the carried Sub-Space belongs to, while one is carried,
        /// in order, its primary first.
        let group: [UUID]?
        /// Where the carried cards' first place was in the order.
        let startIndex: Int
        /// Where the pointer was across the window.
        let startX: CGFloat
        /// How far the board had scrolled.
        let startScroll: CGFloat
        /// How far apart one card's place is from the next's.
        let stride: CGFloat
        /// Which way across the window the board runs toward its end: 1
        /// where it runs left to right, -1 where right to left.
        let direction: CGFloat
        /// The Spaces' order without the carried cards, grouped.
        let others: [[UUID]]
        /// Whether the carried Space may join another group: a Space on its
        /// own, or a Sub-Space once it is out of its group.
        let joinsGroups: Bool
        /// Whether the carried Sub-Space has been pulled out of its group.
        var isOut = false
    }

    /// What a card let go of leaves to do: the Spaces' new order, and whether
    /// the Sub-Space carried must first be separated from its group, or the
    /// Space carried join the group whose primary `joins` names.
    struct Placement: Equatable {
        let order: [UUID]
        let separates: UUID?
        var joins: UUID? = nil
    }

    // MARK: - Variables

    /// The sidebar's own drag the cards' rows lift with, apart from the
    /// window's sidebar: a lift reorders within its card or lands in
    /// another's.
    let rows = BrowserSidebarInteractionState.detached()
    /// Where the pointer is in the window, read by the edge-scroll loop rather
    /// than SwiftUI `body` so pointer motion does not invalidate every card.
    @ObservationIgnored private(set) var location = CGPoint.zero
    /// The order the Spaces would take, while a card is carried.
    private(set) var spaceOrder: [UUID]?
    /// The card carried along the board.
    private(set) var carry: Carry?
    /// How far the carried cards stand from where they were picked up, held
    /// back as a Sub-Space is pulled past its group.
    private(set) var carriedTravel: CGFloat = 0
    /// How far a carried Sub-Space is pulled past its group, from 0 to 1,
    /// where it comes out.
    private(set) var groupStrain: CGFloat = 0
    /// The cards let go a moment ago, which stay above the others until
    /// they lie in their places.
    private(set) var settlingIDs: Set<UUID> = []

    /// The change to a Space's group that a card let go of waits on the
    /// person to confirm.
    var pendingGroupChange: BrowserSpaceGroupChange?

    /// How far the board's content has scrolled to the left, as it last
    /// reported.
    @ObservationIgnored private(set) var scroll: CGFloat = 0
    /// Where the board shows its cards in the window.
    @ObservationIgnored var viewport = CGRect.zero

    var isDragging: Bool { carry != nil }

    /// The primary of the group the carried card stands among and would join
    /// if let go there, or nil.
    var joiningGroup: UUID? { placement?.joins }

    // MARK: - Actions - Dragging

    /// Picks up the card of `spaceID` with the pointer at `location`, where
    /// `groups` are the Spaces' groups in order and `stride` how far apart
    /// the cards stand, on a board that runs right to left or not. A group's
    /// primary takes its group along. A Space that `joinsGroups` may be let
    /// go into another group.
    func carry(
        _ spaceID: UUID, at location: CGPoint, groups: [[UUID]], stride: CGFloat, isRightToLeft: Bool,
        joinsGroups: Bool
    ) {
        guard let group = groups.first(where: { $0.contains(spaceID) }) else { return }
        let isSubSpace = group.first != spaceID
        let ids = isSubSpace ? [spaceID] : group
        let order = groups.flatMap { $0 }
        guard let startIndex = order.firstIndex(of: ids[0]) else { return }
        let others = groups.map { $0.filter { !ids.contains($0) } }.filter { !$0.isEmpty }
        self.location = location
        carry = Carry(
            ids: ids, liftedID: spaceID, group: isSubSpace ? group : nil, startIndex: startIndex, startX: location.x,
            startScroll: scroll, stride: stride, direction: isRightToLeft ? -1 : 1, others: others,
            joinsGroups: joinsGroups && ids.count == 1)
        carriedTravel = 0
        groupStrain = 0
        spaceOrder = order
    }

    /// Follows the pointer to `location` and works out where the carried card
    /// would land.
    func move(to location: CGPoint) {
        guard carry != nil else { return }
        self.location = location
        follow()
    }

    /// Takes how far the board has scrolled, which carries a card along with
    /// it and moves what lies under the pointer.
    func scrolled(to scroll: CGFloat) {
        guard scroll != self.scroll else { return }
        self.scroll = scroll
        guard isDragging else { return }
        move(to: location)
    }

    /// Lets the carried card go and answers whose card it was, with where it
    /// leaves the Spaces.
    func end() -> (spaceID: UUID, placement: Placement?)? {
        defer { cancel() }
        guard let carry else { return nil }
        settlingIDs.formUnion(carry.ids)
        return (carry.liftedID, placement)
    }

    /// Whether the card of `spaceID` was let go and is still settling into
    /// its place.
    func isSettling(_ spaceID: UUID) -> Bool { settlingIDs.contains(spaceID) }

    /// Takes the cards let go off the top once they lie in their places.
    func finishSettling() {
        settlingIDs = []
    }

    func cancel() {
        spaceOrder = nil
        carry = nil
        carriedTravel = 0
        groupStrain = 0
    }

    // MARK: - Actions - Carrying

    /// How far the card of `spaceID` stands from its place in the order the
    /// board lays out now, or nil when it is not carried.
    func carriedOffset(of spaceID: UUID) -> CGFloat? {
        guard let carry, carry.ids.contains(spaceID), let order = spaceOrder,
            let index = order.firstIndex(of: carry.ids[0])
        else { return nil }
        return carriedTravel - CGFloat(index - carry.startIndex) * carry.stride
    }

    /// Moves the carried cards as far as the pointer and the board's
    /// scrolling have taken them, held back past a Sub-Space's group until
    /// they come out of it, and puts them at the nearest place they may take.
    private func follow() {
        guard var carry else { return }
        // How far the card has travelled toward the board's end, the board's
        // own scrolling included.
        let travel = carry.direction * (location.x - carry.startX + scroll - carry.startScroll)
        let wanted = CGFloat(carry.startIndex) + travel / carry.stride
        var shown = wanted
        let own = Self.places(for: carry)
        var nextStrain: CGFloat = 0
        if carry.group != nil, !carry.isOut, let first = own.first.map(CGFloat.init),
            let last = own.last.map(CGFloat.init)
        {
            let past = max(first - wanted, wanted - last, 0)
            if past > BrowserSpaceBoardMetrics.groupBreakaway {
                carry.isOut = true
            } else {
                nextStrain = past / BrowserSpaceBoardMetrics.groupBreakaway
                shown =
                    min(max(wanted, first), last) + (wanted < first ? -1 : 1) * past
                    * BrowserSpaceBoardMetrics.groupGive
            }
        }
        if carry.isOut { nextStrain = 0 }
        if groupStrain != nextStrain { groupStrain = nextStrain }
        if self.carry != carry { self.carry = carry }
        let nextTravel = (shown - CGFloat(carry.startIndex)) * carry.stride
        if carriedTravel != nextTravel { carriedTravel = nextTravel }
        let places = Self.places(for: carry)
        let index = places.min { abs(CGFloat($0) - shown) < abs(CGFloat($1) - shown) } ?? carry.startIndex
        let others = carry.others.flatMap { $0 }
        var order = others
        order.insert(contentsOf: carry.ids, at: min(index, others.count))
        if order != spaceOrder { spaceOrder = order }
    }

    /// Where a carried card would leave the Spaces: a group in its new
    /// order, a Sub-Space among its group's or else separated from it first,
    /// and a Space let go between another group's cards joining that group.
    private var placement: Placement? {
        guard let carry, let order = spaceOrder else { return nil }
        guard carry.ids.count == 1, let index = order.firstIndex(of: carry.liftedID) else {
            return Placement(order: order, separates: nil)
        }
        if let group = carry.group {
            let primary = order.firstIndex(of: group[0]) ?? 0
            if index > primary && index <= primary + group.count - 1 { return Placement(order: order, separates: nil) }
        }
        if carry.joinsGroups, let host = Self.group(around: index, in: carry.others) {
            return Placement(order: order, separates: nil, joins: host[0])
        }
        return Placement(order: order, separates: carry.group == nil ? nil : carry.liftedID)
    }

    /// The group of more than one Space whose cards stand on both sides of
    /// the place `index` among `groups`, or nil where it stands between
    /// groups.
    private static func group(around index: Int, in groups: [[UUID]]) -> [UUID]? {
        var start = 0
        for group in groups {
            if index > start && index < start + group.count { return group }
            start += group.count
        }
        return nil
    }

    /// The places the carried cards may take, by where the first of them
    /// would stand in the order: among its group's Sub-Spaces for a
    /// Sub-Space that stays in it, and between the groups for a group or a
    /// Sub-Space that came out, its own group's places included. A Space
    /// that may join a group may also stand between another group's cards.
    private static func places(for carry: Carry) -> [Int] {
        var between = [0]
        var among: [Int] = []
        var count = 0
        for group in carry.others {
            if group.count > 1, group.first != carry.group?.first { among += (count + 1)..<(count + group.count) }
            count += group.count
            between.append(count)
        }
        if carry.joinsGroups { between = Array(Set(between + among)).sorted() }
        guard let group = carry.group else { return between }
        // The group's own places: right after its primary up to its end.
        var start = 0
        for other in carry.others {
            if other.first == group[0] { break }
            start += other.count
        }
        let own = Array((start + 1)...(start + group.count - 1))
        return carry.isOut ? Array(Set(between + own)).sorted() : own
    }
}
