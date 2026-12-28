import SwiftUI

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
