using CrestCore.Contracts;

namespace CrestCore.Application;

/// Stands a window's layout at its size: which rows each bar and the sidebar
/// draw, what the top bar holds or takes for a sidebar that hides, what
/// hides until the pointer reaches it, where each edge, corner and the page
/// stand, how each component sizes there, and which piece answers for the
/// window's page, Library and downloads. It changes nothing, so a window
/// asks as it is resized.
internal sealed partial class WindowLayoutPass {
    #region Types

    /// The sidebar's side and the top bar once the bar takes the pieces the
    /// side leads with that keep the window's corner: held in the corner at
    /// the bar's start, or lent to its row while the sidebar hides. `Lends`
    /// holds those pieces whether or not the bar has them now.
    private sealed record Lending(LayoutRegion? Side, LayoutRegion Top, IReadOnlyList<LayoutPiece> Lead,
        IReadOnlyList<LayoutPiece> Lends) {
        /// Whether the side's first row still holds pieces, which stand past
        /// those the bar holds in the corner.
        public bool KeepsHead => Lead.Count > 0 && Side?.Items.FirstOrDefault() is LayoutRow row && row.Pieces().Any(piece => !piece.Kind.Role.IsEmptyRoom);
    }

    #endregion

    #region Variables

    private readonly DeviceLayout layout;
    private readonly WindowFacts facts;
    private readonly WindowButtonsRule buttons;
    private readonly LayoutColumns columns;
    private readonly LayoutHolding holding;
    private readonly LayoutLength width;
    private readonly WindowSide? primary;
    private readonly IReadOnlyList<LayoutPiece> primaryLends;
    private readonly bool primaryKeepsHead;
    private readonly WindowSide? secondary;
    private readonly WindowBar? top;
    private readonly WindowBar? bottom;

    /// The whole window.
    internal LayoutFrame Window { get; }

    /// How narrow the page and the sides may stand here.
    internal LayoutMeasuring Measuring { get; }

    /// The columns the bars carry across the page.
    internal LayoutGrid BarGrid { get; }

    /// How much of the window's width its own buttons take at its top right
    /// corner: none where they are a piece, or while the window fills its
    /// screen.
    internal double ButtonsWidth { get; }

    /// How much of a top bar stays clear beside the window's own buttons, to
    /// drag the window by: none where they don't show.
    private double GrabWidth => ButtonsWidth > 0 ? buttons.GrabWidth : 0;

    /// The band that keeps room for the window's own buttons, or null where a
    /// top bar is open or they take none.
    internal WindowBand? Band { get; }

    #endregion

    #region Constructors

    public WindowLayoutPass(DeviceLayout layout, WindowFacts facts, WindowButtonsRule buttons, LayoutSizes sizes) {
        layout = layout.InWindow();
        this.layout = layout;
        this.facts = facts;
        this.buttons = buttons;
        columns = sizes.Columns(facts.ColumnGap);
        ButtonsWidth = facts.IsFullScreen ? 0 : buttons.CornerWidth;
        holding = new LayoutHolding(facts.Width, facts.SidebarWidth);
        width = new LayoutLength(facts.Width, ByWindow: 1);
        Window = new LayoutFrame(0, 0, facts.Width, facts.Height);
        var primaryRegion = layout.Sidebar;
        var secondaryRegion = layout.Regions.FirstOrDefault(region => region.Edge.IsSide && region.IsOpen && region.Edge != primaryRegion?.Edge);
        var lending = Lend(primaryRegion, layout.Region(LayoutEdge.Top));
        // The sidebar stands without what it gives the top bar, and is as
        // narrow as what it keeps lets it, beside what the corner holds.
        primaryKeepsHead = lending.KeepsHead && !layout.Corner(LayoutCorner.TopLeading).Owner.TakesFromSide;
        var measured = primaryKeepsHead ? primaryRegion : lending.Side;
        var regions = layout.Regions.Select(region => region.Edge == measured?.Edge ? measured : region);
        Measuring = new LayoutMeasuring(layout with { Regions = [.. regions] }, columns, ButtonsWidth, GrabWidth);
        primary = lending.Side is null || measured is null ? null : PrimarySide(measured) with { Region = lending.Side };
        primaryLends = lending.Lends;
        secondary = secondaryRegion is null ? null : SecondarySide(secondaryRegion);
        BarGrid = primary is { IsRail: false } ? columns.Across(primary.Width) : columns.Standard;
        top = BarAlong(lending.Top, lending.Lead);
        bottom = BarAlong(layout.Region(LayoutEdge.Bottom), []);
        Band = top is null && ButtonsWidth > 0 ? BandAlong(lending.Lead) : null;
    }

