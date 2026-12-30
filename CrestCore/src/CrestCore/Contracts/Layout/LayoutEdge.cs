namespace CrestCore.Contracts;

/// One of the window's four edges, each a region of the layout around the
/// page. The sides run the window's full height and hold their pieces in a
/// column; the bars sit between the sides and hold rows. The device store
/// spells an edge as its `Name`, so a name never changes, and an edge travels
/// as its index in `All`, so `All` is append-only.
public sealed class LayoutEdge {
    #region Static Variables

    /// The side where reading starts: left in a left-to-right language.
    public static readonly LayoutEdge Leading = new(name: "leading", title: "Left Sidebar", symbol: "sidebar.left", isSide: true,
        inward: new(1, 0), strip: (frame, depth) => frame.Leading(depth));

    /// The bar along the top of the window, between the sides.
    public static readonly LayoutEdge Top = new(name: "top", title: "Top Bar", symbol: "rectangle.topthird.inset.filled", isSide: false,
        inward: new(0, 1), strip: (frame, depth) => frame.Top(depth));

    /// The bar along the bottom of the window, between the sides.
    public static readonly LayoutEdge Bottom = new(name: "bottom", title: "Bottom Bar", symbol: "rectangle.bottomthird.inset.filled",
        isSide: false, inward: new(0, -1), strip: (frame, depth) => frame.Bottom(depth));

    /// The side where reading ends: right in a left-to-right language.
    public static readonly LayoutEdge Trailing = new(name: "trailing", title: "Right Sidebar", symbol: "sidebar.right", isSide: true,
        inward: new(-1, 0), strip: (frame, depth) => frame.Trailing(depth));

    public static IReadOnlyList<LayoutEdge> All { get; } = [Leading, Top, Bottom, Trailing];

    /// The most rows a bar holds.
    public const int MaximumBarRows = 2;

    /// How deep one unit of an edge is: as tall as the window's title bar.
    /// A bar's single row stands this tall and a rail this wide, so one unit
    /// reads alike down a side and across a bar.
    public const double UnitDepth = 52;

    /// The narrowest and widest a rail is: a side that draws its pieces as
    /// icons in its one column. A rail settles one unit wide; one a little
    /// wider still draws as a rail.
    public const double RailMinimumWidth = UnitDepth;
    public const double RailMaximumWidth = 75;

    /// The narrowest and widest a wide side is, which draws its pieces whole:
    /// the narrowest two columns, with the least room between them.
    public const double WideMinimumWidth = 96;
    public const double WideMaximumWidth = 480;

    /// The width a wide side starts at, as today's sidebar.
    public const double StandardSideWidth = 289;

    /// The narrowest and widest a window keeps its wide sidebar, however it is
    /// sized: by its edge, in the layout editor, or as it was kept.
    public const double SidebarMinimumWidth = 164;
    public const double SidebarMaximumWidth = 380;

    /// How far each row of a bar after the first adds to its depth, which
    /// sets the cells of two rows a side's inset apart.
    public const double BarRowPitch = LayoutPieceKind.UnitPoints + LayoutPieceKind.SideInsetPoints;

    #endregion

    #region Variables

    public string Name { get; }

    /// What the edge is called in the editor and Settings.
    [Localized]
    public string Title { get; }

    /// The SF Symbol that stands for the edge.
    public string Symbol { get; }

    /// Whether the edge is a side, which holds a column, rather than a bar,
    /// which holds rows.
    public bool IsSide { get; }

    /// Which way the window's middle lies from the edge, a step across and
    /// down: what stands along the edge reaches into the window that way, as
    /// a carried tab's drop zones float and as a list or popover opens from
    /// a button there.
    public CarryPoint Inward { get; }

    private readonly Func<LayoutFrame, double, LayoutFrame> strip;

    #endregion

    #region Constructors

    private LayoutEdge(string name, string title, string symbol, bool isSide, CarryPoint inward,
        Func<LayoutFrame, double, LayoutFrame> strip) {
        Name = name;
        Title = title;
        Symbol = symbol;
        IsSide = isSide;
        Inward = inward;
        this.strip = strip;
    }

    #endregion

    #region Actions - Lookup

    public static LayoutEdge? Named(string? name) => All.FirstOrDefault(edge => edge.Name == name);

    /// The side across the window from this one, or a bar itself.
    internal LayoutEdge Across => IsSide ? All.FirstOrDefault(edge => edge.IsSide && edge != this) ?? this : this;

    #endregion

    #region Actions - Sizing

    /// Whether a side `width` points wide is one a side may keep: closed, a
    /// rail or a wide side. A bar's extent is its row count instead.
    public static bool IsSideWidth(double width) =>
        width == 0 || (width >= RailMinimumWidth && width <= RailMaximumWidth) || (width >= WideMinimumWidth && width <= WideMaximumWidth);

    /// The nearest width a side may keep to `width`: closed under half a rail,
    /// a rail one unit wide, or a wide side, whichever is nearer.
    internal static double SettledSideWidth(double width) {
        if (!double.IsFinite(width) || width < RailMinimumWidth / 2) return 0;
        if (width < (RailMinimumWidth + WideMinimumWidth) / 2) return RailMinimumWidth;
        return Math.Round(Math.Clamp(width, WideMinimumWidth, WideMaximumWidth));
    }

    /// How deep a bar of `rows` rows stands: nothing where it has none.
    internal static double BarDepth(int rows) => rows <= 0 ? 0 : UnitDepth + (rows - 1) * BarRowPitch;

    /// The part of `frame` that stands `depth` deep along the edge.
    internal LayoutFrame Strip(LayoutFrame frame, double depth) => strip(frame, depth);

    /// Whether a side `width` points wide draws its pieces as a rail.
    public static bool IsRailWidth(double width) => width > 0 && width <= RailMaximumWidth;

    #endregion
}
