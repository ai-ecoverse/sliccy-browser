import SwiftUI

/// Where the selection shows over the sidebar's list, or over a pinned tile
/// above it, and how far it has gathered from a tab's row into the pill at the
/// list's edge.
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

    // MARK: - Static Variables

    /// How much of the way into the pill a press finds it.
    static let pressableCollapse: CGFloat = 0.5
    /// The soft end of what shows of the row, past the favicon once the
    /// selection is the pill.
    static let fadeWidth: CGFloat = 16
    /// The most the selection gathers or spreads in one scroll and still
    /// simply follows it; any more, and it moves there along its spring.
    static let followedCollapse: CGFloat = 0.35
    /// How far past the list's edge a row still only rounds to it.
    private static let roundingAllowance: CGFloat = 0.25
    /// How much of a row is gone as the selection becomes the pill at once,
    /// under Reduce Motion.
    private static let snapShare: CGFloat = 0.5

    // MARK: - Variables

    /// The surface, in the list's own coordinates.
    var frame: CGRect
    var cornerRadius: CGFloat
    /// How far the favicon begins past the surface's leading edge.
    var lead: CGFloat
    /// How far the selection has gathered: 0 lies over a row, and 1 is the
    /// pill.
    var collapse: CGFloat = 0

    /// How much of the pill's arrow shows. It comes in over the last half of
    /// the way into the pill, once the title has left it room.
    var arrowOpacity: Double {
        Double(min(1, max(0, (collapse - Self.pressableCollapse) / (1 - Self.pressableCollapse))))
    }

    // MARK: - Actions - Gathering

    /// The edge by which a list of `size` loses the row whose surface is
    /// `surface`: the one it lies past, or the nearer one while it is in view.
    static func edge(ofRow surface: CGRect, in size: CGSize) -> VerticalEdge {
        -surface.minY >= surface.maxY - size.height ? .top : .bottom
    }

    /// How much of the row whose surface is `surface` lies past the edge of a
    /// list of `size`, from 0 for a row in view to 1 for one that is gone.
    static func shareOutOfView(ofRow surface: CGRect, in size: CGSize) -> CGFloat {
        min(1, max(0, max(-surface.minY, surface.maxY - size.height) / max(1, surface.height)))
    }

    /// How far the selection has gathered over the row whose surface is
    /// `surface` in a list of `size`: as much as the row has left view.
    static func collapse(ofRow surface: CGRect, in size: CGSize, reducesMotion: Bool) -> CGFloat {
        let share = shareOutOfView(ofRow: surface, in: size)
        let collapse = share * surface.height > roundingAllowance ? share : 0
        // Without a morph, show the arrow as soon as half the row is gone.
        guard reducesMotion else { return collapse }
        return collapse < snapShare ? 0 : 1
    }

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

    // MARK: - Actions - Content

    /// How far past the surface's leading edge a row begins, so that its
    /// favicon, which lies `rowLead` into the row, stands at `lead`.
    func contentOffset(ofLead rowLead: CGFloat) -> CGFloat {
        lead - rowLead
    }

    /// Where the row's content has faded out, past the surface's leading
    /// edge: beyond the whole row while the selection lies over it, and just
    /// past the favicon in `pill`.
    func contentEnd(into pill: Pill) -> CGFloat {
        let wide = frame.width + Self.fadeWidth
        let narrow = lead + pill.iconSize + Self.fadeWidth / 2
        // The title leaves ahead of the arrow, which comes over the last half.
        let share = min(1, collapse / Self.pressableCollapse)
        return wide + (narrow - wide) * (share * share * (3 - 2 * share))
    }
}
