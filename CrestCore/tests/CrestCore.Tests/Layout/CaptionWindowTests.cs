using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.LayoutFixtures;
using static CrestCore.Tests.StorageFixtures;

namespace CrestCore.Tests;

/// A window whose platform keeps its buttons in the top right corner, as
/// Windows does: what its layout holds, and where everything stands round
/// buttons that are no piece of it.
public sealed class CaptionWindowTests {
    #region Static Variables

    private static readonly LayoutPart Menu = new(LayoutPieceKind.AppMenu);
    private static readonly LayoutPart Space = new(LayoutPieceKind.FlexibleSpace);
    private static readonly LayoutPart Field = new(LayoutPieceKind.AddressField);
    private static readonly LayoutPart Back = LayoutPart.Of(BrowserCommand.Back);
    private static readonly LayoutPart Forward = LayoutPart.Of(BrowserCommand.Forward);
    private static readonly LayoutPart Reload = LayoutPart.Of(BrowserCommand.ReloadOrStop);

    #endregion

    #region Actions - Reading

    private static CrestApp WindowsApp(StorageDirectory? directory = null) =>
        new(new AppConfiguration(directory?.Path, DevicePlatform.Windows));

    /// The layout today's settings describe there.
    private static DeviceLayout Today(CrestApp app, bool onRight, bool fieldOnTop) {
        app.Send(new SetAppearanceSwitch(AppearanceSwitch.SidebarOnRight, onRight));
        app.Send(new ChooseAddressBarPlacement(fieldOnTop ? AddressBarPlacement.Top : AddressBarPlacement.Sidebar));
        return Layout(app.Send(new AdoptDeviceLayout()));
    }

    private static List<LayoutPart> Parts(IEnumerable<LayoutItem> items) =>
        [.. items.SelectMany(item => item.Pieces()).SelectMany(piece => piece.Parts)];

    /// `layout` with a second side open across from its sidebar, `extent`
    /// wide with `items` down it, its top corner `owner`'s.
    private static DeviceLayout WithFarSide(DeviceLayout layout, double extent, LayoutCornerOwner owner, params LayoutItem[] items) => layout with {
        Regions = [.. layout.Regions.Select(region => region.Edge == LayoutEdge.Trailing ? new LayoutRegion(region.Edge, extent, false, items) : region)],
        Corners = [.. layout.Corners, new LayoutCornerRegion(LayoutCorner.TopTrailing, owner, [])]
    };

    /// `layout` in a window 1280 by 800 that keeps the standard sidebar.
    private static WindowPlacement Placed(CrestApp app, DeviceLayout layout, bool shown = true, bool docked = true, bool pageOnly = false,
        bool fullScreen = false, double width = 1280) =>
        app.Query(new PlaceWindow(layout, new WindowFacts(width, 800, LayoutEdge.StandardSideWidth, shown, docked, pageOnly,
            LayoutGrid.DesignedGap, Drawing, fullScreen)));

    private static bool Overlap(LayoutFrame one, LayoutFrame other) =>
        one.X < other.X + other.Width && other.X < one.X + one.Width && one.Y < other.Y + other.Height && other.Y < one.Y + one.Height;

    /// Nothing on show lies under the window's buttons but the room an edge
    /// gives them, and the page has exactly what the edges and the buttons' band
    /// leave of a window `width` by 800.
    private static void AssertRoomForButtons(WindowPlacement placed, double width = 1280) {
        double Taken(LayoutEdge edge) => placed.Edges.Where(placement => placement.Edge == edge).Sum(placement => placement.Reserve);
        double above = Taken(LayoutEdge.Top) + (placed.Buttons?.Band?.Reserve ?? 0);
        double beside = Taken(LayoutEdge.Leading) + Taken(LayoutEdge.Trailing);
        Assert.Equal(new LayoutFrame(Taken(LayoutEdge.Leading), above, width - beside, 800 - above - Taken(LayoutEdge.Bottom)), placed.Stage.Page);
        if (placed.Buttons is not { } buttons) return;
        Assert.Equal((width, 0), (buttons.Frame.X + buttons.Frame.Width, buttons.Frame.Y));
        Assert.All(placed.Edges.Where(edge => !edge.IsConcealed), edge =>
            Assert.Equal(Overlap(edge.Frame, buttons.Frame) ? buttons.Frame.Width : 0, edge.HeadEndInset));
        // They hide only with a bar that does, and then come over the page.
        Assert.Equal(buttons.Hides, Overlap(placed.Stage.Page, buttons.Frame));
    }

