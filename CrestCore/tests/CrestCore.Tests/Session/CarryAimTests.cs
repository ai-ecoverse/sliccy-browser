using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// Where a carried row aims over a sidebar as a platform measures it, where a
/// wrong answer drops a tab in another list without a word.
public sealed class CarryAimTests {
    private const double CarryRowHeight = 40;

    private static CarryRow CarriedRow(Guid space, Guid tab, TabPlacement placement, double y, double x = 0, double width = 200, Guid? split = null) =>
        new(new(SidebarRowKind.Tab, tab), space, new CarryTabsSection(placement, null), new(x, y, width, CarryRowHeight),
            split is { } parent ? new(SidebarRowKind.Split, parent) : null, ScrollRegionId: null, Shown: true, Holder: null,
            placement == TabPlacement.Pinned ? CarryArrangement.Grid : CarryArrangement.ListDown);

    private static CarryZone Zone(Guid space, TabPlacement placement, double y, double height) => new(
        new CarrySectionZone(new CarryTabsSection(placement, null)), new(0, y, 200, height), MinimumHeight: 12, space, ScrollRegionId: null,
        ViewportId: null, Holder: null, placement == TabPlacement.Pinned ? CarryArrangement.Grid : CarryArrangement.ListDown,
        placement == TabPlacement.Pinned
            ? new CarryTiles(0, FillsLastLine: false, Scale: 1, TileHeight: 47, TileSpacing: 8, MinimumTileWidth: 44, Run: null, Holds: null,
                ShowsPlaces: false, OpensPlace: false)
            : null, ArrivingLength: null);

    private static CarryScene Scene(Guid space, IReadOnlyList<CarryRow> rows, IReadOnlyList<CarryZone> zones, params CarryCard[] cards) => new(
        rows, Marks: [], zones, [new CarryColumn(space, new(0, 0, 200, 800), ViewportId: null)], Viewports: [], ScrollRegions: [], cards,
        [new CarryHolder(null, LayoutEdge.Leading)], new(0, 0, 200, 800),
        new CarryMetrics(CarryRowHeight, 16, CarryRowHeight, 90, 24, 40, 8), ReadsRightToLeft: false);

    /// Carries the tab `tab` of `scene` through `points`, from the first.
    private static CarryState Carry(TestDevice device, Guid window, Guid space, Guid tab, CarryScene scene, params CarryPoint[] points) =>
        Carry(device, window, space, new CarriedTab(tab), Picking(tab), scene, points);

    /// Carries `item` of `scene`, which `selection` holds, through `points`,
    /// from the first.
    private static CarryState Carry(TestDevice device, Guid window, Guid space, CarriedItem item, TabSelection selection, CarryScene scene,
        params CarryPoint[] points) {
        var row = scene.Rows.Single(row => row.Key == item.Row);
        var lift = new CarryLift(item, space, row.Section, row.Holder, row.Arrangement, Picks: null, selection,
            device.Query(new DropTargets(device.Workspace, window, space, selection)));
        CarryState? state = null;
        foreach (var point in points)
            state = device.Query(new AimCarry(device.Workspace, window, lift, scene, point, ContentMoved: false, Rests: false, state));
        return state!;
    }

    [Fact]
    public void ASpaceWithNoPinsTakesItsFirstByDragAtTheRoomItKeepsForIt() {
        var f = new OrderSpace();
        using var device = new TestDevice(f.Session);
        var window = device.Open(f.Second, (f.Second, f.SecondTab));
        // The pinned section draws nothing while the Space has no pins.
        var scene = Scene(f.Second, [CarriedRow(f.Second, f.SecondTab, TabPlacement.Current, y: 100)],
            [Zone(f.Second, TabPlacement.Pinned, y: 40, height: 0), Zone(f.Second, TabPlacement.Current, y: 100, height: CarryRowHeight)]);

        var state = Carry(device, window, f.Second, f.SecondTab, scene, new(50, 120), new(50, 80), new(50, 46));

        var insertion = Assert.IsType<CarryInsert>(state.Target);
        Assert.Equal(new CarryTabsSection(TabPlacement.Pinned, null), insertion.Section);
        Assert.Null(state.Refusal);
    }

