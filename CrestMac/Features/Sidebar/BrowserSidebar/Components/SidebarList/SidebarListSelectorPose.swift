import SwiftUI

/// Where the selection shows over the native sidebar list, or over a pinned
/// tile above it, and how far it has gathered from a tab's row into the pill at
/// the list's edge.
struct SidebarListSelectorPose: Equatable {
    // MARK: - Types

    /// The pill the selection gathers into: the tab's favicon, and an arrow
    /// toward its row.
    struct Pill: Equatable {
        // MARK: - Static Variables

        /// How far the pill stands in from the list's edge.
        static let margin = CrestSpacing.small
        /// The column the arrow takes.
        static let arrowWidth: CGFloat = 12

        // MARK: - Variables

        /// The favicon's width and height.
        let iconSize: CGFloat

        /// How far the favicon and the arrow stand in from the pill's ends.
        var inset: CGFloat { CrestSpacing.small + CrestSpacing.extraExtraSmall }
        var size: CGSize {
            CGSize(
                width: inset * 2 + iconSize + CrestSpacing.extraSmall + Self.arrowWidth,
                height: max(CrestLayout.pointerHitTarget, iconSize + CrestSpacing.small))
        }
    }

    // MARK: - Variables

    /// The surface, in the list's own coordinates.
    var frame: CGRect
    var cornerRadius: CGFloat
    /// How far the favicon begins past the surface's leading edge.
    var lead: CGFloat
    /// How far the selection has gathered: 0 lies over a row, and 1 is the
    /// pill.
    var collapse: CGFloat = 0

    // MARK: - Actions - Gathering

    /// The selection over a row's surface at `row`, gathered by as much of
    /// the surface as lies past `edge` of a list of `size`. What has not yet
    /// left view keeps to the edge, so the selection never goes out of view
    /// with its row.
    func gathered(by collapse: CGFloat, at edge: VerticalEdge, of size: CGSize, into pill: Pill) -> Self {
        guard collapse > 0 else { return self }
        let target = pill.size
        func between(_ start: CGFloat, _ end: CGFloat) -> CGFloat { start + (end - start) * collapse }
        let height = between(frame.height, target.height)
        let width = between(frame.width, target.width)
        // Keep the icon and arrow together near the middle even if the
        // person stops scrolling with the row partway over the edge.
        let centeredLead = (width - target.width) / 2 + pill.inset
        let margin = Pill.margin * collapse
        return SidebarListSelectorPose(
            frame: CGRect(
                x: between(frame.minX, ((size.width - target.width) / 2).rounded()),
                y: edge == .top ? margin : size.height - margin - height,
                width: width, height: height),
            cornerRadius: between(cornerRadius, height / 2), lead: between(lead, centeredLead), collapse: collapse)
    }

    /// The pill past the list's top edge, where the selection goes as the
    /// window shows no tab, and comes from as it shows one again.
    static func beyondTop(of size: CGSize, _ pill: Pill) -> Self {
        let target = pill.size
        return SidebarListSelectorPose(
            frame: CGRect(
                x: ((size.width - target.width) / 2).rounded(), y: -target.height - Pill.margin, width: target.width,
                height: target.height),
            cornerRadius: target.height / 2, lead: pill.inset, collapse: 1)
    }
}

/// The selection on its way from one pose to another: a spring for each of
/// the pose's lengths, each of which keeps its speed when the selection turns
/// to another row or edge midway.
struct SidebarListSelectorMotion {
    // MARK: - Variables

    private var x: BrowserShellStageSpring
    private var y: BrowserShellStageSpring
    private var width: BrowserShellStageSpring
    private var height: BrowserShellStageSpring
    private var cornerRadius: BrowserShellStageSpring
    private var lead: BrowserShellStageSpring
    private var collapse: BrowserShellStageSpring
    /// How much of the selection each of the surfaces it goes between is. On
    /// one spring together, they come to one whole at every moment.
    private var shares: [BrowserShellStageSpring]

    /// Whether the selection changes its surface during this move.
    var changesSurface: Bool { shares.contains { $0.isMoving } }

    /// When the last of the springs settles, or nil at rest.
    var settlesAt: TimeInterval? {
        ([x, y, width, height, cornerRadius, lead, collapse] + shares).compactMap(\.settlesAt).max()
    }
    /// Where the selection comes to rest.
    var resting: SidebarListSelectorPose { pose(at: .infinity) }

    // MARK: - Initializers

    /// The selection at rest at `pose`, on the surface at `surface` among the
    /// `count` it goes between.
    init(at pose: SidebarListSelectorPose, on surface: Int, of count: Int) {
        x = BrowserShellStageSpring(pose.frame.minX)
        y = BrowserShellStageSpring(pose.frame.minY)
        width = BrowserShellStageSpring(pose.frame.width)
        height = BrowserShellStageSpring(pose.frame.height)
        cornerRadius = BrowserShellStageSpring(pose.cornerRadius)
        lead = BrowserShellStageSpring(pose.lead)
        collapse = BrowserShellStageSpring(pose.collapse, settlesWithin: 0.005)
        shares = (0..<count).map { BrowserShellStageSpring($0 == surface ? 1 : 0, settlesWithin: 0.005) }
    }

    // MARK: - Actions - Reading

    func pose(at time: TimeInterval) -> SidebarListSelectorPose {
        SidebarListSelectorPose(
            frame: CGRect(
                x: x.value(at: time), y: y.value(at: time), width: max(1, width.value(at: time)),
                height: max(1, height.value(at: time))),
            cornerRadius: max(0, cornerRadius.value(at: time)), lead: lead.value(at: time),
            collapse: min(1, max(0, collapse.value(at: time))))
    }

    /// How much of the selection each surface is at `time`, from 0 to 1.
    func shares(at time: TimeInterval) -> [CGFloat] {
        shares.map { min(1, max(0, $0.value(at: time))) }
    }

    // MARK: - Mutators

    /// Blends the surfaces without changing the path of the selection.
    mutating func blend(to surface: Int, at time: TimeInterval, along spring: Spring) {
        for index in shares.indices { shares[index].move(to: index == surface ? 1 : 0, at: time, along: spring) }
    }

    /// Let go of a pin's color early enough for the ordinary highlight to
    /// show while crossing the grid.
    mutating func move(to pose: SidebarListSelectorPose, at time: TimeInterval, along spring: Spring) {
        blend(to: 0, at: time, along: .smooth(duration: CrestMotion.paletteTransition))
        x.move(to: pose.frame.minX, at: time, along: spring)
        y.move(to: pose.frame.minY, at: time, along: spring)
        width.move(to: pose.frame.width, at: time, along: spring)
        height.move(to: pose.frame.height, at: time, along: spring)
        cornerRadius.move(to: pose.cornerRadius, at: time, along: spring)
        lead.move(to: pose.lead, at: time, along: spring)
        collapse.move(to: pose.collapse, at: time, along: spring)
    }

    /// Moves the selection, and where it is headed, by `distance` down, as
    /// the list under it scrolls.
    mutating func shift(by distance: CGFloat) {
        y.shift(by: distance)
    }
}
