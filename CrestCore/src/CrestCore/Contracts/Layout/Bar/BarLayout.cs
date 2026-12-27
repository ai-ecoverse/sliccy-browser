namespace CrestCore.Contracts;

/// How this device lays out its bar on a phone, or in a window as narrow as
/// one: the edge it stands on, the row of pieces with the address among them,
/// the piece at each end of the address, and the column of buttons beside it
/// on a folding phone. It is device-local and never synced.
///
/// `Row` and `Column` hold what the person put there, whatever the screen has
/// room for: `FitBar` answers what shows. Until the person customizes it, it
/// is Crest's own. `IsReadOnly` marks one a later build wrote, which this
/// build shows as Crest's own and never changes. `Revision` counts the
/// changes, so an edit begun on an older one is refused.
///
/// Neighbours in the column share a piece of glass. `ColumnStarts` holds the
/// buttons that begin a new one, once a person has put a button on glass of
/// its own or beside others; until then it is null, and they share in pairs.
public sealed record BarLayout(BarEdge Edge, IReadOnlyList<BarPiece> Row, BarPiece? Lead, BarPiece? Trail,
    IReadOnlyList<BarPiece> Column, bool IsCustomized, bool IsReadOnly, long Revision, IReadOnlyList<BarPiece>? ColumnStarts = null) {
    #region Static Variables

    /// The most buttons the column shows.
    internal const int MaximumInColumn = 6;

    /// How many neighbours in the column share a piece of glass where no
    /// person says which do.
    private const int UsualGroup = 2;

    #endregion

    #region Variables

    /// The piece a new button stands before: Tabs where it follows the
    /// address, or null for the row's end.
    internal BarPiece? NewcomersPlace =>
        Row.SkipWhile(piece => piece != BarPiece.Address).FirstOrDefault(piece => piece == BarPiece.Tabs);

    /// The column's buttons as they share its glass, from the top.
    private List<List<BarPiece>> ColumnGroups {
        get {
            List<List<BarPiece>> groups = [];
            foreach (var (index, piece) in Column.Index()) {
                if (groups.Count == 0 || (ColumnStarts?.Contains(piece) ?? index % UsualGroup == 0)) groups.Add([]);
                groups[^1].Add(piece);
            }
            return groups;
        }
    }

    /// The buttons that begin a piece of the column's glass, the first of the
    /// column always among them.
    internal IReadOnlyList<BarPiece> GlassStarts => [.. ColumnGroups.Select(group => group[0])];

    #endregion

    #region Actions - Settling

    /// The bar of a device whose person arranged none, at `revision`: Crest's
    /// own, at the bottom.
    internal static BarLayout Untouched(long revision) =>
        BarPreset.Crest.Layout(BarEdge.Bottom, revision) with { IsCustomized = false };

    /// This bar with every piece standing once, where it first stands in the
    /// row, at the address's ends or in the column, and the address in the
    /// row only, first where the row had none.
    internal BarLayout Settled() {
        HashSet<BarPiece> standing = [];
        List<BarPiece> row = [.. Row.Where(standing.Add)];
        if (standing.Add(BarPiece.Address)) row.Insert(0, BarPiece.Address);
        var settled = this with {
            Row = row,
            Lead = Lead is { } lead && standing.Add(lead) ? lead : null,
            Trail = Trail is { } trail && standing.Add(trail) ? trail : null,
            Column = [.. Column.Where(standing.Add)]
        };
        return settled with { ColumnStarts = settled.ColumnStarts is null ? null : settled.GlassStarts };
    }

    #endregion

    #region Actions - Placing

    /// Whether `piece` stands anywhere in the bar or its column.
    internal bool Holds(BarPiece piece) => Row.Contains(piece) || Lead == piece || Trail == piece || Column.Contains(piece);

    /// This bar with `other` where `piece` stands, or with nothing there. The
    /// rest of a piece of glass stays together without it.
    internal BarLayout Replacing(BarPiece piece, BarPiece? other) {
        List<BarPiece> Replaced(IReadOnlyList<BarPiece> pieces) =>
            [.. pieces.Select(standing => standing == piece ? other : standing).OfType<BarPiece>()];
        return this with {
            Row = Replaced(Row),
            Lead = Lead == piece ? other : Lead,
            Trail = Trail == piece ? other : Trail,
            Column = Replaced(Column),
            ColumnStarts = ColumnStarts is null
                ? null : [.. ColumnGroups.Select(Replaced).Where(group => group.Count > 0).Select(group => group[0])]
        };
    }

    /// This bar without `piece`.
    internal BarLayout Without(BarPiece piece) => Replacing(piece, null);

    /// This bar with `piece` taken from wherever it stands and put in the row
    /// before `before`, or at the end where the row doesn't hold that.
    internal BarLayout PuttingInRow(BarPiece piece, BarPiece? before) {
        var bar = Without(piece);
        return bar with { Row = Putting(piece, before, bar.Row) };
    }

    /// The same, in the column, on `glass`. Without one the column goes on
    /// sharing its glass as it did.
    internal BarLayout PuttingInColumn(BarPiece piece, BarPiece? before, BarColumnGlass? glass = null) {
        var bar = (glass is null ? this : this with { ColumnStarts = GlassStarts }).Without(piece);
        var column = Putting(piece, before, bar.Column);
        if (bar.ColumnStarts is not { } starts) return bar with { Column = column };
        glass ??= bar.UsualGlass(before);
        List<BarPiece> kept = [.. starts.Where(start => start != before)];
        if (!glass.JoinsAbove) kept.Add(piece);
        if (before is not null && !glass.JoinsBelow) kept.Add(before);
        var put = bar with { Column = column, ColumnStarts = kept };
        return put with { ColumnStarts = put.GlassStarts };
    }

    /// The glass of a button put before `before` by someone who doesn't say
    /// whose it shares: that of the buttons on both sides where they share
    /// one, or that of the button above while it has no other.
    private BarColumnGlass UsualGlass(BarPiece? before) {
        var groups = ColumnGroups;
        if (before is not null && groups.Exists(group => group.IndexOf(before) > 0)) return BarColumnGlass.Both;
        var above = groups.TakeWhile(group => before is null || !group.Contains(before)).LastOrDefault();
        return above?.Count < UsualGroup ? BarColumnGlass.Above : BarColumnGlass.Own;
    }

    private static List<BarPiece> Putting(BarPiece piece, BarPiece? before, IReadOnlyList<BarPiece> pieces) =>
        [.. pieces.TakeWhile(standing => standing != before), piece, .. pieces.SkipWhile(standing => standing != before)];

    #endregion

    #region Actions - Equality

    /// Whether `other` stands the same pieces in the same places, whichever
    /// edge either is on. The column counts only where `countsColumn`, since
    /// most screens have none.
    internal bool ArrangesAlike(BarLayout other, bool countsColumn) =>
        Row.SequenceEqual(other.Row) && Lead == other.Lead && Trail == other.Trail
        && (!countsColumn || (Column.SequenceEqual(other.Column) && GlassStarts.SequenceEqual(other.GlassStarts)));

    public bool Equals(BarLayout? other) =>
        other is not null && Edge == other.Edge && ArrangesAlike(other, countsColumn: true)
        && ColumnStarts is null == other.ColumnStarts is null && IsCustomized == other.IsCustomized
        && IsReadOnly == other.IsReadOnly && Revision == other.Revision;

    public override int GetHashCode() => HashCode.Combine(Edge, Row.Count, Lead, Trail, Column.Count, IsCustomized, IsReadOnly, Revision);

    #endregion
}
