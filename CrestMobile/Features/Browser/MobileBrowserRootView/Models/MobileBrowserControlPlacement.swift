import SwiftUI

/// Where a window's page and Space controls live: in Crest's own chrome, or in
/// the system toolbar on iPhone Duo, down the side of the window or, with the
/// display held upright, across the band its top keeps for the status bar and
/// a top bar, or in the toolbar visionOS hangs under every window. The controls
/// move rather than repeat, so the chrome that draws them asks the placement
/// instead of asking which device it is on.
///
/// A page that fills the closed iPhone Duo uses both at once: its controls stay
/// in Crest's bar, as on any iPhone, and the side toolbar carries the page's
/// tools.
struct MobileBrowserControlPlacement: Equatable, Sendable {
    // MARK: - Types

    /// How long a control stays in a system bar that runs out of room, the
    /// highest folding into the bar's overflow menu last: history, reload and
    /// the sidebar toggle, then the rest from leading to trailing, with
    /// Settings the first to go.
    struct Rank: Sendable {
        static let navigation = Rank(stepsBelowHighest: 0)
        static let newTab = Rank(stepsBelowHighest: 1)
        static let pageActions = Rank(stepsBelowHighest: 2)
        static let privateBrowsing = Rank(stepsBelowHighest: 3)
        static let library = Rank(stepsBelowHighest: 4)
        static let settings = Rank(stepsBelowHighest: 5)

        let stepsBelowHighest: Int

        // visionOS ranks no toolbar items.
        #if !os(visionOS)
            @available(iOS 27.0, *)
            var visibilityPriority: ToolbarItemVisibilityPriority {
                (0..<stepsBelowHighest).reduce(.high) { priority, _ in
                    ToolbarItemVisibilityPriority(lowerThan: priority)
                }
            }
        #endif
    }

    // MARK: - Static Variables

    static let chrome = MobileBrowserControlPlacement(
        name: "chrome",
        movesControlsToToolbar: false,
        runsDownSide: false
    )

    static let sideToolbar = MobileBrowserControlPlacement(
        name: "sideToolbar",
        movesControlsToToolbar: true,
        runsDownSide: true,
        pageBarDescent: 16
    )

    static let topBar = MobileBrowserControlPlacement(
        name: "topBar",
        movesControlsToToolbar: true,
        runsDownSide: false
    )

    /// visionOS's toolbar, an ornament under the window. It stays up whatever
    /// the window shows, so every control stays in reach with the sidebar
    /// hidden, without a swipe from an edge.
    static let ornament = MobileBrowserControlPlacement(
        name: "ornament",
        movesControlsToToolbar: true,
        runsDownSide: false,
        standsInOrnament: true
    )

    /// A page that fills the closed iPhone Duo, with only the toolbar's chevron
    /// under the camera.
    static let restingToolbar = MobileBrowserControlPlacement(
        name: "restingToolbar",
        movesControlsToToolbar: false,
        runsDownSide: true,
        holdsPageToolbar: true,
        pageRunsUnderToolbar: true
    )

    /// The same page with the toolbar's tools out over it.
    static let openToolbar = MobileBrowserControlPlacement(
        name: "openToolbar",
        movesControlsToToolbar: false,
        runsDownSide: true,
        holdsPageToolbar: true,
        pageRunsUnderToolbar: true,
        showsPageTools: true
    )

    /// The toolbar's tools docked, with the page beside them and no chevron.
    static let dockedToolbar = MobileBrowserControlPlacement(
        name: "dockedToolbar",
        movesControlsToToolbar: false,
        runsDownSide: true,
        holdsPageToolbar: true,
        showsPageTools: true
    )

    // MARK: - Variables

    let name: String

    /// Whether the controls are toolbar items rather than drawn in the chrome.
    let movesControlsToToolbar: Bool

    /// Whether the toolbar runs down the side of the window, clear of the
    /// status bar and the camera, rather than across its top. Its top group
    /// takes the page controls and its bottom group the Space's.
    let runsDownSide: Bool

    /// Whether the toolbar is an ornament outside the window, which takes no
    /// room from the page and keeps the sidebar's button and the address in
    /// reach while the sidebar is hidden.
    let standsInOrnament: Bool

    /// How far below its usual place the bar at the bottom of a page rests, so
    /// it stands in one row with the side toolbar's last button, which the
    /// system sets lower than the safe area.
    let pageBarDescent: CGFloat

    /// Whether the side toolbar holds the page's tools, and the chevron that
    /// calls them unless they are docked, while the chrome goes on drawing the page's controls.
    let holdsPageToolbar: Bool

    /// Whether the page runs on under the side toolbar rather than beside it.
    let pageRunsUnderToolbar: Bool

    /// Whether the page stands beside the side toolbar, which then has a strip
    /// of the display to itself.
    var pageStandsBesideToolbar: Bool { runsDownSide && !pageRunsUnderToolbar }

    /// Whether the page's tools show, rather than only their chevron.
    let showsPageTools: Bool

