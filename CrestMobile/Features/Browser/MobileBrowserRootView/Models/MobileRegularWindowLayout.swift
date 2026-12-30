import CoreGraphics
import SwiftUI

/// How a regular window fits its sidebar: beside the page when the page
/// keeps a usable width, and otherwise over it. Across a fold, the sidebar
/// keeps to one side of it and the page to the other, or floats over a split
/// whose pages take a side each. A window that stands like a laptop keeps the
/// page over the fold and the sidebar, as cards, under it.
struct MobileRegularWindowLayout: Equatable, Sendable {
    // MARK: - Static Variables

    /// Leaves enough room for an actually usable web viewport while retaining
    /// the iPad sidebar anatomy for every ordinary Stage Manager width.
    static let minimumDetailWidth: CGFloat = 320
    static let overlayEdgeClearance: CGFloat = 44
    /// The least room under a fold for the tabs to stay there while one of
    /// them is named, or the Library searched: the controls and a few rows.
    static let minimumTypingHeight: CGFloat = 240

    // MARK: - Variables

    /// Where the window's own layout stands everything, or nil for Crest's
    /// sidebar beside the page.
    let placement: TouchWindowPlacement?

    /// The window edge the sidebar keeps to.
    let sidebarEdge: HorizontalEdge

    /// The room for the window's own buttons.
    let buttonsRoom: MobileWindowButtonsRoom

    let sidebarWidth: CGFloat

    /// How much of the window's width the page leaves the sidebar: its own
    /// width, and the fold beside it while the sidebar keeps to the fold's
    /// other side.
    let reservedSidebarWidth: CGFloat

    /// Whether the sidebar sits beside the page, taking its width from it,
    /// rather than over it.
    let reservesSidebarWidth: Bool

    /// Whether a fold, rather than the person, sets the sidebar's width.
    let followsFold: Bool

    /// Whether a fold divides a split's pages, a side each.
    let splitsPagesAtFold: Bool

    /// Whether the sidebar runs up to the window's top edge: a foldable
    /// display held upright keeps a band across its top for the status bar
    /// and a top bar, and the status bar takes only its far end.
    let runsSidebarToTopEdge: Bool

    /// The half a fold offers the open tabs as cards, put away or not, or nil
    /// where it offers none.
    private(set) var offeredCardsHalf: MobileCardsHalf?

    /// The half they stand on now, or nil while the person has them put away.
    private(set) var cardsHalf: MobileCardsHalf?

    /// How far over the window's bottom the page ends, which leaves the cards
    /// their half.
    private(set) var pageBottomInset: CGFloat = 0

    /// How far under the window's top the sidebar starts, past the fold.
    private(set) var sidebarTopInset: CGFloat = 0

    /// How tall the window is over a keyboard that covers the half under a
    /// fold, or nil while that half is free. What is typed into down there
    /// comes up over the page meanwhile, at this height.
    private(set) var typingHeight: CGFloat?

    /// Whether the sidebar has a side of the window to itself, and the page the
    /// rest of its width.
    var standsSidebarBesidePage: Bool { reservesSidebarWidth && reservedSidebarWidth > 0 }

    /// Whether the window has a sidebar. One with its tabs across a bar has
    /// none, and nothing brings one out.
    var hasSidebar: Bool { placement.map { $0.sidebar != nil } ?? true }

    /// Whether a person can drag the sidebar's edge: not where a fold sets the
    /// width, nor beside a rail of icons.
    var resizesSidebar: Bool { !followsFold && placement?.sidebar?.isRail != true }

    /// The narrowest the sidebar's own rows let it draw, or nil for Crest's
    /// least.
    var leastSidebarWidth: CGFloat? { placement?.sidebar.map { CGFloat($0.leastWidth) } }

    // MARK: - Initializers

