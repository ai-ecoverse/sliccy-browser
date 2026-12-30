using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.LayoutFixtures;

namespace CrestCore.Tests;

/// Where a whole window's edges, corners and page stand and how its pieces
/// size there, which every platform draws as the core answers it.
public sealed class WindowPlacementTests {
    #region Static Variables

    private static readonly LayoutEditFacts EditFacts = new(ColumnGap: LayoutGrid.DesignedGap,
        new LayoutPinRows(Requested: 4, MinimumTileWidth: 48, TileSpacing: 8, TileInset: 0));

    #endregion

    #region Actions - Reading

    /// `layout` in a window 800 tall that keeps the standard sidebar, docked
    /// where it shows.
    private static WindowPlacement Placed(CrestApp app, DeviceLayout layout, double width, bool showsSidebar) =>
        app.Query(new PlaceWindow(layout, new WindowFacts(width, 800, LayoutEdge.StandardSideWidth, showsSidebar, showsSidebar,
            PageOnly: false, LayoutGrid.DesignedGap, Drawing)));

    /// Each edge: where it stands, what it takes from the page, how far it
    /// stops short at its start and its end, and how far its lead reaches.
    private static List<(LayoutEdge Edge, LayoutFrame Frame, double Reserve, double Start, double End, double Lead)> Edges(WindowPlacement placed) =>
        [.. placed.Edges.Select(edge => (edge.Edge, edge.Frame, edge.Reserve, edge.StartInset, edge.EndInset, edge.LeadWidth))];

    private static List<LayoutPart> Parts(IEnumerable<LayoutItem> items) =>
        [.. items.SelectMany(item => item.Pieces()).SelectMany(piece => piece.Parts)];

    private static LayoutPieceSizing? Sizing(DeviceLayout layout, WindowPlacement placed, LayoutPart part) {
        var id = layout.Pieces().Single(piece => piece.Parts.Contains(part)).Id;
        return placed.Sizings.SingleOrDefault(sizing => sizing.ComponentId == id)?.Sizing;
    }

    #endregion

    [Fact]
    public void TodaysLayoutStandsWholeInItsSidebarBesideThePage() {
        using var app = new CrestApp();
        var layout = Layout(app.Send(new AdoptDeviceLayout()));
        var placed = Placed(app, layout, width: 1280, showsSidebar: true);

        Assert.Equal([(LayoutEdge.Leading, new LayoutFrame(0, 0, 289, 800), 289, 0, 0, 0)], Edges(placed));
        Assert.Equal(new LayoutStage(new LayoutFrame(289, 0, 991, 800), ShowsAddressField: true, LibraryStandsAlone: false), placed.Stage);
        Assert.Empty(placed.Corners);
        var side = placed.Edges[0];
        Assert.Equal(LayoutForm.Column, side.Form);
        Assert.Equal(6, side.Grid.Count);
        Assert.Equal(placed.BarGrid.Facts, side.Grid);
        Assert.Equal([
            new(LayoutPieceKind.WindowButtons), LayoutPart.Of(BrowserCommand.ToggleSidebar), new(LayoutPieceKind.FlexibleSpace),
            LayoutPart.Of(BrowserCommand.Back), LayoutPart.Of(BrowserCommand.Forward), LayoutPart.Of(BrowserCommand.ReloadOrStop),
            new(LayoutPieceKind.AddressField)
        ], Parts(side.Parts.Head));
        Assert.Equal([new(LayoutPieceKind.PinnedExtensions), new(LayoutPieceKind.PinnedTabs), new(LayoutPieceKind.OpenTabs)],
            Parts(side.Parts.Body));
        Assert.Equal([
            new(LayoutPieceKind.Widgets), LayoutPart.Of(BrowserCommand.ToggleLibrary), new(LayoutPieceKind.SpaceSwitcher),
            LayoutPart.Of(BrowserCommand.ShowSpaces)
        ], Parts(side.Parts.Foot));

        // A button takes its column, three across take two, the open tabs what the side leaves, and
        // the field's own button the size a platform draws it at. The pinned
        // tabs reach as far as each Space's, so they have no size here.
        Assert.Equal(side.Grid.Span(1), Sizing(layout, placed, LayoutPart.Of(BrowserCommand.ToggleSidebar))!.FixedWidth);
        Assert.Equal(side.Grid.Span(2), Sizing(layout, placed, LayoutPart.Of(BrowserCommand.Back))!.FixedWidth);
        Assert.True(Sizing(layout, placed, new(LayoutPieceKind.OpenTabs))!.GrowsDown);
        Assert.Null(Sizing(layout, placed, new(LayoutPieceKind.PinnedTabs)));
        var held = layout.Pieces().SelectMany(piece => piece.Holds ?? []).First();
        Assert.Equal(Drawing.HeldWidth, placed.Sizings.Single(sizing => sizing.ComponentId == held.Id).Sizing.FixedWidth);

        // Put away, the sidebar keeps its place and leaves the page its room.
        var away = Placed(app, layout, width: 1280, showsSidebar: false);
        Assert.Equal([(LayoutEdge.Leading, new LayoutFrame(0, 0, 289, 800), 0, 0, 0, 0)], Edges(away));
        Assert.Equal(new LayoutStage(new LayoutFrame(0, 0, 1280, 800), ShowsAddressField: false, LibraryStandsAlone: false), away.Stage);
    }

