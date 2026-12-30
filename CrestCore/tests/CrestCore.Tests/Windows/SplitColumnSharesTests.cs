using CrestCore.Contracts;

using Xunit;

namespace CrestCore.Tests;

/// The shares of a window its split's columns take: what a window may write,
/// and what each window keeps as the split changes.
public sealed class SplitColumnSharesTests {
    /// A stored list that is no longer a share for each column, after a tab
    /// joined or from a damaged file, gives every column the same width, and a
    /// window writes only shares that fill it.
    [Fact]
    public void SplitColumnSharesThatDoNotFillTheWindowAreReplacedOrRefused() {
        var group = Guid.NewGuid();
        Guid a = Guid.NewGuid(), b = Guid.NewGuid(), c = Guid.NewGuid();

        Assert.Equal([0.5, 0.5], new SplitColumnShares(group, [0.6, 0.25, 0.15]).Seeded(2));
        foreach (double[] stored in new double[][] { [0.0, 1.0], [-0.1, 1.1], [double.NaN, 0.5], [double.PositiveInfinity, 0.5] })
            Assert.Equal([0.5, 0.5], new SplitColumnShares(group, stored).Seeded(2));
        Assert.Equal([0.5, 0.5], new SplitColumnShares(group, [0.0, 0.4, 0.6]).Reordered([a, b, c], [a, c]).Shares);

        foreach (double[] sent in new double[][] {
            [], [0.2, 0.2, 0.2, 0.2, 0.2], [0.0, 0.5, 0.5], [-0.1, 0.6, 0.5], [1.2, 0.2], [double.NaN, 0.5], [double.PositiveInfinity, 0.5]
        })
            Assert.Null(SplitColumnShares.Accepted(sent));
        Assert.Equal([0.6, 0.4], SplitColumnShares.Accepted([0.6, 0.4])!);
    }

