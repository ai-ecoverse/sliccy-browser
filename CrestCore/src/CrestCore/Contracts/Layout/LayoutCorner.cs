namespace CrestCore.Contracts;

/// One of the window's four corners, where a side meets a bar. A corner
/// belongs to its side, to its bar, or to itself, as its `LayoutCornerOwner`
/// says. The device store spells a corner as its `Name`, so a name never
/// changes, and a corner travels as its index in `All`, so `All` is
/// append-only.
public sealed class LayoutCorner {
    #region Static Variables

    public static readonly LayoutCorner TopLeading = new(name: "topLeading", title: "Top-Left Corner",
        symbol: "rectangle.inset.topleft.filled", side: LayoutEdge.Leading, bar: LayoutEdge.Top);

    public static readonly LayoutCorner TopTrailing = new(name: "topTrailing", title: "Top-Right Corner",
        symbol: "rectangle.inset.topright.filled", side: LayoutEdge.Trailing, bar: LayoutEdge.Top);

    public static readonly LayoutCorner BottomLeading = new(name: "bottomLeading", title: "Bottom-Left Corner",
        symbol: "rectangle.inset.bottomleft.filled", side: LayoutEdge.Leading, bar: LayoutEdge.Bottom);

    public static readonly LayoutCorner BottomTrailing = new(name: "bottomTrailing", title: "Bottom-Right Corner",
        symbol: "rectangle.inset.bottomright.filled", side: LayoutEdge.Trailing, bar: LayoutEdge.Bottom);

    public static IReadOnlyList<LayoutCorner> All { get; } = [TopLeading, TopTrailing, BottomLeading, BottomTrailing];

    #endregion

    #region Variables

    public string Name { get; }

    /// What the corner is called in the editor.
    [Localized]
    public string Title { get; }

    /// The SF Symbol that stands for the corner.
    public string Symbol { get; }

    /// The side the corner closes.
    public LayoutEdge Side { get; }

    /// The bar the corner closes.
    public LayoutEdge Bar { get; }

    /// The row the corner draws its pieces in while it is a corner of its
    /// own.
    public Guid RowId { get; }

    #endregion

    #region Constructors

    private LayoutCorner(string name, string title, string symbol, LayoutEdge side, LayoutEdge bar) {
        Name = name;
        Title = title;
        Symbol = symbol;
        Side = side;
        Bar = bar;
        RowId = LayoutFixedIds.CornerRow(name);
    }

    #endregion

    #region Actions - Lookup

    public static LayoutCorner? Named(string? name) => All.FirstOrDefault(corner => corner.Name == name);

    /// The corner across the window from this one, at the same bar.
    internal LayoutCorner Across => All.FirstOrDefault(corner => corner.Bar == Bar && corner.Side != Side) ?? this;

    #endregion
}