    /// - Parameters:
    ///   - foldSpan: Where a fold crosses the window, from its leading edge.
    ///   - sidebarEdge: The window edge the sidebar keeps to.
    ///   - presentsColumns: Whether the page is a split, whose pages take the
    ///     fold's two sides.
    ///   - sharesTopBandWithStatusBar: Whether the display keeps a top band
    ///     the status bar shares with a top bar.
    ///   - placement: Where the window's own layout stands everything, which
    ///     gives the sidebar its width.
    ///   - buttonsRoom: The room for the window's own buttons.
    ///   - foldRows: Where a fold that runs across crosses the window, from its
    ///     top.
    ///   - availableHeight: How tall the window is over the keyboard, for the
    ///     page to end at the fold whether or not the keyboard is up.
    ///   - offeredCardsHalf: The half a fold gives the open tabs as cards.
    ///   - cardsAreAway: Whether the person put those cards away.
    ///   - floatsCardsOverHalf: Whether a sidebar that floats over a folded
    ///     split shows cards too, and takes the whole half they lie on.
    init(
        availableWidth: CGFloat,
        preferredSidebarWidth: CGFloat,
        foldSpan: ClosedRange<CGFloat>? = nil,
        sidebarEdge: HorizontalEdge = .leading,
        presentsColumns: Bool = false,
        sharesTopBandWithStatusBar: Bool = false,
        placement: TouchWindowPlacement? = nil,
        buttonsRoom: MobileWindowButtonsRoom = .none,
        foldRows: ClosedRange<CGFloat>? = nil,
        availableHeight: CGFloat = 0,
        offeredCardsHalf: MobileCardsHalf? = nil,
        cardsAreAway: Bool = false,
        floatsCardsOverHalf: Bool = false
    ) {
        self.placement = placement
        self.sidebarEdge = sidebarEdge
        self.buttonsRoom = buttonsRoom
        let availableWidth = max(0, availableWidth)
        let cardsHalf = cardsAreAway ? nil : offeredCardsHalf

        if let foldRows, offeredCardsHalf?.standsBelowPage == true {
            self.offeredCardsHalf = offeredCardsHalf
            self.cardsHalf = cardsHalf
            runsSidebarToTopEdge = false
            splitsPagesAtFold = false
            sidebarWidth = availableWidth
            reservedSidebarWidth = 0
            reservesSidebarWidth = true
            followsFold = true
            sidebarTopInset = max(0, foldRows.upperBound)
            pageBottomInset = cardsHalf == nil ? 0 : max(0, availableHeight - foldRows.lowerBound)
            if cardsHalf != nil, availableHeight < foldRows.upperBound + Self.minimumTypingHeight {
                typingHeight = availableHeight
            }
            return
        }

        runsSidebarToTopEdge = sharesTopBandWithStatusBar
        splitsPagesAtFold = foldSpan != nil && presentsColumns
        let preferredSidebarWidth =
            placement?.sidebar.map { CGFloat($0.width) }
            ?? BrowserChromeLayout.clampedSidebarWidth(preferredSidebarWidth)

        guard placement == nil || placement?.sidebar != nil else {
            // The sidebar keeps its place in the view tree at its own width,
            // out of sight, and takes none from the page.
            sidebarWidth = preferredSidebarWidth
            reservedSidebarWidth = 0
            reservesSidebarWidth = false
            followsFold = false
            return
        }

        if placement?.sidebar?.isRail == true, foldSpan == nil || !presentsColumns {
            sidebarWidth = preferredSidebarWidth
            reservedSidebarWidth = preferredSidebarWidth
            reservesSidebarWidth = true
            followsFold = false
            return
        }

        // How wide the sidebar's side of the fold is.
        let sideWidth = foldSpan.map { sidebarEdge == .leading ? $0.lowerBound : availableWidth - $0.upperBound }

        if let foldSpan, let sideWidth, !presentsColumns {
            let reservedWidth =
                sidebarEdge == .leading
                ? foldSpan.upperBound
                : availableWidth - foldSpan.lowerBound
            if sideWidth >= BrowserChromeLayout.sidebarMinimumWidth {
                sidebarWidth = sideWidth
                reservedSidebarWidth = reservedWidth
                reservesSidebarWidth = true
                followsFold = true
                self.offeredCardsHalf = offeredCardsHalf
                self.cardsHalf = cardsHalf
                return
            }
        }

        if let sideWidth, floatsCardsOverHalf, placement?.sidebar?.isRail != true {
            let cardWidth = sideWidth - 2 * BrowserSidebarPresentation.floatingCardInset
            if cardWidth >= BrowserChromeLayout.sidebarMinimumWidth {
                sidebarWidth = cardWidth
                reservedSidebarWidth = cardWidth
                reservesSidebarWidth = false
                followsFold = true
                return
            }
        }

        let sideBySideLimit = availableWidth - Self.minimumDetailWidth
        if foldSpan == nil, sideBySideLimit >= BrowserChromeLayout.sidebarMinimumWidth {
            // A layout of the window's own has weighed the page's room already,
            // and its rows may need more than is left beside that.
            sidebarWidth = placement == nil ? min(preferredSidebarWidth, sideBySideLimit) : preferredSidebarWidth
            reservedSidebarWidth = sidebarWidth
            reservesSidebarWidth = true
            followsFold = false
            return
        }

        sidebarWidth = min(
            preferredSidebarWidth,
            max(0, availableWidth - Self.overlayEdgeClearance)
        )
        reservedSidebarWidth = sidebarWidth
        reservesSidebarWidth = false
        followsFold = foldSpan != nil
    }

    // MARK: - Actions - Sidebar

    /// Where the sidebar shows in this window while the person has it at
    /// `chosen`. One the page has no room for floats over it, and one a fold
    /// gives a half stands there whatever they chose, unless they put it away.
    func presentation(of chosen: BrowserSidebarPresentation) -> BrowserSidebarPresentation {
        guard hasSidebar else { return .collapsed }
        guard offeredCardsHalf == nil else { return cardsHalf == nil ? .collapsed : .docked }
        return reservesSidebarWidth || chosen == .collapsed ? chosen : .floating
    }

    /// Whether the sidebar takes room of its own in this window while the
    /// person has it at `chosen`, beside the page or on the half a fold gives
    /// its cards.
    func docksSidebar(at chosen: BrowserSidebarPresentation) -> Bool {
        presentation(of: chosen) == .docked && reservesSidebarWidth
    }

    /// How far under its top a page starts what it shows while the person has
    /// the sidebar at `chosen`, which leaves the window's own buttons their
    /// room. The page's color runs up under them.
    func pageButtonsRoom(at chosen: BrowserSidebarPresentation) -> CGFloat {
        docksSidebar(at: chosen) ? buttonsRoom.overPageBesideSidebar : buttonsRoom.overPage
    }
}
