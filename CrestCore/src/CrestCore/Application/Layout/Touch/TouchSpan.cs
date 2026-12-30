using CrestCore.Contracts;

namespace CrestCore.Application;

/// How far something reaches along the run it stands in, which is what a piece
/// carried by touch passes on its way.
internal sealed record TouchSpan(double Middle, double Length) {
    #region Actions

    /// What `frame` takes of a run that goes across, or of one that goes down.
    public static TouchSpan Of(LayoutFrame frame, bool isAcross) => isAcross ? new(frame.MidX, frame.Width) : new(frame.MidY, frame.Height);

    /// Where a carried piece passes this one. A piece `lifted` out of the same
    /// run leaves its place free and this one closes up into it, so the piece
    /// passes halfway there and never has to go further than its next place.
    public double Boundary(TouchSpan? lifted) {
        if (lifted is null || lifted.Middle == Middle) return Middle;
        var closing = Math.Min(Length, lifted.Length) / 2;
        return lifted.Middle < Middle ? Middle - closing : Middle + closing;
    }

    /// Before which of what it passes at `boundaries` a finger at `position`
    /// puts a piece. What isn't drawn, such as a button in a More menu, has
    /// none; the piece keeps to whichever drawn neighbour it is nearer.
    public static int Index(double position, IReadOnlyList<double?> boundaries) {
        var drawn = boundaries.Select((boundary, number) => (Number: number, Boundary: boundary)).Where(each => each.Boundary is not null)
            .Select(each => (each.Number, Boundary: each.Boundary!.Value)).ToList();
        var past = drawn.FindIndex(each => each.Boundary >= position);
        if (past < 0) return drawn.Count == 0 ? 0 : drawn[^1].Number + 1;
        var next = drawn[past];
        if (past == 0) return next.Number;
        var last = drawn[past - 1];
        return position - last.Boundary <= next.Boundary - position ? last.Number + 1 : next.Number;
    }

    #endregion
}
