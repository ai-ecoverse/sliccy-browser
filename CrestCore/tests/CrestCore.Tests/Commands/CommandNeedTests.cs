using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// What a window says its commands can't do, one test for each thing it
/// counts: a command that would do nothing is unavailable, and comes back
/// once it would do something.
public sealed class CommandNeedTests {
    [Fact]
    public void SteppingAndNumbersNeedATabToReach() {
        using var host = new Host(SavedSession().Document["session"]!);
        BrowserCommand[] steps = [BrowserCommand.NextTab, BrowserCommand.PreviousTab];
        BrowserCommand[] numbers = [BrowserCommand.SelectTab1, BrowserCommand.SelectTab2];
        Assert.True(host.Lacks([.. steps, .. numbers]));

        // The saved tab waits in a closed folder. A step reaches it while its page is loaded, which a window's state
        // doesn't follow, and a number never does.
        host.Device.Send(new ShowTab(host.Window, host.Space, host.OpenTab()));
        Assert.True(host.Has(steps));
        Assert.True(host.Lacks(numbers));

        host.OpenTab();
        Assert.True(host.Has([.. steps, .. numbers]));
        Assert.True(host.Lacks(BrowserCommand.SelectTab3));
    }

    [Fact]
    public void RecentTabsNeedAnotherTabWithAPage() {
        using var host = new Host(SavedSession().Document["session"]!);
        BrowserCommand[] recent = [BrowserCommand.MostRecentTab, BrowserCommand.MostRecentTabBackward];
        Assert.True(host.Lacks(recent));

        host.OpenTab();
        Assert.True(host.Has(recent));
    }

    [Fact]
    public void GoingToASpaceNeedsAnotherSpace() {
        BrowserCommand[] going = [BrowserCommand.NextSpace, BrowserCommand.PreviousSpace, BrowserCommand.SelectSpace1, BrowserCommand.SelectSpace2];
        using var alone = new Host(SavedSession().Document["session"]!);
        Assert.True(alone.Lacks(going));

        using var two = new Host(TwoSpaceSession());
        Assert.True(two.Has(going));
    }

    [Fact]
    public void ClearingNeedsAnOpenTabItWouldTake() {
        using var host = new Host(SavedSession().Document["session"]!);
        // The one tab is saved, and clearing leaves saved tabs alone.
        Assert.True(host.Lacks(BrowserCommand.ClearOtherTabs, BrowserCommand.ClearAllTabs));

        var open = host.OpenTab();
        Assert.True(host.Has(BrowserCommand.ClearOtherTabs, BrowserCommand.ClearAllTabs));

        host.Device.Send(new ShowTab(host.Window, host.Space, open));
        Assert.True(host.Lacks(BrowserCommand.ClearOtherTabs));
        Assert.True(host.Has(BrowserCommand.ClearAllTabs));
    }

    /// A window over the first Space of a session, showing its first tab.
    private sealed class Host : IDisposable {
        internal TestDevice Device { get; }
        internal Guid Space { get; }
        internal Guid Window { get; }

        internal Host(JsonNode session) {
            Device = new(session);
            Space = SpaceId(session["spaces"]![0]!);
            Window = Device.Open(Space, (Space, TabId(session["spaces"]![0]!, 0)));
        }

        internal Guid OpenTab() {
            var tab = Guid.NewGuid();
            Device.Send(new OpenTab(Device.Workspace, Window, Space, tab, new TabContent("https://next.example/", null, "Next"),
                TabPlacement.Current, AfterTabId: null, Shows: false, TabOpening.Beside));
            return tab;
        }

        internal bool Lacks(params BrowserCommand[] commands) => commands.All(Device.Shown(Window).UnavailableCommands.Contains);

        internal bool Has(params BrowserCommand[] commands) => !commands.Any(Device.Shown(Window).UnavailableCommands.Contains);

        public void Dispose() => Device.Dispose();
    }
}
