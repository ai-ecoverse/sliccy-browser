using CrestCore.Contracts;

namespace CrestCore.Application;

/// Where the grip that moves the group standing at `group` whole stands: on the
/// line of the ring round the group, as a piece's grabbers do, by the middle
/// of the first of its edges with room for one. Across a row that is over the
/// group, under it, or at one of its ends; down a rail, whose pieces stand too
/// close for one between them, the side toward the page or the other. It keeps
/// clear of `taken`, what stands round the group, and within `canvas`. A group
/// with no such room has it just past the end of an edge. `facts` say how the
/// platform draws it.
internal sealed class GroupGrip(LayoutFrame group, bool isAcross, LayoutFrame canvas, IReadOnlyList<LayoutFrame> taken, LayoutGripFacts facts) {
    #region Types

    /// An edge of the group: whether it runs up and down, and the strip along
    /// it, as deep as it is asked, of a frame.
    private sealed record Edge(bool IsUpright, Func<LayoutFrame, double, LayoutFrame> Strip) {
        /// `frame` grown by `outward` past the edge and its opposite, and by
        /// `along` past each of its ends.
        public LayoutFrame Grown(LayoutFrame frame, double outward, double along) =>
            IsUpright ? frame.Grown(outward, along) : frame.Grown(along, outward);

        /// Where `frame` starts and stops along the edge.
        public (double Start, double Stop) Run(LayoutFrame frame) => IsUpright ? (frame.Y, frame.MaxY) : (frame.X, frame.MaxX);
    }

    #endregion

    #region Static Variables

    private static readonly Edge Leading = new(IsUpright: true, (frame, depth) => frame.Leading(depth));
    private static readonly Edge Trailing = new(IsUpright: true, (frame, depth) => frame.Trailing(depth));
    private static readonly Edge Over = new(IsUpright: false, (frame, depth) => frame.Top(depth));
    private static readonly Edge Under = new(IsUpright: false, (frame, depth) => frame.Bottom(depth));

    /// What a grip may stand short of whole within the canvas, for what
    /// rounding leaves.
    private const double Rounding = 0.5;

    #endregion

    #region Variables

    /// The group's edges, the one it takes first where it has room first.
    private IReadOnlyList<Edge> Edges =>
        isAcross ? [Over, Under, Leading, Trailing] : group.MidX < canvas.MidX ? [Trailing, Leading] : [Leading, Trailing];

    /// How far the far side of a grip on the ring's line stands from the group.
    private double Outset => facts.RingLine + facts.Thickness / 2;

    #endregion

    #region Actions - Placing

    /// Where the grip of `piece`, the group, draws and takes a press, or null
    /// where the canvas has no room for it at all.
    public StandingGrip? Place(Guid piece) {
        foreach (var past in new[] { 0, Math.Max(canvas.Width, canvas.Height) })
            foreach (var edge in Edges)
                if (Along(edge, past) is { } frame) {
                    // Between two pieces of a row it takes no press of the next.
                    var outward = isAcross && edge.IsUpright ? 0 : facts.Reach;
                    var hit = edge.Strip(edge.Grown(frame, outward, facts.Reach), Outset + outward);
                    return new(piece, frame, hit, group.Union(hit).Grown(facts.Reach, facts.Reach));
                }
        return null;
    }

    /// Where the grip draws along `edge`, as near its middle as what is taken
    /// lets it and as long as it can, reaching at the most `past` the ends of
    /// the edge; null where that leaves it too short, or the canvas ends
    /// before it.
    private LayoutFrame? Along(Edge edge, double past) {
        var strip = edge.Grown(edge.Strip(group.Grown(Outset, Outset), facts.Thickness), 0, past - Outset - facts.Clearance);
        if (strip.Intersection(canvas) is not { } room || (edge.IsUpright ? room.Width : room.Height) <= facts.Thickness - Rounding) return null;
        var middle = edge.IsUpright ? group.MidY : group.MidX;
        var spots = Gaps(edge, room).Where(gap => gap.Stop - gap.Start >= facts.Least).Select(gap => Spot(gap.Start, gap.Stop, middle)).ToList();
        if (spots.Count == 0) return null;
        var (start, length) = spots.OrderByDescending(spot => spot.Length).ThenBy(spot => Math.Abs(spot.Start + spot.Length / 2 - middle)).First();
        return edge.IsUpright
            ? room with { Y = start, Width = facts.Thickness, Height = length }
            : room with { X = start, Width = length, Height = facts.Thickness };
    }

    /// What is left of `room`, a strip along `edge`, between what is taken.
    private IEnumerable<(double Start, double Stop)> Gaps(Edge edge, LayoutFrame room) {
        var (start, end) = edge.Run(room);
        foreach (var held in taken.Where(room.Intersects).Select(edge.Run).OrderBy(run => run.Start)) {
            yield return (start, held.Start);
            start = Math.Max(start, held.Stop);
        }
        yield return (start, end);
    }

    /// The longest grip from `start` to `stop`, as near `middle` as it stands.
    private (double Start, double Length) Spot(double start, double stop, double middle) {
        var length = Math.Min(facts.Length, stop - start);
        return (Math.Min(Math.Max(middle - length / 2, start), stop - length), length);
    }

    #endregion
}
