using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.LayoutFixtures;

namespace CrestCore.Tests;

/// What the editor of a window arranged by touch learns of the pieces it
/// draws, and what it offers to set of them.
public sealed class TouchEditorTests {
    #region Static Variables

    private static readonly LayoutFrame Window = new(0, 0, 1210, 834);

    #endregion

    #region Actions - Standing

    /// `layout` in its editor beside a sidebar 280 wide and between bars 60
    /// deep, its pieces drawn at `frames`.
    private static StandTouchLayout Drawn(DeviceLayout layout, IReadOnlyList<TouchFrame> frames, bool readsRightToLeft = false) => new(layout,
        new TouchWindowFacts(Window.Width, SidebarWidth: 280, SidebarShown: true, LayoutEdge.Leading, HasSystemColumn: false, WindowButtons: null,
            LayoutEdge.Leading, PlaysMedia: false, PinnedTabs: 2, Spaces: 2, IsArranging: true),
        new TouchEditorFacts(Window, new(readsRightToLeft ? 0 : 280, 60, 930, 714), Tray: new(312, 92, 866, 650), Column: null, frames, readsRightToLeft, MostPins: 2,
            PinnedPitch: 56, PinnedGap: 8, EditFacts.PinRows));

    /// `shown` with its bottom bar holding `pieces` alone, each it holds
    /// elsewhere taken out.
    private static DeviceLayout WithBar(DeviceLayout shown, params LayoutPiece[] pieces) => shown with {
        Regions = [.. shown.Regions.Select(region => region.Edge == LayoutEdge.Bottom
            ? region with { Extent = 1, Items = [new LayoutRow(Guid.NewGuid(), pieces)] }
            : region with { Items = [.. region.Items.Select(item => item is LayoutRow row
                ? row with { Items = [.. row.Items.Where(held => pieces.All(piece => piece.Id != held.Id))] } : item)
                .Where(item => pieces.All(piece => piece.Id != item.Id) && item is not LayoutRow { Items.Count: 0 })] })]
    };

    private static LayoutPiece Field(DeviceLayout layout) => layout.Pieces().Single(piece => piece.Kind == LayoutPieceKind.AddressField);

    #endregion

    #region Actions - Testing

