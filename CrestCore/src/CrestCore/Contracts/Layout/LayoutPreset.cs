using CrestCore.Application;

namespace CrestCore.Contracts;

/// A starting layout the editor offers, which replaces where every piece
/// stands and keeps the person's groups of buttons and those the address field
/// holds. A preset travels as its index in
/// `All`, so `All` is append-only.
public sealed class LayoutPreset {
    #region Static Variables

    /// Today's sidebar: everything in one side.
    public static readonly LayoutPreset Sidebar = new(name: "sidebar", title: "Sidebar", note: "Everything in the sidebar",
        symbol: "sidebar.left", regions: (primary, buttons) => Today(primary, fieldOnTop: false, buttons));

    /// The address field across the top, the tabs in the sidebar, what starts
    /// the window's top edge where today's chrome stands it.
    public static readonly LayoutPreset TopBar = new(name: "topBar", title: "Top Bar", note: "Address field across the top",
        symbol: "rectangle.topthird.inset.filled", regions: (primary, buttons) => [
            .. Today(primary, fieldOnTop: true, buttons).Select(region => region.Edge.IsSide ? region
                : region with { Items = [.. region.Items.Select(item => ((LayoutRow)item).With(Bar(BrowserCommand.SharePage)))] })
        ]);

    /// No sidebar: the tabs in a row along the top.
    public static readonly LayoutPreset TabStrip = new(name: "tabStrip", title: "Tab Strip", note: "No sidebar, tabs in a row",
        symbol: "rectangle.split.3x1", regions: (_, buttons) => [
            new(LayoutEdge.Top, 2, false, [
                Row([.. Lead(buttons), Navigation(), Bar(LayoutPieceKind.AddressField), Bar(LayoutPieceKind.PinnedExtensions), Bar(LayoutPieceKind.Widgets),
                    Bar(LayoutPieceKind.SpaceSwitcher, units: 4, grows: false), Bar(BrowserCommand.ToggleLibrary)]),
                Row(Bar(LayoutPieceKind.PinnedTabs, units: 4), Bar(LayoutPieceKind.OpenTabs))
            ])
        ]);

    /// A narrow rail of icons beside the page, the address field on top.
    public static readonly LayoutPreset Icons = new(name: "icons", title: "Icons", note: "A rail of icons",
        symbol: "sidebar.squares.left", regions: (primary, buttons) => [
            Side(primary, LayoutEdge.RailMinimumWidth, [Column(LayoutPieceKind.PinnedTabs, units: 3), Column(LayoutPieceKind.OpenTabs),
                Column(LayoutPieceKind.Widgets), Column(LayoutPieceKind.SpaceSwitcher, units: 3)]),
            new(LayoutEdge.Top, 1, false, [
                Row([.. Lead(buttons), Bar(BrowserCommand.ToggleSidebar), Navigation(), Bar(LayoutPieceKind.AddressField),
                    Bar(LayoutPieceKind.PinnedExtensions), Bar(BrowserCommand.ToggleLibrary)])
            ])
        ]);

    /// The sidebar's tabs, and the buttons in a bar along the bottom.
    public static readonly LayoutPreset BottomBar = new(name: "bottomBar", title: "Bottom Bar",
        note: "Buttons along the bottom", symbol: "rectangle.bottomthird.inset.filled", regions: (primary, buttons) => [
            // Its foot's buttons stand in the bar.
            .. Today(primary, fieldOnTop: false, buttons).Select(region => region with { Items = [.. region.Items.SkipLast(1)] }),
            new(LayoutEdge.Bottom, 1, false, [
                Row([.. SidebarButton(buttons), Bar(LayoutPieceKind.FlexibleSpace), Bar(BrowserCommand.NewTab), Bar(BrowserCommand.ToggleLibrary),
                    Bar(BrowserCommand.ShowDownloads), Bar(BrowserCommand.SharePage), Bar(LayoutPieceKind.SpaceSwitcher, units: 5, grows: false),
                    Bar(LayoutPieceKind.FlexibleSpace)])
            ])
        ]);

    /// Today's sidebar, which hides until the pointer reaches its edge.
    public static readonly LayoutPreset Minimal = new(name: "minimal", title: "Minimal",
        note: "The sidebar hides until you point at it", symbol: "rectangle.dashed", regions: (primary, buttons) =>
            [.. Today(primary, fieldOnTop: false, buttons).Select(region => region with { AutoHides = true })]);

    public static IReadOnlyList<LayoutPreset> All { get; } = [Sidebar, TopBar, TabStrip, Icons, BottomBar, Minimal];

    #endregion

    #region Variables

    public string Name { get; }