    #endregion

    #region Actions - Placing

    /// How the window's open edges, its corners and its page stand, how each
    /// component sizes there, and which piece answers for what.
    public WindowPlacement Run() {
        var bars = new[] { top, bottom }.OfType<WindowBar>().Select(bar => bar.Placed(Window, BarGrid));
        var sides = new[] { primary, secondary }.OfType<WindowSide>().Select(side =>
            side.Placed(Window, Taken(side, LayoutEdge.Top), Taken(side, LayoutEdge.Bottom), side == primary ? primaryLends : [], HeadStart(side), HeadEnd(side),
                Taken(side, LayoutEdge.Top) == 0 && LeavesTitleBand(side)));
        IReadOnlyList<LayoutEdgePlacement> edges = [.. bars, .. sides];
        IReadOnlyList<LayoutCornerPlacement> corners = [.. LayoutCorner.All.Select(Corner).OfType<LayoutCornerPlacement>()];
        var route = SiteRoute();
        return new(edges, route?.AskingId, route?.Component.AskingSiteControls, LibraryEdge, LibrarySearch, NewFilesCarrier, corners, Stage,
            BarGrid, Measuring.Measures(), Sizings(edges, corners, route), buttons.Stand(this), Hold());
    }

    /// The page's room between the edges that take some, whether the address
    /// field stands on show, and whether the Library opens over the page.
    private LayoutStage Stage {
        get {
            var page = Window.Inset(top?.Reserve ?? Band?.Reserve ?? 0, Reserve(LayoutEdge.Leading), bottom?.Reserve ?? 0,
                Reserve(LayoutEdge.Trailing));
            var shown = new[] { top, bottom }.OfType<WindowBar>().Where(bar => !bar.IsConcealed).SelectMany(bar => bar.Region.Items)
                .Concat(new[] { primary, secondary }.OfType<WindowSide>().Where(side => !side.IsRail && !side.IsConcealed)
                    .SelectMany(side => side.Region.Items))
                .Concat(OwnCornerItems);
            return new(page, shown.SelectMany(item => item.Pieces()).Any(piece => piece.Kind.HoldsButtons), primary?.PagesSpace != true);
        }
    }

    /// The button new files pile on, standing or held in an address field:
    /// one in sight before one whose edge hides, where files would pile
    /// unseen, and Downloads, which takes them from the Library, before it.
    private Guid? NewFilesCarrier {
        get {
            var hidden = new[] { top, bottom }.OfType<WindowBar>().Where(bar => bar.Hides).Select(bar => bar.Region)
                .Concat(new[] { primary, secondary }.OfType<WindowSide>().Where(side => side.Hides).Select(side => side.Region))
                .SelectMany(region => region.Items).SelectMany(item => item.Pieces()).Select(piece => piece.Id).ToHashSet();
            return layout.Pieces()
                .SelectMany(piece => piece.Buttons.Select(button => (button.Command, button.Id, IsHidden: hidden.Contains(piece.Id))))
                .Where(button => button.Command.Button?.View.CarriesNewFiles == true)
                .OrderBy(button => button.IsHidden).ThenBy(button => button.Command != BrowserCommand.ShowDownloads)
                .Select(button => (Guid?)button.Id).FirstOrDefault();
        }
    }

    /// The address field in the side whose pages slide with the Space,
    /// where the Library opens: a wide side holding a piece of the Space's
    /// own.
    private Guid? LibrarySearch {
        get {
            if (primary is not { PagesSpace: true }) return null;
            return primary.Region.Items.SelectMany(item => item.Pieces()).FirstOrDefault(piece => piece.Kind.HoldsButtons)?.Id;
        }
    }