    #endregion

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void TodaysLayoutStartsWithCrestsMenuAndHoldsNoWindowButtons(bool onRight) {
        using var app = WindowsApp();
        var side = onRight ? LayoutEdge.Trailing : LayoutEdge.Leading;
        LayoutPart[] foot = [LayoutPart.Of(BrowserCommand.ToggleLibrary), new(LayoutPieceKind.SpaceSwitcher), LayoutPart.Of(BrowserCommand.ToggleSidebar)];

        var inSidebar = Today(app, onRight, fieldOnTop: false);
        Assert.Null(inSidebar.Problem(WindowButtonsRule.Caption));
        Assert.Equal([side], inSidebar.Regions.Where(region => region.IsOpen).Select(region => region.Edge));
        var rows = inSidebar.Region(side).Items.OfType<LayoutRow>().ToList();
        Assert.Equal([Menu, Space, Back, Forward, Reload], Parts([rows[0]]));
        Assert.Equal(onRight ? foot.Reverse() : foot, Parts([rows[1]]));

        // Across the top it is one row the window's whole width, over a
        // sidebar whose head has nothing left to hold.
        var onTop = Today(app, onRight, fieldOnTop: true);
        Assert.Null(onTop.Problem(WindowButtonsRule.Caption));
        Assert.Equal([Menu, Back, Forward, Reload, Field, new(LayoutPieceKind.PinnedExtensions)], Parts(onTop.Region(LayoutEdge.Top).Items));
        Assert.Single(onTop.Region(side).Items.OfType<LayoutRow>());
        var corner = Assert.Single(onTop.Corners);
        Assert.Equal((side, LayoutEdge.Top, LayoutCornerOwner.Bar), (corner.Corner.Side, corner.Corner.Bar, corner.Owner));
    }

    [Fact]
    public void EachPlatformKeepsItsOwnWindowPieceAndRefusesTheOther() {
        using var windows = WindowsApp();
        using var mac = new CrestApp();
        var layout = Today(windows, onRight: false, fieldOnTop: false);
        var other = Layout(mac.Send(new AdoptDeviceLayout()));
        Assert.Equal(LayoutProblem.NoForm, layout.Problem(WindowButtonsRule.Leading));
        Assert.Equal(LayoutProblem.NoForm, other.Problem(WindowButtonsRule.Caption));

        var menu = layout.Pieces().Single(piece => piece.Kind == LayoutPieceKind.AppMenu);
        Assert.Equal(LayoutProblem.MissingAppMenu, layout.Removing(menu.Id).Layout.Problem(WindowButtonsRule.Caption));
        // Where the menu stands is the person's choice, as nothing draws over it.
        Assert.Null(layout.Repaired(WindowButtonsRule.Caption).Problem(WindowButtonsRule.Caption));

        // A layout of the other platform's keeps everything both offer.
        var repaired = other.Repaired(WindowButtonsRule.Caption);
        Assert.Null(repaired.Problem(WindowButtonsRule.Caption));
        Assert.Equal(other.Pieces().Where(piece => piece.Kind != LayoutPieceKind.WindowButtons).Select(piece => piece.Id).Order(),
            repaired.Pieces().Where(piece => piece.Kind != LayoutPieceKind.AppMenu).Select(piece => piece.Id).Order());
    }

    [Fact]
    public void AChangedLayoutSurvivesARelaunch() {
        using var directory = new StorageDirectory();
        DeviceLayout kept;
        using (var app = WindowsApp(directory)) {
            var shown = Today(app, onRight: false, fieldOnTop: true);
            kept = Layout(app.Send(new ApplyLayoutPreset(LayoutPreset.TabStrip, shown.Revision)));
        }
        using var again = WindowsApp(directory);
        var read = Layout(again.Send(new AdoptDeviceLayout()));
        Assert.True(read.IsCustomized);
        Assert.Equal(kept.Pieces().Select(piece => piece.Id), read.Pieces().Select(piece => piece.Id));
    }

    /// The sidebar docked, floating over the page, and hidden, then only the
    /// page on show.
    [Theory]
    [InlineData(true, true, false)]
    [InlineData(true, false, false)]
    [InlineData(false, false, false)]
    [InlineData(true, false, true)]
    public void TodaysLayoutLeavesTheCornerToTheWindowButtons(bool shown, bool docked, bool pageOnly) {
        using var app = WindowsApp();
        foreach (bool onRight in new[] { false, true })
            foreach (bool fieldOnTop in new[] { false, true }) {
                var layout = Today(app, onRight, fieldOnTop);
                var placed = Placed(app, layout, shown, docked, pageOnly);
                AssertRoomForButtons(placed);
                Assert.Equal(pageOnly, placed.Buttons!.Hides);
                // With no bar across the top they stand in a band, which holds
                // what a hidden sidebar's head did, each piece with a size.
                var band = placed.Buttons.Band;
                Assert.Equal(fieldOnTop, band is null);
                if (band is not null) {
                    Assert.Equal(shown, band.Lead.Count == 0);
                    Assert.All(band.Lead, piece => Assert.Contains(placed.Sizings, sizing => sizing.ComponentId == piece.Id));
                }

                // A full-screen window has none, and gives them no room.
                var full = Placed(app, layout, shown, docked, pageOnly, fullScreen: true);
                AssertRoomForButtons(full);
                Assert.Null(full.Buttons);
            }
    }