    /// What the editor calls the preset.
    [Localized]
    public string Title { get; }

    /// What the preset does, in a few words.
    [Localized]
    public string Note { get; }

    /// The SF Symbol that stands for the preset.
    public string Symbol { get; }

    /// The regions the preset fills, given the side the person keeps the
    /// sidebar on and how the platform stands the window's buttons. Regions
    /// it leaves out stay closed.
    private readonly Func<LayoutEdge, WindowButtonsRule, IReadOnlyList<LayoutRegion>> regions;

    #endregion

    #region Constructors

    private LayoutPreset(string name, string title, string note, string symbol,
        Func<LayoutEdge, WindowButtonsRule, IReadOnlyList<LayoutRegion>> regions) {
        Name = name;
        Title = title;
        Note = note;
        Symbol = symbol;
        this.regions = regions;
    }

    #endregion

    #region Actions - Laying out

    /// The preset's layout to replace `shown`, its sidebar on `primary`, at
    /// `revision`, where `buttons` say how the platform stands the window's.
    /// Each piece and row takes the identity `shown` hands on to it, and any
    /// other a new one, each group stays together, the address field keeps
    /// the buttons it holds, a piece the platform doesn't offer is left out,
    /// and a title bar hides as `shown`'s does.
    internal DeviceLayout Layout(LayoutEdge primary, long revision, DeviceLayout shown, WindowButtonsRule buttons) {
        var filled = KeepingGroups(regions(primary, buttons), shown);
        var identities = new LayoutIdentities(shown);
        var hidesTitleBar = buttons.HasTitleBar && shown.Region(LayoutEdge.Top).AutoHides;
        var layout = new DeviceLayout(DeviceLayout.CurrentSchema, revision, IsCustomized: true, IsReadOnly: false, [
            .. LayoutEdge.All.Select(edge => filled.FirstOrDefault(region => region.Edge == edge) is { } region
                ? region with { Items = [.. region.Items.Select(item => item.Identified(identities))] }
                : new LayoutRegion(edge, 0, false, []))
        ], buttons.Corners(filled)).Offered(buttons).Revising(LayoutEdge.Top, top => top with { AutoHides = hidesTitleBar || top.AutoHides });
        return HoldingButtons(layout, shown);
    }

    /// `filled` with each group of buttons `shown` holds where `filled` puts
    /// the first of them it places, the others not placed again. Where that is
    /// in a group of its own, the buttons left of it stay there together, and
    /// they and the person's groups stand in the order of the first button
    /// each has of it. A group it places none of goes, as a button it doesn't
    /// place does.
    private static IReadOnlyList<LayoutRegion> KeepingGroups(IReadOnlyList<LayoutRegion> filled, DeviceLayout shown) {
        var placed = filled.SelectMany(region => region.Items).SelectMany(item => item.Pieces()).ToList();
        var groups = shown.Pieces().Where(piece => piece.Actions is { IsGroup: true }).ToLookup(group =>
            group.Parts.Select(part => placed.FirstOrDefault(piece => piece.Parts.Contains(part))?.Id).FirstOrDefault(home => home is not null));
        var kept = groups.SelectMany(group => group).SelectMany(group => group.Parts).ToHashSet();
        IEnumerable<LayoutPiece> Standing(LayoutPiece piece) {
            var parts = piece.Parts.ToList();
            return groups[piece.Id].Select(group => group with { Breadth = 0 }).Append(piece.Without(kept)).OfType<LayoutPiece>()
                .OrderBy(standing => parts.FindIndex(part => standing.Parts.Contains(part)));
        }
        return [.. filled.Select(region => region with { Items = [.. region.Items.SelectMany(item => item.Replaced(Standing))] })];
    }

    /// `layout` with its address field holding the buttons `shown`'s does, less
    /// any `layout` places itself, and the Site Controls where it would
    /// otherwise show them nowhere.
    internal static DeviceLayout HoldingButtons(DeviceLayout layout, DeviceLayout shown) {
        if (shown.Pieces().FirstOrDefault(piece => piece.Holds is not null) is not { Holds: { } held }
            || layout.Pieces().FirstOrDefault(piece => piece.Kind.HoldsButtons) is not { } field) return layout;
        var placed = layout.Pieces().SelectMany(piece => piece.Parts).ToHashSet();
        var identities = layout.Pieces().Select(piece => piece.Id).ToHashSet();
        List<LayoutHeldButton> kept = [.. held.Where(button => !placed.Contains(LayoutPart.Of(button.Command)) && identities.Add(button.Id))];
        if (!placed.Contains(LayoutPart.Of(BrowserCommand.ShowSiteControls)) && kept.All(button => button.Command != BrowserCommand.ShowSiteControls))
            kept.Add(new(Guid.NewGuid(), BrowserCommand.ShowSiteControls, Leads: false, ShowsOnHover: false));
        return layout.Resizing(field with { Holds = kept });
    }

