using CrestCore.Contracts;

namespace CrestCore.Application;

/// Works out where everything in a wide touch window stands. It is apart from
/// the Mac's `WindowLayoutPass`: here a piece stands as large as what it holds
/// until a person sizes it, a side gives way to a rail, and the system stands
/// the window's buttons and, on a folding phone, a column of Crest's.
internal sealed class TouchWindowPass {
    #region Variables

    private readonly DeviceLayout layout;
    private readonly TouchWindowFacts facts;

    /// The system's column, which is no side of the window's.
    private readonly LayoutRegion? column;

    /// The side with the open tabs, or else the first open one, and the one
    /// across from it.
    private readonly TouchSide? sidebar;
    private readonly TouchSide? otherSide;

    /// The widest either side stands.
    private double MostSide => facts.HasSystemColumn ? TouchLayoutSizes.MostSideBesideColumn : TouchLayoutSizes.MostSide;

    #endregion

    #region Constructors

    public TouchWindowPass(DeviceLayout layout, TouchWindowFacts facts) {
        this.facts = facts;
        // A layout made before the device had the column may hold more than
        // buttons there, and that side stands as any other.
        if (new TouchLayoutPlace(facts.Primary, facts.HasSystemColumn).Column is { } edge
            && layout.Region(edge) is { IsOpen: true } held && layout.ColumnProblem(edge) is null) column = held;
        if (!facts.IsArranging) layout = layout.WithoutEmptyRoom(column?.Edge);
        this.layout = layout;
        // Without the column first, which would otherwise be the first open
        // side of a layout with no sidebar.
        var sides = column is null ? layout : layout.Revising(column.Edge, region => region with { Extent = 0, Items = [] });
        sidebar = sides.Sidebar is { } region ? new(region) : null;
        otherSide = sidebar is not null && sides.Region(sidebar.Region.Edge.Across) is { IsOpen: true } across ? new(across) : null;
    }

    #endregion

    #region Actions - Placing

    public TouchWindowPlacement Run() {
        // The side across from the sidebar gives way first, down to a rail, and
        // the sidebar then as far as its rows let it, so the page keeps its
        // room.
        var room = facts.Width - TouchLayoutSizes.LeastPage;
        var wanted = sidebar?.Drawn(facts.SidebarWidth, MostSide, double.PositiveInfinity) ?? 0;
        var otherWidth = otherSide?.GivingWay(otherSide.Region.Extent, MostSide, room - (facts.SidebarShown ? wanted : 0)) ?? 0;
        var sidebarWidth = facts.SidebarShown ? sidebar?.Drawn(wanted, MostSide, room - otherWidth) ?? 0 : wanted;

        var shown = sidebar?.Placed(sidebarWidth, MostSide, ButtonsOver(sidebar.Region.Edge));
        var across = otherSide?.Placed(otherWidth, MostSide, ButtonsOver(otherSide.Region.Edge));
        var docked = new[] { facts.SidebarShown ? shown : null, across }.OfType<TouchSidePlacement>().ToList();
        return new(shown, across, Bar(LayoutEdge.Top, docked), Bar(LayoutEdge.Bottom, docked), Column(), ShowsAddress(docked),
            LibraryStandsAlone: !new[] { shown, across }.Any(side => side is { IsRail: false, Parts.Body.Count: > 0 }),
            [.. sidebar is null || shown is null ? [] : sidebar.Sizings(shown), .. otherSide is null || across is null ? [] : otherSide.Sizings(across), .. BarSizings]);
    }

    /// How each piece a person sized stands in the bars.
    private IEnumerable<TouchPieceSizing> BarSizings => layout.Regions.Where(region => !region.Edge.IsSide)
        .SelectMany(region => region.Items).SelectMany(item => item.Pieces()).Select(piece => new TouchPieceSize(piece).AcrossBar()).OfType<TouchPieceSizing>();

    /// The window's own buttons where they stand over the side along `edge`,
    /// which reaches their corner.
    private LayoutFrame? ButtonsOver(LayoutEdge edge) => edge == facts.ButtonsEdge ? facts.WindowButtons : null;

    /// Whether the address field is in view as a field: in a bar, or down a wide
    /// side that stands beside the page.
    private bool ShowsAddress(IReadOnlyList<TouchSidePlacement> docked) =>
        layout.Regions.Any(region => region.Items.SelectMany(item => item.Pieces()).Any(piece => piece.Kind.HoldsButtons)
            && (region.Edge.IsSide ? docked.Any(side => side.Edge == region.Edge && !side.IsRail) : region.IsOpen));

    /// The bar along `edge` between the sides that stand beside the page, or
    /// null while it is closed. A top bar starts after what the window's buttons
    /// cover of it, past the side at their corner.
    private TouchBarPlacement? Bar(LayoutEdge edge, IReadOnlyList<TouchSidePlacement> docked) {
        if (layout.Region(edge) is not { IsOpen: true } region) return null;
        var beside = docked.Where(side => side.Edge == facts.ButtonsEdge).Sum(side => side.Width);
        var startInset = edge == LayoutEdge.Top && facts.WindowButtons is { } buttons ? Math.Max(0, buttons.MaxX - beside) : 0;
        var insets = LayoutEdge.All.Where(side => side.IsSide).Sum(side =>
            docked.Any(placed => placed.Edge == side) ? TouchLayoutSizes.BarInsetBesideSide : TouchLayoutSizes.BarInset);
        var width = facts.Width - docked.Sum(side => side.Width) - insets - startInset;
        return new(edge, [.. region.Items.OfType<LayoutRow>().Select(row => Fitted(row, width, startInset))], startInset);
    }

    /// `row` along `width`: what stays, and what goes into its More menu, in the
    /// order the Mac's rows give their pieces up. The address and whatever the
    /// layout always keeps in view stay. The first field gives up the
    /// `startInset` the window's buttons take, so they put no button into More.
    private TouchBarRow Fitted(LayoutRow row, double width, double startInset) {
        var pieces = row.Pieces().ToList();
        var yielding = pieces.Find(piece => TouchLayoutPiece.Widths(piece) == TouchPieceWidths.Field);
        var entries = pieces.Select(piece => {
            var across = new TouchPieceSize(piece).InBar(facts);
            var least = piece == yielding ? Math.Max(TouchLayoutSizes.Button, across.Least - startInset) : across.Least;
            return new LayoutRowFit.Entry(piece.Component, least, across.Full, across.Grows);
        }).ToList();
        var folded = new LayoutRowFit(entries, TouchLayoutSizes.BarGap, folds: true, more: TouchLayoutSizes.Button,
                keepsInView: piece => piece.Kind.HoldsButtons || layout.KeepsInView(piece))
            .Fit(width).Spots.Where(spot => spot.IsFolded).Select(spot => spot.ComponentId).ToHashSet();
        return new(row.Id, [.. pieces.Where(piece => !folded.Contains(piece.Id))], [.. pieces.Where(piece => folded.Contains(piece.Id))]);
    }

    /// The system's column, divided at the first room between its buttons.
    private TouchColumnPlacement? Column() {
        if (column is null) return null;
        var pieces = column.Items.SelectMany(item => item.Pieces()).ToList();
        var upper = pieces.TakeWhile(piece => !piece.Kind.Role.IsEmptyRoom).ToList();
        return new(column.Edge, upper, [.. pieces.Skip(upper.Count + 1)]);
    }

    #endregion
}
