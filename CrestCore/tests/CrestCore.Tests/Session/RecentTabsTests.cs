using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Domain;

using Xunit;

using static CrestCore.Tests.PageFixtures;
using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// A window's recent tabs are the tabs it showed in the Space it shows and
/// those the person or their page opened behind them, the shown one first, a
/// split as one item, and the most recent tab commands follow them rather than
/// the Space's synced last-activated times.
public sealed class RecentTabsTests {
    #region Actions - Recent Tabs

    private static Guid[] RecentFocus(TestDevice device, Guid window) =>
        [.. device.Query(new RecentTabs(window)).Items.Select(item => item.FocusedTabId)];

    /// Shows each of `tabs` in `window` in turn, loading its page as showing
    /// it does, and loads the page of the tab shown before them too.
    private static void ShowAll(TestDevice device, Guid window, Guid space, params Guid[] tabs) {
        Load(device, window, space, device.Tab(window, space));
        foreach (var tab in tabs) {
            // Each tab is shown a moment after the last, as a person shows them.
            device.Clock.Now = device.Clock.Now.AddSeconds(1);
            device.Send(new ShowTab(window, space, tab));
            Load(device, window, space, tab);
        }
    }

    /// The list holds as many items as a window keeps with the shown one
    /// first, leaves a Start Page out unless it is the shown tab, and the two
    /// commands go to its second and last items.
    [Fact]
    public void RecentTabsHoldFiveItemsAndLeaveOutStartPagesUnlessShown() {
        var f = new OrderSpace();
        using var device = new TestDevice(f.Session);
        var window = device.Open(f.Space, (f.Space, f.C1));

        ShowAll(device, window, f.Space, f.C2, f.C3, f.N, f.C5, f.P1, f.P2);
        Assert.Equal(Window.RecentLimit, RecentFocus(device, window).Length);
        Assert.Equal([f.P2, f.P1, f.C5, f.C3, f.C2], RecentFocus(device, window));

        device.Send(new ShowMostRecentTab(window));
        Assert.Equal(f.P1, device.Tab(window, f.Space));
        Assert.Equal([f.P1, f.P2, f.C5, f.C3, f.C2], RecentFocus(device, window));
        device.Send(new ShowLeastRecentTab(window));
        Assert.Equal(f.C2, device.Tab(window, f.Space));

        device.Send(new ShowTab(window, f.Space, f.N));
        Assert.Equal([f.N, f.C2, f.P1, f.P2, f.C5], RecentFocus(device, window));
    }

    /// A window that has shown nothing else offers the Space's tab used last,
    /// passing over one another window shows, a split as a whole, and the
    /// command goes there.
    [Fact]
    public void AWindowThatShowedNothingElseOffersTheSpacesTabUsedLast() {
        var f = new OrderSpace();
        using var device = new TestDevice(f.Session);
        var other = device.Open(f.Space, (f.Space, f.C5));
        ShowAll(device, other, f.Space, f.C3, f.C5);
        var window = device.Open(f.Space, (f.Space, f.C1));
        Assert.Equal([f.C1, f.C3], RecentFocus(device, window));

        ShowAll(device, other, f.Space, f.B, f.A);
        Assert.Equal([f.C1, f.C5], RecentFocus(device, window));
        device.Send(new ShowMostRecentTab(window));
        Assert.Equal(f.C5, device.Tab(window, f.Space));
    }

