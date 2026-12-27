using CrestCore.Contracts;

namespace CrestCore.Application;

/// Stands the grip that moves a group whole on `canvas`, the layout editor's:
/// out of the presses of the handles of `edges` and `corners`, of the group's
/// own grabber and of the badge that removes it, and clear of every other of
/// `pieces`. `facts` say how the platform draws them.
internal sealed class GroupGrips(
    LayoutFrame canvas, IReadOnlyList<LayoutEdgePlacement> edges, IReadOnlyList<LayoutCornerPlacement> corners, IReadOnlyList<StandingPiece> pieces,
    LayoutGripFacts facts) {
    #region Variables

    /// Where the handles of the window's edges and corners take a press.
    private readonly IReadOnlyList<LayoutFrame> handles = [.. edges.Select(edge => HandlePress(edge, facts)), .. corners.Select(corner => HandlePress(corner, facts))];

    #endregion

    #region Actions - Placing

    /// Where the grip of `group` stands, or null where the canvas has no room
    /// for it.
    public StandingGrip? Place(StandingPiece group) {
        var plates = pieces.Where(piece => piece.Id != group.Id).Select(piece => piece.Frame.Grown(-facts.PlateInset, -facts.PlateInset));
        var presses = handles.Append(Badge(group.Frame)).Select(press => press.Grown(facts.Reach, facts.Reach));
        IReadOnlyList<LayoutFrame> taken = [.. plates, .. new[] { GrabberPress(group) }.OfType<LayoutFrame>(), .. presses];
        return new GroupGrip(group.Frame, group.Form.IsAcross, canvas, taken, facts).Place(group.Id);
    }

    #endregion

    #region Actions - Measuring

    /// Where the handle in the middle of `edge`'s inner edge takes a press.
    private static LayoutFrame HandlePress(LayoutEdgePlacement edge, LayoutGripFacts facts) {
        var (frame, along, across) = (edge.Frame, facts.HandleLength / 2, facts.HandleDepth / 2);
        return edge.Edge.IsSide
            ? new LayoutFrame(edge.Edge == LayoutEdge.Leading ? frame.MaxX : frame.X, frame.MidY, 0, 0).Grown(across, along)
            : new LayoutFrame(frame.MidX, edge.Edge == LayoutEdge.Top ? frame.MaxY : frame.Y, 0, 0).Grown(along, across);
    }

    /// Where the handle on `corner`'s inner tip takes a press.
    private static LayoutFrame HandlePress(LayoutCornerPlacement corner, LayoutGripFacts facts) {
        var (x, y) = corner.Tip;
        return new LayoutFrame(x, y, 0, 0).Grown(facts.CornerHandle / 2, facts.CornerHandle / 2);
    }

    /// Where the badge on the top trailing corner of a group at `frame`
    /// stands, kept inside the canvas.
    private LayoutFrame Badge(LayoutFrame frame) => new(
        Math.Min(frame.MaxX - facts.Badge + facts.BadgeReach, canvas.Width - facts.Badge - 1), Math.Max(1, frame.Y - facts.BadgeReach),
        facts.Badge, facts.Badge);

    /// Where the grabber that sizes `group` along its run takes a press, or
    /// null where it takes only one size.
    private LayoutFrame? GrabberPress(StandingPiece group) {
        if (group.Resizing.Span is not { } span || (span.Maximum <= span.Minimum && !span.Grows)) return null;
        var ring = group.Frame.Grown(facts.RingLine, facts.RingLine);
        return group.Form.IsAcross
            ? ring.Trailing(0).Grown(facts.GrabberReach, 0)
            : ring.Bottom(0).Grown(0, facts.GrabberReach);
    }

    #endregion
}
