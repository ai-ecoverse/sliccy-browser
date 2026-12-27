using CrestCore.Contracts;

namespace CrestCore.Application;

/// The bar `region`, which stands at `frame`: a piece goes in the row nearest
/// the pointer, and in a new one, `band` deep, just past the bar's inner edge
/// while it has room for one.
internal sealed class BarZone(LayoutRegion region, LayoutFrame frame, double band) : LayoutZone {
    #region Actions - Aiming

    public override LayoutTarget? Target(CarriedPiece carried) {
        var isTop = region.Edge == LayoutEdge.Top;
        var rows = region.Items.OfType<LayoutRow>().ToList();
        if (!carried.IsOver(frame)) {
            if (!carried.IsOver(frame with { Y = isTop ? frame.MaxY : frame.Y - band, Height = band })) return null;
            if (rows.Count < LayoutEdge.MaximumBarRows) return new LayoutNewRowTarget(region.Edge, isTop ? region.Items.Count : 0);
        }
        var nearest = rows.Where(row => carried.Row(row.Id) is not null).MinBy(row => Distance(carried.Pointer.Y, carried.Row(row.Id)!));
        return nearest is null ? null : new LayoutRowTarget(region.Edge, nearest.Id, carried.Index(nearest.Items));
    }

    private static double Distance(double y, LayoutFrame row) => Math.Max(0, Math.Max(row.Y - y, y - row.MaxY));

    #endregion
}