    /// The component a page's prompts ask from: a Site Controls piece of its
    /// own where it shows, down a side, in a bar that shows or in a corner
    /// of its own; else the address field where it stands as a field, which
    /// carries the Site Controls, in a bar, a wide side or a corner of its
    /// own; else a Site Controls piece wherever it stands; else none, and the
    /// page asks for itself.
    private LayoutPiece? SiteRoute() {
        var sides = new[] { primary, secondary }.OfType<WindowSide>().ToList();
        var bars = new[] { top, bottom }.OfType<WindowBar>().ToList();
        var owned = OwnCornerItems.ToList();
        static IEnumerable<LayoutPiece> Pieces(IEnumerable<LayoutItem> items) => items.SelectMany(item => item.Pieces());
        var shown = Pieces([.. sides.SelectMany(side => side.Region.Items), .. bars.Where(bar => !bar.Hides).SelectMany(bar => bar.Region.Items), .. owned]);
        var fields = Pieces([.. sides.Where(side => !side.IsRail).SelectMany(side => side.Region.Items), .. bars.SelectMany(bar => bar.Region.Items), .. owned]);
        return shown.FirstOrDefault(piece => piece.IsSiteControls) ?? fields.FirstOrDefault(piece => piece.Kind.HoldsButtons)
            ?? layout.Pieces().FirstOrDefault(piece => piece.IsSiteControls);
    }

    /// The window's side the Library's own sidebar slides in from: that of
    /// the side holding a button that opens it, or of the end of the bar the
    /// button stands toward. A button before a bar row's first piece that
    /// grows stands toward its start, one after it toward its end, and in a
    /// row with none, toward the nearer end. Without one, the sidebar's.
    private LayoutEdge LibraryEdge {
        get {
            static bool Opens(LayoutPiece piece) => piece.Buttons.Any(button => button.Command.Button?.OpensLibrary == true);
            foreach (var side in new[] { primary, secondary }.OfType<WindowSide>())
                if (side.Region.Items.SelectMany(item => item.Pieces()).Any(Opens)) return side.Region.Edge;
            foreach (var bar in new[] { top, bottom }.OfType<WindowBar>()) {
                foreach (var row in bar.Rows) {
                    var pieces = row.Pieces().ToList();
                    var index = pieces.FindIndex(Opens);
                    if (index < 0) continue;
                    var growing = pieces.FindIndex(piece => piece.Grows);
                    var leading = growing >= 0 && growing != index ? index < growing : index * 2 < pieces.Count;
                    return leading ? LayoutEdge.Leading : LayoutEdge.Trailing;
                }
            }
            return primary?.Region.Edge ?? LayoutEdge.Leading;
        }
    }

    /// How far the window and its sidebar may widen or narrow with everything
    /// standing the same way: as far as every choice made here comes out the
    /// same, and nothing runs out of room.
    private LayoutHold Hold() {
        holding.Turns(width - Reserve(LayoutEdge.Leading) - Reserve(LayoutEdge.Trailing));
        holding.Turns(width - ButtonsWidth);
        foreach (var side in new[] { primary, secondary }.OfType<WindowSide>()) {
            holding.Turns(width - side.DrawnWidth);
            if (!side.IsRail) holding.Turns(side.RoomForRows);
            // The columns it holds, which a bar carries across the page too.
            var count = columns.Across(side.DrawnWidth).Count;
            holding.Turns(side.DrawnWidth - columns.Reach(count + 0.5));
            if (count > 1) holding.Turns(side.DrawnWidth - columns.Reach(count - 0.5));
        }
        return holding.Hold;
    }

    #endregion

    #region Actions - Corners

    /// Who owns the corner where `side` meets `bar`: the layout's owner,
    /// except that a bar that hides gives its corner back to the side, and
    /// that a side with no first row to give the window's own buttons room in
    /// leaves theirs to the bar, or to the band that stands for one.
    private LayoutCornerOwner OwnerOf(LayoutEdge side, LayoutEdge bar, bool barHides) {
        var held = layout.Corners.FirstOrDefault(held => held.Corner.Side == side && held.Corner.Bar == bar);
        var owner = held is null || (held.Owner == LayoutCornerOwner.Bar && barHides) ? LayoutCornerOwner.Side : held.Owner;
        var makesNoRoom = HoldsButtons(side, bar) && !barHides && !owner.TakesFromSide && SideAlong(side)?.StartsWithRow == false;
        return makesNoRoom ? LayoutCornerOwner.Bar : owner;
    }

    /// Whether the window's own buttons stand in the corner where `side`
    /// meets `bar`.
    private bool HoldsButtons(LayoutEdge side, LayoutEdge bar) =>
        ButtonsWidth > 0 && side == LayoutCorner.TopTrailing.Side && bar == LayoutCorner.TopTrailing.Bar;

