using CrestCore.Contracts;

namespace CrestCore.Application;

/// A side of the wide touch window: how wide it may stand for the rows of
/// buttons it holds, where its width settles as a person drags it, and how it
/// makes room for the window's own buttons.
internal sealed record TouchSide(LayoutRegion Region) {
    #region Static Variables

    /// The columns a side stands its pieces on.
    private static readonly LayoutColumns Columns = LayoutSizes.Touch.Columns(TouchLayoutSizes.SideGap);

    #endregion

    #region Variables

    /// The narrowest it stands as a wide side: wide enough for its widest row
    /// of buttons, at its head or its foot.
    public double LeastWidth =>
        Math.Min(Region.Items.OfType<LayoutRow>().Select(RowWidth).Append(TouchLayoutSizes.LeastSide).Max(), TouchLayoutSizes.MostSide);

    /// The rows too wide for the widest side.
    public IEnumerable<LayoutRow> Overfull => Region.IsRail ? [] : Region.Items.OfType<LayoutRow>().Where(row => RowWidth(row) > TouchLayoutSizes.MostSide);

    #endregion

    #region Actions - Sizing

    /// Where a side dragged to `width` settles: closed, a rail, or as wide as it
    /// was left. One that holds anything never closes.
    public double Settled(double width) {
        if (width < TouchLayoutSizes.SettlesClosed && Region.Items.Count == 0) return 0;
        if (width < TouchLayoutSizes.SettlesAsRail) return TouchLayoutSizes.Rail;
        return Math.Max(LeastWidth, Math.Min(Math.Round(width), TouchLayoutSizes.MostSide));
    }

    /// How wide it draws where a person keeps it `width` wide and the window has
    /// `room` for it, never under its least and no wider than `most`.
    public double Drawn(double width, double most, double room) => Region.IsRail
        ? TouchLayoutSizes.Rail : Math.Max(LeastWidth, Math.Min(Math.Min(width, most), room));

    /// As `Drawn`, but a rail where the window has no room for its least.
    public double GivingWay(double width, double most, double room) =>
        room < LeastWidth ? TouchLayoutSizes.Rail : Drawn(width, most, room);

    /// How wide `row` needs its side to be, each piece at its least. Room
    /// between buttons counts for nothing.
    public static double RowWidth(LayoutRow row) => TouchLayoutSizes.SideRowInsets + row.Pieces()
        .Select(piece => new TouchPieceSize(piece).LeastInSide).Where(width => width > 0).Sum(width => width + TouchLayoutSizes.SideGap);

    #endregion

    #region Actions - Placing

    /// How it stands `width` wide where it may be up to `most`, keeping clear of
    /// `buttons`, the window's own, where they are over it.
    public TouchSidePlacement Placed(double width, double most, LayoutFrame? buttons) {
        var isRail = LayoutEdge.IsRailWidth(width);
        var grid = Columns.Across(width);
        var startsBeside = buttons is not null && !isRail && Region.Items.FirstOrDefault() is LayoutRow row
            && width >= RowWidth(row) + buttons.MaxX;
        return new(Region.Edge, isRail, width, isRail ? width : LeastWidth, isRail ? width : Math.Max(LeastWidth, most),
            HeadInset: buttons is not null && startsBeside ? buttons.MaxX : 0,
            TopInset: buttons is not null && !startsBeside ? buttons.MaxY : 0,
            new LayoutSideColumn(Region.Items, grid.Count, isRail).Parts(IsSpacePiece), grid);
    }

    /// How each piece a person sized stands in it as `placed`.
    public IEnumerable<TouchPieceSizing> Sizings(TouchSidePlacement placed) => Region.Items.SelectMany(item => item.Pieces()
        .Select(piece => new TouchPieceSize(piece)).Select(size =>
            placed.IsRail ? size.DownRail() : item is LayoutRow ? size.Across(placed.Grid.Facts) : size.DownSide())).OfType<TouchPieceSizing>();

    private static bool IsSpacePiece(LayoutItem item) => item.Pieces().Any(piece => piece.Kind.IsPerSpace);

    #endregion
}