    /// Today's chrome: the sidebar on `primary` with what starts the window's
    /// top edge, navigation, the address field, pinned extensions and tabs,
    /// the open tabs, the widgets, and the Library, Space switcher and Space
    /// manager at its foot; or `fieldOnTop`, with navigation and the field in
    /// a top bar. What starts the top edge keeps the window's leading corner:
    /// at the head of a sidebar there, or else at the bar's start. At the foot
    /// the Library stands toward the window's edge, on either side, and the
    /// Space manager toward the page, or the sidebar's own button in its place.
    internal static IReadOnlyList<LayoutRegion> Today(LayoutEdge primary, bool fieldOnTop, WindowButtonsRule buttons) {
        var lead = Lead(buttons);
        LayoutPiece[] foot = [Bar(BrowserCommand.ToggleLibrary), Bar(LayoutPieceKind.SpaceSwitcher),
            Bar(buttons.TogglesSidebarAtFoot ? BrowserCommand.ToggleSidebar : BrowserCommand.ShowSpaces)];
        // With the field and navigation in the bar, a head without the
        // sidebar's button has nothing to hold.
        var hasHead = !fieldOnTop || !buttons.TogglesSidebarAtFoot;
        var barLeads = fieldOnTop && (primary != LayoutEdge.Leading || !hasHead);
        var side = Side(primary, LayoutEdge.StandardSideWidth, [
            .. !hasHead ? [] : new LayoutItem[] {
                Row([
                    .. barLeads ? [] : lead, .. buttons.TogglesSidebarAtFoot ? [] : new[] { Bar(BrowserCommand.ToggleSidebar) },
                    Bar(LayoutPieceKind.FlexibleSpace), .. fieldOnTop ? [] : new[] { Navigation() }
                ])
            },
            .. fieldOnTop ? [] : new LayoutItem[] { Column(LayoutPieceKind.AddressField), Column(LayoutPieceKind.PinnedExtensions) },
            Column(LayoutPieceKind.PinnedTabs), Column(LayoutPieceKind.OpenTabs), Column(LayoutPieceKind.Widgets),
            Row([.. primary != LayoutEdge.Leading ? foot.Reverse() : foot])
        ]);
        if (!fieldOnTop) return [side];
        return [side, new(LayoutEdge.Top, 1, false, [
            Row([.. barLeads ? lead : [], Navigation(), Bar(LayoutPieceKind.AddressField), Bar(LayoutPieceKind.PinnedExtensions)])
        ])];
    }

    /// Back, Forward and Reload, three across in the one group they stand in
    /// wherever a layout places them side by side.
    private static LayoutPiece Navigation() =>
        LayoutPiece.Grouping(Guid.NewGuid(), LayoutSplit.Line, BrowserCommand.Back, BrowserCommand.Forward, BrowserCommand.ReloadOrStop);

    /// The piece that starts the window's top edge, or none where the rule
    /// for the window's buttons names none.
    private static LayoutPiece[] Lead(WindowButtonsRule buttons) => buttons.Lead is { } kind ? [Bar(kind)] : [];

    /// The sidebar's own button, where today's chrome stands it at the
    /// sidebar's foot.
    private static LayoutPiece[] SidebarButton(WindowButtonsRule buttons) =>
        buttons.TogglesSidebarAtFoot ? [Bar(BrowserCommand.ToggleSidebar)] : [];

    private static LayoutRegion Side(LayoutEdge edge, double extent, IReadOnlyList<LayoutItem> items) => new(edge, extent, false, items);

    private static LayoutRow Row(params LayoutItem[] items) => new(Guid.NewGuid(), items);

    /// The button that runs `command`, in a bar or a row.
    private static LayoutPiece Bar(BrowserCommand command) => LayoutPiece.Running(Guid.NewGuid(), command);

    /// A piece as it starts in a bar or a row.
    private static LayoutPiece Bar(LayoutPieceKind kind, int? units = null, bool? grows = null) => Placed(kind, false, units, grows);

    /// A piece as it starts down a side's column.
    private static LayoutPiece Column(LayoutPieceKind kind, int? units = null) => Placed(kind, true, units, null);

    private static LayoutPiece Placed(LayoutPieceKind kind, bool inSideColumn, int? units, bool? grows) {
        var piece = kind.Placed(Guid.NewGuid(), inSideColumn);
        return piece with { Units = units ?? piece.Units, Grows = grows ?? piece.Grows };
    }

    #endregion
}