    /// How far in `side` starts its first row wherever it reaches the
    /// window's top: past what the top bar holds in the corner they share.
    private double HeadStart(WindowSide side) =>
        side == primary && primaryKeepsHead && side.StartsWithRow && top is not null ? top.LeadWidth : 0;

    /// How much of its first row `side` gives the window's own buttons: their
    /// width where it reaches the corner they stand in.
    private double HeadEnd(WindowSide side) =>
        HoldsButtons(side.Region.Edge, LayoutEdge.Top) && side.StartsWithRow && Taken(side, LayoutEdge.Top) == 0 ? ButtonsWidth : 0;

    /// Whether `side` leaves the band along the window's top empty where it
    /// reaches there, to move the window by: it starts with no row to do so,
    /// and no top bar on show does, or the system moves the window by that
    /// band whatever stands in it.
    private bool LeavesTitleBand(WindowSide side) =>
        !side.StartsWithRow && (buttons.MovesWindowByTop || top is not { Hides: false, Rows.Count: > 0 });

    /// Whether the window's own buttons hide until the pointer reveals them:
    /// with the top bar, or the band that stands for one, unless a side on
    /// show holds their corner.
    internal bool HidesButtons {
        get {
            if (StripAlong(LayoutEdge.Top) is not { Hides: true }) return false;
            return SideAlong(LayoutCorner.TopTrailing.Side) is not { Hides: false } side
                || (HeadEnd(side) == 0 && !OwnerOf(side.Region.Edge, LayoutEdge.Top, barHides: true).HoldsPieces);
        }
    }

    /// How `corner` stands where its side and its bar are both open, or null
    /// where either is closed.
    private LayoutCornerPlacement? Corner(LayoutCorner corner) {
        if (SideAlong(corner.Side) is not { } side || BarAlong(corner.Bar) is not { } bar) return null;
        var owner = OwnerOf(corner.Side, corner.Bar, bar.Hides);
        var row = owner.HoldsPieces
            ? new LayoutRow(corner.RowId, layout.Corners.First(held => held.Corner == corner).Items) : null;
        holding.Turns(width - side.CornerWidth);
        return new(corner, owner, corner.Side.Strip(corner.Bar.Strip(Window, bar.Depth), side.CornerWidth), row,
            row is not null && HoldsButtons(corner.Side, corner.Bar) ? ButtonsWidth : 0);
    }

    /// What the corners of their own hold where their side and their bar are
    /// both open.
    private IEnumerable<LayoutItem> OwnCornerItems =>
        layout.Corners.Where(corner => corner.Owner.HoldsPieces && SideAlong(corner.Corner.Side) is not null && BarAlong(corner.Corner.Bar) is not null)
            .SelectMany(corner => corner.Items);

    /// How far `side` stops short of the window's edge at `edge`: past the
    /// bar there where the bar or a corner of its own holds the corner, and
    /// past a top bar on show while the sidebar floats over the page or is
    /// away, as the bar then runs over the side's place. The band that keeps
    /// room for the window's own buttons counts as a top bar, and where a bar
    /// or a band holds them either side stops short of it.
    private double Taken(WindowSide side, LayoutEdge edge) {
        if (StripAlong(edge) is not { } strip) return 0;
        var floats = (side == primary || ButtonsWidth > 0) && !side.Docks && edge == LayoutEdge.Top && !strip.Hides;
        return floats || OwnerOf(side.Region.Edge, edge, strip.Hides).TakesFromSide ? strip.Depth : 0;
    }

    /// How deep what runs along `edge` stands, and whether it hides: a bar,
    /// or the band that keeps room for the window's own buttons.
    private (double Depth, bool Hides)? StripAlong(LayoutEdge edge) =>
        BarAlong(edge) is { } bar ? (bar.Depth, bar.Hides) : edge == LayoutEdge.Top && Band is { } band ? (WindowBand.Depth, band.Hides) : null;

    #endregion

    #region Actions - Sides

    /// The sidebar, which stands beside the page while the window docks it,
    /// as it may bring it back while it shows its page only.
    private WindowSide PrimarySide(LayoutRegion region) {
        var least = Measuring.LeastWideWidth(region);
        var wide = region.IsRail ? new LayoutLength(region.Extent) : holding.Longer(new(facts.SidebarWidth, BySidebar: 1), least);
        var shows = facts.SidebarShown && !facts.PageOnly;
        return new(region, wide, wide, least, columns, Docks: facts.SidebarShown && facts.SidebarDocked, Hides: !shows,
            IsConcealed: !shows);
    }