    [Fact]
    public void ATabLiftedFromASplitInOneRowLeavesTheRowsBelowWhereTheyAre() {
        var f = new OrderSpace();
        using var device = new TestDevice(f.Session);
        var window = device.Open(f.Space, (f.Space, f.C1));
        var split = new CarryRow(new(SidebarRowKind.Split, f.Split), f.Space, new CarryTabsSection(TabPlacement.Current, null),
            new(0, 140, 200, CarryRowHeight), Parent: null, ScrollRegionId: null, Shown: true, Holder: null, CarryArrangement.ListDown);
        var scene = Scene(f.Space, [
            CarriedRow(f.Space, f.C1, TabPlacement.Current, y: 100), split,
            CarriedRow(f.Space, f.A, TabPlacement.Current, y: 140, width: 98, split: f.Split),
            CarriedRow(f.Space, f.B, TabPlacement.Current, y: 140, x: 102, width: 98, split: f.Split),
            CarriedRow(f.Space, f.C2, TabPlacement.Current, y: 180), CarriedRow(f.Space, f.C5, TabPlacement.Current, y: 220)
        ], [Zone(f.Space, TabPlacement.Current, y: 100, height: 160)]);

        // Just into the row under the split, above its middle: before it.
        var state = Carry(device, window, f.Space, f.A, scene, new(40, 160), new(40, 172), new(40, 184));

        var insertion = Assert.IsType<CarryInsert>(state.Target);
        Assert.Equal(new CarryRowId(SidebarRowKind.Tab, f.C2), insertion.Before);
    }

