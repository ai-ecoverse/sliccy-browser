using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.PageFixtures;
using static CrestCore.Tests.SessionFixtures;
using static CrestCore.Tests.SetupFixtures;

namespace CrestCore.Tests;

/// Opening, closing, deleting, clearing, copying and moving tabs: where a tab
/// lands, what its section refuses, what closing keeps, and which tab a window
/// shows afterwards.
public sealed class TabLifecycleIntentTests {
    [Fact]
    public void ClosingArchivesAnOpenTabAndPutsASavedTabsPageAwayReturningTheWindowToItsPreviousTab() {
        using var device = new TestDevice(MaximalDocument());
        var core = device.Authority;
        TestGrants.UnlockGuarded(device.Send, device.Workspace, core.Current);
        var space = core.Current.Spaces[0];
        Guid Id(string value) => Guid.Parse(value);
        Guid left = Id("428CAA9C-9A7A-4386-B120-F6096032C167"), right = Id("942AC076-B0D8-454B-9EEB-3791E6113F77"),
            article = Id("B61250D4-3D4E-4DD6-8871-0BB326669142"), start = Id("056F15C0-13CE-4ED0-B9FE-DD4A9D05A56D");
        var window = device.Open(space.Id);
        foreach (var tab in new[] { start, right, article }) device.Send(new ShowTab(window, space.Id, tab));
        Load(device, window, space.Id, right);

        // A saved tab keeps its place, and its page returns to its saved
        // address when the app's preferences say so. The window that asked
        // lets the tab's page go, keeping nothing of it, and goes back to the
        // tab it showed before, whose page is loaded.
        var putAway = device.Send(new CloseTab(device.Workspace, window, space.Id, article)).OfType<TabPagePutAway>();
        var kept = core.Current.Spaces[0].Tabs.Single(tab => tab.Id == article);
        Assert.Equal((TabPlacement.Saved, "https://news.example/article"), (kept.Placement, kept.Url));
        Assert.Equal(right, device.Tab(window, space.Id));
        Assert.Equal([new TabPagePutAway(device.Workspace, window, space.Id, article, KeepsState: false)], putAway);

        // An open tab is archived, and the window goes back to the tab it
        // showed before; no page is put away.
        Assert.Empty(device.Send(new CloseTab(device.Workspace, window, space.Id, right)).OfType<TabPagePutAway>());
        Assert.DoesNotContain(core.Current.Spaces[0].Tabs, tab => tab.Id == right);
        var archived = core.Current.Spaces[0].ArchivedTabs[^1];
        Assert.Equal((right, ArchiveReason.Closed), (archived.Tab.Id, archived.Reason));
        Assert.Null(archived.Tab.SplitGroupId);
        Assert.Equal(start, device.Tab(window, space.Id));
        // Its split partner is left on its own, so the split and its name go.
        Assert.Null(core.Current.Spaces[0].Tabs.Single(tab => tab.Id == left).SplitGroupId);
        Assert.Empty(core.Current.Spaces[0].SplitGroups);
    }

    [Fact]
    public void ClosingATabGoesBackThroughTheLoadedTabsTheWindowShowedAndNeverLoadsOne() {
        var fixture = new BatchSpace();
        using var device = new TestDevice(fixture.Session);
        var window = device.Open(fixture.Space, (fixture.Space, fixture.Open));
        void Show(Guid tab, bool loads = true) {
            device.Send(new ShowTab(window, fixture.Space, tab));
            if (loads) Load(device, window, fixture.Space, tab);
        }
        void Close(Guid tab, Guid? returning = null) =>
            device.Send(new CloseTab(device.Workspace, window, fixture.Space, tab, returning));
        Guid? Shown() => device.Tab(window, fixture.Space);

        // A window with no other loaded tab to go back to, as after a
        // relaunch, shows none rather than the tab beside the closed one,
        // whose page is not loaded.
        Load(device, window, fixture.Space, fixture.Open);
        Close(fixture.Open);
        Assert.Null(Shown());

        // A card of a split with nothing to go back to turns to the other
        // card on screen beside it, and closing that shows none.
        Show(fixture.Left);
        Load(device, window, fixture.Space, fixture.Right);
        Close(fixture.Left);
        Assert.Equal(fixture.Right, Shown());
        Close(fixture.Right);
        Assert.Null(Shown());

        // It goes back through the tabs it showed, newest first, passing over
        // one whose page is no longer loaded, and so does a tab going back
        // past its first page to an opener whose page is not loaded.
        Show(fixture.Pinned);
        Show(fixture.Saved, loads: false);
        Show(fixture.Last);
        Close(fixture.Last);
        Assert.Equal(fixture.Pinned, Shown());
        Show(fixture.Filed);
        Close(fixture.Filed, returning: fixture.Saved);
        Assert.Equal(fixture.Pinned, Shown());

        // Of the tabs a page opened behind it, closing it shows the nearest
        // whose page is loaded, and closing that goes back past the rest.
        Guid Opened() {
            var id = Guid.NewGuid();
            device.Send(new OpenTab(device.Workspace, window, fixture.Space, id, new TabContent($"https://links.example/{id}",
                View: null, Title: null), TabPlacement.Current, AfterTabId: null, Shows: true, TabOpening.Link));
            return id;
        }
        Guid Behind(Guid opener, bool loads = true) {
            var id = Guid.NewGuid();
            device.Send(new OpenTab(device.Workspace, window, fixture.Space, id, new TabContent($"https://behind.example/{id}",
                View: null, Title: null), TabPlacement.Current, AfterTabId: opener, Shows: false, TabOpening.Link));
            if (loads) Load(device, window, fixture.Space, id);
            return id;
        }
        var links = Opened();
        Load(device, window, fixture.Space, links);
        Behind(links, loads: false);
        var read = Behind(links);
        Close(links);
        Assert.Equal(read, Shown());
        Close(read);
        Assert.Equal(fixture.Pinned, Shown());

        // One of them read after their opener's page went still walks the
        // others before going back past the opener.
        var source = Opened();
        var sourcePage = device.ShowPage(window, fixture.Space, source, PageSnapshot.Blank);
        Guid first = Behind(source), second = Behind(source);
        Show(first);
        device.Send(new ReleasePage(sourcePage, KeepsState: false));
        Close(first);
        Assert.Equal(second, Shown());
        Close(second);
        Assert.Equal(fixture.Pinned, Shown());

        // Where windows keep their own pages, a tab loaded only in another
        // window would load in this one, so it is passed over too.
        var separate = new BatchSpace();
        using var own = new TestDevice(separate.Session, WorkspaceKind.Private);
        Guid here = own.Open(separate.Space, (separate.Space, separate.Open)),
            there = own.Open(separate.Space, (separate.Space, separate.Open));
        own.Send(new ShowTab(here, separate.Space, separate.Pinned));
        Load(own, here, separate.Space, separate.Pinned);
        own.Send(new ShowTab(here, separate.Space, separate.Saved));
        Load(own, there, separate.Space, separate.Saved);
        own.Send(new ShowTab(here, separate.Space, separate.Last));
        Load(own, here, separate.Space, separate.Last);
        own.Send(new CloseTab(own.Workspace, here, separate.Space, separate.Last));
        Assert.Equal(separate.Pinned, own.Tab(here, separate.Space));
    }