    /// Two windows on one Space keep separate column shares, stale
    /// `ExpectedMembers` refuses without writing, a title edit publishes no
    /// window change, and join, reorder and leave keep proportions in the
    /// same publication turn as the membership change on each shipping shell.
    [Theory]
    [InlineData("desktop")]
    [InlineData("mobile")]
    [InlineData("windows")]
    public void SplitColumnsKeepSeparateWindowSharesGuardExpectedMembersAndKeepProportions(string platformName) {
        var platform = DevicePlatform.Named(platformName);
        Assert.NotNull(platform);
        var f = new OrderSpace();
        using var device = new TestDevice(f.Session, platform: platform);
        var w1 = device.Open(f.Space, (f.Space, f.A));
        var w2 = device.Open(f.Space, (f.Space, f.A));
        var lone = device.Open(f.Space, (f.Space, f.C1));

        static ShownCards Cards(WindowState state, Guid space) => state.Cards.Single(card => card.SpaceId == space);
        static void AssertShares(double[] expected, IReadOnlyList<double> actual) {
            Assert.Equal(expected.Length, actual.Count);
            for (int index = 0; index < expected.Length; index++)
                Assert.Equal(expected[index], actual[index], precision: 12);
        }

        // Lone tab publishes empty shares; unresized split publishes equal shares.
        Assert.Empty(Cards(device.Shown(lone), f.Space).ColumnShares);
        AssertShares([0.5, 0.5], Cards(device.Shown(w1), f.Space).ColumnShares);
        AssertShares([0.5, 0.5], Cards(device.Shown(w2), f.Space).ColumnShares);

        // Two windows on the same Space keep separate shares.
        device.Send(new ResizeSplitColumns(w1, f.Split, [0.8, 0.2], [f.A, f.B]));
        device.Send(new ResizeSplitColumns(w2, f.Split, [0.3, 0.7], [f.A, f.B]));
        AssertShares([0.8, 0.2], Cards(device.Shown(w1), f.Space).ColumnShares);
        AssertShares([0.3, 0.7], Cards(device.Shown(w2), f.Space).ColumnShares);

        // A tab's title change publishes no WindowChanged.
        var renamed = device.Send(new RenameTab(device.Workspace, f.Space, f.A, "Renamed"));
        Assert.DoesNotContain(renamed, change => change is WindowChanged);

        // Stale ExpectedMembers (wrong order and same-count replacement) refuses and writes nothing.
        Assert.IsType<SelectionChanged>(Assert.Throws<Rejected>(() =>
            device.Send(new ResizeSplitColumns(w1, f.Split, [0.5, 0.5], [f.B, f.A]))).Rejection);
        Assert.IsType<SelectionChanged>(Assert.Throws<Rejected>(() =>
            device.Send(new ResizeSplitColumns(w1, f.Split, [0.5, 0.5], [f.A, f.C1]))).Rejection);
        AssertShares([0.8, 0.2], Cards(device.Shown(w1), f.Space).ColumnShares);

        // Join: C1 joins at index 1; both windows keep proportions in one WindowChanged turn.
        var joined = device.Send(new JoinSplit(device.Workspace, w1, f.Space, f.C1, f.A, Index: 1));
        var w1Joined = Assert.Single(joined.OfType<WindowChanged>(), change => change.Window.Id == w1).Window;
        var w2Joined = Assert.Single(joined.OfType<WindowChanged>(), change => change.Window.Id == w2).Window;
        Assert.Equal([f.A, f.C1, f.B], Cards(w1Joined, f.Space).TabIds);
        AssertShares([8.0 / 15, 1.0 / 3, 2.0 / 15], Cards(w1Joined, f.Space).ColumnShares);
        AssertShares([0.2, 1.0 / 3, 7.0 / 15], Cards(w2Joined, f.Space).ColumnShares);

        // Reorder: move B to index 0; each tab carries its share with it in one turn.
        var drop = new MoveSplitMember(device.Workspace, f.Space, f.B, Index: 0,
            ExpectedGroupId: f.Split, ExpectedMembers: [f.A, f.C1, f.B]);
        Assert.IsType<SelectionChanged>(Assert.Throws<Rejected>(() =>
            device.Send(drop with { ExpectedGroupId = Guid.NewGuid() })).Rejection);
        var moved = device.Send(drop);
        var w1Moved = Assert.Single(moved.OfType<WindowChanged>(), change => change.Window.Id == w1).Window;
        Assert.Equal([f.B, f.A, f.C1], Cards(w1Moved, f.Space).TabIds);
        AssertShares([2.0 / 15, 8.0 / 15, 1.0 / 3], Cards(w1Moved, f.Space).ColumnShares);
        // The first drop committed but its reply was missed. A second drag
        // based on the old order must not move B again.
        Assert.IsType<SelectionChanged>(Assert.Throws<Rejected>(() => device.Send(drop with { Index = 1 })).Rejection);
        Assert.Equal([f.B, f.A, f.C1], Cards(device.Shown(w1), f.Space).TabIds);
        var caughtUp = device.Query(new WindowCatchUp(device.Workspace, w1)).Changes;
        Assert.Equal(w1Moved, Assert.Single(caughtUp.OfType<WindowChanged>()).Window);
        Assert.Equal(device.Authority.Current, Assert.Single(caughtUp.OfType<WorkspaceOpened>()).Session);
        Assert.IsType<WindowNotOpen>(Assert.Throws<Rejected>(() => device.Query(new WindowCatchUp(Guid.NewGuid(), w1))).Rejection);

        // Leave: C1 leaves while w1 shows A; B and A keep their 1:4 ratio (0.2 / 0.8) in one turn.
        device.Send(new ShowTab(w1, f.Space, f.A));
        var left = device.Send(new LeaveSplit(device.Workspace, f.Space, f.C1));
        var w1Left = Assert.Single(left.OfType<WindowChanged>(), change => change.Window.Id == w1).Window;
        Assert.Equal([f.B, f.A], Cards(w1Left, f.Space).TabIds);
        AssertShares([0.2, 0.8], Cards(w1Left, f.Space).ColumnShares);

        // Dissolve: stored shares are removed and the lone tab publishes empty shares.
        var dissolved = device.Send(new DissolveSplit(device.Workspace, f.Space, f.Split));
        var w1Dissolved = Assert.Single(dissolved.OfType<WindowChanged>(), change => change.Window.Id == w1).Window;
        Assert.Empty(w1Dissolved.SplitColumnShares);
        Assert.Empty(Cards(w1Dissolved, f.Space).ColumnShares);
    }
}