    /// With nothing across the top, the closed top edge says whether the band
    /// hides, as it does for a bar: the page then reaches the window's top, the
    /// sidebar keeps Crest's menu, and the buttons come out over the page,
    /// unless a sidebar on show holds their corner.
    [Theory]
    [InlineData(false, true, true)]
    [InlineData(false, false, true)]
    [InlineData(true, true, false)]
    [InlineData(true, false, true)]
    public void TheButtonsBandHidesWhereTheTopEdgeDoes(bool onRight, bool shown, bool hides) {
        using var directory = new StorageDirectory();
        using (var app = WindowsApp(directory)) {
            var today = Today(app, onRight, fieldOnTop: false);
            app.Send(new ChangeDeviceLayout(new SetLayoutEdgeAutoHides(LayoutEdge.Top, AutoHides: true), EditFacts, today.Revision));
        }
        using var again = WindowsApp(directory);
        var layout = Layout(again.Send(new AdoptDeviceLayout()));
        Assert.Null(layout.Problem(WindowButtonsRule.Caption));

        var placed = Placed(again, layout, shown, docked: shown);
        AssertRoomForButtons(placed);
        Assert.Equal(hides, placed.Buttons!.Hides);
        Assert.Equal((0, 0), (placed.Stage.Page.Y, placed.Buttons.Band!.Reserve));
        Assert.Empty(placed.Buttons.Band.Lead);
        var head = placed.Edges.Single().Rows[0];
        Assert.Equal(Menu, Parts([head])[0]);
    }

    [Fact]
    public void WhateverElseReachesTheCornerMakesRoomThere() {
        using var app = WindowsApp();
        var bar = Today(app, onRight: false, fieldOnTop: true);
        var plain = Today(app, onRight: false, fieldOnTop: false);
        LayoutItem share = new LayoutRow(Guid.NewGuid(), [LayoutPiece.Running(Guid.NewGuid(), BrowserCommand.SharePage)]);
        // A side's first row stops short of them, and is wide enough to; a
        // rail has no row to give them, so it stands under the bar or the band.
        foreach (var (layout, gives) in new[] {
            (WithFarSide(bar, 289, LayoutCornerOwner.Side, share), true), (WithFarSide(plain, 100, LayoutCornerOwner.Side, share), true),
            (WithFarSide(bar, 52, LayoutCornerOwner.Side), false), (WithFarSide(plain, 52, LayoutCornerOwner.Side), false)
        }) {
            Assert.Null(layout.Problem(WindowButtonsRule.Caption));
            var placed = Placed(app, layout);
            AssertRoomForButtons(placed);
            var far = placed.Edges.Single(edge => edge.Edge == LayoutEdge.Trailing);
            Assert.Equal((gives, gives), (far.HeadEndInset > 0, far.Frame.Y == 0));
            Assert.True(far.Frame.Width > far.HeadEndInset);
        }
        // A corner of its own keeps its row clear of them.
        var own = Placed(app, WithFarSide(bar, 289, LayoutCornerOwner.Own));
        Assert.Equal(138, own.Corners.Single(corner => corner.Corner == LayoutCorner.TopTrailing).EndInset);
        Assert.Equal(new LayoutFrame(0, 0, 991, 52), own.Edges.Single(edge => edge.Edge == LayoutEdge.Top).Frame);

        // Beside a side on show they stay, though the bar hides.
        var hiding = WithFarSide(bar, 289, LayoutCornerOwner.Side, share);
        hiding = hiding with { Regions = [.. hiding.Regions.Select(region => region.Edge == LayoutEdge.Top ? region with { AutoHides = true } : region)] };
        Assert.False(Placed(app, hiding).Buttons!.Hides);
        Assert.True(Placed(app, hiding, pageOnly: true).Buttons!.Hides);

        // A bar that hides gives the side its corner back, so a narrow side
        // under one is wide enough for its row beside them too, at all times.
        var under = WithFarSide(bar, 100, LayoutCornerOwner.Bar, share);
        DeviceLayout Top(Func<LayoutRegion, LayoutRegion> change) => under with {
            Regions = [.. under.Regions.Select(region => region.Edge == LayoutEdge.Top ? change(region) : region)]
        };
        foreach (var (layout, shown, pageOnly) in new[] {
            (under, true, false), (under, true, true), (Top(region => region with { AutoHides = true }), true, false),
            (Top(region => region with { HidesWithSidebar = true }), true, false), (Top(region => region with { HidesWithSidebar = true }), false, false)
        }) {
            Assert.Null(layout.Problem(WindowButtonsRule.Caption));
            var far = Placed(app, layout, shown, pageOnly: pageOnly).Edges.Single(edge => edge.Edge == LayoutEdge.Trailing);
            Assert.Equal(219, far.Frame.Width);
            Assert.Equal(pageOnly || layout.Region(LayoutEdge.Top).AutoHides || !shown ? 138 : 0, far.HeadEndInset);
        }
    }
}
