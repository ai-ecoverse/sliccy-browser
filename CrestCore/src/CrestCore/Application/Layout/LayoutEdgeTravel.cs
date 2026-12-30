using CrestCore.Contracts;

namespace CrestCore.Application;

/// How far the edge along `edge` of `layout` travels as a person drags it: a
/// side through its whole columns, down to a rail where every piece down it
/// has a form for one, and closed where it holds nothing; a bar through its
/// rows, down to those its pieces keep. `measuring` says how narrow the
/// sidebar goes, and `check` finds the first rule a layout breaks.
internal sealed class LayoutEdgeTravel(DeviceLayout layout, LayoutEdge edge, LayoutEditRoom room, LayoutMeasuring measuring,
    Func<DeviceLayout, LayoutProblem?> check) {
    #region Variables

    private readonly LayoutRegion region = layout.Region(edge);

    #endregion

    #region Actions - Measuring

    /// The depths it may settle at.
    internal LayoutEdgeStops Stops => edge.IsSide ? SideStops() : BarStops();

    private LayoutEdgeStops SideStops() {
        var isSidebar = layout.Sidebar?.Edge == edge;
        var least = isSidebar ? measuring.DragFloor(region) : LayoutEdge.WideMinimumWidth;
        var most = isSidebar ? LayoutEdge.SidebarMaximumWidth : LayoutEdge.WideMaximumWidth;
        var rail = room.Columns.Sizes.Rail;
        List<LayoutEdgeStop> stops = [];
        if (region.Items.Count == 0) stops.Add(new(0, 0, 0));
        // A closed side opens once the drag is half a rail in.
        var standsAsRail = region.IsRail || region.Items.Count == 0 || check(layout.SettingWidth(edge, rail, room)) is null;
        if (standsAsRail) stops.Add(new(rail, rail, region.Items.Count == 0 ? rail / 2 : rail));
        var widths = room.Columns.SideWidths.Where(width => width > LayoutEdge.RailMaximumWidth && width >= least && width <= most).ToList();
        // Each window keeps its sidebar's own width, so it goes as narrow as
        // its edge takes it outside the editor, and where the last whole
        // column would take it past `most`, that far with the column.
        if (isSidebar && widths.FirstOrDefault() != least) widths.Insert(0, least);
        if (isSidebar && widths[^1] < most && room.Columns.Width(room.Columns.Across(most).Count) > most) widths.Add(most);
        stops.AddRange(widths.Select(width => new LayoutEdgeStop(width, width, width)));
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
