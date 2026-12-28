import SwiftUI

/// Keeps a Deck with the tab its window shows: it opens with that tab's card
/// in the middle, and moves there when another tab is shown.
///
/// The Deck only ever scrolls from a task of its own, never from inside a
/// layout pass, and never while the person works in it. Where they moved it
/// themselves it stays, until another tab is shown.
struct BrowserOpenTabDeckFollowing: ViewModifier {
    // MARK: - Types

    /// What the Deck has in the middle, and whether it may move there now.
    private struct Aim: Equatable {
        let item: BrowserSidebarReorderItemID?
        let itemIDs: [BrowserSidebarReorderItemID]
        let cards: BrowserOpenTabsCards
        /// Whether a card is carried, or still on its way to its place.
        let carriesCard: Bool
        /// What a finger carries, or nil until it moves.
        let carriedItem: BrowserSidebarReorderItemID?
        /// Whether the person works in the list, which must not move under
        /// them meanwhile.
        let isHeld: Bool
    }

    /// What the Deck last took up. Nothing redraws for it.
    private final class Course {
        var aim: Aim?
        var carriedCard = false
        /// What the last drag carried, wherever it came from, the first tab of
        /// it, and the card that showed in as the drag began.
        var carriedItem: BrowserSidebarReorderItemID?
        var carriedTabID: UUID?
        var carriedFrom: BrowserSidebarReorderItemID?
        /// The card that rests in the middle, which stays there as others come
        /// and go. SwiftUI's own scroll position never tells it: it takes no
        /// notice of a line inside the Space pager.
        var middleItem: BrowserSidebarReorderItemID?
    }

    // MARK: - Static Variables

    /// How many cards the Deck glides past. A card further away is there at
    /// once, as those between are not made yet.
    private static let longestGlide = 4
    /// How long the card a page grows out of stays where it is, until the
    /// page has covered it.
    private static let promotionLength = Duration.milliseconds(600)
    /// How long a drag that ended may take to change the cards. One that was
    /// called off never does.
    private static let dropLength = Duration.milliseconds(200)
    /// How long an open card menu holds the Deck still. A menu whose end was
    /// never told must not hold it for good.
    private static let menuLimit = Duration.seconds(5)

    // MARK: - Variables

    let items: [BrowserSidebarListItem]
    let shownItem: BrowserSidebarReorderItemID?
    /// The card a tab shows in, or nil while the Deck has none.
    let card: (UUID) -> BrowserSidebarReorderItemID?
    let context: BrowserSidebarListContext
    let cards: BrowserOpenTabsCards
    let place: BrowserOpenTabDeckPlace

    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction: BrowserSidebarInteractionState?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var course = Course()
    /// How often the line came to rest after a finger moved it.
    @State private var stopCount = 0

    private var state: BrowserSidebarReorderState? { sidebarInteraction?.sidebarReorderState }