    /// Each kind of place a carry passes takes the rows it may land there and
    /// turns the others away, and the session accepts a drop wherever the
    /// carry aims.
    [Fact]
    public void EachPlaceTakesTheRowsItMayAndADropIsAcceptedWhereTheCarryAims() {
        var f = new OrderSpace();
        CarriedTab tab = new(f.C2);
        CarriedFolder folder = new(f.Shut);
        CarriedSplit split = new(f.Split, [f.A, f.B]);
        TabSelection one = Picking(f.C2), folded = new([], [f.Shut], [f.C4]), both = Picking(f.A, f.B);
        CarrySection current = new CarryTabsSection(TabPlacement.Current, null);
        CarryRow Row(SidebarRowKind kind, Guid id, double y) => new(new(kind, id), f.Space, current, new(0, y, 200, CarryRowHeight),
            Parent: null, ScrollRegionId: null, Shown: true, Holder: null, CarryArrangement.ListDown);
        CarryZone At(CarryZoneTarget target, LayoutFrame frame) => new(target, frame, MinimumHeight: 0, SpaceId: null, ScrollRegionId: null,
            ViewportId: null, Holder: null, CarryArrangement.ListDown, Tiles: null, ArrivingLength: null);
        var scene = Scene(f.Space, [
            CarriedRow(f.Space, f.S2, TabPlacement.Saved, y: 100), CarriedRow(f.Space, f.C1, TabPlacement.Current, y: 300),
            CarriedRow(f.Space, f.C2, TabPlacement.Current, y: 340), Row(SidebarRowKind.Folder, f.Shut, y: 380),
            Row(SidebarRowKind.Split, f.Split, y: 420), CarriedRow(f.Space, f.C5, TabPlacement.Current, y: 460)
        ], [
            Zone(f.Space, TabPlacement.Pinned, y: 0, height: 47), Zone(f.Space, TabPlacement.Saved, y: 100, height: CarryRowHeight),
            Zone(f.Space, TabPlacement.Current, y: 300, height: 200), At(new CarryFolderZone(f.Shut), new(0, 380, 200, CarryRowHeight)),
            At(new CarrySpaceZone(f.Space), new(0, 720, 40, 40)), At(new CarrySpaceZone(f.Second), new(40, 720, 40, 40)),
            At(new CarryPageZone(f.Space), new(300, 0, 500, 800)), At(new CarrySavedZone(), new(0, 60, 200, 30))
        ], new CarryCard(f.Space, new(300, 0, 500, 800)));
        CarryPoint pins = new(100, 20), saved = new(100, 104), tabRow = new(100, 320), folderRow = new(100, 400), ownTile = new(20, 740),
            otherTile = new(60, 740), page = new(700, 400), savePlace = new(100, 75);

        (string Carry, CarriedItem Item, TabSelection Selection, CarryPoint At, SidebarLandingPlace? Lands)[] carries = [
            ("a tab among the pins", tab, one, pins, new SidebarListGap(TabPlacement.Pinned, null, null)),
            ("a split among the pins", split, both, pins, new SidebarListGap(TabPlacement.Saved, null, f.S2)),
            ("a tab above a saved tab", tab, one, saved, new SidebarListGap(TabPlacement.Saved, null, f.S2)),
            ("a tab on a tab", tab, one, tabRow, new SidebarTabCentre(f.C1)),
            ("a folder on a tab", folder, folded, tabRow, new SidebarListGap(TabPlacement.Current, null, f.C1)),
            ("a tab on a folder", tab, one, folderRow, new SidebarListGap(TabPlacement.Current, f.Shut, null)),
            ("a folder on itself", folder, folded, folderRow, new SidebarListGap(TabPlacement.Current, null, f.Split)),
            ("a tab on another Space", tab, one, otherTile, new SidebarSpaceTile(f.Second)),
            ("a tab on its own Space", tab, one, ownTile, null),
            ("a folder on another Space", folder, folded, otherTile, new SidebarSpaceTile(f.Second)),
            ("a tab on the page", tab, one, page, new SidebarSplitSlot(f.C1, Index: 1)),
            ("a folder on the page", folder, folded, page, null),
            ("a tab on the place that saves", tab, one, savePlace, new SidebarListGap(TabPlacement.Saved, null, null)),
            ("a split on the place that saves", split, both, savePlace, new SidebarListGap(TabPlacement.Saved, null, null)),
            ("a folder on the place that saves", folder, folded, savePlace, new SidebarListGap(TabPlacement.Saved, null, null))
        ];
        foreach (var (carry, item, selection, at, lands) in carries) {
            using var device = new TestDevice(f.Session);
            var window = device.Open(f.Space, (f.Space, f.C1));
            var grabbed = scene.Rows.Single(row => row.Key == item.Row).Frame;

            var state = Carry(device, window, f.Space, item, selection, scene, new(100, grabbed.MidY), at);

            Assert.True(lands == state.Place, $"{carry} lands at {state.Place}, not {lands}.");
            if (state.Place is { } place) device.Send(new PlaceSidebarLift(device.Workspace, window, f.Space, selection, place));
        }
    }