    /// The side across from the sidebar, which gives way so the page keeps
    /// its narrowest width, though never narrower than a rail.
    private WindowSide SecondarySide(LayoutRegion region) {
        var least = Measuring.LeastWideWidth(region);
        var given = region.IsRail ? region.Extent : Math.Max(region.Extent, least);
        var room = width - (primary?.Reserve ?? 0) - Measuring.PageFloor;
        var hides = Conceals(region) || region.AutoHides;
        // One no wider than a rail has nothing to give.
        var drawn = given <= columns.Sizes.Rail ? new LayoutLength(given)
            : holding.Shorter(given, holding.Longer(columns.Sizes.Rail, room));
        return new(region, given, drawn, least, columns, Docks: !hides, hides, Conceals(region));
    }

    /// Whether the edge `region` stands along is out of the way for now:
    /// for the page only, or with the sidebar.
    private bool Conceals(LayoutRegion region) => facts.PageOnly || (!facts.SidebarShown && region.HidesWithSidebar);

    /// How much of the window's width the side along `edge` takes from the
    /// page: none where none is open.
    private LayoutLength Reserve(LayoutEdge edge) => SideAlong(edge)?.Reserve ?? 0;

    private WindowSide? SideAlong(LayoutEdge edge) => new[] { primary, secondary }.OfType<WindowSide>().FirstOrDefault(side => side.Region.Edge == edge);

    #endregion

    #region Actions - Bars

    /// The bar along `region`, or null where it is closed. Its rows stand
    /// past the side where it stops beside it, past a corner that holds
    /// pieces of its own, past what it holds in the window's corner, and short
    /// of the window's own buttons, and the room to drag the window by beside
    /// them, where they stand over its end.
    private WindowBar? BarAlong(LayoutRegion region, IReadOnlyList<LayoutPiece> lead) {
        var rows = region.Items.OfType<LayoutRow>().ToList();
        if (rows.Count == 0) return null;
        var hides = BarHides(region);
        var leadWidth = LeadWidth(lead);
        var start = holding.Longer(BarEnd(region.Edge, LayoutEdge.Leading, hides), leadWidth - columns.Sizes.Inset);
        var end = holding.Longer(BarEnd(region.Edge, LayoutEdge.Trailing, hides), HoldsButtons(LayoutEdge.Trailing, region.Edge) ? ButtonsWidth + GrabWidth : 0);
        var room = holding.Longer(width - start - end, 0);
        var lines = rows.Count == 1 ? Wrapped(rows[0], room) : rows;
        return new WindowBar(region, rows, lines, lead, leadWidth, start, end, hides, Conceals(region));
    }

    /// The band that keeps room for the window's own buttons, which holds
    /// `lead` in the window's corner and stands past the sides a top bar
    /// would. It hides as the closed top edge it stands along says.
    private WindowBand BandAlong(IReadOnlyList<LayoutPiece> lead) {
        var hides = BarHides(layout.Region(LayoutEdge.Top));
        var start = BarEnd(LayoutEdge.Top, LayoutEdge.Leading, hides);
        var end = BarEnd(LayoutEdge.Top, LayoutEdge.Trailing, hides);
        holding.Turns(width - start - end);
        return new(lead, LeadWidth(lead), start, end, hides);
    }

    private WindowBar? BarAlong(LayoutEdge edge) => edge == LayoutEdge.Top ? top : edge == LayoutEdge.Bottom ? bottom : null;

    /// Whether the bar along `region` hides until the pointer reveals it: as
    /// its region says, or for now with the sidebar or for the page only,
    /// unless the layout keeps it shown. A top bar takes the window's
    /// buttons it starts with along, as the sidebar does.
    private bool BarHides(LayoutRegion region) => !layout.KeepsShown(region.Edge) && (Conceals(region) || region.AutoHides);

