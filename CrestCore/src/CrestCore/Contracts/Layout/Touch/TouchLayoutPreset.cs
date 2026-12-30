using CrestCore.Application;

namespace CrestCore.Contracts;

/// A starting layout for the wide window of an iPad or an open folding phone,
/// which replaces where every piece stands. These are apart from the Mac's
/// `LayoutPreset`: the pieces are fewer, the sides are sized for a finger, and
/// one brings a look of the open tabs with it. A preset travels as its index
/// in `All`, so `All` is append-only.
public sealed class TouchLayoutPreset {
    #region Static Variables

    /// Everything in one side, which a device starts with.
    public static readonly TouchLayoutPreset Sidebar = new(name: "sidebar", title: "Sidebar", symbol: "sidebar.left",
        regions: place => [Whole(place, place.SidebarWidth)]);

    /// The address across the top, and the tabs in the sidebar.
    public static readonly TouchLayoutPreset TopBar = new(name: "topBar", title: "Top Bar", symbol: "rectangle.topthird.inset.filled",
        regions: place => [
            Side(place, place.SidebarWidth, [.. Tabs, Foot]),
            Bar(LayoutEdge.Top, Row([.. Navigation, Across(LayoutPieceKind.AddressField), Button(BrowserCommand.SharePage)]))
        ]);

    /// No sidebar: the tabs in a row along the top.
    public static readonly TouchLayoutPreset TabStrip = new(name: "tabStrip", title: "Tab Strip", symbol: "rectangle.split.3x1",
        regions: _ => [
            Bar(LayoutEdge.Top,
                Row([.. Navigation, Across(LayoutPieceKind.AddressField), Button(BrowserCommand.SharePage), Button(BrowserCommand.ToggleLibrary),
                    Across(LayoutPieceKind.SpaceSwitcher)]),
                Row([Across(LayoutPieceKind.PinnedTabs), Across(LayoutPieceKind.OpenTabs), Across(LayoutPieceKind.Widgets),
                    Button(BrowserCommand.NewTab)]))
        ]);

    /// A narrow rail of icons beside the page, and the address across the top.
    public static readonly TouchLayoutPreset Icons = new(name: "icons", title: "Icons", symbol: "sidebar.squares.left",
        regions: place => [
            Side(place, TouchLayoutSizes.Rail, [.. Tabs, Down(LayoutPieceKind.SpaceSwitcher)]),
            Bar(LayoutEdge.Top, Row([.. Navigation, Across(LayoutPieceKind.AddressField), Button(BrowserCommand.SharePage),
                Button(BrowserCommand.ToggleLibrary), Button(BrowserCommand.NewTab)]))
        ]);

    /// The sidebar, wider, with a picture of each open tab.
    public static readonly TouchLayoutPreset Cards = new(name: "cards", title: "Cards", symbol: "square.grid.2x2",
        regions: place => [Whole(place, place.CardsWidth)], look: OpenTabsLook.Grid);

    /// The sidebar's tabs, and the address and buttons along the bottom.
    public static readonly TouchLayoutPreset BottomBar = new(name: "bottomBar", title: "Bottom Bar",
        symbol: "rectangle.bottomthird.inset.filled", regions: place => [
            Side(place, place.SidebarWidth, [.. Tabs, Row([Button(BrowserCommand.ToggleLibrary), Across(LayoutPieceKind.SpaceSwitcher)])]),
            Bar(LayoutEdge.Bottom, Row([.. Navigation, Across(LayoutPieceKind.AddressField), Button(BrowserCommand.SharePage),
                Button(BrowserCommand.NewTab)]))
        ]);

    public static IReadOnlyList<TouchLayoutPreset> All { get; } = [Sidebar, TopBar, TabStrip, Icons, Cards, BottomBar];

    #endregion

    #region Variables

    public string Name { get; }

    /// What the editor calls the preset.
    [Localized]
    public string Title { get; }

    /// The SF Symbol that stands for the preset.
    public string Symbol { get; }

    /// The look of the open tabs the preset brings, or null where it leaves
    /// the person's.
    public OpenTabsLook? Look { get; }