    /// A card moves out of the way as a carry reaches its edge, without
    /// waiting. Its middle changes nothing for a carry that passes and opens
    /// the parts around it for one that rests, which stay until the carry is
    /// back at the edge.
    [Fact]
    public void ACardMovesForACarryAtItsEdgeAndOpensItsPartsForOneRestingFurtherIn() {
        var f = new OrderSpace();
        using var device = new TestDevice(f.Session);
        var window = device.Open(f.Space, (f.Space, f.C1));
        CarrySection current = new CarryTabsSection(TabPlacement.Current, null);
        CarryRowId[] cards = [new(SidebarRowKind.Tab, f.C1), new(SidebarRowKind.Split, f.Split), new(SidebarRowKind.Tab, f.C2),
            new(SidebarRowKind.Folder, f.Shut), new(SidebarRowKind.Tab, f.C5)];
        LayoutFrame Slot(int index) => new(index % 2 * 105, 100 + (index / 2 * 110), 95, 100);
        var scene = Scene(f.Space, [.. cards.Select((card, index) => new CarryRow(card, f.Space, current, Slot(index), Parent: null,
            ScrollRegionId: null, Shown: true, Holder: null, CarryArrangement.Cards))],
            [new CarryZone(new CarrySectionZone(current), new(0, 100, 200, 320), MinimumHeight: 100, f.Space, ScrollRegionId: null, ViewportId: null,
                Holder: null, CarryArrangement.Cards, new CarryTiles(PreferredColumns: 2, FillsLastLine: false, Scale: 1, TileHeight: 100,
                    TileSpacing: 10, MinimumTileWidth: 0, Run: null, Holds: null, ShowsPlaces: false, OpensPlace: false), ArrivingLength: null)]);
        var lift = new CarryLift(new CarriedTab(f.C5), f.Space, current, Holder: null, CarryArrangement.Cards, Picks: null, Picking(f.C5),
            device.Query(new DropTargets(device.Workspace, window, f.Space, Picking(f.C5))));
        CarryState? state = null;
        CarryState To(double x, double y, bool rests = false) => state = device.Query(new AimCarry(device.Workspace, window, lift, scene, new(x, y),
            ContentMoved: false, rests, state));
        Assert.Empty(To(47, 370).Shifts);
        Assert.Equal(Slot(4), state!.Landing);

        Assert.Equal([new(cards[2], 105, 0, 0), new(cards[3], -105, 110, 0)], To(1, 260).Shifts);
        Assert.Equal(new SidebarListGap(TabPlacement.Current, null, f.C2), state!.Place);
        Assert.Equal(Slot(2), state!.Landing);

        Assert.Equal(new SidebarListGap(TabPlacement.Current, null, f.C2), To(30, 170).Place);
        Assert.Equal(new SidebarTabSide(f.C1, 0), To(30, 170, rests: true).Place);
        LayoutFrame[] parts = [new(14.25, 150, 33.25, 35), new(14.25, 115, 66.5, 35), new(47.5, 150, 33.25, 35)];
        Assert.Equal(parts, state!.TabDrop!.OnCard!.Parts.Select(part => new LayoutFrame(Math.Round(part.X, 6), Math.Round(part.Y, 6),
            Math.Round(part.Width, 6), Math.Round(part.Height, 6))));
        Assert.Equal(new SidebarTabCentre(f.C1), To(16, 117).Place);
        Assert.Equal(new SidebarListGap(TabPlacement.Current, null, f.C1), To(2, 102).Place);
    }

    /// A card of a pile is as tall as several rows, and what it lands on is
    /// what the pointer is over: the way the pointer last moved changes
    /// nothing.
    [Fact]
    public void ASplitCarriedInAPileKeepsThePartsUnderThePointerWhicheverWayItMoves() {
        var f = new OrderSpace();
        using var device = new TestDevice(f.Session);
        var window = device.Open(f.Space, (f.Space, f.C1));
        CarryRow Card(CarryRowId key, double y) => new(key, f.Space, new CarryTabsSection(TabPlacement.Current, null), new(0, y, 200, 100),
            Parent: null, ScrollRegionId: null, Shown: true, Holder: null, CarryArrangement.Pile);
        CarriedSplit split = new(f.Split, [f.A, f.B]);
        var scene = Scene(f.Space, [Card(new(SidebarRowKind.Tab, f.C1), y: 100), Card(split.Row, y: 200)],
            [Zone(f.Space, TabPlacement.Current, y: 100, height: 200)]);

        foreach (var points in new CarryPoint[][] { [new(100, 250), new(100, 151), new(100, 150)], [new(100, 250), new(100, 150), new(100, 151)] }) {
            var state = Carry(device, window, f.Space, split, Picking(f.A, f.B), scene, points);

            Assert.Equal(new SidebarTabCentre(f.C1), state.Place);
        }
    }

