using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.LayoutFixtures;
using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// How many pins a window's layout takes: what refuses one more, and what
/// only the limit every Space has refuses.
public sealed class PinRoomTests {
    #region Static Variables

    /// Sizes at which one unit of Pinned Tabs down a sidebar holds four pins.
    private static readonly LayoutEditFacts Sizes = new(ColumnGap: LayoutGrid.DesignedGap,
        new LayoutPinRows(Requested: 4, MinimumTileWidth: 48, TileSpacing: 8, TileInset: 0));

    private const int Room = 4;

    #endregion

    #region Actions - Fixtures

    private static TabSelection Picking(params Guid[] tabs) => new(tabs, [], tabs);

    /// Sizes the layout's Pinned Tabs as one row, or lets them grow with what
    /// the Space pins.
    private static IReadOnlyList<Change> SizePins(TestDevice device, bool grows) {
        var shown = Layout(device.Send(new AdoptDeviceLayout()));
        var pins = shown.Pieces().Single(piece => piece.Kind == LayoutPieceKind.PinnedTabs);
        return device.Send(new ChangeDeviceLayout(new SizeLayoutPiece(pins.Id, Units: 1, grows, pins.Breadth, pins.Lead), Sizes, shown.Revision));
    }

    private static void AssertFull(int capacity, Rejection? refusal) =>
        Assert.Equal(new PinnedTabsFull(capacity, InLayout: capacity < TabPlacement.PinnedCapacity), refusal);

    /// How many more pins the last of `changes` that tells of `window` says fit.
    private static int RoomTold(IReadOnlyList<Change> changes, Guid window) =>
        changes.OfType<WindowChanged>().Last(change => change.Window.Id == window).Window.PinnedRoom;

    #endregion

