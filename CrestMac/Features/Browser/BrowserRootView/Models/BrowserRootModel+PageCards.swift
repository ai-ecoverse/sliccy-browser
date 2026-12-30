import SwiftUI

/// One page of the row the window shows, as its top edge is drawn.
struct BrowserPageCard {
    let width: CGFloat
    /// The colour of the ring round the page a Split View's chrome speaks
    /// for, or nil for a page without one.
    let accent: Color?
}

extension BrowserRootModel {
    // MARK: - Actions - Page Cards

    /// What the window's content shows of `space`, which is the Space the
    /// window shows where `isSelected`.
    func pageSurface(of space: SpaceModel, isSelected: Bool) -> BrowserPageSurfacePresentation {
        let picture = sidebarInteraction.sidebarReorderState.picture
        return BrowserPageSurfacePresentation(
            space: space,
            isLocked: spaceAccess.isLocked(space),
            cards: browser.cards(in: space),
            hasEnteredSplitContent: isSelected && picture.hasEnteredSplitContent,
            resolvedTarget: isSelected ? picture.splitInsertionTarget : nil,
            presentsTrailingPanel: isSelected && extensionSidePanel.panel != nil,
            // A lone page is a row of one card, so a card joining or leaving
            // it, or the address bar moving into the cards, only resizes and
            // moves what is already there.
            presentsCardsInRow: true
        )
    }

    /// The pages of the Space the window shows, side by side in a row `width`
    /// wide: a tab's each, the room a drag opens, and an extension's panel.
    func pageCards(in width: CGFloat) -> [BrowserPageCard] {
        guard let space = browser.shownSpace,
            case .columns(_, let members, let placeholderIndex) = pageSurface(of: space, isSelected: true)
        else { return [BrowserPageCard(width: max(0, width), accent: nil)] }
        let shares = splitWidthTransaction.shares(
            drawing: members.map(\.id), cards: browser.windowModel?.cards(in: space.id))
        var focused = members.map { members.count > 1 && $0.id == pages.activeTabID }
        if let placeholderIndex { focused.insert(false, at: min(placeholderIndex, focused.count)) }
        let widths = BrowserSplitColumnLayout.slotWidths(
            containerWidth: width,
            fractions: placeholderIndex.map { BrowserSplitColumnLayout.fractionsInserting(at: $0, into: shares) }
                ?? shares,
            panelWidth: extensionSidePanel.panel.map { _ in extensionSidePanel.width })
        return widths.enumerated().map { index, width in
            let isFocused = focused.indices.contains(index) && focused[index]
            return BrowserPageCard(width: width, accent: isFocused ? space.settings.paint.primary.color : nil)
        }
    }
}
