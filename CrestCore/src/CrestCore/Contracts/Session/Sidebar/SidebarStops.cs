namespace CrestCore.Contracts;

/// The rows a person steps through in a Space's sidebar, in the order `outline`
/// lists them, and where a step or a swipe from a tab leads among them; see
/// <see cref="SidebarOutline.Stops"/>.
internal sealed class SidebarStops(SidebarOutline outline, IReadOnlyList<SidebarRow> rows) {
    #region Variables

    public IReadOnlyList<SidebarRow> Rows { get; } = rows;

    /// The tab each stop shows when a person steps onto it, its first.
    public IReadOnlyList<Guid> Tabs => [.. Rows.Select(row => row.Members[0])];

    #endregion

    #region Actions - Stepping

    /// The tab one step in `direction` from the shown tab `shownTabId`, wrapping
    /// at both ends: the first tab of the stop the step reaches, or null when
    /// there is no stop or the step reaches the stop that shows it. A tab no
    /// stop shows steps from where it lives in the sidebar's order, inside a
    /// collapsed folder or section, or from the ends when it has no place
    /// there, as a Start Page has none.
    public Guid? Step(Guid shownTabId, AdjacentDirection direction) {
        if (Rows.Count == 0) return null;
        int? shown = Showing(shownTabId);
        int reached = shown is { } index ? direction.From(index, Rows.Count) : direction.FromGap(GapFor(shownTabId) ?? 0, Rows.Count);
        return reached == shown ? null : Rows[reached].Members[0];
    }

    /// The tab beside `tabId` that `available` holds, which a window that shows
    /// it shows once it goes and nothing it showed before is left: another card
    /// of the stop that shows it, else the first card of the nearest stop after
    /// it, else the last card of the nearest stop before it, never wrapping. A
    /// tab no stop shows looks from where it lives, inside a collapsed folder
    /// or section. Null for a tab with no place there, as a Start Page has
    /// none, and when no stop shows an available tab.
    public Guid? Neighbor(Guid tabId, IReadOnlySet<Guid> available) {
        int? shown = Showing(tabId);
        if (shown is { } own && Available(own, 1).FirstOrDefault(member => member != tabId) is { } partner) return partner;
        if ((shown + 1 ?? GapFor(tabId)) is not { } after) return null;
        return Available(after, Rows.Count - after).FirstOrDefault() ?? Available(0, shown ?? after).LastOrDefault();

        IEnumerable<Guid?> Available(int first, int count) =>
            Rows.Skip(first).Take(count).SelectMany(row => row.Members).Where(available.Contains).Cast<Guid?>();
    }

    /// The tab a swipe in `direction` from the shown tab `shownTabId` reaches,
    /// which stops at both ends: the next card of the split that shows it, or
    /// past its last card, the next stop, entered at its nearest card. Null past
    /// either end. A tab no stop shows swipes from where it lives, as `Step`
    /// steps, and a tab with no place from before the first stop.
    public Guid? Swipe(Guid shownTabId, AdjacentDirection direction) {
        int? reached;
        if (Showing(shownTabId) is { } shown) {
            var cards = Rows[shown].Members;
            int card = cards.TakeWhile(member => member != shownTabId).Count();
            if (direction.Within(card, cards.Count) is { } next) return cards[next];
            reached = direction.Within(shown, Rows.Count);
        } else {
            reached = direction.WithinFromGap(GapFor(shownTabId) ?? 0, Rows.Count);
        }
        return reached is { } stop ? direction.Entering(Rows[stop].Members) : null;
    }

    /// The index of the stop that shows `tabId`, or null when none does.
    private int? Showing(Guid tabId) {
        for (int index = 0; index < Rows.Count; index++)
            if (Rows[index].Members.Contains(tabId)) return index;
        return null;
    }

    /// How many stops come before the place `tabId` has in the sidebar's order
    /// while no stop shows it, or null when it has no place there.
    private int? GapFor(Guid tabId) {
        var positions = outline.Positions();
        return positions.TryGetValue(tabId, out int place) ? Rows.Count(row => positions[row.Members[0]] < place) : null;
    }

    #endregion
}
