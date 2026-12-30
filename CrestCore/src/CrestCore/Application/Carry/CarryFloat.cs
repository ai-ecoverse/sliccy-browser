using CrestCore.Contracts;

namespace CrestCore.Application;

/// How the parts of a tab's row float out of it once the row is too short
/// across for them to lie on it: as one cluster laid along the line its
/// holder's rows run, a gap off the row across that line toward the
/// window's middle from the edge the holder stands along, each part as big
/// as the platform draws one, the cluster kept within the window.
internal sealed class CarryFloat {
    #region Variables

    /// The line the parts lie along, as the holder's rows run.
    private readonly CarryAxis along;

    /// The line the cluster comes out of its row along, across the first.
    private readonly CarryAxis outward;

    /// The window's middle lies further along `outward` than the row.
    private readonly bool inwardIsForward;

    private readonly CarryMetrics metrics;

    /// Where the window shows what the cluster floats over, or null where
    /// unmeasured.
    private readonly LayoutFrame? bounds;

    #endregion

    #region Constructors

    /// How the parts float out of rows `arrangement` lays out for a holder
    /// along `edge`, or below and after them for a holder that names none,
    /// each `metrics` big, within `bounds`.
    internal CarryFloat(CarryArrangement arrangement, LayoutEdge? edge, CarryMetrics metrics, LayoutFrame? bounds) {
        along = arrangement.Axis;
        outward = along.Cross;
        inwardIsForward = edge is null || outward.Along(edge.Inward) >= 0;
        this.metrics = metrics;
        this.bounds = bounds;
    }

    #endregion

    #region Actions - Floating

    /// The `count` parts of a row at `row`, floated out of it where the row
    /// is too short across for each to have the least it needs, or null
    /// where they lie on it. The cluster stands centred on the row along
    /// its line, on the side toward the window's middle, or on the other
    /// side where the window has no room there, and along its line no
    /// further out than the window.
    internal CarryFloatingParts? Parts(LayoutFrame row, int count) {
        if (count == 0 || row.Width >= count * metrics.PartLength) return null;
        double size = metrics.FloatingPartSize, gap = metrics.FloatingGap, length = size * count;
        var room = bounds?.Inset(gap, gap, gap, gap);
        double after = outward.End(row) + gap, before = outward.Start(row) - gap - size;
        double start = inwardIsForward ? after : before;
        if (room is not null && (start < outward.Start(room) || start + size > outward.End(room))) start = inwardIsForward ? before : after;
        double first = along.Middle(row) - (length / 2);
        if (room is not null) first = Math.Max(along.Start(room), Math.Min(first, along.End(room) - length));
        var frame = outward.Placed(along.Placed(row, first, length), start, size);
        var parts = Enumerable.Range(0, count).Select(index => along.Placed(frame, first + (index * size), size));
        return new(frame, [.. parts], row);
    }

    /// The part of `parts` level with `pointer` along their line: the one
    /// under it in the cluster, and over the row or the gap, the one it
    /// stands beside, the nearer end's beyond them.
    internal int Lit(CarryFloatingParts parts, CarryPoint pointer) =>
        CarryTabDrop.PartAt(along.Along(pointer), along.Start(parts.Frame), along.Length(parts.Frame), parts.Parts.Count);

    /// The cluster of `parts` reaching back across the gap to the row they
    /// came out of, as wide along their line as the wider of the two, which
    /// keeps them open while the pointer crosses it.
    internal LayoutFrame Bridge(CarryFloatingParts parts) {
        double first = Math.Min(along.Start(parts.Frame), along.Start(parts.Row));
        double last = Math.Max(along.End(parts.Frame), along.End(parts.Row));
        double start = Math.Min(outward.Start(parts.Frame), outward.End(parts.Row));
        double end = Math.Max(outward.End(parts.Frame), outward.Start(parts.Row));
        return outward.Placed(along.Placed(parts.Frame, first, last - first), start, end - start);
    }

    #endregion
}