    /// The sidebar's side and the top bar once the bar takes the pieces the
    /// side leads with that keep the window's corner, while the bar stays on
    /// show: a sidebar along the window's leading edge leaves them in the
    /// corner at the start of a bar that starts with no window buttons of
    /// its own, whether or not the sidebar shows, and any other sidebar
    /// lends them to the bar's row, after its own window buttons, while it
    /// hides. Where no top bar is open, the band that keeps room for the
    /// window's own buttons holds them while the sidebar hides.
    private Lending Lend(LayoutRegion? side, LayoutRegion topRegion) {
        var none = new Lending(side, topRegion, [], []);
        var row = topRegion.Items.OfType<LayoutRow>().FirstOrDefault();
        if (side is null || facts.PageOnly || (row is null && ButtonsWidth <= 0) || BarHides(topRegion)
            || side.Items.FirstOrDefault() is not LayoutRow head)
            return none;
        var lent = head.Items.TakeWhile(item => item is LayoutPiece { Component.KeepsWindowCorner: true }).ToList();
        if (lent.Count == 0) return none;
        var dropped = side with { Items = [head with { Items = [.. head.Items.Skip(lent.Count)] }, .. side.Items.Skip(1)] };
        IReadOnlyList<LayoutPiece> lends = [.. lent.OfType<LayoutPiece>()];
        if (row is null) return facts.SidebarShown ? none with { Lends = lends } : new(dropped, topRegion, lends, lends);
        if (side.Edge == LayoutEdge.Leading && !row.StartsWithWindowLead) return new(dropped, topRegion, lends, lends);
        if (facts.SidebarShown) return none with { Lends = lends };
        var own = row.Items.TakeWhile(item => item.LeadsWindow).Count();
        var lentRow = row with { Items = [.. row.Items.Take(own), .. lent, .. row.Items.Skip(own)] };
        var index = topRegion.Items.ToList().IndexOf(row);
        return new(dropped, topRegion with { Items = [.. topRegion.Items.Select((item, at) => at == index ? lentRow : item)] }, [],
            lends);
    }

    /// How much of the window's width a bar gives up toward `end`: a corner
    /// of its own that stands there, none where it reaches over the side,
    /// else what the side takes from the page.
    private LayoutLength BarEnd(LayoutEdge bar, LayoutEdge end, bool hides) {
        var side = SideAlong(end);
        if (side is null) return 0;
        var owner = OwnerOf(end, bar, hides);
        return owner.HoldsPieces ? side.CornerWidth : owner.TakesFromSide ? new LayoutLength(0) : side.Reserve;
    }

    /// How wide the pieces a top bar holds in the window's corner stand,
    /// with the room before them and a gap after each: nothing where it
    /// holds none.
    private LayoutLength LeadWidth(IReadOnlyList<LayoutPiece> lead) =>
        lead.Count == 0 ? 0 : columns.Sizes.Inset + lead.Aggregate(new LayoutLength(0),
            (reach, piece) => reach + Span(piece.Component.FullColumns(columns))) + lead.Count * BarGrid.Gap;

    /// How wide `count` of the bars' columns stand, which widen with a wide
    /// sidebar's.
    private LayoutLength Span(int count) => new(BarGrid.Span(count), BySidebar: count * (primary?.Width.BySidebar ?? 0) / BarGrid.Count);

    /// The rows `row` wraps onto when its least columns outgrow the `room` its
    /// bar has: what fits in order on the first, the rest on the second.
    private IReadOnlyList<LayoutRow> Wrapped(LayoutRow row, LayoutLength room) {
        // How far the room reaches past `count` of the bars' columns.
        LayoutLength Spare(int count) => room - 2 * columns.Sizes.Inset - Span(count);
        // A bar holds a column however narrow it is, and its first item.
        bool Fits(int count) => count <= 1 || Spare(count).Value >= 0;
        var first = new List<LayoutItem>();
        var rest = new List<LayoutItem>();
        var used = 0;
        foreach (var item in row.Items) {
            var needs = item.Pieces().Sum(piece => LayoutComponent.Of(piece).LeastColumns(columns));
            if (rest.Count == 0 && (first.Count == 0 || Fits(used + needs))) {
                first.Add(item);
                used += needs;
            } else {
                if (rest.Count == 0) holding.Turns(Spare(used + needs));
                rest.Add(item);
            }
        }
        if (first.Count > 1 && used > 1) holding.Turns(Spare(used));
        return rest.Count == 0 ? [row] : [row with { Items = first }, new LayoutRow(LayoutFixedIds.WrappedRow, rest)];
    }

    #endregion
}