    /// The regions the preset fills where nothing but the sidebar's side is
    /// known. Regions it leaves out stay closed.
    private readonly Func<TouchLayoutPlace, IReadOnlyList<LayoutRegion>> regions;

    #endregion

    #region Constructors

    private TouchLayoutPreset(string name, string title, string symbol, Func<TouchLayoutPlace, IReadOnlyList<LayoutRegion>> regions,
        OpenTabsLook? look = null) {
        Name = name;
        Title = title;
        Symbol = symbol;
        this.regions = regions;
        Look = look;
    }

    #endregion

    #region Actions - Laying out

    /// The preset's layout as the person's own at `revision`, in place of
    /// `shown`: a piece that only moves stays the same piece, and the address
    /// field keeps the buttons it holds.
    internal DeviceLayout Layout(TouchLayoutPlace place, long revision, DeviceLayout shown) {
        var filled = place.Arranged(regions(place));
        var identities = new LayoutIdentities(shown);
        var layout = new DeviceLayout(DeviceLayout.CurrentSchema, revision, IsCustomized: true, IsReadOnly: false, [
            .. LayoutEdge.All.Select(edge => filled.FirstOrDefault(region => region.Edge == edge) is { } region
                ? region with { Items = [.. region.Items.Select(item => item.Identified(identities))] }
                : new LayoutRegion(edge, 0, false, []))
        ], []);
        return LayoutPreset.HoldingButtons(layout.NamingTouchHolds(), shown);
    }

    /// The layout of a device whose person never changed it: Sidebar's, its
    /// pieces the same ones every time.
    internal static DeviceLayout Standard(TouchLayoutPlace place, long revision) =>
        DeviceLayout.Untouched(place.Arranged(Sidebar.regions(place)), place.Column, revision);

    /// The preset `shown` reads as while the open tabs look as `look`, or null
    /// for an arrangement of the person's own. Cards and Sidebar place the
    /// same pieces, so one that brings a look is asked first.
    internal static TouchLayoutPreset? Worn(DeviceLayout shown, TouchLayoutPlace place, OpenTabsLook look) =>
        All.OrderBy(preset => preset.Look is null).FirstOrDefault(preset =>
            (preset.Look ?? look) == look && preset.Layout(place, shown.Revision, shown).ArrangesAlike(shown));

    #endregion

    #region Actions - Support

    private static LayoutPiece[] Navigation =>
        [Button(BrowserCommand.Back), Button(BrowserCommand.Forward), Button(BrowserCommand.ReloadOrStop)];

    /// The Space's tabs down a side, with what plays under them.
    private static LayoutPiece[] Tabs => [Down(LayoutPieceKind.PinnedTabs), Down(LayoutPieceKind.OpenTabs), Down(LayoutPieceKind.Widgets)];

    private static LayoutRow Foot =>
        Row([Button(BrowserCommand.ToggleLibrary), Across(LayoutPieceKind.SpaceSwitcher), Button(BrowserCommand.NewTab)]);

    /// A sidebar that holds everything.
    private static LayoutRegion Whole(TouchLayoutPlace place, double width) => Side(place, width, [
        Row([Button(BrowserCommand.ToggleSidebar), Across(LayoutPieceKind.FlexibleSpace), .. Navigation]),
        Down(LayoutPieceKind.AddressField), .. Tabs, Foot
    ]);

    private static LayoutRegion Side(TouchLayoutPlace place, double width, IReadOnlyList<LayoutItem> items) =>
        new(place.Primary, width, false, items);

    private static LayoutRegion Bar(LayoutEdge edge, params LayoutRow[] rows) => new(edge, rows.Length, false, rows);

    private static LayoutRow Row(IReadOnlyList<LayoutItem> items) => new(Guid.NewGuid(), items);

    private static LayoutPiece Button(BrowserCommand command) => LayoutPiece.Running(Guid.NewGuid(), command);

    /// A piece as it starts in a bar or a row.
    private static LayoutPiece Across(LayoutPieceKind kind) => kind.Placed(Guid.NewGuid(), inSideColumn: false);

    /// A piece as it starts down a side's column.
    private static LayoutPiece Down(LayoutPieceKind kind) => kind.Placed(Guid.NewGuid(), inSideColumn: true);

    #endregion
}