    /// Cards in one line across move aside along it and never wrap, and the
    /// room beside the first of them aims into the line too.
    [Fact]
    public void CardsInOneLineMoveAlongItAndTakeACarryBesideTheFirst() {
        var f = new OrderSpace();
        using var device = new TestDevice(f.Session);
        var window = device.Open(f.Space, (f.Space, f.C1));
        CarrySection current = new CarryTabsSection(TabPlacement.Current, null);
        CarryRowId[] cards = [new(SidebarRowKind.Tab, f.C1), new(SidebarRowKind.Split, f.Split), new(SidebarRowKind.Tab, f.C2),
            new(SidebarRowKind.Folder, f.Shut), new(SidebarRowKind.Tab, f.C5)];
        LayoutFrame Slot(int index) => new(60 + (index * 110), 100, 100, 300);
        var scene = Scene(f.Space, [.. cards.Select((card, index) => new CarryRow(card, f.Space, current, Slot(index), Parent: null,
            ScrollRegionId: null, Shown: true, Holder: null, CarryArrangement.CardsAcross))],
            [new CarryZone(new CarrySectionZone(current), new(60, 100, 540, 300), MinimumHeight: 300, f.Space, ScrollRegionId: null,
                ViewportId: null, Holder: null, CarryArrangement.CardsAcross, new CarryTiles(PreferredColumns: 1, FillsLastLine: false,
                    Scale: 1, TileHeight: 300, TileSpacing: 10, MinimumTileWidth: 100, new CarryTileRun(IsAcross: true, TileWidth: 100,
                        TileHeight: 300, Spacing: 10, Lines: 1, LineSpacing: 10), Holds: null, ShowsPlaces: false, OpensPlace: false),
                ArrivingLength: null)]);
        var lift = new CarryLift(new CarriedTab(f.C5), f.Space, current, Holder: null, CarryArrangement.CardsAcross, Picks: null,
            Picking(f.C5), device.Query(new DropTargets(device.Workspace, window, f.Space, Picking(f.C5))));
        CarryState? state = null;
        CarryState To(double x, double y) => state = device.Query(new AimCarry(device.Workspace, window, lift, scene, new(x, y),
            ContentMoved: false, Rests: false, state));
        To(550, 250);

        // How far down a card the carry stands makes no difference.
        Assert.Equal([new(cards[2], 110, 0, 0), new(cards[3], 110, 0, 0)], To(282, 390).Shifts);
        Assert.Equal(Slot(2), state!.Landing);

        Assert.Equal(new SidebarListGap(TabPlacement.Current, null, f.C1), To(5, 250).Place);
        Assert.Equal(Slot(0), state!.Landing);
    }

    /// In a window that reads right to left the first row of a line stands at
    /// its right end. A row carried past the next one's middle, reading that
    /// way, lands after it, and settles under the pointer that carried it, as
    /// it does the other way round.
    [Theory]
    [InlineData("listDown")]
    [InlineData("stripAcross")]
    [InlineData("grid")]
    [InlineData("lineDown")]
    [InlineData("chipsAcross")]
    [InlineData("chipsDown")]
    [InlineData("pile")]
    public void ARowCarriedAlongALineThatReadsRightToLeftLandsUnderThePointer(string arranged) {
        var arrangement = CarryArrangement.All.Single(arrangement => arrangement.Name == arranged);
        var f = new OrderSpace();
        using var device = new TestDevice(f.Session);
        var window = device.Open(f.Space, (f.Space, f.C1));
        var pinned = arrangement.RestingShape == CarryShape.Tile;
        var holder = arrangement.StepsAside ? Guid.NewGuid() : (Guid?)null;
        CarrySection section = new CarryTabsSection(pinned ? TabPlacement.Pinned : TabPlacement.Current, null);
        Guid[] tabs = pinned ? [f.P1, f.P2] : [f.C1, f.C2, f.C5];
        double across = arrangement.RunsAcross ? 100 : 0, down = arrangement.RunsAcross ? 0 : 50, right = 900;
        LayoutFrame Slot(int index) => new(right - 100 - (index * across), 100 + (index * down), 100, 50);
        var line = new LayoutFrame(right - 100 - (across * (tabs.Length - 1)), 100, 100 + (across * (tabs.Length - 1)),
            50 + (down * (tabs.Length - 1)));
        var tiles = pinned
            ? new CarryTiles(tabs.Length, FillsLastLine: false, Scale: 1, TileHeight: 50, TileSpacing: 0, MinimumTileWidth: 40,
                arrangement == CarryArrangement.Grid ? null : new(arrangement.RunsAcross, 100, 50, Spacing: 0, Lines: 1, LineSpacing: 0),
                Holds: null, ShowsPlaces: false, OpensPlace: false)
            : null;
        var scene = Scene(f.Space, [.. tabs.Select((tab, index) => new CarryRow(new(SidebarRowKind.Tab, tab), f.Space, section, Slot(index),
            Parent: null, ScrollRegionId: null, Shown: true, holder, arrangement))],
            [new CarryZone(new CarrySectionZone(section), line, MinimumHeight: 12, f.Space, ScrollRegionId: null, ViewportId: null, holder,
                arrangement, tiles, ArrivingLength: null)]) with {
            Columns = [new CarryColumn(f.Space, new(700, 0, 200, 800), ViewportId: null)],
            Bounds = new(0, 0, right, 800),
            ReadsRightToLeft = true,
        };
        var pointer = arrangement.RunsAcross ? new CarryPoint(right - 170, 120) : new CarryPoint(right - 50, 195);

        var state = Carry(device, window, f.Space, tabs[0], scene, new(right - 60, 120), pointer);

        var insertion = Assert.IsType<CarryInsert>(state.Target);
        Assert.Equal(1, insertion.Index);
        Assert.Equal(tabs.Length > 2 ? new CarryRowId(SidebarRowKind.Tab, tabs[2]) : null, insertion.Before);
        Assert.True(state.Landing!.Contains(pointer.X, pointer.Y), $"{arranged} lands at {state.Landing}.");
        Assert.Equal(Slot(0), state.Lifted);
        Assert.Equal(new CarryPoint(40, 20), state.Grab);
    }

