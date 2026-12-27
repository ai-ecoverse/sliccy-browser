using CrestCore.Contracts;

namespace CrestCore.Application;

/// The rows a sidebar lists, in the order it shows them, and how a selection
/// steps over them. A split is taken and let go whole.
internal sealed class SelectableRows(IReadOnlyList<SelectableRow> rows) {
    #region Variables

    private readonly Dictionary<CarryRowId, int> places =
        rows.SelectMany((row, at) => row.Items.Select(item => (item, at))).DistinctBy(place => place.item)
            .ToDictionary(place => place.item, place => place.at);

    internal int Count => rows.Count;

    /// Every row, as Select All takes them.
    internal SidebarSelection All => new([.. rows.SelectMany(row => row.Items)], rows.FirstOrDefault()?.Items[0],
        rows.LastOrDefault()?.Items[0], IsEngaged: true, RangeBase: null);

    #endregion

    #region Actions - Reading

    /// Where the row that holds `item` stands, or null while it isn't listed.
    internal int? Place(CarryRowId? item) => item is not null && places.TryGetValue(item, out int at) ? at : null;

    /// `selection` with only what is still listed, and never part of a row
    /// that changed under it.
    internal SidebarSelection Keeping(SidebarSelection selection) => selection with {
        Picked = Whole(selection.Picked),
        Anchor = Place(selection.Anchor) is null ? null : selection.Anchor,
        Focus = Place(selection.Focus) is null ? null : selection.Focus,
        RangeBase = selection.RangeBase is { } kept ? Whole(kept) : null,
    };

    private CarryRowId[] Whole(IReadOnlyList<CarryRowId> items) {
        var held = items.ToHashSet();
        return [.. rows.Where(row => row.Items.All(held.Contains)).SelectMany(row => row.Items)];
    }

    #endregion

    #region Actions - Picking

    /// `current` after a click on the row at `target`. A range with no anchor,
    /// as right after a tab was opened, grows from the `shown` tab.
    internal SidebarSelection Picking(SidebarSelection current, int target, bool toggles, bool extends, CarryRowId? shown) {
        if ((toggles || extends) && MarksAwayFrom(shown, current)) current = SidebarSelection.None;
        var row = rows[target].Items;
        if (extends) {
            // A new anchor starts a new range, never one over a base an earlier anchor left.
            if (current.Anchor is null && Place(shown) is { } from)
                current = current with { Anchor = rows[from].Items[0], RangeBase = null };
            if (Place(current.Anchor) is { } anchor) {
                var kept = current.RangeBase ?? (toggles ? current.Picked : []);
                var range = rows.Take(Math.Max(anchor, target) + 1).Skip(Math.Min(anchor, target)).SelectMany(taken => taken.Items);
                return new([.. kept.Union(range)], current.Anchor, row[0], IsEngaged: true, kept);
            }
        }
        IEnumerable<CarryRowId> picked = !toggles ? row : row.All(current.Picked.Contains) ? current.Picked.Except(row) : current.Picked.Union(row);
        return new([.. picked], row[0], row[0], IsEngaged: toggles || extends, RangeBase: null);
    }

    /// Whether `current` is only the mark a plain click left on a tab that no
    /// longer shows, as after a move by keys or a menu: the mark was seen only
    /// while its tab showed, so nothing grows from it.
    private bool MarksAwayFrom(CarryRowId? shown, SidebarSelection current) =>
        !current.IsEngaged && shown is not null && current.Anchor is { Kind.OpensList: false } anchor && Place(anchor) != Place(shown);

    #endregion
}
