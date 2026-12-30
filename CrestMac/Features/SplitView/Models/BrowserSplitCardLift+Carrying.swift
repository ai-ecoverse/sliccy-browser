import SwiftUI

/// The whole of "Fancy Move": when a Split View card can be picked up, which
/// slot the gap it leaves is standing in, and how the row is drawn while
/// somebody is carrying one.
///
/// The gesture itself is a local `NSEvent` monitor no unit test can drive, so
/// what *is* testable has to be the answers it asks for rather than the asking:
/// arithmetic over frames and booleans here, and the slot from the core.
extension BrowserSplitCardLift {
    // MARK: - Static Variables

    /// The modifiers that turn a press into a carry: the same pair that moves a
    /// card by keyboard.
    ///
    /// ⇧⌘← and ⇧⌘→ already mean "move this card one place"; ⇧⌘ and the pointer
    /// means "move this card to wherever I put it". One idea, one binding,
    /// reached two ways.
    static let carryModifiers: BrowserKeyboardModifierFlags = [.command, .shift]

    // MARK: - Actions - Carrying

    /// Whether a modified mouse-down lifts the card it landed in.
    ///
    /// The guards, in the order they read:
    ///
    /// - **⇧⌘, and nothing else.** The bare click is how focus moves between
    ///   cards, and how web content receives every click somebody makes;
    ///   reordering has to ask for itself. The match is exact rather than a
    ///   containment test, so ⌥⇧⌘ and ⌃⇧⌘ stay available to the page and to
    ///   whatever else may want them.
    /// - **Inside a card.** The insets around the row, and the row's own gaps,
    ///   are not cards.
    /// - **Not a divider.** The handles overhang the cards they separate, so a
    ///   point a few units inside a card's edge is both inside that card and
    ///   under the control that resizes it. The resize wins: it is the older
    ///   affordance and the one already under the pointer's own cursor.
    /// - **More than one card.** A lone card has nowhere to go.
    /// - **No sidebar drag, no command palette.** Both already own the pointer,
    ///   exactly as they do for click-to-focus.
    ///
    /// Focus is deliberately absent from this list, and the omission is the
    /// point: the card somebody is pointing at is the card they may pick up,
    /// whether or not the chrome is currently speaking for it. Nothing here can
    /// tell the focused card apart from any other.
    static func picksUp(
        modifiers: BrowserKeyboardModifierFlags,
        isInsideCard: Bool,
        isOverDivider: Bool,
        memberCount: Int,
        isDraggingSidebarItem: Bool,
        isCommandPalettePresented: Bool
    ) -> Bool {
        modifiers == carryModifiers
            && isInsideCard
            && !isOverDivider
            && memberCount > 1
            && !isDraggingSidebarItem
            && !isCommandPalettePresented
    }

    /// The card `point` landed in, resolved against the row's own membership.
    ///
    /// The registry is keyed by tab and outlives the cards in it: a member the
    /// row is animating out keeps its frame until SwiftUI runs its
    /// disappearance, and a frame left behind by a card that has gone overlaps
    /// the cards that closed up around it. A lookup over the registry alone
    /// therefore has two ways to answer wrongly — with a tab that is no longer a
    /// member, or with whichever of two overlapping frames a dictionary happened
    /// to visit first — and a pickup that resolved a stranger simply refused,
    /// silently, leaving the press to be an ordinary click.
    ///
    /// Asking the members first removes both. Membership is the row's order, the
    /// answer carries the slot as well as the tab, and a frame belonging to
    /// nobody on show is not a card anybody can be pointing at.
    static func card<Member: Identifiable>(
        at point: CGPoint,
        members: [Member],
        cardFrames: [UUID: CGRect]
    ) -> (tabID: UUID, index: Int, frame: CGRect)? where Member.ID == UUID {
        for (index, member) in members.enumerated() {
            guard let frame = cardFrames[member.id],
                !frame.isEmpty,
                frame.contains(point)
            else { continue }
            return (member.id, index, frame)
        }
        return nil
    }

    /// The cards on show, in reading order — the only frames a divider between
    /// two of them may be measured from.
    ///
    /// Restricted to members for the same reason `card(at:members:cardFrames:)`
    /// is: a frame left behind by a departing card sits between two that are
    /// still there, and the midpoint between it and its neighbour lands in the
    /// middle of a card, which would read a whole column as a resize divider and
    /// refuse every pickup inside it.
    static func orderedMemberFrames<Member: Identifiable>(
        members: [Member],
        cardFrames: [UUID: CGRect]
    ) -> [CGRect] where Member.ID == UUID {
        BrowserSplitColumnLayout.orderedCardFrames(members.compactMap { cardFrames[$0.id] })
    }