    /// The first card of a split stands at the page's right end where it reads
    /// right to left, so a tab carried there goes before it.
    [Fact]
    public void ATabCarriedAmongCardsThatReadRightToLeftTakesTheSlotUnderThePointer() {
        var f = new OrderSpace();
        using var device = new TestDevice(f.Session);
        var window = device.Open(f.Space, (f.Space, f.A));
        var scene = Scene(f.Space, [CarriedRow(f.Space, f.C1, TabPlacement.Current, y: 100, x: 700)],
            [new CarryZone(new CarryPageZone(f.Space), new(0, 0, 600, 800), MinimumHeight: 0, SpaceId: null, ScrollRegionId: null, ViewportId: null,
                Holder: null, CarryArrangement.ListDown, Tiles: null, ArrivingLength: null)],
            new(f.Space, new(300, 0, 300, 800)), new(f.Space, new(0, 0, 300, 800))) with {
            Columns = [new CarryColumn(f.Space, new(700, 0, 200, 800), ViewportId: null)],
            ReadsRightToLeft = true,
        };

        int? SlotAt(double x) => Carry(device, window, f.Space, f.C1, scene, new(800, 120), new(x, 400)).SplitInsertion?.Index;

        Assert.Equal([0, 1, 1, 2], new[] { SlotAt(550), SlotAt(400), SlotAt(200), SlotAt(50) });
    }

    /// Three cards or more stand one under another in a window too narrow for
    /// them side by side, so a tab carried there goes before or after the one
    /// under the pointer by how far down it stands, wherever it is across.
    [Fact]
    public void ATabCarriedAmongCardsThatStandOneUnderAnotherTakesTheSlotUnderThePointer() {
        var f = new OrderSpace();
        using var device = new TestDevice(f.Session);
        var window = device.Open(f.Space, (f.Space, f.A));
        var scene = Scene(f.Space, [CarriedRow(f.Space, f.C1, TabPlacement.Current, y: 100)],
            [new CarryZone(new CarryPageZone(f.Space), new(200, 0, 600, 916), MinimumHeight: 0, SpaceId: null, ScrollRegionId: null, ViewportId: null,
                Holder: null, CarryArrangement.ListDown, Tiles: null, ArrivingLength: null)],
            new(f.Space, new(200, 616, 600, 300)), new(f.Space, new(200, 0, 600, 300)), new(f.Space, new(200, 308, 600, 300)));

        int? SlotAt(double x, double y) => Carry(device, window, f.Space, f.C1, scene, new(100, 120), new(x, y)).SplitInsertion?.Index;

        Assert.Equal([0, 1, 1, 2, 3], new[] { SlotAt(780, 100), SlotAt(220, 200), SlotAt(780, 400), SlotAt(220, 604), SlotAt(220, 900) });
    }
}