    [Fact]
    public void TwoSidesTwoBarsAndTheirCornersShareTheWindowAndTheFarSideGivesWayToThePage() {
        using var app = new CrestApp();
        var adopted = Layout(app.Send(new AdoptDeviceLayout()));
        var layout = Layout(app.Send(new ApplyLayoutPreset(LayoutPreset.TopBar, adopted.Revision)));
        foreach (var edit in new LayoutEdit[] {
            new OpenLayoutEdge(LayoutEdge.Trailing, LayoutEdge.StandardSideWidth), new OpenLayoutEdge(LayoutEdge.Bottom, 1),
            new GiveLayoutCorner(LayoutCorner.TopTrailing, LayoutCornerOwner.Own),
            new GiveLayoutCorner(LayoutCorner.BottomLeading, LayoutCornerOwner.Bar),
            new GiveLayoutCorner(LayoutCorner.BottomTrailing, LayoutCornerOwner.Bar),
            new MoveLayoutPiece(layout.Pieces().Single(piece => piece.Kind == LayoutPieceKind.AddressField),
                new LayoutCornerTarget(LayoutCorner.TopTrailing, 0))
        })
            layout = Layout(app.Send(new ChangeDeviceLayout(edit, EditFacts, layout.Revision)));

        // The far side narrows from 289 so the page keeps its 320, while it
        // still says, and its corner keeps, the width the layout gives it.
        var placed = Placed(app, layout, width: 860, showsSidebar: true);
        Assert.Equal([
            (LayoutEdge.Top, new LayoutFrame(289, 0, 282, 52), 52, 289, 289, 148.5),
            (LayoutEdge.Bottom, new LayoutFrame(0, 748, 860, 52), 52, 0, 0, 0),
            (LayoutEdge.Leading, new LayoutFrame(0, 0, 289, 748), 289, 0, 52, 0),
            (LayoutEdge.Trailing, new LayoutFrame(609, 52, 251, 696), 251, 52, 52, 0)
        ], Edges(placed));
        Assert.Equal([52, 52, 289, 289], placed.Edges.Select(edge => edge.Depth));
        Assert.Equal(new LayoutStage(new LayoutFrame(289, 52, 320, 696), ShowsAddressField: true, LibraryStandsAlone: false), placed.Stage);
        Assert.Equal([
            (LayoutCorner.TopLeading, LayoutCornerOwner.Side, new LayoutFrame(0, 0, 289, 52)),
            (LayoutCorner.TopTrailing, LayoutCornerOwner.Own, new LayoutFrame(571, 0, 289, 52)),
            (LayoutCorner.BottomLeading, LayoutCornerOwner.Bar, new LayoutFrame(0, 748, 289, 52)),
            (LayoutCorner.BottomTrailing, LayoutCornerOwner.Bar, new LayoutFrame(571, 748, 289, 52))
        ], placed.Corners.Select(corner => (corner.Corner, corner.Owner, corner.Frame)));
        var own = Assert.Single(placed.Corners, corner => corner.Row is not null).Row!;
        Assert.Equal(LayoutCorner.TopTrailing.RowId, own.Id);
        Assert.Equal([new(LayoutPieceKind.AddressField)], Parts([own]));
        Assert.Equal([new(LayoutPieceKind.WindowButtons), LayoutPart.Of(BrowserCommand.ToggleSidebar)], Parts(placed.Edges[0].Lead));
        Assert.True(Sizing(layout, placed, new(LayoutPieceKind.AddressField))!.GrowsAcross);

        // Without the sidebar the bar's own pieces move up to those the
        // corner holds, the sidebar waits under the bar, and the far side
        // has its whole width back.
        var away = Placed(app, layout, width: 860, showsSidebar: false);
        Assert.Equal([
            (LayoutEdge.Top, new LayoutFrame(140.5, 0, 430.5, 52), 52, 140.5, 289, 148.5),
            (LayoutEdge.Bottom, new LayoutFrame(0, 748, 860, 52), 52, 0, 0, 0),
            (LayoutEdge.Leading, new LayoutFrame(0, 52, 289, 696), 0, 52, 52, 0),
            (LayoutEdge.Trailing, new LayoutFrame(571, 52, 289, 696), 289, 52, 52, 0)
        ], Edges(away));
        Assert.Equal(new LayoutFrame(0, 52, 571, 696), away.Stage.Page);
    }
}