    /// A locked Space lists none of its tabs to switch between, so neither
    /// the panel nor a quick jump reveals or shows them until it unlocks.
    [Fact]
    public void ALockedSpaceListsNoRecentTabsUntilItUnlocks() {
        var session = GuardedSession();
        var identity = Identity(session);
        // The fixture's one tab sits in a collapsed folder, so the window
        // opens on it rather than on the Space's fallback, which passes it.
        var tab = Guid.Parse(session["spaces"]![0]!["tabs"]![0]!["id"]!["rawValue"]!.GetValue<string>());
        using var device = new TestDevice(session);
        var window = device.Open(identity.Space, (identity.Space, tab));
        var shown = device.Tab(window, identity.Space);

        Assert.Empty(RecentFocus(device, window));
        Assert.Empty(Own(device.Send(new ShowMostRecentTab(window))));
        Assert.Equal(shown, device.Tab(window, identity.Space));

        Unlock(device.Send, device.Workspace, identity.Space);
        Assert.NotEmpty(RecentFocus(device, window));
    }

    /// A tab the person or their page opened behind the shown one counts as
    /// used when it opened, even before its page loads, so the most recent tab
    /// command walks such tabs, the latest first, and then returns to the page
    /// they were opened from, in a Space of its own and in a group alike. One
    /// software opened, or whose page went before anyone saw it, stays out.
    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void ATabOpenedBehindIsUsedWhenItOpens(bool hasSubSpace) {
        var f = new OrderSpace();
        using var device = new TestDevice(f.Session);
        if (hasSubSpace) device.Send(new JoinSpace(device.Workspace, f.Second, f.Space));
        var window = device.Open(f.Space, (f.Space, f.C1));
        var source = device.ShowPage(window, f.Space, f.C3, PageSnapshot.Blank);
        ShowAll(device, window, f.Space, f.C2, f.C3);
        var profile = device.Authority.Current.Space(f.Space)!.ProfileId;
        Guid Behind(bool asked = true) {
            var id = Guid.NewGuid();
            device.Send(new OpenTab(device.Workspace, window, f.Space, id, new TabContent($"https://behind.example/{id}",
                View: null, Title: null), TabPlacement.Current, AfterTabId: f.C3, Shows: false, asked ? TabOpening.Link : TabOpening.Beside));
            return id;
        }
        PageState Offered(Guid? from) => Assert.Single(device.Report(new PageOffered(Guid.NewGuid(), profile, from, window,
            SpaceId: null, "https://offered.example/", Foreground: false)).OfType<PageOpened>()).Page;
        Guid Jump() {
            device.Send(new ShowMostRecentTab(window));
            var shown = Assert.NotNull(device.Tab(window, f.Space));
            Load(device, window, f.Space, shown);
            return shown;
        }

        // An agent's tab and an extension's stay out; one the page's own menu opened counts.
        Load(device, window, f.Space, Behind(asked: false));
        Offered(from: null);
        Guid first = Behind(), second = Offered(source).TabId!.Value, third = Behind();
        Assert.Equal([f.C3, third, second, first, f.C2], RecentFocus(device, window));
        Assert.Equal([third, second, first, f.C3, first], [Jump(), Jump(), Jump(), Jump(), Jump()]);

        // Tabs shown after one opened count as used later, until the walk reaches it.
        ShowAll(device, window, f.Space, f.C3);
        Guid fourth = Behind(), fifth = Behind();
        ShowAll(device, window, f.Space, f.C2);
        Assert.Equal([f.C2, fifth, fourth, f.C3, first], RecentFocus(device, window));
        Assert.Equal([fifth, fourth, f.C3], [Jump(), Jump(), Jump()]);

        // One unloaded, or saved and put away from another window, before it was seen leaves the list.
        var unloaded = Offered(source);
        device.Send(new ReleasePage(unloaded.Id, KeepsState: true));
        var putAway = Behind();
        device.Send(new MoveTab(device.Workspace, f.Space, putAway, TabPlacement.Saved, FolderId: null, BeforeTabId: null, LeavesSplit: false));
        Assert.Equal([f.C3, putAway, fourth, fifth, f.C2], RecentFocus(device, window));
        device.Send(new CloseTab(device.Workspace, device.Open(f.Space, (f.Space, f.C5)), f.Space, putAway));
        Assert.Equal([f.C3, fourth, fifth, f.C2, first], RecentFocus(device, window));

        // Arriving in a Space uses the tab it shows, and software in a page an agent works in, out of sight, opens for no one.
        Guid sixth = Behind(), agents = Behind(asked: false), agent = Guid.NewGuid();
        var worked = device.ShowPage(window, f.Space, agents, PageSnapshot.Blank);
        foreach (var intent in new Intent[] { new SetAgents(true), new AllowAgentSpace(f.Space, true),
            new ApproveAgent(new ApprovedAgent(AgentTests.Claude, "claude")), new BeginAgentSession(agent, AgentTests.Claude, "claude"),
            new ClaimAgentTab(agent, agents) })
            device.Send(intent);
        device.Send(new ShowSpace(window, f.Second));
        Load(device, window, f.Second, f.SecondTab);
        device.Send(new ShowSpace(window, f.Space));
        Offered(worked);
        ShowAll(device, window, f.Space, f.C5);
        Guid[] visited = hasSubSpace ? [f.SecondTab] : [];
        Assert.Equal([f.C5, f.C3, .. visited, sixth], RecentFocus(device, window)[..(3 + visited.Length)]);

        // A window that copies this one never used the tabs it shows out of sight.
        ShowAll(device, window, f.Space, f.C2);
        var copy = Guid.NewGuid();
        device.Send(new OpenWindow(copy, device.Workspace, Saved: false, window, ShowingSpaceId: null, [], RestoresTabs: true));
        Assert.NotEqual(f.SecondTab, RecentFocus(device, copy)[1]);
    }

