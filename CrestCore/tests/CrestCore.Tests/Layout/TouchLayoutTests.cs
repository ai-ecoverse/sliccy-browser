using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.LayoutFixtures;
using static CrestCore.Tests.StorageFixtures;

namespace CrestCore.Tests;

/// The wide window a person arranges by touch: every starting layout is one the
/// device keeps, a starting layout and the look it brings are one step, and a
/// side is never narrower than its buttons nor under the window's own.
public sealed class TouchLayoutTests {
    private static readonly LayoutEditFacts Facts = new(ColumnGap: LayoutGrid.DesignedGap,
        new LayoutPinRows(Requested: 4, MinimumTileWidth: 48, TileSpacing: 8, TileInset: 0));

    private static CrestApp App(DevicePlatform platform) => new(new AppConfiguration(null, platform));

    /// Where each part of `layout` stands: the pieces that are it.
    private static ILookup<LayoutPart, Guid> Placed(DeviceLayout layout) => layout.Pieces()
        .SelectMany(piece => piece.Parts.Select(part => (part, piece.Id))).ToLookup(placed => placed.part, placed => placed.Id);

    private static TouchSidePlacement Sidebar(CrestApp app, DeviceLayout layout, double width, LayoutFrame? buttons) =>
        app.Query(new PlaceTouchWindow(layout, new TouchWindowFacts(Width: 1210, SidebarWidth: width, SidebarShown: true, LayoutEdge.Leading,
            HasSystemColumn: false, buttons, LayoutEdge.Leading, PlaysMedia: false, PinnedTabs: 0, Spaces: 2, IsArranging: false))).Sidebar!;

    [Fact]
    public void EveryStartingLayoutIsOneTheDeviceKeepsWithAndWithoutTheSystemsColumnOnEitherSide() {
        foreach (var hasColumn in new[] { false, true }) {
            using var app = App(DevicePlatform.Mobile);
            var shown = Layout(app.Send(new AdoptTouchLayout(hasColumn)));
            Assert.Null(app.Query(new CheckDeviceLayout(shown)).Problem);
            foreach (var preset in TouchLayoutPreset.All) {
                // A piece the preset places again stays the same piece, so a
                // window moves it rather than making it again.
                var before = Placed(shown);
                shown = Layout(app.Send(new ApplyTouchLayoutPreset(preset, shown.Revision)));
                Assert.All(Placed(shown).Where(placed => before.Contains(placed.Key)), placed => Assert.Equal(before[placed.Key].First(), placed.First()));
                Assert.Equal(preset, app.Query(new OfferTouchLayoutPresets()).Presets.Single(offer => offer.IsCurrent).Preset);
                foreach (var onRight in new[] { true, false }) {
                    // A person's own layout turns with the setting.
                    var primary = onRight ? LayoutEdge.Trailing : LayoutEdge.Leading;
                    var extent = shown.Region(primary.Across).Extent;
                    shown = Layout(app.Send(new SetAppearanceSwitch(AppearanceSwitch.SidebarOnRight, onRight)));
                    Assert.Equal(extent, shown.Region(primary).Extent);
                    Assert.Null(app.Query(new CheckDeviceLayout(shown)).Problem);
                    var saved = DeviceLayoutDocument.Write(shown, DeviceLayoutItems.None, kept: null, WindowButtonsRule.System);
                    Assert.Equal(shown, DeviceLayoutDocument.Read(saved!, WindowButtonsRule.System).Layout);

                    var placed = app.Query(new PlaceTouchWindow(shown, new TouchWindowFacts(Width: 951, SidebarWidth: 248, SidebarShown: true,
                        primary, hasColumn, WindowButtons: null, LayoutEdge.Leading, PlaysMedia: true, PinnedTabs: 3, Spaces: 3,
                        IsArranging: false)));
                    Assert.Equal(hasColumn ? primary.Across : null, placed.Column?.Edge);
                    Assert.Null(placed.OtherSide);
                }
            }
        }
    }

