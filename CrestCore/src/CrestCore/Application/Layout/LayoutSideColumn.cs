using CrestCore.Contracts;

namespace CrestCore.Application;

/// The items down a side `columns` columns across, in lines, those narrower
/// than a wide side standing side by side over its columns, and in blocks:
/// rows, and lines of pieces, each as tall as its components stand.
internal sealed class LayoutSideColumn(IReadOnlyList<LayoutItem> items, int columns, bool inRail) {
    #region Types

    /// An item over the columns it stands on, the first counted from zero.
    internal sealed record Place(LayoutItem Item, int First, int Columns);

    #endregion

    #region Actions - Lining

    /// The items in lines, each with the share of what the side has left
    /// that it takes beside the other lines that grow.
    public LayoutSideLines Lines() => new([.. Placed().Select(line => new LayoutSideLine(
        [.. line.Select(place => new LayoutLinePlace(place.Item.Id, place.First, place.Columns))], Weight(line), IsBand(line)))]);

    /// The share of what a wide side has left that `line` takes beside the
    /// other lines that grow: the largest of those of its pieces that grow.
    private static int Weight(IReadOnlyList<Place> line) =>
        line.Select(place => (place.Item as LayoutPiece)?.Component).OfType<LayoutComponent>()
            .Where(component => component.GrowsDown(inRail: false)).Select(component => component.Weight).DefaultIfEmpty(1).Max();

    /// Whether `line` is a row's band, across a wide side.
    private bool IsBand(IReadOnlyList<Place> line) => !inRail && line[0].Item is LayoutRow;

    #endregion

    #region Actions - Parting

    /// The items in the parts a side draws them in: from the first that
    /// `pages` with the Space to the last, whatever stands beside either on
    /// its line paging with it, under its head and over its foot. A side
    /// where none does is all head.
    public LayoutEdgeParts Parts(Func<LayoutItem, bool> pages) {
        IReadOnlyList<LayoutItem> all = [.. items];
        var (first, last) = (all.TakeWhile(item => !pages(item)).Count(), all.Count - 1 - all.Reverse().TakeWhile(item => !pages(item)).Count());
        if (first == all.Count) return new([], all, [], [], []);
        var start = 0;
        foreach (var line in Placed()) {
            var end = start + line.Count - 1;
            if (first >= start && first <= end) first = start;
            if (last >= start && last <= end) last = end;
            start = end + 1;
        }
        return new([], [.. all.Take(first)], [.. all.Skip(first).Take(last + 1 - first)], [.. all.Skip(last + 1)], []);
    }

    #endregion

    #region Actions - Starting

    /// The items that start a line.
    internal IReadOnlySet<Guid> Starts() => Placed().Select(line => line[0].Item.Id).ToHashSet();

    /// The items, each of `starts` that now stands after another on a line
    /// starting one of its own.
    internal IReadOnlyList<LayoutItem> Starting(IReadOnlySet<Guid> starts) {
        var kept = Starts();
        return [.. items.Select(item => item is LayoutPiece piece && starts.Contains(piece.Id) && !kept.Contains(piece.Id)
            ? piece with { StartsLine = true } : item)];
    }

    #endregion

    #region Actions - Keeping places

    /// The items, sized as they now are, with what stood after the item `id`
    /// on its line in `before` still on the column it stood on, where `id`
    /// leaves it that column.
    internal IReadOnlyList<LayoutItem> Keeping(Guid id, LayoutSideColumn before) {
        if (before.After(id) is not { } after || Find(id) is not { } sized) return items;
        var lead = Math.Max(0, after.First - sized.First - sized.Columns);
        return [.. items.Select(item => item is LayoutPiece piece && piece.Id == after.Item.Id ? piece with { Lead = lead } : item)];
    }

    private Place? Find(Guid id) => Placed().SelectMany(line => line).FirstOrDefault(place => place.Item.Id == id);

    /// Where the item after `id` on its line stands, or null at a line's end.
    private Place? After(Guid id) =>
        Placed().SelectMany(line => line.Zip(line.Skip(1))).FirstOrDefault(pair => pair.First.Item.Id == id).Second;

    #endregion

    #region Actions - Placing