    [Fact]
    public void AnAddressFieldInABarGoesDownToThreeCellsAndKeepsThem() {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Mobile));
        var shown = Layout(app.Send(new AdoptTouchLayout(HasSystemColumn: false)));
        var field = Field(shown);
        shown = Layout(app.Send(new ChangeDeviceLayout(new MoveLayoutPiece(field, new LayoutOpenEdgeTarget(LayoutEdge.Bottom)), EditFacts,
            shown.Revision)));
        var described = app.Query(new DescribeTouchLayoutPiece(Drawn(shown, [new(field.Id, new(284, 780, 922, 44))]), EditFacts, field.Id, null));
        var size = Assert.IsType<LayoutSizeControl>(described.Rows.Single(row => row.Setting == LayoutPieceSetting.Size).Control);
        Assert.Equal(3, size.Columns!.Least);

        shown = Layout(app.Send(new ChangeDeviceLayout(new SizeLayoutPiece(field.Id, 3, Grows: false, 0, 0), EditFacts, shown.Revision)));
        Assert.Null(app.Query(new CheckDeviceLayout(shown)).Problem);
        var saved = DeviceLayoutDocument.Write(shown, DeviceLayoutItems.None, kept: null, WindowButtonsRule.System);
        Assert.Equal(3, Field(DeviceLayoutDocument.Read(saved!, WindowButtonsRule.System).Layout!).Units);
        var row = Assert.IsType<LayoutRow>(shown.Region(LayoutEdge.Bottom).Items.Single());
        shown = Layout(app.Send(new ChangeDeviceLayout(new MoveLayoutPiece(LayoutPiece.Running(Guid.NewGuid(), BrowserCommand.SharePage),
            new LayoutRowTarget(LayoutEdge.Bottom, row.Id, 0)), EditFacts, shown.Revision)));
        shown = Layout(app.Send(new ChangeDeviceLayout(new MoveLayoutPiece(Field(shown), new LayoutRowTarget(LayoutEdge.Bottom, row.Id, 0)),
            EditFacts, shown.Revision)));
        Assert.Equal(3, Field(shown).Units);
    }

    /// The Mac's field keeps the least it always had.
    [Fact]
    public void AFieldForAPointerStillTakesFiveCells() {
        using var app = new CrestApp();
        var shown = Layout(app.Send(new ApplyLayoutPreset(LayoutPreset.TopBar, Layout(app.Send(new AdoptDeviceLayout())).Revision)));
        Assert.Equal(5, app.Query(LayoutFixtures.Drawn(shown, 1280)).Pieces.Single(piece => piece.Id == Field(shown).Id).Resizing.Span!.Minimum);
    }

    [Fact]
    public void AGroupOffersNoSplitNorSize() {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Mobile));
        var shown = Layout(app.Send(new AdoptTouchLayout(HasSystemColumn: false)));
        var cells = new[] { BrowserCommand.Back, BrowserCommand.Forward, BrowserCommand.SharePage }
            .Select(command => new LayoutActionCell(Guid.NewGuid(), command, Hides: false)).ToList();
        var group = new LayoutPiece(Guid.NewGuid(), LayoutPieceKind.Actions, Units: 1, Grows: false) { Actions = new(LayoutSplit.Columns, cells) };
        var drawn = Drawn(WithBar(shown, group), [new(group.Id, new(292, 780, 144, 44))]);

        var settings = app.Query(new DescribeTouchLayoutPiece(drawn, EditFacts, group.Id, null)).Rows.Select(row => row.Setting).ToList();
        Assert.Equal([LayoutPieceSetting.GroupButtons, LayoutPieceSetting.JoinsAction], settings);
    }

    /// A piece nobody sized reads as the size it is drawn at, and one that says
    /// no frame is folded away.
    [Fact]
    public void AnUnsizedPieceReadsAsTheSizeItIsDrawnAt() {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Mobile));
        var shown = Layout(app.Send(new AdoptTouchLayout(HasSystemColumn: false)));
        var pins = new LayoutPiece(Guid.NewGuid(), LayoutPieceKind.PinnedTabs, Units: 5, Grows: false);
        var layout = WithBar(shown, pins);
        var drawn = Drawn(layout, [new(pins.Id, new(292, 780, 194, 44))]);
        var described = app.Query(new DescribeTouchLayoutPiece(drawn, EditFacts, pins.Id, null));
        Assert.Equal(4, Assert.IsType<LayoutSizeControl>(described.Rows.Single(row => row.Setting == LayoutPieceSetting.Size).Control).StandsColumns);
        Assert.True(app.Query(Drawn(layout, [])).Pieces.Single(piece => piece.Id == pins.Id).IsFolded);
    }

    /// The layout's leading side is the window's left, so where the window
    /// reads from the right it stands at the far end.
    [Fact]
    public void ASideStandsWhereTheWindowHasItWhicheverWayItReads() {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Mobile));
        var shown = Layout(app.Send(new AdoptTouchLayout(HasSystemColumn: false)));
        var tabs = shown.Pieces().Single(piece => piece.Kind == LayoutPieceKind.OpenTabs);
        double Start(bool readsRightToLeft) => app.Query(Drawn(shown, [], readsRightToLeft)).Pieces.Single(piece => piece.Id == tabs.Id).Reach.X;
        Assert.True(Start(false) < Start(true));
    }

    /// A field takes every button the tray has that stands nowhere else, those
    /// no menu there offers among them.
    [Fact]
    public void AFieldOffersTheButtonsTheTrayHas() {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Mobile));
        var field = Field(Layout(app.Send(new AdoptTouchLayout(HasSystemColumn: false)))) with { Holds = [], Units = 5 };
        var offered = app.Query(new OfferFieldButtons(WithBar(Bare(app), field), field.Id)).Sections
            .SelectMany(section => section.Actions).Select(action => action.Command).ToList();
        Assert.All(new[] { BrowserCommand.ReloadOrStop, BrowserCommand.ShowSiteControls, BrowserCommand.ToggleLibrary },
            command => Assert.Contains(command, offered));
        Assert.DoesNotContain(BrowserCommand.ListExtensions, offered);
    }

    #endregion

    #region Actions - Aiming

    private static LayoutPiece Button(BrowserCommand command) => LayoutPiece.Running(Guid.NewGuid(), command);

    /// The window's first layout with no button and no field in it, so a test
    /// adds each once.
    private static DeviceLayout Bare(CrestApp app) {
        var shown = Layout(app.Send(new AdoptTouchLayout(HasSystemColumn: false)));
        var regions = shown.Regions.Select(region => region.Edge.IsSide
            ? region with { Items = [.. region.Items.Where(item => item is not LayoutRow)] }
            : region with { Extent = 0, Items = [] });
        return shown with { Regions = [.. regions] };
    }

    private static TouchLayoutAim Aim(CrestApp app, StandTouchLayout drawn, LayoutPiece carried, double x, double y, bool isNew = true,
        LayoutEdge? held = null) => app.Query(new AimTouchLayoutPiece(drawn, EditFacts, carried, isNew, new(x, y), held));

    /// A window whose bottom bar holds Share and Downloads, drawn side by side.
    private static (StandTouchLayout Drawn, LayoutPiece Share, LayoutPiece Downloads, LayoutRow Row) Bar(CrestApp app) {
        var shown = Bare(app);
        var (share, downloads) = (Button(BrowserCommand.SharePage), Button(BrowserCommand.ShowDownloads));
        var layout = WithBar(shown, share, downloads);
        return (Drawn(layout, [new(share.Id, new(292, 780, 44, 44)), new(downloads.Id, new(342, 780, 44, 44))]), share, downloads,
            (LayoutRow)layout.Region(LayoutEdge.Bottom).Items.Single());
    }

    [Fact]
    public void AButtonOverTheMiddleOfAnotherJoinsItAndNearItsEndsStandsBesideIt() {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Mobile));
        var (drawn, share, _, row) = Bar(app);
        var carried = Button(BrowserCommand.Back);
        var joined = Aim(app, drawn, carried, 320, 802);
        Assert.Equal((share.Id, 1), joined.Target is LayoutGroupTarget group ? (group.PieceId, group.Index) : default);
        Assert.Equal([BrowserCommand.SharePage, BrowserCommand.Back],
            joined.Layout!.Pieces().Single(piece => piece.Actions?.IsGroup == true).Actions!.Cells.Select(cell => cell.Command));
        Assert.Equal(new LayoutRowTarget(LayoutEdge.Bottom, row.Id, 0), Aim(app, drawn, carried, 296, 802).Target);
        Assert.Equal(new LayoutRowTarget(LayoutEdge.Bottom, row.Id, 1), Aim(app, drawn, carried, 333, 802).Target);
    }

    /// A piece lifted out of a row passes the next one halfway into the room it
    /// left.
    [Fact]
    public void ACarriedPiecePassesTheNextOneHalfwayThere() {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Mobile));
        var (drawn, share, _, row) = Bar(app);
        Assert.Equal(new LayoutRowTarget(LayoutEdge.Bottom, row.Id, 0), Aim(app, drawn, share, 340, 802, isNew: false).Target);
        Assert.Equal(new LayoutRowTarget(LayoutEdge.Bottom, row.Id, 1), Aim(app, drawn, share, 346, 802, isNew: false).Target);
    }

    [Fact]
    public void AButtonLandsAmongThoseTheAddressFieldHolds() {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Mobile));
        var shown = Bare(app);
        var field = Field(Layout(app.Send(new AdoptTouchLayout(HasSystemColumn: false)))) with {
            Units = 5,
            Holds = [new LayoutHeldButton(Guid.NewGuid(), BrowserCommand.ShowSiteControls, Leads: true, ShowsOnHover: false)]
        };
        var drawn = Drawn(WithBar(shown, field), [new(field.Id, new(292, 780, 400, 44))]);
        Assert.Equal(new LayoutFieldTarget(field.Id, Leads: false, 0), Aim(app, drawn, Button(BrowserCommand.SharePage), 600, 802).Target);
        Assert.IsType<LayoutRowTarget>(Aim(app, drawn, Button(BrowserCommand.SharePage), 688, 802).Target);
    }

    /// An edge that has the piece keeps it a little into the page, past it the
    /// piece has no place, and only one already in the layout goes to the tray.
    [Fact]
    public void AnEdgeKeepsThePieceItHasAndTheTrayTakesOnlyWhatStood() {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Mobile));
        var (drawn, share, _, _) = Bar(app);
        Assert.Null(Aim(app, drawn, share, 290, 400).Edge);
        Assert.Equal(LayoutEdge.Leading, Aim(app, drawn, share, 290, 400, held: LayoutEdge.Leading).Edge);
        Assert.IsType<LayoutTrayTarget>(Aim(app, drawn, share, 700, 400, isNew: false).Target);
        Assert.Equal(new TouchLayoutAim(null, null, null, null), Aim(app, drawn, share, 700, 400));
        Assert.Equal(new LayoutOpenEdgeTarget(LayoutEdge.Trailing), Aim(app, drawn, share, 1190, 400).Target);
        Assert.IsType<LayoutNewRowTarget>(Aim(app, drawn, Button(BrowserCommand.Back), 700, 770).Target);
    }

    /// Nine buttons fill a side at its widest, so a tenth is refused in words.
    [Fact]
    public void ASidesRowTakesNoMoreButtonsThanTheWidestSideHolds() {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Mobile));
        var shown = Bare(app);
        StandTouchLayout Holding(int count, out LayoutRow row) {
            var buttons = BrowserCommand.All.Where(command => command.Button is not null && command != BrowserCommand.Back).Take(count).Select(Button).ToList();
            var made = new LayoutRow(Guid.NewGuid(), [.. buttons]);
            row = made;
            var regions = shown.Regions.Select(region =>
                region.Edge == LayoutEdge.Leading ? region with { Items = [.. region.Items, made] } : region);
            var layout = shown with { Regions = [.. regions] };
            return Drawn(layout, [.. buttons.Select((button, at) => new TouchFrame(button.Id, new(8 + at * 48, 700, 44, 44)))]);
        }
        var eight = Holding(8, out var fits);
        Assert.Equal(new LayoutRowTarget(LayoutEdge.Leading, fits.Id, 0), Aim(app, eight, Button(BrowserCommand.Back), 12, 722).Target);
        var nine = Holding(9, out _);
        Assert.Equal(new TouchLayoutAim(null, LayoutEdge.Leading, null, LayoutProblem.SideRowFull),
            Aim(app, nine, Button(BrowserCommand.Back), 12, 722));
    }

    #endregion
}
