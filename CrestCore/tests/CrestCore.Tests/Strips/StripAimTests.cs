using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// Where an item carried along a strip lands, which decides the order letting
/// go keeps, and whether it takes an action off Site Controls.
public sealed class StripAimTests : IDisposable {
    #region Variables

    private readonly TestDevice device = new(SavedSession().Document["session"]!);

    #endregion

    #region Actions - Fixture

    /// A strip of places 40 wide and 20 tall, 10 apart, from 100 across.
    private static StripScene Strip(StripKind kind, int places) => new(kind,
        [.. Enumerable.Range(0, places).Select(place => new LayoutFrame(100 + (place * 50), 60, 40, 20))],
        new(100, 60, (places * 50) - 10, 20), Reach: 12, ReadsRightToLeft: false);

    /// The answer with the middle of the item at `x` and `y`, asked of a strip
    /// that reads left to right and again of its mirror, which must agree.
    private StripAim Aim(StripScene strip, int? lifted, double x, double y = 70, int? previous = null, bool broughtIn = false) {
        var aim = device.Query(new AimStrip(strip, lifted, broughtIn, new(x + 3, y + 2), new(3, 2), previous));
        var mirrored = device.Query(new AimStrip(strip.Reflected(), lifted, broughtIn, new(-x - 3, y + 2), new(-3, 2), previous))
            .Reflected();
        Assert.Equal((aim.Index, aim.Landing, aim.TakesOut, aim.Moves), (mirrored.Index, mirrored.Landing, mirrored.TakesOut, mirrored.Moves));
        Assert.Equal(aim.Shifts, mirrored.Shifts);
        return aim;
    }

    public void Dispose() => device.Dispose();

    #endregion

    #region Actions - Along the strip

    [Theory]
    [InlineData("pinnedExtensions")]
    [InlineData("siteExtensions")]
    [InlineData("siteActions")]
    [InlineData("splitCards")]
    public void AnItemCarriedOverTheNextTakesItsPlaceInEitherReadingDirection(string named) {
        var strip = Strip(StripKind.All.Single(kind => kind.Name == named), 4);

        var aim = Aim(strip, lifted: 0, x: 172);

        Assert.Equal(1, aim.Index);
        Assert.True(aim.Moves);
        Assert.Equal([new StripShift(1, -50, 0)], aim.Shifts);
        Assert.Equal(strip.Slots[1], aim.Landing);
        Assert.False(Aim(strip, lifted: 1, x: 172).Moves);
    }

    /// A tile goes to the next line's cell under it, and a point beyond the
    /// last tile is the last one's.
    [Fact]
    public void ATileTakesTheCellUnderItAcrossLines() {
        LayoutFrame Cell(int place) => new(100 + (place % 3 * 50), 60 + (place / 3 * 30), 40, 20);
        var grid = new StripScene(StripKind.SiteExtensions, [.. Enumerable.Range(0, 5).Select(Cell)], new(100, 60, 140, 50), Reach: 0,
            ReadsRightToLeft: false);

        Assert.Equal(3, Aim(grid, lifted: 0, x: 110, y: 95).Index);
        Assert.Equal(4, Aim(grid, lifted: 0, x: 230, y: 95).Index);
        Assert.Equal(0, Aim(grid, lifted: 3, x: 230, y: 50).Index);
    }

    /// A narrow card keeps the place it took from a wide one, though the wide
    /// one's middle now stands on the pointer's other side.
    [Fact]
    public void ACardIsPassedWhereTheRowShowsItNow() {
        var row = new StripScene(StripKind.SplitCards, [new(0, 0, 100, 500), new(110, 0, 300, 500)], new(0, 0, 410, 500), Reach: 0,
            ReadsRightToLeft: false);

        Assert.Equal(0, Aim(row, lifted: 0, x: 200).Index);
        Assert.Equal(1, Aim(row, lifted: 0, x: 270).Index);
        Assert.Equal(1, Aim(row, lifted: 0, x: 200, previous: 1).Index);
        Assert.Equal(new LayoutFrame(310, 0, 100, 500), Aim(row, lifted: 0, x: 270).Landing);
    }

    #endregion

    #region Actions - Off the strip

    /// An action let go off the row leaves it unless it is the last, and one
    /// brought from the list there changes nothing, on top already or not; any
    /// other strip keeps the item.
    [Fact]
    public void OnlyAnActionLeavesItsStripAndNeverTheLast() {
        var actions = SiteControlTopActions.Default.Actions;
        var strip = Strip(StripKind.SiteActions, actions.Count);

        Assert.True(Aim(strip, lifted: 1, x: 170, y: 91).TakesOut);
        Assert.Equal((null, false, false), Off(Aim(strip, lifted: null, x: 170, y: 91, broughtIn: true)));
        Assert.Equal((null, false, false), Off(Aim(strip, lifted: 1, x: 170, y: 91, broughtIn: true)));
        Assert.Equal(1, Aim(strip, lifted: 1, x: 170, y: 89).Index);
        Assert.Equal(0, Aim(strip, lifted: 1, x: 89).Index);
        Assert.Equal(1, Aim(Strip(StripKind.PinnedExtensions, 4), lifted: 0, x: 170, y: 900).Index);

        foreach (var action in actions.Skip(1)) device.Send(new RemoveSiteControlTopAction(action));
        var last = Aim(Strip(StripKind.SiteActions, SiteControlTopActions.MaximumCount), lifted: 0, x: 170, y: 91);
        Assert.Equal((null, false, false), Off(last));
        Assert.Equal(new LayoutFrame(100, 60, 40, 20), last.Landing);

        static (int?, bool, bool) Off(StripAim aim) => (aim.Index, aim.TakesOut, aim.Moves);
    }

    /// Over the editor's row, which shows its empty places too, an action
    /// lands no further than the one after the last, and never past the most
    /// the row takes.
    [Fact]
    public void AnActionBroughtInTakesThePlaceAfterTheLastWhileThereIsRoom() {
        var actions = SiteControlTopActions.Default.Actions;
        var strip = Strip(StripKind.SiteActions, SiteControlTopActions.MaximumCount);

        Assert.Equal(3, Aim(strip, lifted: null, x: 280, broughtIn: true).Index);
        foreach (var action in actions.Skip(1)) device.Send(new RemoveSiteControlTopAction(action));
        Assert.Equal(1, Aim(strip, lifted: null, x: 280, broughtIn: true).Index);
        Assert.Equal([new StripShift(0, 50, 0)], Aim(strip, lifted: null, x: 110, broughtIn: true).Shifts);
    }

    /// An action already on top moves when it is brought from the list, as its
    /// own tile would: the rest close up behind it and none is pushed out.
    [Fact]
    public void AnActionOnTopBroughtFromTheListMovesAsItsTileWould() {
        var strip = Strip(StripKind.SiteActions, SiteControlTopActions.Default.Actions.Count);

        var brought = Aim(strip, lifted: 0, x: 170, broughtIn: true);

        Assert.Equal((1, true), (brought.Index, brought.Moves));
        Assert.Equal([new StripShift(1, -50, 0)], brought.Shifts);
        Assert.Equal(Aim(strip, lifted: 0, x: 170).Shifts, brought.Shifts);
    }

    #endregion
}