    [Fact]
    public void CombiningTwoTabsClearsThePicksAndClosingTheFocusedCardKeepsTheOtherOnScreen() {
        var fixture = new BatchSpace();
        using var device = new TestDevice(fixture.Session, platform: DevicePlatform.Windows);
        var window = device.Open(fixture.Space, (fixture.Space, fixture.Open), (fixture.Other, fixture.Resident));
        device.Send(new LeaveSplit(device.Workspace, fixture.Space, fixture.Right));
        Load(device, window, fixture.Space, fixture.Open);
        Load(device, window, fixture.Space, fixture.Left);
        Load(device, window, fixture.Space, fixture.Right);

        const int revision = 7;
        var menu = device.Query(new SelectionContextMenu(device.Workspace, window, fixture.Space,
            [fixture.Left, fixture.Right], []));
        var combine = menu.Rows.OfType<MenuActionRow>().Single(row =>
            row.Choice is SelectionMenuChoice choice && choice.Action == SelectionMenuAction.CombineInSplitView);
        Assert.True(combine.IsEnabled);
        var context = new CommandContext(window, PageId: null, InterfaceLayoutDirection.LeftToRight, SelectionRevision: revision);
        var changes = device.Send(new ChooseMenuEntry(combine.Choice, context));
        Assert.Equal(fixture.Right, device.Tab(window, fixture.Space));

        device.Send(new CloseTab(device.Workspace, window, fixture.Space, fixture.Right));
        Assert.Equal(fixture.Left, device.Tab(window, fixture.Space));
        Assert.Null(device.Authority.Current.Spaces[0].Tabs.Single(tab => tab.Id == fixture.Left).SplitGroupId);
        Assert.Contains(new PlatformActionRequested(window, new ClearSidebarSelection(fixture.Space, revision)), changes);

        device.Send(new CloseTab(device.Workspace, window, fixture.Space, fixture.Left));
        Assert.Equal(fixture.Open, device.Tab(window, fixture.Space));
        Assert.Equal(fixture.Resident, device.Tab(window, fixture.Other));
    }