    [Fact]
    public void AWindowRefusesEveryPinItsLayoutHasNoRoomForAndAnUnnamedOrUnreportedOneDoesNot() {
        var f = new BatchSpace();
        using var device = new TestDevice(f.Session);
        var window = device.Open(f.Space, (f.Space, f.Open));
        var unreported = device.Open(f.Space, (f.Space, f.Open));
        SizePins(device, grows: false);
        Assert.Equal(Room - 1, RoomTold(device.Send(new ReportWindowRoom(window, Sizes)), window));
        Assert.Empty(device.Send(new ReportWindowRoom(window, Sizes)));
        Rejection? Refusal(SessionIntent intent) => device.Query(new CanSend(intent)).Refusal;
        TogglePin Toggling(Guid? asking) => new(device.Workspace, f.Space, f.Last, asking);
        MoveTab Moving(Guid tab, Guid? before, Guid? asking) =>
            new(device.Workspace, f.Space, tab, TabPlacement.Pinned, FolderId: null, before, LeavesSplit: false, asking);
        FileTabs Filing(Guid asking, params Guid[] tabs) =>
            new(device.Workspace, asking, f.Space, Picking(tabs), TabPlacement.Pinned, null, null, null, LeavesSplits: false);
        OpenTab Opening(Guid asking) => new(device.Workspace, asking, f.Space, Guid.NewGuid(),
            new TabContent("https://pinned.example/", View: null, Title: null), TabPlacement.Pinned, AfterTabId: null, Shows: false, TabOpening.Beside);
        DropIntoList Dropping(Guid asking) => new(device.Workspace, asking, f.Space, Picking(f.Last), TabPlacement.Pinned, null, null, null);

        CommandContext Asking(Guid asking) => new(asking, PageId: null, InterfaceLayoutDirection.LeftToRight);
        MenuActionRow PinRow(Guid asking) => device.Query(new TabContextMenu(device.Workspace, asking, f.Space, f.Last, InterfaceLayoutDirection.LeftToRight))
            .Rows.OfType<MenuActionRow>().Single(row => row.Choice is TabMenuChoice choice && (choice.Action == TabMenuAction.Pin || choice.Action == TabMenuAction.PinnedTabsFull));
        TabMenuAction PinAction(Guid asking) => Assert.IsType<TabMenuChoice>(PinRow(asking).Choice).Action;

        // The Space pins one tab. A selection is refused whole when only part of it fits.
        AssertFull(Room, Refusal(Filing(window, f.Saved, f.Open, f.Last, f.Filed)));
        device.Send(Filing(window, f.Saved, f.Open));
        Assert.Equal(TabMenuAction.Pin, PinAction(window));
        var offered = PinRow(window).Choice;
        Assert.Equal(0, RoomTold(device.Send(Moving(f.Filed, null, window)), window));
        foreach (var showing in new[] { window, unreported }) device.Send(new ShowTab(showing, f.Space, f.Last));
        var full = device.Authority.Current;

        foreach (var pinning in new SessionIntent[] { Toggling(window), Moving(f.Last, null, window), Filing(window, f.Last), Opening(window), Dropping(window) })
            AssertFull(Room, Assert.Throws<Rejected>(() => device.Send(pinning)).Rejection);
        // The command is dimmed there, and its keys pin nothing and say why.
        Assert.Contains(BrowserCommand.ToggleSelectedTabPinned, device.Shown(window).UnavailableCommands);
        Assert.DoesNotContain(BrowserCommand.ToggleSelectedTabPinned, device.Shown(unreported).UnavailableCommands);
        Assert.Equal([new ShowRejectionNotice(new PinnedTabsFull(Room, InLayout: true))],
            PlatformActionsIn(device.Send(new PerformCommand(BrowserCommand.ToggleSelectedTabPinned, Asking(window)))));
        Assert.False(PinRow(window).IsEnabled);
        Assert.Equal(TabMenuAction.PinnedTabsFull, PinAction(window));
        // The row a menu showed before the room went pins nothing either.
        foreach (var chosen in new[] { offered, PinRow(window).Choice }) device.Send(new ChooseMenuEntry(chosen, Asking(window)));
        Assert.Same(full, device.Authority.Current);

        // Only the Space's own limit holds for the others.
        foreach (var pinning in new SessionIntent[] { Toggling(null), Moving(f.Last, null, null), Toggling(unreported), Moving(f.Last, null, unreported),
            Filing(unreported, f.Last), Opening(unreported), Dropping(unreported) })
            Assert.Null(Refusal(pinning));
        Assert.True(PinRow(unreported).IsEnabled);
        Assert.Equal(TabMenuAction.Pin, PinAction(unreported));

        // Pins beyond the room stay, move among themselves and leave.
        device.Send(new PerformCommand(BrowserCommand.ToggleSelectedTabPinned, Asking(unreported)));
        device.Send(Moving(f.Last, f.Pinned, window));
        device.Send(Filing(window, f.Saved, f.Open));
        Assert.Equal(Room + 1, device.Authority.Current.Spaces[0].Tabs.Count(tab => tab.IsPinned));
        device.Send(Toggling(window));
        AssertFull(Room, Refusal(Toggling(window)));
    }

    [Fact]
    public void ASpaceWithMorePinsThanTheSizeFillsTheLastRowTheyStandIn() {
        var f = new BatchSpace();
        using var device = new TestDevice(f.Session);
        var window = device.Open(f.Space, (f.Space, f.Open));
        device.Send(new ReportWindowRoom(window, Sizes));
        OpenTab Pinning(Guid tab) => new(device.Workspace, window, f.Space, tab,
            new TabContent("https://pinned.example/", View: null, Title: null), TabPlacement.Pinned, AfterTabId: null, Shows: false, TabOpening.Beside);
        // One more than a row, pinned before the layout has a size.
        for (var pinned = 1; pinned <= Room; pinned++) device.Send(Pinning(Guid.NewGuid()));
        Assert.Equal(Room - 1, RoomTold(SizePins(device, grows: false), window));
        for (var left = Room - 1; left > 0; left--) device.Send(Pinning(Guid.NewGuid()));
        AssertFull(2 * Room, device.Query(new CanSend(Pinning(Guid.NewGuid()))).Refusal);
    }

