using CrestCore.Contracts;

namespace CrestCore.Application;

/// How far the edge along `edge` of `layout` travels as a person drags it: a
/// side through its whole columns, down to a rail where every piece down it
/// has a form for one, and closed where it holds nothing; a bar through its
/// rows, down to those its pieces keep. `check` finds the first rule a
/// layout breaks.
internal sealed class LayoutEdgeTravel(DeviceLayout layout, LayoutEdge edge, LayoutEditRoom room, Func<DeviceLayout, LayoutProblem?> check) {
    #region Variables

    private readonly LayoutRegion region = layout.Region(edge);

    #endregion

    #region Actions - Measuring

    /// The depths it may settle at, a wide side between `least` and `most`.
    internal LayoutEdgeStops Stops(double least, double most) => edge.IsSide ? SideStops(least, most) : BarStops();

    private LayoutEdgeStops SideStops(double least, double most) {
        var rail = room.Columns.Sizes.Rail;
        List<LayoutEdgeStop> stops = [];
        if (region.Items.Count == 0) stops.Add(new(0, 0, 0));
        // A closed side opens once the drag is half a rail in.
        var standsAsRail = region.IsRail || region.Items.Count == 0 || check(layout.SettingWidth(edge, rail, room)) is null;
        if (standsAsRail) stops.Add(new(rail, rail, region.Items.Count == 0 ? rail / 2 : rail));
        stops.AddRange(room.Columns.SideWidths.Where(width => width > LayoutEdge.RailMaximumWidth && width >= least && width <= most)
            .Select(width => new LayoutEdgeStop(width, width, width)));
        // Each window keeps its sidebar's own width, so where the last whole
        // column would take it past `most`, it goes that far with the column.
        if (layout.Sidebar?.Edge == edge && room.Columns.Width(room.Columns.Across(most).Count) > most)
            stops.Add(new(most, most, most));
        return new(stops, standsAsRail ? null : rail,
            standsAsRail ? [] : [.. region.Items.SelectMany(item => item.Pieces()).Where(piece => !piece.Kind.HasRailForm).Select(piece => piece.Id)]);
    }

    private LayoutEdgeStops BarStops() {
        var kept = region.Items.OfType<LayoutRow>().Where(row => row.HoldsPieces).ToList();
        var stops = Enumerable.Range(kept.Count, LayoutEdge.MaximumBarRows - kept.Count + 1)
            .Select(rows => new LayoutEdgeStop(LayoutEdge.BarDepth(rows), rows, LayoutEdge.BarDepth(rows)));
        return new([.. stops], kept.Count == 0 ? null : LayoutEdge.BarDepth(kept.Count - 1),
            [.. kept.SelectMany(row => row.Pieces()).Where(piece => !piece.Kind.Role.IsEmptyRoom).Select(piece => piece.Id)]);
    }

    #endregion
}
