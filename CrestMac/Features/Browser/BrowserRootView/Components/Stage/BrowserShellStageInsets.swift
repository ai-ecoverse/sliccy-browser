import SwiftUI

/// What a customized layout takes from the page besides the sidebar: the
/// bars along its top and bottom, and a side across the window from the
/// sidebar. Today's chrome takes none of it.
struct BrowserShellStageInsets: Equatable {
    // MARK: - Types

    /// The corners where a bar, or a corner of its own beside it, stands
    /// over the side rather than the side running through to the window's
    /// edge.
    struct Reach: Equatable {
        static let none = Reach(topLeading: false, topTrailing: false, bottomLeading: false, bottomTrailing: false)

        let topLeading: Bool
        let topTrailing: Bool
        let bottomLeading: Bool
        let bottomTrailing: Bool
    }

    // MARK: - Static Variables

    static let none = BrowserShellStageInsets(top: 0, bottom: 0, secondaryWidth: 0)

    // MARK: - Variables

    /// The height of the bar along the page's top.
    let top: CGFloat
    /// The height of the bar along the page's bottom.
    let bottom: CGFloat
    /// The width of the side across the window from the sidebar.
    let secondaryWidth: CGFloat
    /// Whether that side hides until pointed at, and slides in over the
    /// page rather than taking room from it.
    let secondaryFloats: Bool
    /// How far in from the window's edge presses reach that side: all of
    /// it, unless it hides and is hidden.
    let secondaryReach: CGFloat
    /// The room that side takes from the page.
    var secondaryRoom: CGFloat {
        secondaryFloats ? 0 : secondaryWidth
    }
    /// How far down from the page's top presses reach the bars rather than
    /// the page: a bar that hides until pointed at takes only a strip along
    /// the edge while it hides, and its whole height while it shows.
    let topReach: CGFloat
    /// How far up from the page's bottom presses reach the bars.
    let bottomReach: CGFloat
    /// The narrowest the page gets: the window keeps at least the sides and
    /// this much between them. Zero leaves the window's own minimum.
    let pageFloor: CGFloat
    /// The corners the bars stand over.
    let reach: Reach
    /// How far along the top bar from the window's leading edge the pieces
    /// the window's corner holds at its start reach, which stand there
    /// wherever the sidebar is.
    let topLead: CGFloat
    /// How far down from the window's top those pieces reach: the bar's
    /// first row, beside which they stand, however many rows it has.
    let topLeadDepth: CGFloat

    // MARK: - Initializers

    init(
        top: CGFloat, bottom: CGFloat, secondaryWidth: CGFloat, secondaryFloats: Bool = false,
        secondaryReach: CGFloat? = nil, topReach: CGFloat? = nil, bottomReach: CGFloat? = nil,
        pageFloor: CGFloat = 0, reach: Reach = .none, topLead: CGFloat = 0, topLeadDepth: CGFloat = 0
    ) {
        self.reach = reach
        self.topLead = topLead
        self.topLeadDepth = topLeadDepth
        self.top = top
        self.bottom = bottom
        self.secondaryWidth = secondaryWidth
        self.secondaryFloats = secondaryFloats
        self.secondaryReach = secondaryReach ?? secondaryWidth
        self.topReach = topReach ?? top
        self.bottomReach = bottomReach ?? bottom
        self.pageFloor = pageFloor
    }
}
