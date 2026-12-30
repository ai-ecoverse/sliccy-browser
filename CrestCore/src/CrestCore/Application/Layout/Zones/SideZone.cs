using CrestCore.Contracts;

namespace CrestCore.Application;

/// The side `region`, which stands at `frame`: a piece that goes in a row lands
/// in the one under the pointer, and any other beside what stands on the line
/// there, or on a line of its own between two others. The column it lands at
/// follows its leading edge, and the layout finds what room a line has.
internal sealed class SideZone(LayoutRegion region, LayoutFrame frame) : LayoutZone {
    #region Types

    /// What stands side by side across the side: the room from the first of it
    /// to the last, as tall as the tallest, and each item that stays while the
    /// piece is carried.
    private sealed record Line(LayoutFrame Band, IReadOnlyList<(Guid Id, LayoutFrame Frame)> Items) {
        /// How near its top or bottom, over what stands on it, a piece goes
        /// above or below it rather than beside.
        private const double EdgeReach = 12;

        /// Whether a piece with its pointer at `pointer` goes on the line:
        /// anywhere level with it, but not near its top or bottom over what
        /// stands there.
        public bool Takes(CarryPoint pointer) {
            var isOver = Items.Any(item => item.Frame.X <= pointer.X && pointer.X <= item.Frame.MaxX);
            var reach = isOver ? Math.Min(EdgeReach, Band.Height / 4) : 0;
            return pointer.Y >= Band.Y + reach && pointer.Y <= Band.MaxY - reach;
        }
    }

    #endregion

    #region Actions - Aiming

    public override LayoutTarget? Target(CarriedPiece carried) {
        if (!carried.IsOver(frame)) return null;
        if (region.Items.OfType<LayoutRow>().FirstOrDefault(row => TakesInRow(carried, row)) is { } row)
            return new LayoutRowTarget(region.Edge, row.Id, carried.Index(row.Items));
        var grid = carried.Columns.Across(frame.Width);
        var across = carried.Pointer.X - frame.X - carried.Columns.Sizes.Inset;
        var held = carried.Pieces.FirstOrDefault(piece => piece.Id == carried.Piece.Id)?.Frame.Width * carried.Grab ?? 0;
        var column = (int)Math.Round((across - held) / grid.Pitch, MidpointRounding.AwayFromZero);
        var lines = Lines(carried);
        // Counted among the items once the carried one is lifted out, as the
        // move inserts it.
        var index = lines.Where(line => carried.Pointer.Y > line.Band.MidY).Sum(line => line.Items.Count);
        return lines.FirstOrDefault(line => line.Takes(carried.Pointer)) is { Items: [var (beside, _), ..] }
            ? new LayoutLineTarget(region.Edge, beside, index, column, Over: Math.Clamp((int)Math.Floor(across / grid.Pitch), 0, grid.Count - 1))
            : new LayoutColumnTarget(region.Edge, index, column);
    }

    /// Whether the piece goes in `row`: a button from anywhere over it, and any
    /// other piece a row takes from over its middle, so it still goes above or
    /// below the row.
    private static bool TakesInRow(CarriedPiece carried, LayoutRow row) => carried.Piece.Kind.SharesRows && carried.Row(row.Id) is { } band
        && carried.IsOver(band.Grown(0, carried.Piece.Kind.IsControl ? 0 : -band.Height / 4));

    /// The lines down the side, from its top.
    private List<Line> Lines(CarriedPiece carried) {
        List<Line> lines = [];
        foreach (var item in region.Items) {
            var stood = item is LayoutRow ? carried.Row(item.Id) : carried.Pieces.FirstOrDefault(piece => piece.Id == item.Id)?.Frame;
            if (stood is null) continue;
            if (lines.LastOrDefault()?.Band.Y != stood.Y) lines.Add(new(stood, []));
            var line = lines[^1];
            lines[^1] = new(line.Band.Union(stood), item.Id == carried.Piece.Id ? line.Items : [.. line.Items, (item.Id, stood)]);
        }
        return lines;
    }

    #endregion
}
