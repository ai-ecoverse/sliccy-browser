using CrestCore.Contracts;

namespace CrestCore.Application;

#region Types

/// A place a group opens for what is dragged over it: before the button at
/// `Index`, the group divided as `Split` says. `X` and `Y` are the middle of
/// the room it opens there, in a square one point wide.
internal sealed record LayoutGroupSpot(int Index, LayoutSplit Split, double X, double Y) {
    /// How far the spot's middle stands from the point at `x` and `y`.
    public double Distance(double x, double y) => Math.Sqrt(Math.Pow(X - x, 2) + Math.Pow(Y - y, 2));

    /// Whether `target` is this spot.
    public bool Is(LayoutGroupTarget? target) => target is not null && Index == target.Index && Split == target.Split;
}

#endregion

/// The places a button or a group of them offers for `joining` where `form`
/// draws it, in one line where only one fits: each of them one the place can
/// draw. The group's own buttons keep to where they stand. One gives up half
/// its room, or where they stand one after another the rest part, and only the
/// fourth, which makes two by two, may take any quarter. A button dragged out
/// of the group goes among the others, or back where it was. A group that is
/// full offers none.
internal sealed class LayoutGroupSpots(LayoutActions group, LayoutActions joining, LayoutForm form, bool oneLine) {
    #region Static Variables

    /// How much nearer another spot has to stand than the one aimed at before
    /// the aim moves there, so a pointer at a border doesn't hunt.
    private const double Hold = 0.05;

    /// How far apart two spots' middles stand and still open one place.
    private const double Same = 1e-3;

    #endregion

    #region Variables

    /// The group without what is dragged out of it.
    private readonly LayoutActions held = Without(group, joining);

    /// Where a button dragged out of the group stood in it, and the room it
    /// had there; null for one from anywhere else.
    private readonly (LayoutGroupSpot Spot, LayoutFrame Room)? home = Home(group, joining, form, oneLine);

    private int Total => held.Cells.Count + joining.Cells.Count;

    /// How the group stands without what is dragged.
    private LayoutCellArrangement Standing => Drawn(held, form, oneLine);

    #endregion

    #region Actions - Reading

    private static LayoutActions Without(LayoutActions group, LayoutActions joining) =>
        group.Cells.Where(cell => joining.Cells.Any(dragged => dragged.Id == cell.Id))
            .Aggregate(group, (left, cell) => left.Without(cell.Id) ?? LayoutActions.EmptyGroup);

    private static (LayoutGroupSpot Spot, LayoutFrame Room)? Home(LayoutActions group, LayoutActions joining, LayoutForm form, bool oneLine) {
        var at = group.Cells.ToList().FindIndex(cell => joining.Cells is [var dragged] && dragged.Id == cell.Id);
        if (at < 0) return null;
        var room = Drawn(group, form, oneLine).Parts[at];
        return (new(at, group.Split, room.MidX, room.MidY), room);
    }

    private static LayoutCellArrangement Drawn(LayoutActions actions, LayoutForm form, bool oneLine) =>
        LayoutCellArrangement.InRun(actions.Cells.Count, form, oneLine) ?? actions.Arrangement;

    #endregion

    #region Actions - Offering

    /// Every spot, once for each place it opens, or for each side of the
    /// others where several buttons are dragged into more than a run. Where
    /// two ways open the same one, the way that keeps the dragged as they
    /// stood, then the one that moves the others least, and then the group's
    /// own split before another. A button of the group's own spot comes first.
    public IReadOnlyList<LayoutGroupSpot> All() {
        if (joining.Cells.Count == 0 || Total > LayoutActions.MaximumCells) return [];
        if (held.Cells.Count == 0) return [new(0, joining.IsGroup ? joining.Split : held.Split, 0.5, 0.5)];
        var bySide = joining.Cells.Count > 1 && LayoutCellArrangement.InRun(Total, form, oneLine) is null;
        double Place(double at) => bySide ? Math.Sign(Math.Round(at - 0.5, 3)) : Math.Round(at, 3);
        var spots = Ways().GroupBy(way => (Place(way.Spot.X), Place(way.Spot.Y)))
            .Select(ways => ways.OrderByDescending(way => way.Keeps).ThenBy(way => way.Travel).First().Spot);
        return home is var (own, _) ? [own, .. spots.Where(spot => spot.Distance(own.X, own.Y) > Same)] : [.. spots];
    }

    /// The spot nearest the point at `x` and `y`, from the group's leading
    /// top corner in parts of its width and height, or the one `aimed` at
    /// before while no other is clearly nearer; null where there is none. A
    /// button not yet dragged out of the room it had stays there.
    public LayoutGroupSpot? Nearest(double x, double y, LayoutGroupTarget? aimed) {
        if (home is var (own, room) && own.Is(aimed) && room.Contains(x, y)) return own;
        var spots = All();
        var nearest = spots.MinBy(spot => spot.Distance(x, y));
        var last = spots.FirstOrDefault(spot => spot.Is(aimed));
        return last is not null && nearest is not null && last.Distance(x, y) <= nearest.Distance(x, y) + Hold ? last : nearest;
    }

    /// Each way the dragged may stand among the others, whether it `Keeps`
    /// them side by side or over one another as they stood, and how far the
    /// others move for it.
    private IEnumerable<(LayoutGroupSpot Spot, bool Keeps, double Travel)> Ways() {
        static (int Across, int Down) Stands(IEnumerable<LayoutFrame> parts) =>
            (parts.Select(part => part.X).Distinct().Count(), parts.Select(part => part.Y).Distinct().Count());
        var standing = Standing;
        foreach (var (split, grown) in Grown())
            for (var index = 0; index <= held.Cells.Count; index++)
                if (Opens(grown, standing, index)) {
                    var room = grown.Parts.Skip(index).Take(joining.Cells.Count).ToList();
                    yield return (new(index, split, room.Average(part => part.MidX), room.Average(part => part.MidY)),
                        Stands(room) == Stands(joining.Parts), grown.Travel(standing, index, joining.Cells.Count));
                }
    }

    /// How as many buttons as there would be stand here, by the split that
    /// arranges them so.
    private IEnumerable<(LayoutSplit Split, LayoutCellArrangement As)> Grown() =>
        LayoutCellArrangement.InRun(Total, form, oneLine) is { } run
            ? [(group.Split.First(split => split.Arrangement(Total).StandsAs(run)) ?? group.Split, run)]
            : held.Split.BeforeOthers().Select(split => (split, split.Arrangement(Total)));

    /// Whether `grown` opens a spot at `index`: along the run the group stands
    /// in, out of the room of one of its buttons, or in any quarter of two by
    /// two, what is dragged standing together wherever it can.
    private bool Opens(LayoutCellArrangement grown, LayoutCellArrangement standing, int index) {
        var count = joining.Cells.Count;
        if (grown.Continues(standing)) return true;
        if (!grown.StandsTogether(index, count)) return false;
        return Total == LayoutActions.MaximumCells ? grown.IsStacked
            : grown.Divides(standing, index, count) && grown.Moves(standing, index, count) == 1;
    }

    #endregion
}