    /// Each window keeps its own list, whatever the other showed more recently.
    [Fact]
    public void EachWindowKeepsItsOwnRecentTabs() {
        var f = new OrderSpace();
        using var device = new TestDevice(f.Session);
        var first = device.Open(f.Space, (f.Space, f.C1));
        var second = device.Open(f.Space, (f.Space, f.C5));

        ShowAll(device, first, f.Space, f.C2);
        ShowAll(device, second, f.Space, f.C3);
        Assert.Equal([f.C2, f.C1], RecentFocus(device, first));
        Assert.Equal([f.C3, f.C5], RecentFocus(device, second));
        device.Send(new ShowMostRecentTab(second));
        Assert.Equal(f.C5, device.Tab(second, f.Space));
        Assert.Equal(f.C2, device.Tab(first, f.Space));
    }

    /// A tab moved to another window leaves the first window's recent tabs
    /// at once, even while that window still shows it, and returns to them
    /// when the window shows it again; the other window lists it once shown.
    [Fact]
    public void ATabMovedToAnotherWindowLeavesTheFirstWindowsRecentTabs() {
        var f = new OrderSpace();
        using var device = new TestDevice(f.Session);
        var first = device.Open(f.Space, (f.Space, f.C1));
        var second = device.Open(f.Space, (f.Space, f.C5));
        ShowAll(device, second, f.Space);

        ShowAll(device, first, f.Space, f.C2, f.C3);
        device.Send(new MoveTabToWindow(device.Workspace, first, f.Space, f.C2, second));
        Assert.Equal([f.C3, f.C1], RecentFocus(device, first));
        Assert.Equal([f.C2, f.C5], RecentFocus(device, second));

        // The first window still shows the moved tab it was on, then drops it.
        device.Send(new MoveTabToWindow(device.Workspace, first, f.Space, f.C3, second));
        Assert.Equal([f.C3, f.C1], RecentFocus(device, first));
        device.Send(new ShowTab(first, f.Space, f.C1));
        var afterwards = RecentFocus(device, first);
        Assert.Equal(f.C1, afterwards[0]);
        Assert.DoesNotContain(f.C2, afterwards);
        Assert.DoesNotContain(f.C3, afterwards);
        device.Send(new ShowTab(first, f.Space, f.C3));
        Assert.Equal([f.C3, f.C1], RecentFocus(device, first));
    }

    #endregion
}
