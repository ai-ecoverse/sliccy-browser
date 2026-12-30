import CoreGraphics

/// Feature-specific chrome geometry; cross-feature hit targets come from `CrestLayout`.
enum MobileBrowserChromeLayout {
    static let compactToolbarSpacing = CrestSpacing.small
    static let compactToolbarHorizontalPadding: CGFloat = 10
    static let compactToolbarVerticalPadding: CGFloat = 6
    static let compactToolbarSymbolSize: CGFloat = 16

    /// How far a finger travels before it counts as interacting with a
    /// transient sidebar and holds the dismissal timer open.
    ///
    /// It may not be zero. The keep-alive rides a `simultaneousGesture` over the
    /// whole sidebar, rows included, and a zero-distance drag begins on
    /// touch-down — before `UIDragInteraction`'s long press has had a chance to
    /// settle into the lift a row's reorder depends on. The threshold is the
    /// same order as the slop UIKit already allows that press, so the keep-alive
    /// still catches a scroll and can no longer take the touch away from a lift
    /// that has not started yet.
    static let transientSidebarKeepAliveDistance: CGFloat = 10

    /// Where the find bar is placed. What it is made of now comes from the
    /// shared `BrowserFindBarMetrics` touch profile.
    static let regularFindMaximumWidth: CGFloat = 440
    static let compactFindHorizontalPadding: CGFloat = 10
    static let regularFindHorizontalPadding = CrestSpacing.medium
    static let regularFindTopPadding = CrestSpacing.medium
    static let compactFindToolbarGap: CGFloat = 14
    static let findFallbackBottomPadding = CrestSpacing.medium

    /// Buttons that share a piece of the bar's glass.
    static let barDividerHeight: CGFloat = 18
    static let barDividerOpacity = 0.24
    static let barRunHorizontalPadding = CrestSpacing.extraExtraSmall

    /// The capsule the bar shrinks into, how far it rests from the display's
    /// bottom edge, and how far the buttons beside it slide as they go.
    static let capsuleHeight: CGFloat = 30
    static let capsuleEdgeDistance: CGFloat = 20
    static let shrunkRunTravel: CGFloat = 40

    /// How many buttons the closed iPhone Duo's column holds.
    static let closedDisplayColumnRoom = 6

    /// How far a bar at the page's top starts below the safe area, which the
    /// closed iPhone Duo's rounder corners push further in.
    static let topBarPadding = compactToolbarVerticalPadding
    static let closedDisplayTopBarPadding: CGFloat = 14
    /// The room a window's own buttons take beside a bar at its top.
    static let windowButtonsRoom: CGFloat = 74
}

/// Geometry and timing owned by the mobile browser composition shell.
enum MobileBrowserRootLayout {
    /// visionOS windows are wide and read from across a room, so tab titles
    /// get more of one there.
    #if os(visionOS)
        static let defaultRegularSidebarWidth: CGFloat = 320
    #else
        static let defaultRegularSidebarWidth: CGFloat = 240
    #endif
    static let resizeHandleOverlap: CGFloat = 8

    /// The system's layout margin, kept between chrome and a display edge
    /// with nothing else in between.
    static let displayEdgeMargin: CGFloat = 20

    /// How far chrome that starts in a corner of the display stands from its
    /// top edge. Its own rounded shape, a little in from the side, then clears
    /// a corner as large as iPhone Duo's.
    static let displayCornerClearance: CGFloat = 18

    static let compactOverlayTopPadding = CrestSpacing.medium
    static let regularOverlayTopPadding: CGFloat = 18

    static let paletteLayer: Double = 10
    static let utilityLayer: Double = 8

    /// Gives detached sidebar controls the same breathing room as the card's
    /// other floating chrome without moving their docked-window alignment.
    static let floatingSidebarBottomChromeInset: CGFloat = 6
}

enum MobileBrowserRootPreferences {
    /// Keep the existing key so current installs retain their preferred width.
    /// The value now applies to every expanded iOS layout, not only iPad.
    static let adaptiveSidebarWidthKey = "crest.sidebar.width.ipad"
}