    [Fact]
    public void AMoveToAnotherSpaceKeepsOnlyTheSpacesOwnLimit() {
        var f = new BatchSpace();
        using var device = new TestDevice(f.Session);
        var window = device.Open(f.Space, (f.Space, f.Open));
        SizePins(device, grows: false);
        device.Send(new ReportWindowRoom(window, Sizes));
        foreach (var tab in new[] { f.Saved, f.Open, f.Last }) device.Send(new TogglePin(device.Workspace, f.Space, tab, window));
        MoveTabToSpace Moving(Guid tab) => new(device.Workspace, window, f.Other, tab, f.Space, TabPlacement.Pinned, null, null);
        device.Send(new ShowSpace(window, f.Other));
        device.Send(Moving(f.Resident));

        void OpenPinned(Guid tab) => device.Send(new OpenTab(device.Workspace, window, f.Other, tab,
            new TabContent("https://pinned.example/", View: null, Title: null), TabPlacement.Pinned, AfterTabId: null, Shows: false, TabOpening.Beside));
        for (var pinned = Room + 1; pinned < TabPlacement.PinnedCapacity; pinned++) {
            var tab = Guid.NewGuid();
            OpenPinned(tab);
            device.Send(new ShowSpace(window, f.Other));
            device.Send(new MoveTabsToSpace(device.Workspace, window, f.Other, Picking(tab), f.Space));
        }
        var last = Guid.NewGuid();
        device.Send(new ShowSpace(window, f.Other));
        OpenPinned(last);
        AssertFull(TabPlacement.PinnedCapacity, device.Query(new CanSend(Moving(last))).Refusal);
        AssertFull(TabPlacement.PinnedCapacity, device.Query(new CanSend(
            new MoveTabsToSpace(device.Workspace, window, f.Other, Picking(last), f.Space))).Refusal);
    }

    [Fact]
    public void ADropIntoAnotherSpaceTheWindowPresentsTakesTheRoomOfItsLayout() {
        var f = new BatchSpace();
        using var device = new TestDevice(f.Session);
        var window = device.Open(f.Other, (f.Other, f.Resident));
        SizePins(device, grows: false);
        device.Send(new ReportWindowRoom(window, Sizes));
        foreach (var tab in new[] { f.Saved, f.Open, f.Filed }) device.Send(new TogglePin(device.Workspace, f.Space, tab, window));
        device.Send(new PresentSpaceManager(window, Shows: true));
        FileTabsInSpace Dropping(TabPlacement placement) => new(device.Workspace, window, f.Other, Picking(f.Resident), f.Space, placement,
            FolderId: null, BeforeTabId: null, BeforeFolderId: null);
        AssertFull(Room, device.Query(new CanSend(Dropping(TabPlacement.Pinned))).Refusal);
        Assert.Null(device.Query(new CanSend(Dropping(TabPlacement.Current))).Refusal);
        device.Send(new TogglePin(device.Workspace, f.Space, f.Filed, window));
        Assert.Null(device.Query(new CanSend(Dropping(TabPlacement.Pinned))).Refusal);
    }

    [Fact]
    public void AChangedLayoutChangesTheRoomWithoutANewReport() {
        var f = new BatchSpace();
        using var device = new TestDevice(f.Session);
        var window = device.Open(f.Space, (f.Space, f.Open));
        device.Send(new ReportWindowRoom(window, Sizes));
        TogglePin Pinning(Guid tab) => new(device.Workspace, f.Space, tab, window);
        // Until the person customizes the layout it holds every pin.
        foreach (var tab in new[] { f.Saved, f.Open, f.Filed }) device.Send(Pinning(tab));
        Assert.Null(device.Query(new CanSend(Pinning(f.Last))).Refusal);

        Assert.Equal(0, RoomTold(SizePins(device, grows: false), window));
        AssertFull(Room, device.Query(new CanSend(Pinning(f.Last))).Refusal);
        Assert.Equal(TabPlacement.PinnedCapacity - Room, RoomTold(SizePins(device, grows: true), window));
        Assert.Null(device.Query(new CanSend(Pinning(f.Last))).Refusal);
        SizePins(device, grows: false);
        AssertFull(Room, device.Query(new CanSend(Pinning(f.Last))).Refusal);

        // Each window has the room its own sizes give it.
        var wider = device.Open(f.Space, (f.Space, f.Open));
        device.Send(new ReportWindowRoom(wider, Sizes with { PinRows = Sizes.PinRows with { Requested = 6, MinimumTileWidth = 20 } }));
        Assert.Null(device.Query(new CanSend(Pinning(f.Last) with { WindowId = wider })).Refusal);
        AssertFull(Room, device.Query(new CanSend(Pinning(f.Last))).Refusal);

        device.Send(new CloseWindow(window));
        Assert.IsType<WindowNotOpen>(Assert.Throws<Rejected>(() => device.Send(new ReportWindowRoom(window, Sizes))).Rejection);
    }
}
