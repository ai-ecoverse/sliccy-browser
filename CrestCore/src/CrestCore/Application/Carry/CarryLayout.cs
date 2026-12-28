using CrestCore.Application;

namespace CrestCore.Contracts;

/// How the rows make room while a carry holds a measured row: the row it
/// lifted from `SourceFrame`, drawn by `SourceHolder` as `SourceArrangement`
/// lays it out, and the rows it hides; the room `Gap` opens, `GapLength` long
/// along its list; the tile layouts that grow or shrink; and the rows a
/// lifted selection takes out of its lists. A row's room closes along its
/// line where it gives way, which a tile's does not, and the room opens along
/// the line of the list it opens in. Where the lifted row `SharesLine` with
/// others of its split, the line stands as long without it and nothing
/// closes.
public sealed record CarryLayout(CarryRowId SourceId, LayoutFrame SourceFrame, Guid? SourceHolder,
    CarryArrangement SourceArrangement, IReadOnlyList<CarryRowId> HiddenIds, CarryGap? Gap, IReadOnlyList<CarryGrid> Grids,
    IReadOnlyList<CarryRow> Removed, double GapLength, bool SharesLine) {
    #region Static Variables

    /// How near two edges must come to count as meeting.
    private const double EdgeTolerance = 0.5;

    #endregion

    #region Variables

    /// Where the open room stands once the rows around it settle, or null
    /// while it opens none.
    internal LayoutFrame? GapFrame => Gap is { } gap
        ? gap.Arrangement.Axis.Placed(gap.Frame, Resting(gap.Arrangement.Axis.Start(gap.Frame), gap.Frame, gap.Holder, gap.Arrangement.Axis),
            GapLength)
        : null;

    /// Whether the lifted row's room closes along its line, as a row's does
    /// and a tile's, or one of several side by side, does not.
    internal bool ClosesSource => SourceArrangement.GivesWay && !SharesLine;

    /// The rooms that close as the carry takes rows out of their lists: those
    /// of a lifted selection's rows, or else the lifted row's where it gives
    /// way.
    private IEnumerable<(LayoutFrame Frame, Guid? Holder, CarryAxis Axis)> Closing =>
        Removed.Count > 0 ? Removed.Select(row => (row.Frame, row.Holder, row.Arrangement.Axis))
            : ClosesSource ? [(SourceFrame, SourceHolder, SourceArrangement.Axis)] : [];

    #endregion

    #region Actions - Sizing

    /// The layout with the lifted row at `source`.
    internal CarryLayout Holding(LayoutFrame source) => this with { SourceFrame = source };

    #endregion

    #region Actions - Reflecting

    /// The layout as `CarryScene.Reflected` turns the scene it was laid out
    /// over. Its own inverse.
    internal CarryLayout Reflected() => this with {
        SourceFrame = SourceFrame.Reflected(),
        Gap = Gap is { } gap ? gap with { Frame = gap.Frame.Reflected() } : null,
        Grids = [.. Grids.Select(grid => grid with { Frame = grid.Frame.Reflected() })],
        Removed = [.. Removed.Select(row => row with { Frame = row.Frame.Reflected() })],
    };

    #endregion

    #region Actions - Projecting

    /// Whether the carry hides the row `id`.
    internal bool Hides(CarryRowId id) => HiddenIds.Contains(id);

    /// Where `row` stands once the rows make room, or null where the carry
    /// hides it. A tile stands where the tile layout places it.
    internal LayoutFrame? Frame(CarryRow row) {
        if (!row.Arrangement.GivesWay) return row.Frame;
        if (Hides(row.Key)) return null;
        return Projected(row.Frame, row.Holder, row.Arrangement,
            containsGap: row.Key.Kind.OpensList && Gap?.ContainingFolders.Contains(row.Key.Id) == true);
    }

    /// Where `row` stands with no room open: once the rows the carry lifted
    /// close up and the tile layouts settle, or null where the carry hides
    /// it.
    internal LayoutFrame? Resting(CarryRow row) => (this with { Gap = null }).Frame(row);

    /// Whether a list `section` at `frame`, drawn by `holder`, holds the
    /// open room: it is the room's list, it stands in a folder around it, or
    /// it reaches over it along its line.
    internal bool HoldsGap(CarrySection section, LayoutFrame frame, Guid? holder) {
        if (Gap is not { } gap || holder != gap.Holder) return false;
        var axis = gap.Arrangement.Axis;
        double at = axis.Start(gap.Frame);
        return section == gap.Section
            || (section.ParentFolderId is { } parent && gap.ContainingFolders.Contains(parent))
            || (axis.Start(frame) < at && axis.End(frame) >= at);
    }

    /// Where `frame`, drawn by `holder` as `arrangement` lays it out, stands
    /// once the rows before it along its line settle, longer by the open room
    /// where it holds it, or past the room where it stands after it.
    internal LayoutFrame Projected(LayoutFrame frame, Guid? holder, CarryArrangement arrangement, bool containsGap) {
        var axis = arrangement.Axis;
        double start = Resting(axis.Start(frame), frame, holder, axis);
        var result = axis.Placed(frame, start, Resting(axis.End(frame), frame, holder, axis) - start);
        if (Gap is not { } gap || GapFrame is not { } room || holder != gap.Holder || axis != gap.Arrangement.Axis
            || !axis.SharesLine(frame, gap.Frame))
            return result;
        if (containsGap) return axis.Placed(result, axis.Start(result), axis.Length(result) + GapLength);
        return axis.Start(result) >= axis.Start(room) - EdgeTolerance
            ? axis.Placed(result, axis.Start(result) + GapLength, axis.Length(result))
            : result;
    }

    /// Where a point `at` along `axis` in the line of `frame`, drawn by
    /// `holder`, settles: back by the rows the carry lifted before it in that
    /// line, and, down a sidebar's column, down or up by the tile layouts
    /// above it that grow or shrink.
    private double Resting(double at, LayoutFrame frame, Guid? holder, CarryAxis axis) {
        double result = at;
        foreach (var closing in Closing)
            if (closing.Holder == holder && closing.Axis == axis && axis.SharesLine(frame, closing.Frame))
                result -= Math.Min(axis.Length(closing.Frame), Math.Max(0, at - axis.Start(closing.Frame)));
        if (holder is null && axis == CarryAxis.Down) {
            foreach (var grid in Grids)
                if (axis.SharesLine(frame, grid.Frame) && at >= grid.Frame.MaxY - EdgeTolerance) result += grid.HeightDelta;
        }
        return result;
    }

    #endregion
}
