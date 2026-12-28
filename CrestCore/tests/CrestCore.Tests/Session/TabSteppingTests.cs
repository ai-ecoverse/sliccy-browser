using System.Text.Json.Nodes;

using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// Which tab Next and Previous Tab show and a swipe reaches, in the order a
/// window's sidebar shows its tabs.
public sealed class TabSteppingTests {
    /// A step goes from stop to stop and wraps at both ends, a split being one
    /// stop. A tab hidden in a collapsed folder or section steps from where it
    /// lives, and a Start Page from the ends.
    [Fact]
    public void AStepGoesFromStopToStopAndWraps() {
        var f = new OrderSpace();
        using var device = new TestDevice(f.Session);
        var window = device.Open(f.Space, (f.Space, f.P1));

        Assert.Equal([.. f.Stops[1..], f.P1], f.Stops.Select(_ => Step(AdjacentDirection.Next)!.Value));
        Assert.Equal(Enumerable.Reverse(f.Stops), f.Stops.Select(_ => Step(AdjacentDirection.Previous)!.Value));
        Assert.Equal((f.C1, f.C2), Around(f.B));
        Assert.Equal((f.C3, f.C5), Around(f.C4));
        Assert.Equal((f.P2, f.S2), Around(f.S1));
        Assert.Equal((f.C5, f.P1), Around(f.N));

        device.Send(new ExpandSavedTabs(device.Workspace, f.Space, IsExpanded: false));
        Assert.Equal((f.P2, f.C1), Around(f.S2));

        (Guid? Previous, Guid? Next) Around(Guid tab) => (StepFrom(tab, AdjacentDirection.Previous), StepFrom(tab, AdjacentDirection.Next));

        Guid? StepFrom(Guid tab, AdjacentDirection direction) {
            device.Send(new ShowTab(window, f.Space, tab));
            return Step(direction);
        }

        Guid? Step(AdjacentDirection direction) {
            device.Send(new ShowAdjacentTab(window, direction));
            return device.Tab(window, f.Space);
        }
    }

    /// A step stops on what a closed folder keeps under its row: every loaded
    /// tab in a folder, and in a group those the window showed since it closed.
    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void AStepStopsOnTheTabsAClosedFolderKeepsInTheSidebar(bool isGroup) {
        var f = new OrderSpace();
        var folders = f.Session["spaces"]![0]!["folders"]!.AsArray();
        folders[^1]!["isGroup"] = isGroup;
        using var device = new TestDevice(f.Session);
        var window = device.Open(f.Space, (f.Space, f.C3));

        Assert.Equal(f.C5, Step(AdjacentDirection.Next));
        device.ShowPage(window, f.Space, f.C4, PageSnapshot.Blank with { Url = "https://order.example/kept" });
        Assert.Equal(isGroup ? f.C3 : f.C4, Step(AdjacentDirection.Previous));

        device.Send(new ShowTab(window, f.Space, f.C4));
        Assert.Equal(f.C5, Step(AdjacentDirection.Next));
        Assert.Equal(f.C4, Step(AdjacentDirection.Previous));
        Assert.Equal(f.C3, Step(AdjacentDirection.Previous));

        // Closing a group anew keeps only what the window shows then.
        device.Send(new CollapseFolder(device.Workspace, f.Space, f.Shut, Collapsed: false));
        device.Send(new CollapseFolder(device.Workspace, f.Space, f.Shut, Collapsed: true));
        Assert.Equal(isGroup ? f.C5 : f.C4, Step(AdjacentDirection.Next));

        Guid? Step(AdjacentDirection direction) {
            device.Send(new ShowAdjacentTab(window, direction));
            return device.Tab(window, f.Space);
        }
    }

    /// Next Tab is available when the only other stop is a tab a closed folder
    /// keeps, and not while that tab has no page.
    [Fact]
    public void NextTabReachesATabOnlyAClosedFolderKeeps() {
        var f = new OrderSpace();
        var space = f.Session["spaces"]![0]!;
        space["tabs"] = new JsonArray([.. space["tabs"]!.AsArray().TakeLast(2).Select(tab => tab!.DeepClone())]);
        using var device = new TestDevice(f.Session);
        var window = device.Open(f.Space, (f.Space, f.C5));
        var next = new PerformCommand(BrowserCommand.NextTab, ContextFor(window));

        device.Send(next);
        Assert.Equal(f.C5, device.Tab(window, f.Space));
        device.ShowPage(window, f.Space, f.C4, PageSnapshot.Blank with { Url = "https://order.example/kept" });
        device.Send(next);
        Assert.Equal(f.C4, device.Tab(window, f.Space));
    }

    /// A tab a person chose away from its row brings the row into view, but
    /// only when the window comes to show it, and a click on the row never
    /// moves the list.
    [Fact]
    public void ATabReachedAwayFromItsRowBringsTheRowIntoView() {
        var f = new OrderSpace();
        using var device = new TestDevice(f.Session);
        var window = device.Open(f.Space, (f.Space, f.P1));

        Assert.Equal([new RevealSidebarTab(f.Space, f.P2)], Asked(new ShowAdjacentTab(window, AdjacentDirection.Next)));
        Assert.Equal([new RevealSidebarTab(f.Space, f.C1)], Asked(new RevealTab(window, f.Space, f.C1)));
        Assert.Empty(Asked(new RevealTab(window, f.Space, f.C1)));
        Assert.Empty(Asked(new ShowTab(window, f.Space, f.C2)));

        IReadOnlyList<PlatformAction> Asked(Intent intent) => PlatformActionsIn(device.Send(intent));
    }

    /// A swipe goes card by card through a split, enters one at its nearest
    /// card, and reaches nothing past either end.
    [Fact]
    public void ASwipeGoesFromCardToCardAndStopsAtTheEnds() {
        var f = new OrderSpace();
        using var device = new TestDevice(f.Session);
        var window = device.Open(f.Space, (f.Space, f.P1));

        Assert.Equal(new(null, f.P2), Around(f.P1));
        Assert.Equal(new(f.S2, f.A), Around(f.C1));
        Assert.Equal(new(f.C1, f.B), Around(f.A));
        Assert.Equal(new(f.A, f.C2), Around(f.B));
        Assert.Equal(new(f.B, f.C3), Around(f.C2));
        Assert.Equal(new(f.C3, null), Around(f.C5));
        Assert.Equal(new(f.C3, f.C5), Around(f.C4));
        Assert.Equal(new(null, f.P1), Around(f.N));

        SwipeNeighborTabs Around(Guid tab) {
            device.Send(new ShowTab(window, f.Space, tab));
            return device.Query(new SwipeNeighbors(window));
        }
    }
}