    [Fact]
    public void NowPlayingLeavesATouchLayoutAndStaysGoneWhileTheOpenTabsCannot() {
        using var app = App(DevicePlatform.Mobile);
        var shown = Layout(app.Send(new AdoptTouchLayout(HasSystemColumn: true)));
        var playing = shown.Pieces().Single(piece => piece.Kind == LayoutPieceKind.Widgets);
        var without = Layout(app.Send(new ChangeDeviceLayout(new RemoveLayoutPiece(playing.Id), Facts, shown.Revision)));
        Assert.DoesNotContain(without.Pieces(), piece => piece.Kind == LayoutPieceKind.Widgets);
        Assert.Null(app.Query(new CheckDeviceLayout(without)).Problem);
        var saved = DeviceLayoutDocument.Write(without, DeviceLayoutItems.None, kept: null, WindowButtonsRule.System);
        Assert.Equal(without, DeviceLayoutDocument.Read(saved!, WindowButtonsRule.System).Layout);

        Assert.False(LayoutPieceKind.Widgets.IsRequiredByTouch);
        Assert.True(LayoutPieceKind.OpenTabs.IsRequiredByTouch);
        // The Mac's Software Update shows among its widgets, so those stay.
        Assert.Contains(LayoutPieceKind.Widgets, DeviceLayout.Required(DevicePlatform.Desktop.WindowButtons));
    }

    [Fact]
    public void AStartingLayoutAndTheLookItBringsAreOneStepAndEveryOtherStepLeavesLooksAlone() {
        using var app = App(DevicePlatform.Mobile);
        OpenTabsLook Look() => app.Device.Appearance.OpenTabsLook;
        var before = Layout(app.Send(new AdoptTouchLayout(HasSystemColumn: false)));
        var cards = Layout(app.Send(new ApplyTouchLayoutPreset(TouchLayoutPreset.Cards, before.Revision)));
        Assert.Equal(OpenTabsLook.Grid, Look());

        var undone = Layout(app.Send(new UndoLayoutChange(cards.Revision)));
        Assert.Equal(before with { Revision = undone.Revision }, undone);
        Assert.Equal(OpenTabsLook.Rows, Look());

        var again = Layout(app.Send(new RedoLayoutChange(undone.Revision)));
        Assert.Equal(cards with { Revision = again.Revision }, again);
        Assert.Equal(OpenTabsLook.Grid, Look());

        // A step takes back only the look it gave, not one chosen since.
        app.Send(new ChoosePinLayout(PinLayout.UpToThree));
        undone = Layout(app.Send(new UndoLayoutChange(again.Revision)));
        Assert.Equal((OpenTabsLook.Rows, PinLayout.UpToThree), (Look(), app.Device.Appearance.PinLayout));
        again = Layout(app.Send(new RedoLayoutChange(undone.Revision)));
        Assert.Equal((OpenTabsLook.Grid, PinLayout.UpToThree), (Look(), app.Device.Appearance.PinLayout));

        // Leaving Cards leaves its look, and any other look is the person's.
        var strip = Layout(app.Send(new ApplyTouchLayoutPreset(TouchLayoutPreset.TabStrip, again.Revision)));
        Assert.Equal(OpenTabsLook.Rows, Look());
        app.Send(new ChooseOpenTabsLook(OpenTabsLook.Deck));
        var top = Layout(app.Send(new ApplyTouchLayoutPreset(TouchLayoutPreset.TopBar, strip.Revision)));
        Assert.Equal(OpenTabsLook.Deck, Look());

        // What Settings changes after a step is not the editor's to take back:
        // a look stays, and the layout turns to the side the sidebar is on now.
        app.Send(new ChooseOpenTabsLook(OpenTabsLook.Stack));
        var turned = Layout(app.Send(new SetAppearanceSwitch(AppearanceSwitch.SidebarOnRight, true)));
        Assert.Equal(top.Mirrored() with { Revision = turned.Revision }, turned);
        var back = Layout(app.Send(new UndoLayoutChange(turned.Revision)));
        Assert.Equal(strip.Mirrored() with { Revision = back.Revision }, back);
        Assert.Equal(OpenTabsLook.Stack, Look());
        Assert.True(app.Device.Appearance.SidebarOnRight);
        Assert.Equal(turned with { Revision = back.Revision + 1 }, Layout(app.Send(new RedoLayoutChange(back.Revision))));
        Assert.Equal(OpenTabsLook.Stack, Look());

        using var mac = App(DevicePlatform.Desktop);
        var standing = Layout(mac.Send(new AdoptDeviceLayout()));
        var minimal = Layout(mac.Send(new ApplyLayoutPreset(LayoutPreset.Minimal, standing.Revision)));
        mac.Send(new ChoosePinLayout(PinLayout.UpToThree));
        mac.Send(new UndoLayoutChange(minimal.Revision));
        Assert.Equal(PinLayout.UpToThree, mac.Device.Appearance.PinLayout);
    }

