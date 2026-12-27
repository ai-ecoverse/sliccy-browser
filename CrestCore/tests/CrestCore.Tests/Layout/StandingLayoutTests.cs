using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.LayoutFixtures;

namespace CrestCore.Tests;

/// A layout as its editor shows it: every piece stands once, in the edge that
/// holds it, whatever the window that draws the layout hides, moves or folds.
public sealed class StandingLayoutTests {
    #region Actions - Reading

    /// `layout` as `Drawn` stands it.
    private static StandingLayout Standing(CrestApp app, DeviceLayout layout, double width, LayoutStretch? stretch = null,
        LayoutEdge? sidebar = null) => app.Query(Drawn(layout, width, stretch, sidebar));

    /// Whether two pieces stand the same, the buttons of a group among them,
    /// whose list a record tells apart by which list it is.
    private static bool StandAlike(StandingPiece one, StandingPiece other) =>
        one with { Buttons = other.Buttons } == other && one.Buttons.SequenceEqual(other.Buttons);

    private static IEnumerable<Guid> Pieces(LayoutRegion region) => region.Items.SelectMany(item => item.Pieces()).Select(piece => piece.Id);

    #endregion

    [Theory]
    [InlineData(false, 1280)]
    [InlineData(false, 640)]
    [InlineData(true, 1280)]
    [InlineData(true, 640)]
    public void EveryPieceStandsOnceInTheEdgeThatHoldsIt(bool onWindows, double width) {
        using var app = onWindows ? new CrestApp(new AppConfiguration(null, DevicePlatform.Windows)) : new CrestApp();
        var layout = Layout(app.Send(new AdoptDeviceLayout()));
        foreach (var preset in LayoutPreset.All) {
            layout = Layout(app.Send(new ApplyLayoutPreset(preset, layout.Revision)));
            var standing = Standing(app, layout, width);
            Assert.Equal(layout.Pieces().Select(piece => piece.Id).Order(), standing.Pieces.Select(piece => piece.Id).Order());
            Assert.Equal(layout.Regions.Where(region => region.IsOpen).Select(region => region.Edge.Name).Order(),
                standing.Window.Edges.Select(edge => edge.Edge.Name).Order());
            foreach (var edge in standing.Window.Edges) {
                Assert.False(edge.Hides);
                var held = Pieces(layout.Region(edge.Edge)).ToHashSet();
                foreach (var piece in standing.Pieces.Where(piece => held.Contains(piece.Id) && !piece.IsFolded)) {
                    Assert.InRange(piece.Frame.X, edge.Frame.X - 0.5, edge.Frame.MaxX);
                    Assert.InRange(piece.Frame.MaxX, edge.Frame.X, edge.Frame.MaxX + 0.5);
                    // Nothing stands under a Windows window's own buttons.
                    Assert.False(standing.Window.Buttons is { } buttons && buttons.Frame.Intersects(piece.Frame));
                }
            }
        }
    }

    [Fact]
    public void ADraggedEdgeReachesAsFarAsThePointerAndLaysOutAtItsStop() {
        using var app = new CrestApp();
        var layout = Layout(app.Send(new AdoptDeviceLayout()));
        var settled = Standing(app, layout, 1280);
        var dragged = Standing(app, layout, 1280, new LayoutStretch(LayoutEdge.Leading, Reach: 310, Stop: LayoutEdge.StandardSideWidth));
        Assert.Equal(310, dragged.Window.Edges.Single().Frame.Width);
        Assert.Equal(310, dragged.Window.Stage.Page.X);
        Assert.Equal(settled.Pieces, dragged.Pieces, StandAlike);

        // A closed bar pulled open takes its room before it holds a row.
        var opening = Standing(app, layout, 1280, new LayoutStretch(LayoutEdge.Top, Reach: 20, Stop: 0));
        Assert.Equal(20, opening.Window.Stage.Page.Y);
        Assert.Empty(opening.Window.Corners);
        Assert.Equal(settled.Pieces, opening.Pieces, StandAlike);
    }

    [Fact]
    public void ASideKeepsItsWidthWhileTheOpenTabsAreCarriedAcross() {
        using var app = new CrestApp();
        const double across = 336;
        DeviceLayout Edited(DeviceLayout layout, LayoutEdit edit) => app.Query(new EditDeviceLayout(layout, edit, EditFacts)).Layout;
        static Dictionary<LayoutEdge, double> Widths(StandingLayout standing) => standing.Window.Edges.ToDictionary(edge => edge.Edge, edge => edge.Frame.Width);
        var layout = Edited(Layout(app.Send(new AdoptDeviceLayout())), new OpenLayoutEdge(LayoutEdge.Trailing, across));
        var tabs = layout.Pieces().Single(piece => piece.Kind == LayoutPieceKind.OpenTabs);
        var carried = Edited(layout, new MoveLayoutPiece(tabs, new LayoutColumnTarget(LayoutEdge.Trailing, 0, null)));
        Assert.Contains(tabs.Id, Pieces(carried.Region(LayoutEdge.Trailing)));

        var picked = Widths(Standing(app, layout, 1280));
        Assert.Equal(LayoutEdge.StandardSideWidth, picked[LayoutEdge.Leading]);
        Assert.Equal(across, picked[LayoutEdge.Trailing]);
        Assert.Equal(picked, Widths(Standing(app, carried, 1280, sidebar: LayoutEdge.Leading)));

        // Put down, the side that holds them is the sidebar, as wide as the
        // window keeps it.
        Assert.Equal(LayoutEdge.StandardSideWidth, Widths(Standing(app, carried, 1280))[LayoutEdge.Trailing]);
    }
}
