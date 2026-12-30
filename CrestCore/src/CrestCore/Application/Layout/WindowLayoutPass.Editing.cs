using CrestCore.Contracts;

namespace CrestCore.Application;

internal sealed partial class WindowLayoutPass {
    #region Constructors

    /// A window as the layout editor shows it: nothing hides, each edge keeps
    /// its own pieces and its own rows however narrow the window, the edge
    /// `stretch` drags reaches as far as it says, and the side along
    /// `sidebarEdge`, where any, stands as the sidebar whichever side the
    /// layout has for one.
    private WindowLayoutPass(DeviceLayout layout, WindowFacts facts, WindowButtonsRule buttons, LayoutSizes sizes, LayoutStretch? stretch, LayoutEdge? sidebarEdge) {
        this.layout = layout;
        this.facts = facts;
        this.buttons = buttons;
        columns = sizes.Columns(facts.ColumnGap);
        ButtonsWidth = facts.IsFullScreen ? 0 : buttons.CornerWidth;
        holding = new LayoutHolding(facts.Width, facts.SidebarWidth);
        width = facts.Width;
        Window = new LayoutFrame(0, 0, facts.Width, facts.Height);
        Measuring = new LayoutMeasuring(layout, columns, ButtonsWidth, GrabWidth);
        primaryLends = [];
        var sides = layout.Regions.Where(region => region.Edge.IsSide && region.IsOpen).ToList();
        sidebarEdge ??= layout.Sidebar?.Edge;
        var (sidebar, across) = (sides.Find(region => region.Edge == sidebarEdge), sides.Find(region => region.Edge != sidebarEdge));
        var (near, far) = (sidebar is null ? null : PrimarySide(sidebar), across is null ? null : SecondarySide(across));
        var scale = Scale([.. new[] { near, far }.OfType<WindowSide>().Select(side => Drawn(side, stretch).Reach)]);
        primary = near is null ? null : Fitted(near, stretch, scale);
        secondary = far is null ? null : Fitted(far, stretch, scale);
        BarGrid = primary is { IsRail: false } ? columns.Across(primary.DrawnWidth) : columns.Standard;
        top = EditedBar(LayoutEdge.Top, stretch);
        bottom = EditedBar(LayoutEdge.Bottom, stretch);
        Band = top is null && ButtonsWidth > 0 ? BandAlong([]) : null;
    }

    #endregion

    #region Actions - Editing

    /// `layout` as its editor shows it in the window `facts` give, whatever
    /// the window or the layout hides, the side along `sidebar`, where any, as
    /// wide as the window keeps its sidebar.
    internal static WindowLayoutPass Editing(DeviceLayout layout, WindowFacts facts, WindowButtonsRule buttons, LayoutSizes sizes, LayoutStretch? stretch,
        LayoutEdge? sidebar) => new(
        layout with {
            Regions = [.. layout.Regions.Select(region => region with { AutoHides = false, HidesWithSidebar = false })],
            // A bar pulled open takes its corners once it holds a row.
            Corners = [.. layout.Corners.Where(corner => corner.Corner.Bar != stretch?.Edge || HoldsRows(layout.Region(corner.Corner.Bar)))]
        },
        facts with { SidebarShown = true, SidebarDocked = true, PageOnly = false }, buttons, sizes, stretch, sidebar);