    [Fact]
    public void TheSidebarsSideFollowsTheOpenTabsAcrossTheWindowAndBackThroughUndo() {
        using var app = App(DevicePlatform.Mobile);
        bool OnRight() => app.Device.Appearance.SidebarOnRight;
        var facts = new LayoutEditFacts(ColumnGap: 8, new LayoutPinRows(Requested: 3, MinimumTileWidth: 48, TileSpacing: 8, TileInset: 0));
        var shown = Layout(app.Send(new AdoptTouchLayout(HasSystemColumn: false)));
        var tabs = shown.Descendants().OfType<LayoutPiece>().Single(piece => piece.Kind == LayoutPieceKind.OpenTabs);
        var moved = Layout(app.Send(new ChangeDeviceLayout(
            new MoveLayoutPiece(tabs, new LayoutOpenEdgeTarget(LayoutEdge.Trailing)), facts, shown.Revision)));
        Assert.Contains(moved.Region(LayoutEdge.Trailing).Items, item => item.Id == tabs.Id);
        Assert.True(OnRight());

        // The layout stands as the edit left it, and Undo takes back both.
        var undone = Layout(app.Send(new UndoLayoutChange(moved.Revision)));
        Assert.Equal(shown with { Revision = undone.Revision }, undone);
        Assert.False(OnRight());
        var again = Layout(app.Send(new RedoLayoutChange(undone.Revision)));
        Assert.Equal(moved with { Revision = again.Revision }, again);
        Assert.True(OnRight());

        // Turned round in Settings, the changes made before turn with it.
        var turned = Layout(app.Send(new SetAppearanceSwitch(AppearanceSwitch.SidebarOnRight, false)));
        Assert.Equal(moved.Mirrored() with { Revision = turned.Revision }, turned);
        var back = Layout(app.Send(new UndoLayoutChange(turned.Revision)));
        Assert.Contains(back.Region(LayoutEdge.Trailing).Items.SelectMany(item => item.Pieces()), piece => piece.Id == tabs.Id);
        Assert.True(OnRight());
    }

