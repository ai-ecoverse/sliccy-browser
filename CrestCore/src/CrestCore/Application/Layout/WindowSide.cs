using CrestCore.Contracts;

namespace CrestCore.Application;

/// A side of a window as the pass resolves it: its region, the width its
/// layout and window give it, the width it draws at, which the side across
/// from the sidebar gives up some of so the page keeps its room, the
/// narrowest it draws its rows whole at, the columns it stands on,
/// whether it stands beside the page and takes its room, and whether it
/// hides.
internal sealed record WindowSide(LayoutRegion Region, LayoutLength Width, LayoutLength DrawnWidth, double LeastWidth, LayoutColumns Columns, bool Docks,
    bool Hides, bool IsConcealed) {
    #region Static Variables

    /// How far short of its least width a wide side still draws whole, as a
    /// width a platform rounds to its pixels may stand.
    private const double WidthTolerance = 0.5;

    #endregion

    #region Variables

    /// Whether the layout keeps the side a rail.
    public bool IsRail => Region.IsRail;

    /// How its pieces stand in it: down a rail where the layout keeps it one
    /// or it draws too narrow for its rows, else down a wide side.
    public LayoutForm Form => IsRail || RoomForRows < 0 ? LayoutForm.Rail : LayoutForm.Column;

    /// How much wider it draws than the narrowest its rows stand whole at,
    /// below nothing where they don't.
    public LayoutLength RoomForRows => DrawnWidth - (LeastWidth - WidthTolerance);

    /// How far its edge reaches, where that is not as wide as it draws: as far
    /// as a person dragging it in the layout editor has taken it.
    public LayoutLength? Reach { get; init; }

    /// How wide the corners at its ends stand: as far as its edge reaches, or
    /// as wide as it is before it gives way to the page.
    public LayoutLength CornerWidth => Reach ?? Width;

    /// How much of the window's width it takes from the page.
    public LayoutLength Reserve => Docks ? Reach ?? DrawnWidth : 0;

    /// Whether its first line is a row, which can stop short for the window's
    /// own buttons beside it.
    public bool StartsWithRow => !Form.IsRail && Region.Items.FirstOrDefault() is LayoutRow;

    /// Whether it holds pieces of the Space's own at a width that pages them
    /// with the Space, so the Library opens in it.
    public bool PagesSpace => !IsRail && Region.Items.Any(IsSpacePiece);

    /// Its items in the parts it draws them in. What stands beside one of
    /// the Space's own pieces on its line pages with it, on the columns the
    /// layout gives the side.
    private LayoutEdgeParts Parts => new LayoutSideColumn(Region.Items, Columns.Across(Region.Extent).Count, IsRail).Parts(IsSpacePiece);

    #endregion

    #region Actions - Placing

    /// How the side stands in `window`, stopping `start` short of its top
    /// and `end` short of its bottom, giving a top bar the pieces `lends`
    /// whenever it hides. Its first row starts `headStart` in, past what the
    /// top bar holds in the window's corner, and gives the window's own
    /// buttons `headEnd` of its width. Without one it `leavesTitleBand` empty,
    /// or starts at the window's top.
    public LayoutEdgePlacement Placed(LayoutFrame window, double start, double end, IReadOnlyList<LayoutPiece> lends, double headStart,
        double headEnd, bool leavesTitleBand) =>
        new(Region.Edge, [.. Region.Items.OfType<LayoutRow>()], Lead: [], lends, Hides, IsConcealed,
            Region.Edge.Strip(window.Inset(top: start, bottom: end), Reach ?? DrawnWidth), Width, Reserve, Form,
            Columns.Across(DrawnWidth).Facts, start, end, LeadWidth: 0, Parts, headStart, headEnd, leavesTitleBand);

    private static bool IsSpacePiece(LayoutItem item) => item is LayoutPiece { Kind.IsPerSpace: true };

    #endregion
}
