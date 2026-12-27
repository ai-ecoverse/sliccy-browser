import SwiftUI

/// The half of a partly folded window its open tabs take as cards, with the
/// page on the other. It lasts as long as the fold does and is never saved.
struct MobileCardsHalf: Equatable, Sendable {
    // MARK: - Static Variables

    /// The sidebar's side of a window held like a book.
    static let beside = MobileCardsHalf(standsBelowPage: false)
    /// The lower half of a window that stands like a laptop.
    static let below = MobileCardsHalf(standsBelowPage: true)

    // MARK: - Variables

    /// Whether the cards stand under the page rather than beside it, with the
    /// window's controls in their half.
    let standsBelowPage: Bool

    // MARK: - Initializers

    private init(standsBelowPage: Bool) {
        self.standsBelowPage = standsBelowPage
    }

    // MARK: - Actions - Choosing

    /// The half `fold` gives the cards, or nil where there is none to give: no
    /// fold, or an upright one with the pages of a split on its two sides,
    /// which `presentsColumns` tells.
    static func given(by fold: MobileBrowserFold?, presentsColumns: Bool) -> MobileCardsHalf? {
        guard let fold else { return nil }
        if fold.runsAcross { return .below }
        return presentsColumns ? nil : .beside
    }
}

extension EnvironmentValues {
    /// The half the open tabs stand on as cards now, or nil.
    @Entry var mobileCardsHalf: MobileCardsHalf?
    /// Whether a fold has the open tabs show as a grid whatever look the person
    /// chose, in a sidebar that floats over a folded split too.
    @Entry var mobileFoldShowsCards = false

    /// Whether a split's pages may stand one under another: not across an
    /// upright fold, whose two sides divide them, nor over the cards, which
    /// leave the page only half the window's height.
    var mobilePagesMayStack: Bool {
        (mobileBrowserFold?.runsAcross ?? true) && mobileCardsHalf?.standsBelowPage != true
    }
}