    /// A size a person gives a piece is still there after a relaunch, and
    /// resetting it leaves the piece as one nobody sized, which is also how a
    /// layout stored before sizes were kept reads.
    [Fact]
    public void AGivenSizeOutlivesARelaunchAndResettingTakesItBack() {
        using var directory = new StorageDirectory();
        LayoutPiece untouched, sized;
        {
            using var app = DeviceApp(directory, platform: DevicePlatform.Mobile).App;
            var shown = Layout(app.Send(new AdoptTouchLayout(HasSystemColumn: false)));
            untouched = Pins(shown);
            Assert.False(untouched.IsSized);
            shown = Layout(app.Send(new ChangeDeviceLayout(new SizeLayoutPiece(untouched.Id, Units: 3, Grows: false, Breadth: 0, Lead: 0), Facts, shown.Revision)));
            sized = Pins(shown);
            Assert.True(sized.IsSized);
            AwaitStored(app, directory, stored => stored?.Contains("\"sized\"", StringComparison.Ordinal) == true);
        }
        {
            using var app = DeviceApp(directory, platform: DevicePlatform.Mobile).App;
            var kept = Layout(app.Send(new AdoptTouchLayout(HasSystemColumn: false)));
            Assert.Equal(sized, Pins(kept));
            Assert.Equal(untouched, Pins(Layout(app.Send(new ChangeDeviceLayout(new ResetLayoutPieceSize(sized.Id), Facts, kept.Revision)))));
            AwaitStored(app, directory, stored => stored?.Contains("\"sized\"", StringComparison.Ordinal) == false);
        }
        {
            using var app = DeviceApp(directory, platform: DevicePlatform.Mobile).App;
            Assert.Equal(untouched, Pins(Layout(app.Send(new AdoptTouchLayout(HasSystemColumn: false)))));
        }

        static LayoutPiece Pins(DeviceLayout layout) => layout.Pieces().Single(piece => piece.Kind == LayoutPieceKind.PinnedTabs);
    }

    [Fact]
    public void ASideFitsItsWidestRowOfButtonsAndStartsBesideOrUnderTheWindowsOwn() {
        using var app = App(DevicePlatform.Mobile);
        var facts = new LayoutEditFacts(ColumnGap: 8, new LayoutPinRows(Requested: 3, MinimumTileWidth: 48, TileSpacing: 8, TileInset: 0));
        var shown = Layout(app.Send(new AdoptTouchLayout(HasSystemColumn: false)));
        void Change(LayoutEdit edit) => shown = Layout(app.Send(new ChangeDeviceLayout(edit, facts, shown.Revision)));

        // Three buttons in its foot, then four in its head.
        shown = Layout(app.Send(new ApplyTouchLayoutPreset(TouchLayoutPreset.TopBar, shown.Revision)));
        Assert.Equal(164, Sidebar(app, shown, 100, buttons: null).Width);
        shown = Layout(app.Send(new ApplyTouchLayoutPreset(TouchLayoutPreset.Sidebar, shown.Revision)));
        Assert.Equal(212, Sidebar(app, shown, 100, buttons: null).Width);
        Assert.Equal(460, Sidebar(app, shown, 900, buttons: null).Width);

        // Beside the window's buttons where its first row fits there too.
        var buttons = new LayoutFrame(0, 0, 115, 44);
        var (under, beside) = (Sidebar(app, shown, 326, buttons), Sidebar(app, shown, 327, buttons));
        Assert.Equal((0.0, 44.0, 212.0), (under.HeadInset, under.TopInset, under.LeastWidth));
        Assert.Equal((115.0, 0.0, 212.0), (beside.HeadInset, beside.TopInset, beside.LeastWidth));

        // The widest row counts, wherever it stands.
        var foot = Assert.IsType<LayoutRow>(shown.Region(LayoutEdge.Leading).Items[^1]);
        foreach (var command in new[] { BrowserCommand.SharePage, BrowserCommand.NewPrivateWindow, BrowserCommand.OpenSettings })
            Change(new MoveLayoutPiece(LayoutPiece.Running(Guid.NewGuid(), command), new LayoutRowTarget(LayoutEdge.Leading, foot.Id, 0)));
        Assert.Equal(308, Sidebar(app, shown, 100, buttons: null).Width);

        // Dragged narrower it stops there, and well under it, at a rail.
        Change(new SetTouchSideWidth(LayoutEdge.Leading, 200));
        Assert.Equal(308, shown.Region(LayoutEdge.Leading).Extent);
        Change(new SetTouchSideWidth(LayoutEdge.Leading, 10));
        Assert.Equal(64, shown.Region(LayoutEdge.Leading).Extent);
    }
}