    /// How the window stands and where each piece of it does, where `column`
    /// and `editor` say what the platform knows of them and `carried` is the
    /// piece a person carries, if any. A window of another size gives its
    /// sides other widths, so the answer holds for this one alone.
    internal StandingLayout Stand(LayoutColumnFacts column, LayoutEditorFacts editor, LayoutPiece? carried) {
        var placed = Run();
        var window = placed with {
            Corners = [.. placed.Corners.Where(corner => HoldsRows(layout.Region(corner.Corner.Bar)))],
            Hold = new(facts.Width, facts.Width, facts.SidebarWidth, facts.SidebarWidth)
        };
        var pieces = new EditedPieces(columns.Sizes, facts.Drawing, column, editor);
        foreach (var side in new[] { primary, secondary }.OfType<WindowSide>()) {
            var edge = window.Edges.First(edge => edge.Edge == side.Region.Edge);
            pieces.StandSide(edge.Parts, edge.Form, edge.Edge.Strip(edge.Frame, side.DrawnWidth), columns.Across(side.DrawnWidth),
                ReachesTop(side), ReachesTop(side) && LeavesTitleBand(side), edge.HeadEndInset);
        }
        foreach (var bar in window.Edges.Where(edge => !edge.Edge.IsSide)) pieces.StandBar(bar, window.BarGrid);
        foreach (var corner in window.Corners) pieces.StandCorner(corner, window.BarGrid);
        // A bar pulled open has no handle before it holds a row.
        var handles = window.Edges.Where(edge => layout.Region(edge.Edge).IsOpen).ToList();
        var grips = new GroupGrips(Window, handles, window.Corners, [.. pieces.Standing.Where(piece => !piece.IsFolded)], editor.Grip);
        var page = new EditorPage(window.Stage.Page, facts.Width);
        return new(window, pieces.Standing, pieces.Rows, carried is null ? null : pieces.Landing(carried),
            [.. pieces.Groups.Select(grips.Place).OfType<StandingGrip>()], page.Tray, page.Openings);
    }

    /// Whether `side` runs to the window's top, with no bar or corner of its
    /// own above it, one dragged shut among them.
    private bool ReachesTop(WindowSide side) =>
        StripAlong(LayoutEdge.Top) is not { } strip || !OwnerOf(side.Region.Edge, LayoutEdge.Top, strip.Hides).TakesFromSide;

    /// How far `side` reaches, and how wide its pieces lay out, before it
    /// gives way: its width, or while `stretch` drags its edge, as deep as
    /// that has come and the stop it has room for.
    private static (double Reach, double Content) Drawn(WindowSide side, LayoutStretch? stretch) =>
        stretch?.Edge == side.Region.Edge ? (stretch.Reach, stretch.Stop) : (side.Width, side.Width);

    /// How much of what each side `reaches` past a rail it keeps. Both stay
    /// on show to be edited, so in a window too narrow for them and the page's
    /// least width, each gives way in proportion to what it has past a rail.
    private double Scale(IReadOnlyList<double> reaches) {
        var room = Math.Max(0, facts.Width - LayoutMeasures.LeastPageWidth);
        var past = reaches.Sum(reach => Math.Max(0, reach - columns.Sizes.Rail));
        var spare = Math.Max(0, room - reaches.Sum(reach => Math.Min(reach, columns.Sizes.Rail)));
        return reaches.Sum() > room && past > 0 ? Math.Min(1, spare / past) : 1;
    }

    /// `side` as wide as it draws while `stretch` drags its edge, keeping
    /// `scale` of what it has past a rail. Its own width stays what it was
    /// before it gave way.
    private WindowSide Fitted(WindowSide side, LayoutStretch? stretch, double scale) {
        double Given(double width) => Math.Min(width, columns.Sizes.Rail) + Math.Max(0, width - columns.Sizes.Rail) * scale;
        var (reach, content) = Drawn(side, stretch);
        return side with { Width = content, DrawnWidth = Math.Min(Given(content), Given(reach)), Reach = Given(reach) };
    }

    /// The bar along `edge` with its own rows, as deep as `stretch` drags it,
    /// or null where it is closed. One pulled open stands as deep as it has
    /// come before it holds a row, but for a top one where the band that keeps
    /// room for the window's own buttons stands until it does.
    private WindowBar? EditedBar(LayoutEdge edge, LayoutStretch? stretch) {
        var region = layout.Region(edge);
        double? reach = stretch?.Edge == edge ? stretch.Reach : null;
        if (BarAlong(region, []) is { } bar) return bar with { Lines = bar.Rows, Reach = reach };
        if (reach is null || (edge == LayoutEdge.Top && ButtonsWidth > 0)) return null;
        return new WindowBar(region, [], [], [], LeadWidth: 0, BarEnd(edge, LayoutEdge.Leading, hides: false),
            BarEnd(edge, LayoutEdge.Trailing, hides: false), Hides: false, IsConcealed: false) { Reach = reach };
    }

    private static bool HoldsRows(LayoutRegion region) => region.Items.Any(item => item is LayoutRow);

    #endregion
}