    [Fact]
    public void PuttingAPageAwayNeverShowsATabTheWindowWouldHaveToLoad() {
        var fixture = new BatchSpace();
        using var device = new TestDevice(fixture.Session);

        // A window that has shown nothing else, as after a relaunch, shows no
        // tab once the pinned tab's page is put away, rather than the tab
        // beside it, whose page is not loaded.
        var window = device.Open(fixture.Space, (fixture.Space, fixture.Pinned));
        Load(device, window, fixture.Space, fixture.Pinned);
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, fixture.Pinned));
        Assert.Null(device.Tab(window, fixture.Space));

        // Nor does it go back to the tab it showed before while that tab's
        // page is not loaded, however its page was put away.
        device.Send(new ShowTab(window, fixture.Space, fixture.Open));
        device.Send(new ShowTab(window, fixture.Space, fixture.Pinned));
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, fixture.Pinned));
        Assert.Null(device.Tab(window, fixture.Space));
        device.Send(new ShowTab(window, fixture.Space, fixture.Open));
        device.Send(new ShowTab(window, fixture.Space, fixture.Saved));
        device.Send(new PutAwayTabs(device.Workspace, window, fixture.Space, [fixture.Saved, fixture.Pinned]));
        Assert.Null(device.Tab(window, fixture.Space));

        // A tab whose page is loaded, it goes back to, past one shown since
        // whose page is not.
        Load(device, window, fixture.Space, fixture.Last);
        device.Send(new ShowTab(window, fixture.Space, fixture.Last));
        device.Send(new ShowTab(window, fixture.Space, fixture.Pinned));
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, fixture.Pinned));
        Assert.Equal(fixture.Last, device.Tab(window, fixture.Space));
        device.Send(new ShowTab(window, fixture.Space, fixture.Open));
        device.Send(new ShowTab(window, fixture.Space, fixture.Pinned));
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, fixture.Pinned));
        Assert.Equal(fixture.Last, device.Tab(window, fixture.Space));
    }

    [Fact]
    public void PuttingAPageAwayShowsTheTabsItOpenedBehindItFirst() {
        var fixture = new BatchSpace();
        using var device = new TestDevice(fixture.Session);
        var window = device.Open(fixture.Space, (fixture.Space, fixture.Last));
        Guid Behind(bool loads = true) {
            var id = Guid.NewGuid();
            device.Send(new OpenTab(device.Workspace, window, fixture.Space, id, new TabContent($"https://behind.example/{id}",
                View: null, Title: null), TabPlacement.Current, AfterTabId: fixture.Pinned, Shows: false, TabOpening.Link));
            if (loads) Load(device, window, fixture.Space, id);
            return id;
        }
        Load(device, window, fixture.Space, fixture.Last);
        Load(device, window, fixture.Space, fixture.Pinned);

        // Two links opened behind a pinned page, at the top of the open tabs:
        // putting its page away shows the nearer, closing that shows the
        // other, and closing the other goes back to the tab shown before.
        device.Send(new ShowTab(window, fixture.Space, fixture.Pinned));
        Guid first = Behind(), second = Behind();
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, fixture.Pinned));
        Assert.Equal(second, device.Tab(window, fixture.Space));
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, second));
        Assert.Equal(first, device.Tab(window, fixture.Space));
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, first));
        Assert.Equal(fixture.Last, device.Tab(window, fixture.Space));

        // It never shows one whose page it would have to load, and once the
        // window has shown the rest it goes back.
        device.Send(new ShowTab(window, fixture.Space, fixture.Pinned));
        var read = Behind();
        Behind(loads: false);
        device.Send(new ShowTab(window, fixture.Space, read));
        device.Send(new ShowTab(window, fixture.Space, fixture.Last));
        device.Send(new ShowTab(window, fixture.Space, fixture.Pinned));
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, fixture.Pinned));
        Assert.Equal(fixture.Last, device.Tab(window, fixture.Space));
    }

    [Fact]
    public void ClosingATabOpenedBehindWalksTheTabsOpenedWithItBeforeReturning() {
        var fixture = new BatchSpace();
        using var device = new TestDevice(fixture.Session);
        var window = device.Open(fixture.Space, (fixture.Space, fixture.Open));
        Guid Behind() {
            var id = Guid.NewGuid();
            device.Send(new OpenTab(device.Workspace, window, fixture.Space, id, new TabContent($"https://behind.example/{id}",
                View: null, Title: null), TabPlacement.Current, AfterTabId: fixture.Pinned, Shows: false, TabOpening.Link));
            Load(device, window, fixture.Space, id);
            return id;
        }

        // Three links opened behind the pinned tab, then the first one read:
        // closing walks to the next one the window has not shown, then the
        // last, and only then back to the pinned tab.
        device.Send(new ShowTab(window, fixture.Space, fixture.Pinned));
        Load(device, window, fixture.Space, fixture.Pinned);
        Guid first = Behind(), second = Behind(), third = Behind();
        device.Send(new ShowTab(window, fixture.Space, first));
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, first));
        Assert.Equal(second, device.Tab(window, fixture.Space));
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, second));
        Assert.Equal(third, device.Tab(window, fixture.Space));
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, third));
        Assert.Equal(fixture.Pinned, device.Tab(window, fixture.Space));

        // One shown after another goes back to the one shown before.
        Guid left = Behind(), right = Behind();
        device.Send(new ShowTab(window, fixture.Space, left));
        device.Send(new ShowTab(window, fixture.Space, right));
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, right));
        Assert.Equal(left, device.Tab(window, fixture.Space));

        // A tab the window showed as the other side of a split was on screen,
        // even once it leaves the split, so closing returns to the pinned tab.
        device.Send(new ShowTab(window, fixture.Space, fixture.Pinned));
        Guid shownSide = Behind(), otherSide = Behind(), last = Behind();
        device.Send(new JoinSplit(device.Workspace, device.Open(fixture.Space), fixture.Space, otherSide, shownSide, null));
        device.Send(new ShowTab(window, fixture.Space, shownSide));
        device.Send(new ShowTab(window, fixture.Space, fixture.Pinned));
        device.Send(new LeaveSplit(device.Workspace, fixture.Space, otherSide));
        device.Send(new ShowTab(window, fixture.Space, last));
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, last));
        Assert.Equal(fixture.Pinned, device.Tab(window, fixture.Space));
    }

    /// While tabs open after the current tab, links opened behind a page keep
    /// the order they were clicked in, after the ones its window has not shown
    /// yet, one from a tab in a folder leaves the folder in place once that
    /// tab closes, and New Tab brings the Space's unused Start Page along,
    /// except out of a folder, which would go with its last tab.
    [Fact]
    public void TabsOpenedAfterTheCurrentTabKeepTheirOrderAndMoveNoFolder() {
        var fixture = new BatchSpace();
        using var device = new TestDevice(fixture.Session);
        var window = device.Open(fixture.Space, (fixture.Space, fixture.Open));
        device.Send(new SetAppPreferences(device.Workspace, AppPreferences.Default with { NewTabPosition = NewTabPosition.AfterCurrent }));
        Guid Opened(Guid from, bool shows = false) {
            var id = Guid.NewGuid();
            device.Send(new OpenTab(device.Workspace, window, fixture.Space, id, new TabContent($"https://link.example/{id}",
                View: null, Title: null), TabPlacement.Current, AfterTabId: from, Shows: shows, TabOpening.Link));
            return id;
        }
        void Show(Guid tab) => device.Send(new ShowTab(window, fixture.Space, tab));
        void NewTab(Guid id) => device.Send(new ShowStartPage(device.Workspace, window, fixture.Space, id, OutsideSplits: false,
            PlacesAsNewTab: true));
        Guid[] Row() => [.. device.Authority.Current.Spaces[0].Tabs.Where(tab => tab.Placement == TabPlacement.Current).Select(tab => tab.Id)];

        // One read in front of them stays next to the page; one the window has
        // shown no longer holds the next one back.
        Guid first = Opened(fixture.Open), second = Opened(fixture.Open), front = Opened(fixture.Open, shows: true);
        Show(fixture.Open);
        var third = Opened(fixture.Open);
        Assert.Equal([fixture.Open, front, first, second, third, fixture.Left, fixture.Right, fixture.Last, fixture.Filed], Row());
        foreach (var read in new[] { first, second, third, fixture.Open }) Show(read);
        var fourth = Opened(fixture.Open);
        Assert.Equal([fixture.Open, fourth, front, first, second, third], Row().Take(6));

        // Either side of a split opens after the whole split, in one order.
        Show(fixture.Left);
        Guid left = Opened(fixture.Left), right = Opened(fixture.Right);
        Assert.Equal([fixture.Left, fixture.Right, left, right, fixture.Last, fixture.Filed], Row().Skip(6));

        // The unused Start Page follows the tab New Tab is opened from.
        var start = Guid.NewGuid();
        Show(fixture.Last);
        NewTab(start);
        Assert.Equal(Array.IndexOf(Row(), fixture.Last) + 1, Array.IndexOf(Row(), start));
        Show(fixture.Left);
        NewTab(Guid.NewGuid());
        Assert.Equal(start, device.Tab(window, fixture.Space));
        Assert.Equal([fixture.Left, fixture.Right, start, left, right, fixture.Last, fixture.Filed], Row().Skip(6));

        // A folder sits where its first tab does, so a tab opened from that
        // one goes after everything the folder holds.
        var filed = Guid.NewGuid();
        device.Send(new OpenTab(device.Workspace, window, fixture.Space, filed, new TabContent("https://filed.example/", View: null,
            Title: null), TabPlacement.Current, AfterTabId: null, Shows: false, TabOpening.Beside));
        device.Send(new MoveTab(device.Workspace, fixture.Space, filed, TabPlacement.Current, fixture.OpenFolder, null, LeavesSplit: false));
        Show(fixture.Filed);
        var outside = Opened(fixture.Filed);
        Assert.Equal([fixture.Filed, filed, outside], Row().TakeLast(3));

        // A Start Page alone in its folder stays there, and the folder with it.
        device.Send(new MoveTab(device.Workspace, fixture.Space, start, TabPlacement.Current, fixture.OpenFolder, null, LeavesSplit: false));
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, filed));
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, fixture.Filed));
        Show(fixture.Last);
        var fresh = Guid.NewGuid();
        NewTab(fresh);
        Assert.Equal(fresh, device.Tab(window, fixture.Space));
        Assert.Equal(Array.IndexOf(Row(), fixture.Last) + 1, Array.IndexOf(Row(), fresh));
        Assert.Contains(device.Authority.Current.Spaces[0].Folders, folder => folder.Id == fixture.OpenFolder);

        // Links a rule sends behind to a Space the window has not shown yet
        // keep their order too, after the tab it would show there.
        Guid[] routed = [.. Enumerable.Range(0, 3).Select(_ => Guid.NewGuid())];
        foreach (var id in routed)
            device.Send(new OpenTab(device.Workspace, window, fixture.Other, id, new TabContent($"https://routed.example/{id}",
                View: null, Title: null), TabPlacement.Current, AfterTabId: null, Shows: false, TabOpening.Link));
        Assert.Equal([fixture.Resident, .. routed], device.Authority.Current.Spaces[1].Tabs.Select(tab => tab.Id));
    }

    /// While new tabs open at an end of the list, New Tab brings the Space's
    /// unused Start Page to that end from where later tabs left it, also when
    /// the window shows it already. One in a folder new tabs don't open in
    /// stays there, and a new one opens at that end.
    [Theory]
    [InlineData("top")]
    [InlineData("bottom")]
    public void NewTabBringsTheUnusedStartPageToTheEndNewTabsOpenAt(string end) {
        var fixture = new BatchSpace();
        using var device = new TestDevice(fixture.Session);
        var window = device.Open(fixture.Space, (fixture.Space, fixture.Open));
        var position = NewTabPosition.Named(end)!;
        device.Send(new SetAppPreferences(device.Workspace, AppPreferences.Default with { NewTabPosition = position }));
        void NewTab(Guid id) => device.Send(new ShowStartPage(device.Workspace, window, fixture.Space, id, OutsideSplits: false,
            PlacesAsNewTab: true));
        void FollowLink(bool shows) => device.Send(new OpenTab(device.Workspace, window, fixture.Space, Guid.NewGuid(),
            new TabContent("https://link.example/", View: null, Title: null), TabPlacement.Current, AfterTabId: null, shows, TabOpening.Link));
        Guid[] Row() => [.. device.Authority.Current.Spaces[0].Tabs.Where(tab => tab.Placement == TabPlacement.Current).Select(tab => tab.Id)];
        Guid AtEnd() => position == NewTabPosition.Top ? Row()[0] : Row()[^1];

        var start = Guid.NewGuid();
        NewTab(start);
        foreach (var leaves in new[] { true, false }) {
            FollowLink(shows: leaves);
            Assert.NotEqual(start, AtEnd());
            NewTab(Guid.NewGuid());
            Assert.Equal(start, device.Tab(window, fixture.Space));
            Assert.Equal(start, AtEnd());
        }

        device.Send(new MoveTab(device.Workspace, fixture.Space, start, TabPlacement.Current, fixture.OpenFolder, null, LeavesSplit: false));
        device.Send(new ShowTab(window, fixture.Space, fixture.Last));
        var fresh = Guid.NewGuid();
        NewTab(fresh);
        Assert.Equal(fresh, device.Tab(window, fixture.Space));
        Assert.Equal(fresh, AtEnd());
        Assert.Equal(fixture.OpenFolder, device.Authority.Current.Spaces[0].Tabs.Single(tab => tab.Id == start).FolderId);
    }

    /// Copies of several selected tabs go to the end of the open tabs, or,
    /// while new tabs open after the current tab, each after its own source: a
    /// split's together after the whole split, those of a folder's tabs in the
    /// folder when new tabs open there, and those of tabs outside the open tabs
    /// at the top, all in the sidebar's order.
    [Fact]
    public void CopiesOfSelectedTabsFollowTheirSourcesOnlyWhileNewTabsOpenAfterTheCurrentTab() {
        var fixture = new BatchSpace();
        Guid[] selected = [fixture.Pinned, fixture.Saved, fixture.Open, fixture.Left, fixture.Right, fixture.Filed];
        (Guid[] Row, Guid[] Copies, SpaceState Space) Duplicated(NewTabPosition position) {
            using var device = new TestDevice(fixture.Session);
            var window = device.Open(fixture.Space, (fixture.Space, fixture.Open));
            device.Send(new SetAppPreferences(device.Workspace,
                AppPreferences.Default with { NewTabPosition = position, NewTabsJoinFolder = true }));
            var changes = device.Send(new DuplicateTabs(device.Workspace, window, fixture.Space, new TabSelection(selected, [], selected)));
            var copies = changes.OfType<TabCopied>().ToDictionary(copy => copy.SourceTabId, copy => copy.CopyTabId);
            var space = device.Authority.Current.Spaces[0];
            return ([.. space.Tabs.Where(tab => tab.Placement == TabPlacement.Current).Select(tab => tab.Id)],
                [.. selected.Select(source => copies[source])], space);
        }

        var (row, copy, _) = Duplicated(NewTabPosition.Top);
        Assert.Equal([fixture.Open, fixture.Left, fixture.Right, fixture.Last, fixture.Filed, .. copy], row);

        (row, copy, var space) = Duplicated(NewTabPosition.AfterCurrent);
        Assert.Equal([copy[0], copy[1], fixture.Open, copy[2], fixture.Left, fixture.Right, copy[3], copy[4], fixture.Last,
            fixture.Filed, copy[5]], row);
        TabState Held(Guid id) => space.Tabs.Single(tab => tab.Id == id);
        Assert.Equal(fixture.OpenFolder, Held(copy[5]).FolderId);
        Assert.NotNull(Held(copy[3]).SplitGroupId);
        Assert.Equal(Held(copy[3]).SplitGroupId, Held(copy[4]).SplitGroupId);
        Assert.NotEqual(fixture.Split, Held(copy[3]).SplitGroupId);
    }

    [Fact]
    public void ClosingATabThatOpenedTabsBehindItShowsTheNearestOfThemFirst() {
        var fixture = new BatchSpace();
        using var device = new TestDevice(fixture.Session);
        var window = device.Open(fixture.Space, (fixture.Space, fixture.Open));
        Guid Behind() {
            var id = Guid.NewGuid();
            device.Send(new OpenTab(device.Workspace, window, fixture.Space, id, new TabContent($"https://behind.example/{id}",
                View: null, Title: null), TabPlacement.Current, AfterTabId: fixture.Last, Shows: false, TabOpening.Link));
            Load(device, window, fixture.Space, id);
            return id;
        }
        void Show(Guid tab) {
            device.Send(new ShowTab(window, fixture.Space, tab));
            Load(device, window, fixture.Space, tab);
        }

        // A page of links opens three of them behind it, at the top of the
        // open tabs, in a window with no earlier tab, as after a relaunch.
        // Closing it shows the nearest of them, and closing each walks the
        // rest; closing the last shows none, with no loaded tab to go back to.
        Guid a = Behind(), b = Behind(), c = Behind();
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, fixture.Open));
        Assert.Equal(a, device.Tab(window, fixture.Space));
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, a));
        Assert.Equal(b, device.Tab(window, fixture.Space));
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, b));
        Assert.Equal(c, device.Tab(window, fixture.Space));
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, c));
        Assert.Null(device.Tab(window, fixture.Space));

        // With a tab shown before, the walk returns there instead.
        Show(fixture.Pinned);
        Show(fixture.Last);
        Guid first = Behind(), second = Behind(), third = Behind();
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, fixture.Last));
        Assert.Equal(first, device.Tab(window, fixture.Space));
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, first));
        Assert.Equal(second, device.Tab(window, fixture.Space));
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, second));
        Assert.Equal(third, device.Tab(window, fixture.Space));
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, third));
        Assert.Equal(fixture.Pinned, device.Tab(window, fixture.Space));

        // Once the window has shown each of them, closing it goes back.
        Show(fixture.Filed);
        Guid read = Behind();
        Show(read);
        Show(fixture.Right);
        Show(fixture.Filed);
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, fixture.Filed));
        Assert.Equal(fixture.Right, device.Tab(window, fixture.Space));
    }

    [Fact]
    public void PuttingAwaySavedTabsTogetherReturnsTheWindowToATabOutsideThem() {
        using var device = new TestDevice(MaximalDocument());
        var core = device.Authority;
        TestGrants.UnlockGuarded(device.Send, device.Workspace, core.Current);
        var space = core.Current.Spaces[0];
        Guid Id(string value) => Guid.Parse(value);
        Guid pinned = Id("853D3F20-BB2C-45F0-98BD-CCC71C646370"), article = Id("B61250D4-3D4E-4DD6-8871-0BB326669142"),
            start = Id("056F15C0-13CE-4ED0-B9FE-DD4A9D05A56D");
        var window = device.Open(space.Id);
        foreach (var tab in new[] { start, pinned, article }) device.Send(new ShowTab(window, space.Id, tab));

        // Closing them one by one would show the pinned tab again once the
        // shown article closed; together, the window goes back past both, and
        // each page is put away.
        var putAway = device.Send(new PutAwayTabs(device.Workspace, window, space.Id, [pinned, article]))
            .OfType<TabPagePutAway>().Select(change => change.TabId);
        Assert.Equal(start, device.Tab(window, space.Id));
        Assert.Equal([pinned, article], putAway.Order());
        Assert.All([pinned, article], id => Assert.Contains(core.Current.Spaces[0].Tabs, tab => tab.Id == id));

        // The window's history forgets both, so closing the tab it went back
        // to brings neither back.
        device.Send(new CloseTab(device.Workspace, window, space.Id, start));
        Assert.DoesNotContain(device.Tab(window, space.Id), new Guid?[] { pinned, article });
    }

    /// A Space with no pinned tab whose first saved tab and first open tab
    /// each sit in a collapsed folder, ahead of a loose saved tab and two
    /// loose open tabs.
    private sealed class CollapsedFoldersSpace {
        public Guid Space { get; } = Guid.NewGuid();
        public Guid SavedFolder { get; } = Guid.NewGuid();
        public Guid SavedInFolder { get; } = Guid.NewGuid();
        public Guid LooseSaved { get; } = Guid.NewGuid();
        public Guid OpenInFolder { get; } = Guid.NewGuid();
        public Guid Shown { get; } = Guid.NewGuid();
        public Guid NextOpen { get; } = Guid.NewGuid();
        public JsonNode Session { get; }

        public CollapsedFoldersSpace() {
            var openFolder = Guid.NewGuid();
            Session = SavedSession().Document["session"]!;
            Session.AsObject().Remove("disposableSeedMarker");
            Session.AsObject().Remove("selectedSpaceID");
            var space = Session["spaces"]![0]!.AsObject();
            space["id"] = SwiftId(Space);
            space["tabs"] = new JsonArray(Tab(SavedInFolder, TabPlacement.Saved, SavedFolder), Tab(LooseSaved, TabPlacement.Saved, null),
                Tab(OpenInFolder, TabPlacement.Current, openFolder), Tab(Shown, TabPlacement.Current, null),
                Tab(NextOpen, TabPlacement.Current, null));
            space["folders"] = new JsonArray(Folder(SavedFolder, TabPlacement.Saved), Folder(openFolder, TabPlacement.Current));
            space.Remove("selectedTabID");
        }

        private static JsonObject Tab(Guid id, TabPlacement placement, Guid? folder) => new() {
            ["id"] = SwiftId(id),
            ["title"] = "Page",
            ["url"] = $"https://folders.example/{id}",
            ["placement"] = placement.Name,
            ["savedURL"] = placement.IsDurable ? $"https://folders.example/{id}" : null,
            ["folderID"] = folder is { } folderId ? SwiftId(folderId) : null,
            ["symbol"] = "globe",
            ["lastActivatedAt"] = 800000000.0
        };

        private static JsonObject Folder(Guid id, TabPlacement location) => new() {
            ["id"] = SwiftId(id),
            ["title"] = "Folder",
            ["location"] = location.Name,
            ["isCollapsed"] = true
        };
    }

    [Fact]
    public void ASpaceFallsBackOnlyToATabItsSidebarShows() {
        var fixture = new CollapsedFoldersSpace();
        using var device = new TestDevice(fixture.Session);
        var window = device.Open(fixture.Space, (fixture.Space, fixture.Shown));

        // Deleting the shown tab, with no tab to go back to, passes the open
        // tab inside a collapsed folder.
        device.Send(new DeleteTab(device.Workspace, window, fixture.Space, fixture.Shown));
        Assert.Equal(fixture.NextOpen, device.Tab(window, fixture.Space));

        // Clearing the open tabs passes the first saved tab, inside a
        // collapsed folder, for the loose one, and so does a new window.
        device.Send(new ClearCurrentTabs(device.Workspace, window, fixture.Space, Guid.NewGuid()));
        Assert.Equal(fixture.LooseSaved, device.Tab(window, fixture.Space));
        Assert.Equal(fixture.LooseSaved, device.Tab(device.Open(fixture.Space), fixture.Space));

        // Opened, the folder's tab is the first saved tab again.
        device.Send(new CollapseFolder(device.Workspace, fixture.Space, fixture.SavedFolder, Collapsed: false));
        Assert.Equal(fixture.SavedInFolder, device.Tab(device.Open(fixture.Space), fixture.Space));

        // With the Saved section collapsed the sidebar shows no tab, so a
        // window shows none.
        device.Send(new ExpandSavedTabs(device.Workspace, fixture.Space, IsExpanded: false));
        Assert.Null(device.Tab(device.Open(fixture.Space), fixture.Space));
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void ClosingTheStartPageSkipsARecentlyShownTabInACollapsedFolder(bool showedVisibleTab) {
        var fixture = new CollapsedFoldersSpace();
        using var device = new TestDevice(fixture.Session);
        var window = device.Open(fixture.Space, (fixture.Space, showedVisibleTab ? fixture.LooseSaved : fixture.OpenInFolder));
        if (showedVisibleTab) Load(device, window, fixture.Space, fixture.LooseSaved);
        device.Send(new ShowTab(window, fixture.Space, fixture.OpenInFolder));
        Load(device, window, fixture.Space, fixture.OpenInFolder);
        var start = Guid.NewGuid();
        device.Send(new ShowStartPage(device.Workspace, window, fixture.Space, start, OutsideSplits: true));

        device.Send(new PerformCommand(BrowserCommand.CloseTabOrWindow, ContextFor(window)));

        Assert.Equal(showedVisibleTab ? fixture.LooseSaved : (Guid?)null, device.Tab(window, fixture.Space));
        var space = device.Authority.Current.KnownSpace(fixture.Space);
        Assert.DoesNotContain(space.Tabs, tab => tab.Id == start);
        Assert.DoesNotContain(space.Stops().Rows, row => row.Members.Contains(fixture.OpenInFolder));
    }

    [Fact]
    public void TakingBackAClearReopensItsTabsWhereTheyStoodInTheirFolderAndSplit() {
        var fixture = new BatchSpace();
        using var device = new TestDevice(fixture.Session);
        var window = device.Open(fixture.Space, (fixture.Space, fixture.Open));
        var before = device.Authority.Current.KnownSpace(fixture.Space);
        var clear = Guid.NewGuid();

        // Clearing the other tabs archives the split, the last tab and the
        // open folder's only tab, and the emptied folder goes.
        device.Send(new ClearCurrentTabs(device.Workspace, window, fixture.Space, clear, KeptTabId: fixture.Open));
        var cleared = device.Authority.Current.KnownSpace(fixture.Space);
        Assert.Equal([fixture.Pinned, fixture.Saved, fixture.Open], cleared.Tabs.Select(tab => tab.Id));
        Assert.DoesNotContain(cleared.Folders, folder => folder.Id == fixture.OpenFolder);
        Assert.Empty(cleared.SplitGroups);

        // Taken back after a new tab opened and showed, each tab returns where
        // it stood, after the tab it followed, with its folder and split as
        // they were; the new tab follows them, and the window shows the tab
        // it showed when it cleared.
        var opened = Guid.NewGuid();
        device.Send(new OpenTab(device.Workspace, window, fixture.Space, opened, new TabContent("https://opened.example/", View: null,
            Title: null), TabPlacement.Current, AfterTabId: fixture.Open, Shows: true, TabOpening.Beside));
        var reopened = device.Send(new RestoreClearedTabs(device.Workspace, window, fixture.Space, clear));
        var restored = device.Authority.Current.KnownSpace(fixture.Space);
        Assert.Equal([fixture.Pinned, fixture.Saved, fixture.Open, fixture.Left, fixture.Right, fixture.Last, fixture.Filed, opened],
            restored.Tabs.Select(tab => tab.Id));
        Assert.Equal(before.Folders, restored.Folders);
        Assert.Equal(before.SplitGroups, restored.SplitGroups);
        Assert.Equal(before.Tabs.Select(tab => (tab.Id, tab.FolderId, tab.SplitGroupId)),
            restored.Tabs.Where(tab => tab.Id != opened).Select(tab => (tab.Id, tab.FolderId, tab.SplitGroupId)));
        Assert.DoesNotContain(restored.ArchivedTabs, archived => cleared.ArchivedTabs.Any(entry => entry.Tab.Id == archived.Tab.Id
            && entry.ArchivedAt == archived.ArchivedAt && entry.Reason == ArchiveReason.Closed));
        Assert.Equal(fixture.Open, device.Tab(window, fixture.Space));
        Assert.Equal([fixture.Left, fixture.Right, fixture.Last, fixture.Filed],
            reopened.OfType<TabsOpened>().Single().Tabs.Select(tab => tab.TabId));

        // Nothing is left to take back a second time.
        Assert.Equal(clear, Assert.IsType<ClearedTabsGone>(Assert.Throws<Rejected>(() =>
            device.Send(new RestoreClearedTabs(device.Workspace, window, fixture.Space, clear))).Rejection).ClearId);

        // Clearing every open tab takes the shown one too, which shows again
        // once the clear is taken back.
        var all = Guid.NewGuid();
        device.Send(new ClearCurrentTabs(device.Workspace, window, fixture.Space, all));
        Assert.Equal(fixture.Pinned, device.Tab(window, fixture.Space));
        Assert.Equal([fixture.Resident], device.Authority.Current.KnownSpace(fixture.Other).Tabs.Select(tab => tab.Id));
        device.Send(new RestoreClearedTabs(device.Workspace, window, fixture.Space, all));
        Assert.Equal(restored.Tabs.Select(tab => tab.Id), device.Authority.Current.KnownSpace(fixture.Space).Tabs.Select(tab => tab.Id));
        Assert.Equal(fixture.Open, device.Tab(window, fixture.Space));
    }

    /// Archiving a group's tabs together and taking it back puts each where it
    /// stood, in its group and split. The window goes back to the tab it
    /// showed only when that tab was archived too: a person who has moved on
    /// from a tab that stayed is left where they are.
    [Fact]
    public void TakingBackAnArchivedGroupPutsItsTabsBackAndMovesTheWindowOnlyToATabThatWent() {
        var fixture = new BatchSpace();
        using var device = new TestDevice(fixture.Session);
        var window = device.Open(fixture.Space, (fixture.Space, fixture.Right));
        device.Send(new SetFolderGroup(device.Workspace, fixture.Space, fixture.OpenFolder, IsGroup: true));
        device.Send(new FileTabs(device.Workspace, window, fixture.Space, Picking(fixture.Left, fixture.Right), TabPlacement.Current,
            FolderId: fixture.OpenFolder, BeforeTabId: null, BeforeFolderId: null, LeavesSplits: false));
        var before = device.Authority.Current.KnownSpace(fixture.Space);

        void ArchiveAndTakeBack(Guid shown, Guid movedOnTo, Guid shownAfter) {
            var archive = Guid.NewGuid();
            device.Send(new ShowTab(window, fixture.Space, shown));
            device.Send(new CloseTabs(device.Workspace, window, fixture.Space, Picking(fixture.Filed, fixture.Left, fixture.Right),
                archive));
            var archived = device.Authority.Current.KnownSpace(fixture.Space);
            Assert.Equal([fixture.Pinned, fixture.Saved, fixture.Open, fixture.Last], archived.Tabs.Select(tab => tab.Id));
            Assert.DoesNotContain(archived.Folders, folder => folder.Id == fixture.OpenFolder);

            device.Send(new ShowTab(window, fixture.Space, movedOnTo));
            device.Send(new RestoreClearedTabs(device.Workspace, window, fixture.Space, archive));
            var restored = device.Authority.Current.KnownSpace(fixture.Space);
            Assert.Equal(before.Folders, restored.Folders);
            Assert.Equal(before.SplitGroups, restored.SplitGroups);
            Assert.Equal(before.Tabs.Select(tab => (tab.Id, tab.FolderId, tab.SplitGroupId)),
                restored.Tabs.Select(tab => (tab.Id, tab.FolderId, tab.SplitGroupId)));
            Assert.Equal(shownAfter, device.Tab(window, fixture.Space));
        }

        ArchiveAndTakeBack(shown: fixture.Right, movedOnTo: fixture.Open, shownAfter: fixture.Right);
        ArchiveAndTakeBack(shown: fixture.Last, movedOnTo: fixture.Open, shownAfter: fixture.Open);
    }

    [Fact]
    public void WithNothingCollapsedASpaceFallsBackAsTheSectionRankingAlonePicks() {
        using var device = new TestDevice(MaximalDocument());
        foreach (var space in device.Authority.Current.Spaces) {
            var open = space with {
                Folders = [.. space.Folders.Select(folder => folder with { IsCollapsed = false })],
                Settings = space.Settings with { IsSavedTabsExpanded = true }
            };
            Guid? ranked = TabPlacement.Fallback([.. open.Tabs.Select(tab => tab.Placement)]) is { } index ? open.Tabs[index].Id : null;
            Assert.Equal(ranked, open.FallbackTab());
        }
    }

    [Fact]
    public void OnlyTheWindowThatOpensATabHearsItOpenedAndNeverForAMoveOrAnImport() {
        var fixture = new BatchSpace();
        using var device = new TestDevice(fixture.Session);
        var window = device.Open(fixture.Space, (fixture.Space, fixture.Open));
        var other = device.Open(fixture.Space);
        var opened = Guid.NewGuid();

        var changes = device.Send(new OpenTab(device.Workspace, window, fixture.Space, opened,
            new TabContent("https://opened.example/", View: null, Title: null), TabPlacement.Current, AfterTabId: null, Shows: false, TabOpening.Beside));
        Assert.Equal([new OpenedTab(fixture.Space, opened)], changes.OfType<TabsOpened>().Single(change => change.WindowId == window).Tabs);
        Assert.DoesNotContain(changes.OfType<TabsOpened>(), change => change.WindowId == other);

        // A copy and a closed tab brought back are opened too.
        var copied = device.Send(new DuplicateTab(device.Workspace, window, fixture.Space, opened, Placement: null, Shows: false));
        Assert.Equal(copied.OfType<TabCopied>().Single().CopyTabId, copied.OfType<TabsOpened>().Single().Tabs.Single().TabId);
        device.Send(new CloseTab(device.Workspace, window, fixture.Space, opened));
        Assert.Equal([new OpenedTab(fixture.Space, opened)],
            device.Send(new ReopenClosedTab(device.Workspace, window, fixture.Space)).OfType<TabsOpened>().Single().Tabs);

        // A tab that only moves to another Space did not open.
        Assert.Empty(device.Send(new MoveTabToSpace(device.Workspace, window, fixture.Space, opened, fixture.Other, null, null, null))
            .OfType<TabsOpened>());

        // An imported Space's tabs are the import's, not the window's.
        Assert.Empty(device.Send(new ImportSpaces(device.Workspace, window, ReadSpaces(fixture.Session["spaces"]![0]!)))
            .OfType<TabsOpened>());
    }
}
