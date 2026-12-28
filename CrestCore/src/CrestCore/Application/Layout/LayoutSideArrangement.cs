using CrestCore.Contracts;

namespace CrestCore.Application;

/// The items down a side `columns` columns across, in lines, as a move
/// rearranges them. Everything keeps the columns it stands on: a piece taken
/// off a line or put on one moves nothing beside it further than it has to,
/// and nothing to another line.
internal sealed class LayoutSideArrangement {
    #region Types

    /// An item over the columns it stands on, the first counted from zero.
    private sealed record Spot(LayoutItem Item, int First, int Columns) {
        public int End => First + Columns;
    }

    /// The items side by side on one line, in order, and whether the move
    /// changed where they stand.
    private sealed class Line(IEnumerable<Spot> spots) {
        public List<Spot> Spots { get; } = [.. spots];

        public bool IsChanged { get; set; }

        public bool Holds(Guid id) => Spots.Any(spot => spot.Item.Id == id);

        /// Whether nothing on it stands over the column `over`.
        public bool IsEmpty(int over) => Spots.All(spot => over < spot.First || spot.End <= over);

        /// How many of its items stand before the column `over`, which one
        /// under it does once `over` is past its middle.
        public int CountBefore(int over) => Spots.Count(spot => 2 * over + 1 > spot.First + spot.End);
    }

    #endregion

    #region Variables

    private readonly int columns;
    private readonly LayoutSideColumn side;
    private readonly List<Line> lines;

    /// The line the piece being moved was taken off, and how many stood
    /// before it there, until it goes back.
    private (Line Line, int Index)? left;

    #endregion

    #region Constructors

    public LayoutSideArrangement(IReadOnlyList<LayoutItem> items, int columns) {
        this.columns = columns;
        side = new(items, columns, inRail: false);
        lines = [.. side.Placed().Select(line => new Line(line.Select(place => new Spot(place.Item, place.First, place.Columns))))];
    }

    #endregion

    #region Actions - Reading

    /// The items in order, as a side holds them: on a line that changed,
    /// each piece after the columns that keep it where it stands, the last
    /// taking the width it is left where it reaches the side's end, and the
    /// first of every line starting it where it would join the line before.
    public IReadOnlyList<LayoutItem> Items() {
        if (left is var (line, index)) CloseUp(line, index);
        List<LayoutItem> items = [];
        var used = columns;
        foreach (var each in lines) {
            var end = 0;
            foreach (var spot in each.Spots) {
                var item = spot.Item;
                if (item is LayoutPiece piece) {
                    if (each.IsChanged) piece = piece with { Lead = spot.First - end, Breadth = spot.End >= columns ? 0 : spot.Columns };
                    item = piece with { StartsLine = spot == each.Spots[0] && used < columns && side.Fit(piece, used) is not null };
                }
                items.Add(item);
                end = spot.End;
            }
            used = end;
        }
        return items;
    }

    #endregion

    #region Actions - Moving

    /// Takes the piece `id` off its line, for it to stand somewhere else.
    public void Lift(Guid id) {
        if (lines.FirstOrDefault(line => line.Holds(id)) is not { } line) return;
        var index = line.Spots.FindIndex(spot => spot.Item.Id == id);
        line.Spots.RemoveAt(index);
        line.IsChanged = true;
        if (line.Spots.Count == 0) lines.Remove(line);
        else left = (line, index);
    }

    /// Has the piece after the one taken off `line`, `index` along it, take
    /// that one's room, where it takes the width it is left.
    private static void CloseUp(Line line, int index) {
        if (index >= line.Spots.Count || line.Spots[index] is not { Item: LayoutPiece { Breadth: <= 0, Lead: 0 } } next) return;
        var start = index > 0 ? line.Spots[index - 1].End : 0;
        line.Spots[index] = next with { First = start, Columns = next.End - start };
    }

    /// Stands `item` on a line of its own, before the line of the item at
    /// `index`, its leading edge as near `column` as the side lets it.
    public void Stand(LayoutItem item, int index, int column) {
        var width = item is LayoutPiece { Breadth: > 0 } piece ? Math.Min(columns, Math.Max(piece.Component.LeastSideColumns, piece.Breadth)) : columns;
        var at = 0;
        for (var before = 0; at < lines.Count && before < index; at++) before += lines[at].Spots.Count;
        lines.Insert(at, new([new(item, Math.Clamp(column, 0, columns - width), width)]) { IsChanged = true });
    }

    /// Stands `piece` beside what is on the line that holds `itemId`, where
    /// the columns nothing stands on have room for it, and answers whether
    /// they did. It goes where the pointer is, over the column `over`, its
    /// leading edge as near `column` as that room lets it, as wide as it was
    /// or as wide as the room. One that came off the line goes round what
    /// stands there; any other needs `over` to be an empty column.
    public bool StandBeside(Guid itemId, LayoutPiece piece, int column, int over) {
        if (lines.FirstOrDefault(line => line.Holds(itemId)) is not { } line) return false;
        var spots = line.Spots;
        var returns = left?.Line == line;
        if (!returns && !line.IsEmpty(over)) return false;
        var least = Math.Min(columns, piece.Component.LeastSideColumns);
        var room = columns - spots.Sum(spot => spot.Columns);
        if (room < least) return false;
        var index = line.CountBefore(over);
        var start = index > 0 ? spots[index - 1].End : 0;
        var gap = (index < spots.Count ? spots[index].First : columns) - start;
        var most = returns || gap < least ? room : gap;
        var width = piece.Breadth > 0 ? Math.Clamp(piece.Breadth, least, most) : most;
        var first = width <= gap ? Math.Clamp(column, start, start + gap - width) : column;
        spots.Insert(index, new(piece, first, width));
        Settle(spots);
        line.IsChanged = true;
        if (returns) left = null;
        return true;
    }

    /// Moves `spots`, which have room side by side, only as far as keeps
    /// them off one another and within the side.
    private void Settle(List<Spot> spots) {
        var end = 0;
        for (var index = 0; index < spots.Count; index++) {
            spots[index] = spots[index] with { First = Math.Max(spots[index].First, end) };
            end = spots[index].End;
        }
        var limit = columns;
        for (var index = spots.Count - 1; index >= 0; index--) {
            spots[index] = spots[index] with { First = Math.Min(spots[index].First, limit - spots[index].Columns) };
            limit = spots[index].First;
        }
    }

    /// Has the line that holds `itemId` become a row with `button` in it,
    /// where the pointer is, over the column `over`, and answers whether it
    /// did: where that column is empty, and everything on the line stands one
    /// row tall, as a row holds it.
    public bool StandInRow(Guid itemId, LayoutPiece button, int over) {
        if (lines.FirstOrDefault(line => line.Holds(itemId)) is not { } line) return false;
        if (!line.IsEmpty(over) || !line.Spots.All(spot => spot.Item is LayoutPiece { Component.StandsOneRow: true })) return false;
        List<LayoutItem> items = [.. line.Spots.Select(spot => ((LayoutPiece)spot.Item).Component.AcrossRow(spot.Columns))];
        items.Insert(line.CountBefore(over), button);
        lines[lines.IndexOf(line)] = new([new(new LayoutRow(Guid.NewGuid(), items), 0, columns)]);
        return true;
    }

    #endregion
}
