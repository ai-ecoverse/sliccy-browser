using CrestCore.Application;

namespace CrestCore.Contracts;

/// What a layout is on a device people arrange by touch: the one it starts
/// with, the buttons its address field holds, and the system's own column.
public sealed partial record DeviceLayout {
    #region Actions - Starting for touch

    /// `regions` as the layout of a device whose person never changed it, at
    /// `revision`. Its pieces keep the same identities each time, so an
    /// editor's changes stay attached to them, and each row of the side
    /// `column`, the system's own, takes one from its button.
    internal static DeviceLayout Untouched(IReadOnlyList<LayoutRegion> regions, LayoutEdge? column, long revision) =>
        new DeviceLayout(CurrentSchema, revision, IsCustomized: false, IsReadOnly: false, [
            .. LayoutEdge.All.Select(edge => regions.FirstOrDefault(region => region.Edge == edge) is { } region
                ? region with { Items = [.. region.Items.Select((item, index) => Untouched(item, region, index, isColumn: edge == column))] }
                : new LayoutRegion(edge, 0, false, []))
        ], []).NamingTouchHolds();

    /// `item`, standing `index` places into `region`, with the identity it
    /// keeps every time it is made.
    private static LayoutItem Untouched(LayoutItem item, LayoutRegion region, int index, bool isColumn) {
        var kept = Compatible(item, region, index);
        return isColumn && kept is LayoutRow row ? row with { Id = LayoutFixedIds.ColumnRow(row.Pieces().First().Parts.First()) } : kept;
    }

    #endregion

    #region Actions - Held buttons for touch

    /// This layout with an address field that names no buttons holding the
    /// Site Controls, or none where they stand on their own. The Mac's field
    /// may start with a copy button too, and one for touch never does.
    internal DeviceLayout NamingTouchHolds() => NamingHolds(showsCopyLink: false);

    #endregion

    #region Actions - The system's column

    /// The rule broken where the system draws the side along `column` as its
    /// own column of buttons, which can show nothing else, or null where the
    /// side holds only buttons and room between them, or is closed.
    internal LayoutProblem? ColumnProblem(LayoutEdge column) =>
        Region(column).Items.SelectMany(item => item.Pieces()).All(piece => piece.Actions is not null || piece.Kind.Role.IsEmptyRoom)
            ? null : LayoutProblem.NoForm;

    #endregion

    #region Actions - Showing for touch

    /// The layout as a touch window draws it once nobody arranges it: without
    /// the rows of a bar, and the sides, that hold nothing but empty room. The
    /// system draws the side along `column` whatever it holds.
    internal DeviceLayout WithoutEmptyRoom(LayoutEdge? column) =>
        this with { Regions = [.. Regions.Select(region => region.Edge == column ? region : region.WithoutEmptyRoom())] };

    #endregion

    #region Actions - Replacing a piece

    /// The layout with the piece `id` as one of `kind`, in the same place with
    /// the same identity, at the size it starts with there.
    internal DeviceLayout Replacing(Guid id, LayoutPieceKind kind, LayoutEditRoom room) =>
        Pieces().Any(piece => piece.Id == id && piece.Kind != kind) ? Resizing(LayoutPiece.New(id, kind)).ResettingSize(id, room) : this;

    #endregion
}