    /// Whether the controls ride in the bar across the window's top: one run
    /// from its leading end, the page's controls and then the Space's, so the
    /// bar weighs them all against each other as it runs out of room.
    var carriesControlsInTopBar: Bool {
        movesControlsToToolbar && !runsDownSide && !standsInOrnament
    }

    /// Where the page's controls go as toolbar items: the side column's top
    /// group, or the start of the top bar's run.
    var pageControlsPlacement: ToolbarItemPlacement {
        #if os(visionOS)
            .bottomOrnament
        #else
            .topBarTrailing
        #endif
    }

    /// Where the Space's controls go as toolbar items: the side column's
    /// bottom group, or on along the top bar's run.
    var spaceControlsPlacement: ToolbarItemPlacement {
        #if os(visionOS)
            .bottomOrnament
        #else
            runsDownSide ? .bottomBar : .topBarTrailing
        #endif
    }

    /// How much further down a bar at a page's top starts on the closed iPhone
    /// Duo, whose corners are rounder.
    var topBarExtraPadding: CGFloat {
        holdsPageToolbar
            ? MobileBrowserChromeLayout.closedDisplayTopBarPadding - MobileBrowserChromeLayout.topBarPadding : 0
    }

    /// The visibility of the bars inside the window: shown only to carry
    /// controls.
    var barVisibility: Visibility {
        (movesControlsToToolbar && !standsInOrnament) || holdsPageToolbar ? .automatic : .hidden
    }

    // MARK: - Initializers

    private init(
        name: String, movesControlsToToolbar: Bool, runsDownSide: Bool, standsInOrnament: Bool = false,
        pageBarDescent: CGFloat = 0, holdsPageToolbar: Bool = false, pageRunsUnderToolbar: Bool = false,
        showsPageTools: Bool = false
    ) {
        self.name = name
        self.movesControlsToToolbar = movesControlsToToolbar
        self.runsDownSide = runsDownSide
        self.standsInOrnament = standsInOrnament
        self.pageBarDescent = pageBarDescent
        self.holdsPageToolbar = holdsPageToolbar
        self.pageRunsUnderToolbar = pageRunsUnderToolbar
        self.showsPageTools = showsPageTools
    }

    // MARK: - Actions - Sizing

    /// How the closed iPhone Duo lays out a page that fills it. A docked
    /// toolbar stays out whether or not it was called.
    static func closedDisplay(isDocked: Bool, toolbarIsOut: Bool) -> MobileBrowserControlPlacement {
        if isDocked { return .dockedToolbar }
        return toolbarIsOut ? .openToolbar : .restingToolbar
    }

    /// The placement for a window whose system bars prefer `verticalEdge`, or
    /// that lays them out across the top and bottom when there is none. A
    /// display that keeps a band across its top for the status bar and a top
    /// bar puts the controls there; any other keeps them in the chrome.
    /// `closedDisplay` is how a page that fills the closed iPhone Duo wants its
    /// side toolbar, or nil anywhere else. While the open tabs stand below the
    /// page as cards, the controls stand in a row over them and no system bar
    /// takes room from the page, which `cardsStandBelowPage` tells.
    static func fitting(
        verticalEdge: HorizontalEdge?,
        sharesTopBandWithStatusBar: Bool,
        closedDisplay: MobileBrowserControlPlacement? = nil,
        cardsStandBelowPage: Bool = false
    ) -> MobileBrowserControlPlacement {
        if cardsStandBelowPage { return .chrome }
        if verticalEdge != nil { return closedDisplay ?? .sideToolbar }
        return sharesTopBandWithStatusBar ? .topBar : .chrome
    }

    // MARK: - Actions - Layout

    /// The page frame's insets. Where the controls move to the side toolbar the
    /// display rounds its corners far more than a page frame does, so a page
    /// that reaches the window's leading edge stands off it, and off the top
    /// and bottom, by the layout margin, and its corners clear the display's.
    func pageInsets(_ insets: EdgeInsets) -> EdgeInsets {
        guard runsDownSide, insets.leading > 0 else { return insets }
        let margin = MobileBrowserRootLayout.displayEdgeMargin
        return EdgeInsets(
            top: max(insets.top, margin),
            leading: max(insets.leading, margin),
            bottom: max(insets.bottom, margin),
            trailing: insets.trailing
        )
    }

    // MARK: - Actions - Identity

    static func == (lhs: MobileBrowserControlPlacement, rhs: MobileBrowserControlPlacement) -> Bool {
        lhs.name == rhs.name
    }
}

extension EnvironmentValues {
    @Entry var mobileBrowserControlPlacement: MobileBrowserControlPlacement = .chrome
}

extension ToolbarContent {
    /// The content, folding into its bar's overflow menu at `rank` where the
    /// system ranks a bar's items.
    @ToolbarContentBuilder
    func collapsing(at rank: MobileBrowserControlPlacement.Rank) -> some ToolbarContent {
        #if os(visionOS)
            self
        #else
            if #available(iOS 27.0, *) {
                visibilityPriority(rank.visibilityPriority)
            } else {
                self
            }
        #endif
    }
}
