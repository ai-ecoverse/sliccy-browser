import SwiftUI

/// How a phone on its side shows its bar: as a column beside the page, in the
/// strip the display leaves free across from its camera.
struct MobileSideForm: Equatable {
    // MARK: - Variables

    /// Whether the column stands at the display's right, as it does while the
    /// camera is on the left.
    let isOnRight: Bool
    /// What the column takes of the page's width, where the display's own
    /// strip is narrower than the column needs.
    let givenRoom: CGFloat
    /// Whether the display has no strip of its own there. The one the page
    /// gives closes again while the buttons are away.
    let makesStrip: Bool
    /// How tall the display is, which the column stands down the middle of.
    let displayHeight: CGFloat

    // MARK: - Actions - Fitting

    /// The column for a window, or nil where the bar stands at an edge of the
    /// page: on an iPad, on a phone held upright, and where the system lays
    /// the controls out in toolbars of its own. The size and the safe area
    /// leave the keyboard out.
    static func fitting(
        isPhone: Bool, windowSize: CGSize, safeArea: EdgeInsets, displayHeight: CGFloat,
        placement: MobileBrowserControlPlacement, cameraIsOnLeft: Bool?
    ) -> MobileSideForm? {
        guard isPhone, placement == .chrome, windowSize.width > windowSize.height, let cameraIsOnLeft else {
            return nil
        }
        let strip = min(safeArea.leading, safeArea.trailing)
        let needed = MobileSideLayout.columnInset + MobileSideLayout.columnWidth + MobileSideLayout.pageGap
        return MobileSideForm(
            isOnRight: cameraIsOnLeft,
            givenRoom: strip > 0 ? max(0, needed - strip) : MobileSideLayout.madeStripWidth,
            makesStrip: strip <= 0, displayHeight: displayHeight)
    }

    // MARK: - Actions - Layout

    /// The side of the window the column stands at.
    func edge(in direction: LayoutDirection) -> HorizontalEdge {
        isOnRight == (direction == .leftToRight) ? .trailing : .leading
    }

    /// What the page gives up at the column's side.
    func pageInsets(buttonsAreAway: Bool, in direction: LayoutDirection) -> EdgeInsets {
        let room = makesStrip && buttonsAreAway ? 0 : givenRoom
        let isLeading = edge(in: direction) == .leading
        return EdgeInsets(top: 0, leading: isLeading ? room : 0, bottom: 0, trailing: isLeading ? 0 : room)
    }

    /// How far a finger that went by `translation` went from the column toward
    /// the page. Gestures count from the left whichever way a layout reads.
    func distanceTowardPage(_ translation: CGSize) -> CGFloat {
        isOnRight ? -translation.width : translation.width
    }
}

extension HorizontalEdge {
    var edges: Edge.Set { self == .leading ? .leading : .trailing }
    var alignment: Alignment { self == .leading ? .leading : .trailing }
    var opposite: HorizontalEdge { self == .leading ? .trailing : .leading }

    /// `distance` out past this side of what it stands in.
    func outward(_ distance: CGFloat) -> CGFloat { self == .leading ? -distance : distance }
}