    /// Whether `point` belongs to the divider between two cards rather than to
    /// the card whose frame contains it.
    ///
    /// Measured from the cards themselves rather than from a handle's frame, for
    /// the same reason a divider drag is: the handles are positioned from the
    /// widths the row is drawing, so the cards are the only geometry that is
    /// true before the handle has been laid out.
    static func isOverDivider(
        _ point: CGPoint,
        orderedCardFrames: [CGRect],
        panelFrame: CGRect? = nil,
        hitWidth: CGFloat = BrowserSplitLayoutMetrics.resizeHandleHitWidth
    ) -> Bool {
        let reach = max(0, hitWidth) / 2
        let frames = BrowserSplitColumnLayout.orderedCardFrames(
            orderedCardFrames + (panelFrame.map { [$0] } ?? [])
        )
        return zip(frames, frames.dropFirst()).contains {
            leading, trailing in
            abs(point.x - (leading.maxX + trailing.minX) / 2) <= reach
        }
    }

    /// The slot the core would drop the carried card into, with the pointer at
    /// `point`, or nil when it can't answer.
    ///
    /// The row is handed over as it stands now, the carried card's column where
    /// the gap is, so the answer keeps up with a sidebar or a window that
    /// changes its size during the carry. It counts the cards that are left in
    /// the row, which is exactly the vocabulary
    /// `moveSplitMember(toMemberIndex:)` takes — remove the card, put it back at
    /// this index — so the index the gap is drawn at is the index the release
    /// commits, with no translation in between.
    static func gapIndex(
        at point: CGPoint,
        cardFrames: [UUID: CGRect],
        lifted liftedTabID: UUID,
        layoutDirection: LayoutDirection,
        core: CrestCore
    ) -> Int? {
        let readsRightToLeft = layoutDirection == .rightToLeft
        let row = cardFrames.filter { !$0.value.isEmpty }
            .sorted { readsRightToLeft ? $0.value.maxX > $1.value.maxX : $0.value.minX < $1.value.minX }
        return StripScene(.splitCards, slots: row.map(\.value), readsRightToLeft: readsRightToLeft)
            .aim(lifted: row.firstIndex { $0.key == liftedTabID }, at: point, by: core)?.index
    }

    /// The row as it is drawn while one card is being carried: the lifted member
    /// moved to the gap, everybody else closed up around where it was.
    ///
    /// The lifted member stays in the list rather than standing down for a slot
    /// of its own, and that is the whole reason a lift never remounts a card.
    /// Its `UUID` is still the identity at the gap's position, so `ForEach`
    /// moves the host it already has instead of building a second one for a live
    /// `WKWebView` to be handed to. The card simply stops drawing while it is
    /// away.
    ///
    /// It is also why the drop is invisible: the row is already in the order the
    /// commit produces, so the session catching up changes nothing on screen.
    static func displayMembers<Member: Identifiable>(
        _ members: [Member],
        lifted liftedTabID: UUID?,
        gapIndex: Int
    ) -> [Member] where Member.ID == UUID {
        guard let liftedTabID,
            let sourceIndex = members.firstIndex(where: { $0.id == liftedTabID })
        else { return members }
        var ordered = members
        let lifted = ordered.remove(at: sourceIndex)
        ordered.insert(lifted, at: min(max(gapIndex, 0), ordered.count))
        return ordered
    }

    /// Where inside the card the pointer took hold, as a fraction of it on each
    /// axis.
    ///
    /// The preview is scaled about this point rather than about its centre, so
    /// the pixel somebody grabbed stays under the cursor for the whole carry
    /// however far the card rises.
    static func grabFraction(pointer: CGPoint, in cardFrame: CGRect) -> CGPoint {
        CGPoint(
            x: fraction(pointer.x - cardFrame.minX, of: cardFrame.width),
            y: fraction(pointer.y - cardFrame.minY, of: cardFrame.height)
        )
    }

    /// A degenerate card is grabbed in the middle, which is the one answer that
    /// cannot put the preview somewhere absurd.
    private static func fraction(
        _ distance: CGFloat,
        of extent: CGFloat
    ) -> CGFloat {
        guard extent > 0, distance.isFinite else { return 0.5 }
        return min(max(distance / extent, 0), 1)
    }
}