    /// The blocks down the side, in order, where `facts` say how its pieces
    /// stand. A line is as tall as its tallest piece, grows where one of
    /// them does, and shrinks no shorter than the least any of them takes.
    public LayoutColumnBlocks Blocks(LayoutColumnFacts facts) => new([.. Placed().Select(line => Block(line, facts))]);

    private LayoutColumnBlock Block(IReadOnlyList<Place> line, LayoutColumnFacts facts) {
        if (line[0].Item is LayoutRow row) {
            var count = Math.Max(1, row.Pieces().Sum(piece => piece.Component.RailCells));
            var height = inRail ? LayoutPieceKind.Span(count) : LayoutPieceKind.RowPoints;
            return new([new(row.Id, line[0].First, line[0].Columns, height, Grows: false)], IsRow: true, height, height, Grows: false,
                IsBand(line), Weight: 1);
        }
        var placed = line.Select(place => (place, component: (place.Item as LayoutPiece)?.Component)).ToList();
        var places = placed.Select(entry => new LayoutColumnPlace(entry.place.Item.Id, entry.place.First, entry.place.Columns,
            entry.component?.ColumnHeight(inRail, entry.place.Columns, facts) ?? 0, entry.component?.GrowsDown(inRail) ?? false)).ToList();
        var tallest = places.Select(place => place.Height).DefaultIfEmpty(0).Max();
        var least = placed.Zip(places, (entry, place) => entry.component?.LeastColumnHeight(place.Height, inRail, facts.TabRowPitch) ?? 0)
            .DefaultIfEmpty(tallest).Max();
        var components = placed.Select(entry => entry.component).OfType<LayoutComponent>().ToList();
        return new(places, IsRow: false, tallest, least, components.Any(component => component.GrowsDown(inRail)), IsBand: false,
            Weight(line));
    }

    /// The room round the blocks down a side. A row's band keeps the room
    /// round its cells itself, as the Space's pages do; every other block
    /// stands `gap` from what it meets. A side under the window's title bar
    /// that doesn't start with a row of buttons, or is a rail, leaves that
    /// row's band empty, so the window moves by it.
    internal static LayoutSideRoom Room(IReadOnlyList<bool> bands, bool inRail, bool reachesTop, bool startsWithRow, double gap) {
        var clearsTitle = reachesTop && (inRail || !startsWithRow);
        var top = clearsTitle ? LayoutPieceKind.RowPoints : bands.FirstOrDefault() ? 0 : gap;
        var between = bands.Zip(bands.Skip(1), (above, below) => above || below ? 0 : gap);
        return new(top, [.. between], bands.LastOrDefault() ? 0 : gap, clearsTitle);
    }

    /// The items in lines: each alone down a rail; across a wide side, the
    /// pieces narrower than it beside one another over its columns, each
    /// after the columns it leaves empty before it and taking the columns
    /// it asks for, a piece asking for none the rest of its line, one that
    /// starts a line staying off the one before, and anything else a line of
    /// its own.
    internal List<IReadOnlyList<Place>> Placed() {
        if (inRail) return [.. items.Select(item => (IReadOnlyList<Place>)[new Place(item, 0, columns)])];
        List<IReadOnlyList<Place>> lines = [];
        List<Place> open = [];
        var used = 0;
        void Close() {
            if (open.Count == 0) return;
            lines.Add(open);
            open = [];
            used = 0;
        }
        foreach (var item in items) {
            if (item is not LayoutPiece piece || piece.Kind.SideColumns <= 0) {
                Close();
                lines.Add([new Place(item, 0, columns)]);
                continue;
            }
            if (piece.StartsLine || Fit(piece, used) is null) Close();
            if (Fit(piece, used) is not { } place) continue;
            open.Add(place);
            used = place.First + place.Columns;
            if (used >= columns) Close();
        }
        Close();
        return lines;
    }

    /// Where `piece` stands on a line across a wide side whose first `used`
    /// columns are taken, or null where the line has no room for it, as an
    /// empty one always has.
    internal Place? Fit(LayoutPiece piece, int used) {
        var least = Math.Min(columns, piece.Component.LeastSideColumns);
        var lead = Math.Min(piece.Lead, columns - least);
        var taken = piece.Breadth <= 0 ? columns - used - lead : Math.Min(columns - lead, Math.Max(least, piece.Breadth));
        return taken < least || used + lead + taken > columns ? null : new(piece, used + lead, taken);
    }

    #endregion
}