    private var aim: Aim {
        let carriesCard = state?.hasLiftInFlight == true || state?.landing.preview != nil
        return Aim(
            item: shownItem, itemIDs: items.map(\.id), cards: cards, carriesCard: carriesCard,
            carriedItem: state?.lift?.item.id,
            isHeld: carriesCard || sidebarInteraction?.isWorkedInByTouch == true)
    }

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        let aim = aim
        ScrollViewReader { proxy in
            content
                .task(id: aim) { await follow(aim, with: proxy) }
                .onScrollPhaseChange { previous, phase in
                    if phase == .idle, previous != .idle, previous != .animating { stopCount += 1 }
                }
                .task(id: stopCount) { rest(aim, with: proxy) }
                // Coming back, the Deck opens anew.
                .onDisappear { course.aim = nil }
        }
    }

    // MARK: - Actions - Following

    private func follow(_ aim: Aim, with proxy: ScrollViewProxy) async {
        if aim.carriesCard {
            course.carriedCard = true
            if let carried = state?.lift?.item {
                course.carriedItem = carried.id
                course.carriedTabID = carried.rowPicks.tabIDs.first
                course.carriedFrom = carriedPlace
            }
        }
        let previous = course.aim
        guard !aim.isHeld else {
            guard aim.item != previous?.item, sidebarInteraction?.isRowMenuOpen == true else { return }
            do { try await Task.sleep(for: Self.menuLimit) } catch { return }
            sidebarInteraction?.forgetRowMenu()
            return
        }
        if let item = aim.item, item != previous?.item {
            if previous != nil, context.capabilities.usesNativeNavigationTransition,
                place.shows(item, of: context.assignment, in: state)
            {
                do { try await Task.sleep(for: Self.promotionLength) } catch { return }
            }
            show(item, isAnimated: previous?.cards == aim.cards && isNear(item), with: proxy)
        } else if course.carriedCard {
            // The cards change after the drag has ended, which begins this anew.
            if previous?.itemIDs == aim.itemIDs {
                do { try await Task.sleep(for: Self.dropLength) } catch { return }
            }
            // The card a drag moved, or the one it dropped its tab into, comes
            // to rest in the middle. Holding one at the side and letting it go
            // back may have left the line between two.
            let landed = carriedPlace.flatMap { item in
                previous?.itemIDs != aim.itemIDs || item != course.carriedFrom ? item : nil
            }
            if let item = landed ?? place.middleItem(among: items, of: context.assignment, in: state) {
                show(item, isAnimated: true, with: proxy)
            }
        } else if previous?.cards != aim.cards, let item = course.middleItem ?? aim.item {
            show(item, isAnimated: false, with: proxy)
        } else if previous?.itemIDs != aim.itemIDs, let item = keptItem(in: aim) {
            show(item, isAnimated: true, with: proxy)
        }
        course.carriedCard = false
        course.carriedItem = nil
        course.carriedTabID = nil
        course.carriedFrom = nil
        course.aim = aim
    }

    /// The card that shows what the last drag carried: its tab's, or the
    /// folder's own, or that of the folder it now lies in.
    private var carriedPlace: BrowserSidebarReorderItemID? {
        if let card = course.carriedTabID.flatMap(card) { return card }
        guard let folder = context.space.folderChain(from: course.carriedItem?.folderID).last else { return nil }
        return items.first { $0.id == .folder(folder.id) }?.id
    }

    /// Brings the nearest card to the middle where the line stopped between
    /// two, as it does when a finger that catches it moving then goes up or
    /// down.
    private func rest(_ aim: Aim, with proxy: ScrollViewProxy) {
        guard stopCount > 0, !aim.isHeld else { return }
        course.middleItem = place.middleItem(among: items, of: context.assignment, in: state)
        guard let item = place.strayItem(among: items, of: context.assignment, in: state) else { return }
        show(item, isAnimated: true, with: proxy)
    }

    /// The card that keeps the middle after others came or went: the one that
    /// had it, or the nearest where that one went itself.
    private func keptItem(in aim: Aim) -> BrowserSidebarReorderItemID? {
        if let item = course.middleItem, aim.itemIDs.contains(item) { return item }
        return place.middleItem(among: items, of: context.assignment, in: state)
    }

    /// Whether `item` is few enough cards from the middle to glide there.
    private func isNear(_ item: BrowserSidebarReorderItemID) -> Bool {
        guard let start = items.firstIndex(where: { $0.id == course.middleItem }),
            let end = items.firstIndex(where: { $0.id == item })
        else { return false }
        return abs(end - start) <= Self.longestGlide
    }

    /// Brings `item` to the middle, where the cards start as the Deck's margins
    /// leave room for just one.
    private func show(_ item: BrowserSidebarReorderItemID, isAnimated: Bool, with proxy: ScrollViewProxy) {
        let animation = isAnimated ? CrestMotion.selectionGlide.unlessReducingMotion(reduceMotion) : nil
        var transaction = Transaction(animation: animation)
        transaction.disablesAnimations = animation == nil
        course.middleItem = item
        withTransaction(transaction) {
            proxy.scrollTo(item, anchor: .leading)
        }
    }
}
