using CrestCore.Application;

namespace CrestCore.Contracts;

/// Everything a platform measured for a carry, in window points: the rows it
/// shows and places, the marks drawn among them, the zones a carry may aim
/// at, each Space's sidebar column, the sidebar viewports and scroll regions
/// that clip them, the cards the page shows, the edges the holders of the
/// rows stand along, where the window shows what a carry floats over, or
/// null where unmeasured, the measures the platform draws by, and whether the
/// window reads right to left, its lines starting at their right end. Every
/// frame counts from the window's left edge either way. A platform sends each
/// row once, the carried row included while its list still places it.
public sealed record CarryScene(IReadOnlyList<CarryRow> Rows, IReadOnlyList<CarryMark> Marks, IReadOnlyList<CarryZone> Zones,
    IReadOnlyList<CarryColumn> Columns, IReadOnlyList<CarryClip> Viewports, IReadOnlyList<CarryClip> ScrollRegions,
    IReadOnlyList<CarryCard> Cards, IReadOnlyList<CarryHolder> Holders, LayoutFrame? Bounds, CarryMetrics Metrics,
    bool ReadsRightToLeft) {
    #region Actions - Reflecting

    /// The scene turned round, so a window that reads right to left stands as
    /// one that reads left to right would, and every rule of a carry reads it
    /// from the left. The edges its holders stand along already count from
    /// where reading starts, so they stay. Its own inverse.
    internal CarryScene Reflected() => this with {
        Rows = [.. Rows.Select(row => row with { Frame = row.Frame.Reflected() })],
        Marks = [.. Marks.Select(mark => mark with { Frame = mark.Frame.Reflected() })],
        Zones = [.. Zones.Select(zone => zone with { Frame = zone.Frame.Reflected() })],
        Columns = [.. Columns.Select(column => column with { Frame = column.Frame.Reflected() })],
        Viewports = [.. Viewports.Select(viewport => viewport with { Frame = viewport.Frame.Reflected() })],
        ScrollRegions = [.. ScrollRegions.Select(region => region with { Frame = region.Frame.Reflected() })],
        Cards = [.. Cards.Select(card => card with { Frame = card.Frame.Reflected() })],
        Bounds = Bounds?.Reflected(),
        ReadsRightToLeft = !ReadsRightToLeft,
    };

    #endregion

    #region Actions - Rows

    /// The row `id` of `spaceId`, in view or not.
    internal CarryRow? Row(CarryRowId id, Guid spaceId) => Rows.FirstOrDefault(row => row.Key == id && row.SpaceId == spaceId);

    /// The rows of `spaceId` in view, those drawn inside another row included.
    internal IReadOnlyList<CarryRow> Shown(Guid spaceId) => [.. Rows.Where(row => row.SpaceId == spaceId && row.Shown)];

    /// The rows of `spaceId` a list stands in, in view or not.
    internal IEnumerable<CarryRow> Placed(Guid spaceId) => Rows.Where(row => row.SpaceId == spaceId && row.Parent is null);

    /// The rows in view of the list `section` of `spaceId` that `holder`
    /// drew, in the order it shows them.
    internal IReadOnlyList<CarryRow> Run(CarrySection section, Guid spaceId, Guid? holder) =>
        Ordered(Placed(spaceId).Where(row => row.Shown && row.Section == section && row.Holder == holder));

    /// `rows` in the order their holders show them.
    internal static IReadOnlyList<CarryRow> Ordered(IEnumerable<CarryRow> rows) =>
        [.. rows.OrderBy(row => row, Comparer<CarryRow>.Create((first, second) =>
            first.Arrangement.Precedes(first.Frame, second.Frame) ? -1
                : second.Arrangement.Precedes(second.Frame, first.Frame) ? 1 : 0))];

    #endregion

    #region Actions - Holders

    /// How the parts of `row`, a tab's, float out of it where it is too
    /// short across for them: from the edge its holder stands along.
    internal CarryFloat Float(CarryRow row) =>
        new(row.Arrangement, Holders.FirstOrDefault(holder => holder.Id == row.Holder)?.Edge, Metrics, Bounds);

    #endregion

    #region Actions - Columns

    /// The Space whose sidebar column the pointer at `point` is over, within
    /// the viewport that clips it.
    internal Guid? ColumnAt(CarryPoint point) =>
        Columns.FirstOrDefault(column => Clipped(column.Frame, scrollRegionId: null, column.ViewportId) is { } frame
            && frame.Contains(point.X, point.Y))?.SpaceId;

    /// Where the sidebar column of `spaceId` stands, or null where none shows.
    internal LayoutFrame? ColumnOf(Guid spaceId) => Columns.FirstOrDefault(column => column.SpaceId == spaceId)?.Frame;

    /// `frame` within the scroll region and the viewport that clip it, or
    /// null where either is gone or leaves nothing of it.
    internal LayoutFrame? Clipped(LayoutFrame frame, Guid? scrollRegionId, Guid? viewportId) {
        LayoutFrame? clipped = frame;
        if (scrollRegionId is { } regionId) {
            if (ScrollRegion(regionId) is not { } region) return null;
            clipped = clipped.Intersection(region);
            if (clipped is null || clipped.IsEmpty) return null;
        }
        if (viewportId is { } id) {
            if (Viewport(id) is not { } viewport) return null;
            clipped = clipped.Intersection(viewport);
            if (clipped is null || clipped.IsEmpty) return null;
        }
        return clipped;
    }

    /// Where the scroll region `id` shows its rows.
    internal LayoutFrame? ScrollRegion(Guid id) => ScrollRegions.FirstOrDefault(region => region.Id == id)?.Frame;

    /// Where the sidebar viewport `id` shows its column.
    internal LayoutFrame? Viewport(Guid id) => Viewports.FirstOrDefault(viewport => viewport.Id == id)?.Frame;

    #endregion
}
