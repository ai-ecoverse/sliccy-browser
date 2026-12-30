using System.Text;

using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.SessionFixtures;
using static CrestCore.Tests.StorageFixtures;

namespace CrestCore.Tests;

/// The device store: what each window shows lives beside the session in its
/// file, never in the session, survives a relaunch, is repaired when the
/// session changes under it, and was carried once from the records an
/// installed release kept.
public sealed class DeviceStoreTests {
    private static WindowState Shown(IReadOnlyList<Change> changes) => changes.OfType<WindowChanged>().Last().Window;

    private static void Unload(CrestApp app, Guid tab) =>
        app.Send(new ReleasePage(app.Pages.All.Single(page => page.TabId == tab).Id, KeepsState: true));

    private static Guid? ShownTab(WindowState window, Guid space) => window.ShownTabs.SingleOrDefault(tab => tab.SpaceId == space)?.TabId;

    [Fact]
    public void ASavedWindowReopensOnWhatItShowedAndTheSessionNeverHoldsIt() {
        using var directory = new StorageDirectory();
        var window = Guid.NewGuid();
        Guid second, tab, group;
        {
            var (app, workspace, spaces) = DeviceApp(directory);
            using var disposal = app;
            second = SpaceId(spaces[1]!);
            tab = TabId(spaces[1]!, 3);
            group = Guid.Parse(spaces[0]!["splitGroups"]![0]!["id"]!["rawValue"]!.GetValue<string>());
            app.Send(new OpenWindow(window, workspace, Saved: true, CopyingWindowId: null, ShowingSpaceId: null, ShowingTabs: [], RestoresTabs: true));
            var touched = app.Send(new ShowTab(window, second, tab));
            Assert.Equal(tab, Assert.Single(Assert.Single(touched.OfType<TabsChanged>()).Updated).Id);
            Assert.Equal(second, Shown(touched).ShownSpaceId);
            var members = spaces[0]!["tabs"]!.AsArray().Count(item => item!["splitGroupID"]?["rawValue"]?.GetValue<string>() == group.ToString().ToUpperInvariant());
            var resized = Shown(app.Send(new ResizeSplitColumns(window, group, [.. Enumerable.Repeat(1.0, members)])));
            Assert.Equal(1.0 / members, resized.SplitColumnShares.Single().Shares[0], precision: 12);
            Assert.Equal([new WindowClosed(window)], Own(app.Send(new CloseWindow(window))));
        }

        var parts = StoredParts(directory);
        Assert.DoesNotContain("selectedTabID", Encoding.UTF8.GetString(parts["core"]), StringComparison.Ordinal);
        using var connection = SqliteConnection.Open(directory.InLibrary(LibraryFile.Device), Sqlite.OpenReadOnly);
        Assert.Equal(Library.Version, connection.ReadUserVersion());

        var (relaunched, persistent, _) = DeviceApp(directory);
        using var relaunchedDisposal = relaunched;
        var restored = Shown(relaunched.Send(new OpenWindow(window, persistent, Saved: true, null, null, [], RestoresTabs: true)));
        Assert.Equal(second, restored.ShownSpaceId);
        Assert.Equal(tab, ShownTab(restored, second));
        Assert.Single(restored.SplitColumnShares);
        // A scene that restores only its Space keeps the Space and chooses tabs afresh.
        relaunched.Send(new CloseWindow(window));
        var spaceOnly = Shown(relaunched.Send(new OpenWindow(window, persistent, Saved: true, null, null, [], RestoresTabs: false)));
        Assert.Equal(second, spaceOnly.ShownSpaceId);
        Assert.Null(ShownTab(spaceOnly, second));
    }

    [Fact]
    public void WindowsFollowTheSessionAndOnlyTheOnesThatChangePublish() {
        using var directory = new StorageDirectory();
        var (app, workspace, spaces) = DeviceApp(directory);
        using var disposal = app;
        var (first, second) = (SpaceId(spaces[0]!), SpaceId(spaces[1]!));
        Guid showing = Guid.NewGuid(), elsewhere = Guid.NewGuid();
        app.Send(new OpenWindow(showing, workspace, Saved: true, null, null, [], true));
        app.Send(new OpenWindow(elsewhere, workspace, Saved: false, null, null, [], true));
        var shownTab = TabId(spaces[1]!, 2);
        app.Send(new ShowTab(showing, second, shownTab));
        app.Send(new ShowTab(elsewhere, second, TabId(spaces[1]!, 0)));
        app.Send(new ShowSpace(elsewhere, first));
        _ = app.Drain();

        // Another window deletes the tab this one shows: it shows nothing in that
        // Space, and the window that shows another Space is left alone.
        var session = app.Workspace(workspace);
        var space = session.Current.Spaces[1];
        var repaired = Assert.Single(app.Send(new DeleteTab(workspace, elsewhere, second, shownTab)).OfType<WindowChanged>()).Window;
        Assert.Equal(showing, repaired.Id);
        Assert.Null(ShownTab(repaired, second));
        Assert.Equal(space.Tabs.Count - 1, session.Current.Spaces[1].Tabs.Count);

        // Showing the Space again shows its fallback tab.
        app.Send(new ShowSpace(showing, first));
        var back = Shown(app.Send(new ShowSpace(showing, second)));
        Assert.Equal(session.Current.Spaces[1].FallbackTab(), ShownTab(back, second));
        // A tab that is gone publishes nothing, and a window that is not open is refused.
        Assert.Empty(Own(app.Send(new ShowTab(showing, second, shownTab))));
        Assert.Equal(new WindowNotOpen(Guid.Empty), Assert.Throws<Rejected>(() => app.Send(new ShowSpace(Guid.Empty, first))).Rejection);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void ReturningToAnEmptySpaceKeepsItsSavedPagesUnloaded(bool pins) {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Windows));
        var binding = new RecordingEngine();
        var engine = app.RegisterEngine(new EngineRegistration(EngineKind.Chromium, EngineCapability.All, IsDefault: true), binding.Run);
        var workspace = TestWorkspaces.Opened(app.Send(new OpenWorkspace(WorkspaceKind.Persistent, app.Query(new FirstInstallSession()))));
        var window = Guid.NewGuid();
        var opened = Shown(app.Send(new OpenWindow(window, workspace, Saved: false, null, null, [], RestoresTabs: true)));
        var other = opened.ShownSpaceId;
        var loaded = Guid.NewGuid();
        app.Send(new OpenTab(workspace, window, other, loaded, new TabContent("https://other.test/", null, null),
            TabPlacement.Current, AfterTabId: null, Shows: true, TabOpening.Beside));
        var loadedPage = app.Pages.All.Single(page => page.TabId == loaded).Id;
        app.Report(engine, new PageCreated(loadedPage));
        app.Drain();

        var space = Guid.NewGuid();
        var creation = app.Send(new CreateSpace(workspace, window, space));
        var created = Assert.Single(creation.OfType<WindowChanged>()).Window;
        var initial = Assert.NotNull(ShownTab(created, space));
        // Sliccy Browser pins SLICC in every new Space; deleting it leaves the
        // Space holding only the pages this case saves.
        var template = creation.OfType<SpacesChanged>().SelectMany(change => change.Added).Single(added => added.Id == space);
        foreach (var pinned in template.Tabs.Where(tab => tab.IsPinned)) {
            app.Send(new DeleteTab(workspace, window, space, pinned.Id));
        }
        var placement = pins ? TabPlacement.Pinned : TabPlacement.Saved;
        var saved = Guid.NewGuid();
        app.Send(new OpenTab(workspace, window, space, saved, new TabContent("https://saved.test/", null, null),
            placement, AfterTabId: null, Shows: false, TabOpening.Beside));
        var second = Guid.NewGuid();
        app.Send(new OpenTab(workspace, window, space, second, new TabContent("https://second.test/", null, null),
            placement, AfterTabId: saved, Shows: false, TabOpening.Beside));
        app.Send(new CloseTab(workspace, window, space, initial));
        var draft = Guid.NewGuid();
        app.Send(new ShowStartPage(workspace, window, space, draft, OutsideSplits: false, PlacesAsNewTab: true));
        app.Send(new OpenAddress(workspace, window, space, Guid.NewGuid(), "https://current.test/", PlacesAsNewTab: true));
        var closed = Assert.Single(app.Send(new CloseTab(workspace, window, space, draft)).OfType<WindowChanged>()).Window;
        Assert.Null(ShownTab(closed, space));

        var leaving = Shown(app.Send(new ShowSpace(window, other)));
        Assert.Equal(loaded, ShownTab(leaving, other));
        Assert.Empty(leaving.Cards.Single(cards => cards.SpaceId == other).HeldUnloadedTabIds);
        var returning = app.Send(new ShowSpace(window, space));
        Assert.DoesNotContain(returning, change => change is PageOpened);
        var returned = Shown(returning);
        Assert.Equal([saved], returned.Cards.Single(cards => cards.SpaceId == space).HeldUnloadedTabIds);

        var start = Guid.NewGuid();
        var presented = Shown(app.Send(new ShowStartPage(workspace, window, space, start, OutsideSplits: true)));
        Assert.Equal(start, ShownTab(presented, space));
        Assert.Equal(start, Assert.Single(app.Query(new RecentTabs(window)).Items).FocusedTabId);
        var selecting = app.Send(new ShowTab(window, space, saved));
        var selected = Shown(selecting);
        Assert.Empty(selected.Cards.Single(cards => cards.SpaceId == space).HeldUnloadedTabIds);
        Assert.Contains(selecting,
            change => change is PageOpened { Page.TabId: var tab } && tab == saved);
    }

    /// A window entering a Space shows a Start Page in place of a tab with no
    /// page, so it says when it came for the tab instead: one opened there,
    /// moved there and followed, or picked there. Going to the Space itself,
    /// or showing another tab once there, ends that.
    [Fact]
    public void AWindowSaysWhenItCameToASpaceForTheTabItShowsThere() {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Windows));
        app.RegisterEngine(new EngineRegistration(EngineKind.Chromium, EngineCapability.All, IsDefault: true), new RecordingEngine().Run);
        var workspace = TestWorkspaces.Opened(app.Send(new OpenWorkspace(WorkspaceKind.Persistent, app.Query(new FirstInstallSession()))));
        var window = Guid.NewGuid();
        var home = Shown(app.Send(new OpenWindow(window, workspace, Saved: false, null, null, [], RestoresTabs: true))).ShownSpaceId;
        var space = Guid.NewGuid();
        app.Send(new CreateSpace(workspace, window, space));
        app.Send(new ShowSpace(window, home));
        Guid linked = Guid.NewGuid(), moved = Guid.NewGuid();

        void Comes(Guid tab, IReadOnlyList<Change> changes) {
            Assert.Equal(tab, Assert.Single(app.Pages.All, page => page.TabId == tab).TabId);
            var arrived = Shown(changes);
            Assert.Equal((space, tab, true), (arrived.ShownSpaceId, ShownTab(arrived, space), arrived.CameForTab));
            Assert.Empty(arrived.Cards.Single(cards => cards.SpaceId == space).HeldUnloadedTabIds);
        }

        Comes(linked, app.Send(new OpenTab(workspace, window, space, linked, new TabContent("https://linked.test/", null, null),
            TabPlacement.Current, AfterTabId: null, Shows: true, TabOpening.Beside)));
        Assert.False(Shown(app.Send(new ShowSpace(window, home))).CameForTab);
        var returned = Shown(app.Send(new ShowSpace(window, space)));
        Assert.Equal((linked, false), (ShownTab(returned, space), returned.CameForTab));

        // The tab the window left there is what it comes back for when a person picks it.
        app.Send(new ShowSpace(window, home));
        Comes(linked, app.Send(new ShowTab(window, space, linked)));

        // A tab whose page the person had put away opens where it is followed to.
        app.Send(new OpenTab(workspace, window, home, moved, new TabContent("https://moved.test/", null, null),
            TabPlacement.Current, AfterTabId: null, Shows: true, TabOpening.Beside));
        app.Send(new ShowSpace(window, space));
        Unload(app, moved);
        Assert.Contains(moved, Shown(app.Send(new ShowSpace(window, home))).Cards.Single(cards => cards.SpaceId == home).HeldUnloadedTabIds);
        Comes(moved, app.Send(new MoveTabToSpace(workspace, window, home, moved, space, null, null, null)));
        Assert.False(Shown(app.Send(new ShowTab(window, space, linked))).CameForTab);
    }

    /// The core refuses a locked Space's Start Page, so nothing would release
    /// a tab held on entering it, and its card would stay empty once unlocked.
    [Fact]
    public void EnteringALockedSpaceLeavesItsUnloadedTabFreeToLoadOnceUnlocked() {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Windows));
        app.RegisterEngine(new EngineRegistration(EngineKind.Chromium, EngineCapability.All, IsDefault: true), new RecordingEngine().Run);
        var workspace = TestWorkspaces.Opened(app.Send(new OpenWorkspace(WorkspaceKind.Persistent, app.Query(new FirstInstallSession()))));
        var window = Guid.NewGuid();
        var other = Shown(app.Send(new OpenWindow(window, workspace, Saved: false, null, null, [], RestoresTabs: true))).ShownSpaceId;
        var space = Guid.NewGuid();
        app.Send(new CreateSpace(workspace, window, space));
        var unloaded = Guid.NewGuid();
        app.Send(new OpenTab(workspace, window, space, unloaded, new TabContent("https://locked.test/", null, null),
            TabPlacement.Current, AfterTabId: null, Shows: true, TabOpening.Beside));
        app.Send(new SetSpaceAccess(workspace, space, SpaceAccessPolicy.DeviceOwnerAuthentication));
        app.Send(new ShowSpace(window, other));
        Unload(app, unloaded);
        app.Send(new LockSpace(space));

        var entering = app.Send(new ShowSpace(window, space));
        Assert.DoesNotContain(entering, change => change is PageOpened);
        var entered = Shown(entering);
        Assert.Equal(unloaded, ShownTab(entered, space));
        Assert.Empty(entered.Cards.Single(cards => cards.SpaceId == space).HeldUnloadedTabIds);
        Assert.IsType<SpaceLocked>(Assert.Throws<Rejected>(() =>
            app.Send(new ShowStartPage(workspace, window, space, Guid.NewGuid(), OutsideSplits: true))).Rejection);

        Assert.DoesNotContain(app.Pages.All, page => page.TabId == unloaded);

        TestGrants.Unlock(app.Send, workspace, space);
        Assert.Contains(app.Pages.All, page => page.TabId == unloaded);
    }

    /// On iPhone and iPad a window goes to a Space without loading anything
    /// there: it shows the tab it left while that tab's page is loaded, and
    /// otherwise no tab, however often the person goes back and forth.
    [Fact]
    public void AMobileWindowEntersASpaceOnTheTabItLeftOnlyWhileItsPageIsLoaded() {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Mobile));
        var binding = new RecordingEngine();
        var engine = app.RegisterEngine(new EngineRegistration(EngineKind.WebKit, EngineCapability.All, IsDefault: true), binding.Run);
        var workspace = TestWorkspaces.Opened(app.Send(new OpenWorkspace(WorkspaceKind.Persistent, app.Query(new FirstInstallSession()))));
        var window = Guid.NewGuid();
        var home = Shown(app.Send(new OpenWindow(window, workspace, Saved: false, null, null, [], RestoresTabs: true))).ShownSpaceId;
        Guid loaded = Guid.NewGuid(), page = Guid.NewGuid();
        app.Send(new OpenTab(workspace, window, home, loaded, new TabContent("https://loaded.test/", null, null),
            TabPlacement.Current, AfterTabId: null, Shows: true, TabOpening.Beside));
        app.Send(new RestoreTabPage(page, workspace, home, loaded, window));
        app.Report(engine, new PageCreated(page));
        app.Drain();
        Guid space = Guid.NewGuid(), unloaded = Guid.NewGuid();
        app.Send(new CreateSpace(workspace, window, space));
        app.Send(new OpenTab(workspace, window, space, unloaded, new TabContent("https://unloaded.test/", null, null),
            TabPlacement.Current, AfterTabId: null, Shows: true, TabOpening.Beside));

        for (int visit = 0; visit < 2; visit++) {
            Assert.Equal(loaded, ShownTab(Shown(app.Send(new ShowSpace(window, home))), home));
            var entered = app.Send(new ShowSpace(window, space));
            Assert.DoesNotContain(entered, change => change is PageOpened);
            Assert.Null(ShownTab(Shown(entered), space));
            Assert.DoesNotContain(Shown(entered).Cards, cards => cards.SpaceId == space);
        }

        // Once the page of the tab it left is gone, going back shows no tab either.
        app.Send(new ReleasePage(page, KeepsState: true));
        app.Drain();
        var back = Shown(app.Send(new ShowSpace(window, home)));
        Assert.Null(ShownTab(back, home));
        Assert.DoesNotContain(back.Cards, cards => cards.SpaceId == home || cards.SpaceId == space);
        // Choosing a tab there still shows it.
        Assert.Equal(unloaded, ShownTab(Shown(app.Send(new ShowTab(window, space, unloaded))), space));
    }

    /// A window that forgot its tabs publishes, for each Space it doesn't
    /// show, the cards it shows on entering it, so a Space that slides in
    /// shows the page it lands on; the Space it shows keeps showing nothing.
    [Fact]
    public void AWindowPublishesTheCardsItShowsOnEnteringASpaceItDoesNotShow() {
        using var directory = new StorageDirectory();
        var (app, workspace, spaces) = DeviceApp(directory);
        using var disposal = app;
        var (first, second) = (SpaceId(spaces[0]!), SpaceId(spaces[1]!));
        var window = Guid.NewGuid();
        var opened = Shown(app.Send(new OpenWindow(window, workspace, Saved: false, null, first, [], RestoresTabs: false)));
        var fallback = app.Workspace(workspace).Current.Spaces[1].FallbackTab();
        Assert.NotNull(fallback);
        Assert.Null(ShownTab(opened, second));
        Assert.Equal([fallback.Value], opened.Cards.Single(cards => cards.SpaceId == second).TabIds);

        var entered = Shown(app.Send(new ShowSpace(window, second)));
        Assert.Equal(fallback, ShownTab(entered, second));
        Assert.Equal([fallback.Value], entered.Cards.Single(cards => cards.SpaceId == second).TabIds);
    }

    [Fact]
    public void OnlyWindowsOverThePersistentSessionAreSavedAndTheStoreKeepsTheSixteenUsedLast() {
        using var directory = new StorageDirectory();
        var windows = Enumerable.Range(0, Device.MaximumSavedWindows + 1).Select(_ => Guid.NewGuid()).ToArray();
        {
            var (app, workspace, spaces) = DeviceApp(directory);
            using var disposal = app;
            var memoryWorkspace = TestWorkspaces.Open(app, SavedSession().Document["session"]!);
            Assert.Equal(new UnsavedWorkspace(memoryWorkspace),
                Assert.Throws<Rejected>(() => app.Send(new OpenWindow(Guid.NewGuid(), memoryWorkspace, true, null, null, [], true))).Rejection);
            app.Send(new OpenWindow(Guid.NewGuid(), memoryWorkspace, Saved: false, null, null, [], true));
            foreach (var window in windows) app.Send(new OpenWindow(window, workspace, Saved: true, null, null, [], true));
            // Using the first window again keeps it; the second is now the oldest.
            app.Send(new ShowSpace(windows[0], SpaceId(spaces[1]!)));
            // A workspace that closes takes its windows with it.
            app.Send(new CloseWorkspace(memoryWorkspace));
        }
        using var connection = SqliteConnection.Open(directory.InLibrary(LibraryFile.Device), Sqlite.OpenReadOnly);
        var stored = connection.ReadDevice(WindowButtonsRule.Leading).Windows.Select(record => record.Id).ToHashSet();
        Assert.Equal(Device.MaximumSavedWindows, stored.Count);
        Assert.Contains(windows[0], stored);
        Assert.DoesNotContain(windows[1], stored);
    }

    [Fact]
    public void AWindowOnlyChangeIsPendingUntilItIsWritten() {
        using var directory = new StorageDirectory();
        var (app, workspace, spaces) = DeviceApp(directory);
        using var disposal = app;
        var (window, second) = (Guid.NewGuid(), SpaceId(spaces[1]!));
        Assert.NotEqual(second, Shown(app.Send(new OpenWindow(window, workspace, Saved: true, null, null, [], true))).ShownSpaceId);
        _ = DrainUntil(app, _ => app.Query(new PendingSave()).Revision is null);
        var revision = app.Workspace(workspace).Revision;

        // Another writer holds the file, so the device store cannot write behind yet.
        using var holder = SqliteConnection.Open(directory.InLibrary(LibraryFile.Device), Sqlite.OpenReadWrite);
        holder.Execute("BEGIN IMMEDIATE");
        Assert.Equal(second, Shown(app.Send(new ShowSpace(window, second))).ShownSpaceId);
        Assert.Equal(revision, app.Workspace(workspace).Revision);
        var pending = Assert.NotNull(app.Query(new PendingSave()).Revision);
        Assert.NotEqual(second, holder.ReadDevice(WindowButtonsRule.Leading).Windows.Single(record => record.Id == window).ShownSpaceId);
        holder.Execute("ROLLBACK");

        _ = DrainUntil(app, changes => changes.OfType<Saved>().Any(saved => saved.Revision >= pending));
        Assert.Null(app.Query(new PendingSave()).Revision);
        Assert.Equal(second, holder.ReadDevice(WindowButtonsRule.Leading).Windows.Single(record => record.Id == window).ShownSpaceId);
    }

    [Fact]
    public void ALaunchReopensTheWindowsLeftOpenBackToFrontOrTheOneUsedLast() {
        using var directory = new StorageDirectory();
        Guid back = Guid.NewGuid(), closed = Guid.NewGuid(), minimized = Guid.NewGuid(), front = Guid.NewGuid();
        var installed = LaunchEnvironment.Installed;
        {
            var (app, workspace, _) = DeviceApp(directory);
            using var disposal = app;
            foreach (var window in new[] { back, closed, minimized, front })
                app.Send(new OpenWindow(window, workspace, Saved: true, null, null, [], RestoresTabs: true));
            app.Send(new OpenWindow(Guid.NewGuid(), workspace, Saved: false, null, null, [], RestoresTabs: true));
            // A window the person closed is not reopened, and one never saved is not either.
            app.Send(new CloseWindow(closed));
            Assert.Equal([back, minimized, front], app.Query(new LaunchWindows(installed)).WindowIds);

            // At quit the platform says how its windows stack; one it left out
            // goes behind. Once the quit is allowed, the windows closing as
            // the app goes are still the ones to reopen.
            app.Send(new RememberWindowsForLaunch([back, Guid.NewGuid(), front]));
            Assert.Contains(app.Send(new PrepareToQuit(Guid.NewGuid())), change => change is CloseReady { Allowed: true });
            foreach (var window in new[] { back, minimized, front }) app.Send(new CloseWindow(window));
        }
        {
            var (relaunched, workspace, _) = DeviceApp(directory);
            using var disposal = relaunched;
            var plan = relaunched.Query(new LaunchWindows(installed));
            Assert.Equal([minimized, front, back], plan.WindowIds);
            Assert.Equal(back, plan.StartupWindowId);
            // With every window closed, the Dock brings back the one used last.
            relaunched.Send(new OpenWindow(minimized, workspace, Saved: true, null, null, [], RestoresTabs: true));
            Assert.Equal(new ReopenedWindow(minimized, OpensWindow: false), relaunched.Query(new WindowToReopen([minimized])));
            relaunched.Send(new CloseWindow(minimized));
            Assert.Equal(new ReopenedWindow(minimized, OpensWindow: true), relaunched.Query(new WindowToReopen([])));
            relaunched.Send(new RememberWindowsForLaunch([]));
        }
        var (again, _, _) = DeviceApp(directory);
        using var againDisposal = again;
        Assert.Equal([minimized], again.Query(new LaunchWindows(installed)).WindowIds);
        using var fresh = new StorageDirectory();
        var (first, _, _) = DeviceApp(fresh);
        using var firstDisposal = first;
        Assert.NotEqual(Guid.Empty, Assert.Single(first.Query(new LaunchWindows(installed)).WindowIds));
    }

    [Fact]
    public void ALaunchThatEndsWhileItReopensItsPagesIsKnownToTheNextOne() {
        using var directory = new StorageDirectory();
        var installed = LaunchEnvironment.Installed;
        {
            var (app, _, _) = DeviceApp(directory);
            using var disposal = app;
            Assert.False(app.Query(new LaunchWindows(installed)).QuitWhileReopening);
            // The launch ends before its pages settle, as a crash would: nothing more is sent.
            app.Send(new BeginReopeningPages());
        }
        {
            var (app, _, _) = DeviceApp(directory);
            using var disposal = app;
            Assert.True(app.Query(new LaunchWindows(installed)).QuitWhileReopening);
            app.Send(new BeginReopeningPages());
            app.Send(new FinishReopeningPages());
            _ = DrainUntil(app, _ => app.Query(new PendingSave()).Revision is null);
        }
        {
            var (app, _, _) = DeviceApp(directory);
            using var disposal = app;
            Assert.False(app.Query(new LaunchWindows(installed)).QuitWhileReopening);
            // A quit the person agreed to ends the launch while its pages still open.
            app.Send(new BeginReopeningPages());
            Assert.Contains(app.Send(new PrepareToQuit(Guid.NewGuid())), change => change is CloseReady { Allowed: true });
            app.Send(new RememberWindowsForLaunch([]));
        }
        var (again, _, _) = DeviceApp(directory);
        using var againDisposal = again;
        Assert.False(again.Query(new LaunchWindows(installed)).QuitWhileReopening);
    }

    private static IEnumerable<ReleaseNotesDue> TakenNotes(CrestApp app) => app.Send(new TakeReleaseNotes()).OfType<ReleaseNotesDue>();

    [Fact]
    public void ALaunchThatFollowsAnUpdateShowsItsReleaseNotesOnceAndTheStoreKeepsTheReleaseLaunchedLast() {
        using var directory = new StorageDirectory();
        {
            // Before setup is completed, a launch shows no notes, but its release is kept.
            var (app, _, _) = DeviceApp(directory, platform: DevicePlatform.Windows);
            using var disposal = app;
            app.Send(new NoteLaunchRelease("0.10.100"));
            Assert.Empty(TakenNotes(app));
            _ = DrainUntil(app, _ => app.Query(new PendingSave()).Revision is null);
        }
        {
            var (app, _, _) = DeviceApp(directory, platform: DevicePlatform.Windows);
            using var disposal = app;
            app.Send(new AdoptSetupCompletion(Completed: true));
            app.Send(new NoteLaunchRelease("0.10.100"));
            Assert.Empty(TakenNotes(app));
            // A later release's notes go to the first window that asks, and only to it.
            app.Send(new NoteLaunchRelease("0.10.101"));
            Assert.Equal([new ReleaseNotesDue("0.10.101")], TakenNotes(app));
            Assert.Empty(TakenNotes(app));
            _ = DrainUntil(app, _ => app.Query(new PendingSave()).Revision is null);
        }
        {
            // The same release again, then an earlier one, shows none.
            var (app, _, _) = DeviceApp(directory, platform: DevicePlatform.Windows);
            using var disposal = app;
            app.Send(new NoteLaunchRelease("0.10.101"));
            Assert.Empty(TakenNotes(app));
            app.Send(new NoteLaunchRelease("0.10.99"));
            Assert.Empty(TakenNotes(app));
        }

        // A device that completed setup under a release that kept none was updated.
        using var updatedDirectory = new StorageDirectory();
        var (updated, _, _) = DeviceApp(updatedDirectory, platform: DevicePlatform.Windows);
        using var updatedDisposal = updated;
        updated.Send(new AdoptSetupCompletion(Completed: true));
        updated.Send(new NoteLaunchRelease("0.10.101"));
        Assert.Equal([new ReleaseNotesDue("0.10.101")], TakenNotes(updated));

        // On iPhone and iPad, the App Store and TestFlight say what changed.
        using var mobileDirectory = new StorageDirectory();
        var (mobile, _, _) = DeviceApp(mobileDirectory, platform: DevicePlatform.Mobile);
        using var mobileDisposal = mobile;
        mobile.Send(new AdoptSetupCompletion(Completed: true));
        mobile.Send(new NoteLaunchRelease("0.10.101"));
        Assert.Empty(TakenNotes(mobile));
    }

    /// The password extension notice is said once on a device, whichever
    /// launch hears of it again, and a store from before it was kept opens.
    [Fact]
    public void APasswordExtensionIsAnnouncedOnceOnADevice() {
        using var directory = new StorageDirectory();
        static IEnumerable<NoticeDue> Noted(CrestApp app) => app.Send(new NotePasswordExtension()).OfType<NoticeDue>();
        {
            var (app, _, _) = DeviceApp(directory);
            app.Dispose();
        }
        using (var older = SqliteConnection.Open(directory.InLibrary(LibraryFile.Device), Sqlite.OpenReadWrite)) older.Execute("DROP TABLE device_said_notice");
        {
            var (app, _, _) = DeviceApp(directory);
            using var disposal = app;
            Assert.Equal([new NoticeDue(ToastNotice.PasswordsLeftToExtension)], Noted(app));
            Assert.Empty(Noted(app));
            _ = DrainUntil(app, _ => app.Query(new PendingSave()).Revision is null);
        }
        var (reopened, _, _) = DeviceApp(directory);
        using var reopenedDisposal = reopened;
        Assert.Empty(Noted(reopened));
    }

    [Fact]
    public void ReleaseNotesStayDueUntilAWindowOpensThem() {
        using var directory = new StorageDirectory();
        var (app, workspace, spaces) = DeviceApp(directory, platform: DevicePlatform.Windows);
        using var disposal = app;
        app.Send(new AdoptSetupCompletion(Completed: true));
        app.Send(new NoteLaunchRelease("0.10.101"));
        var window = Guid.NewGuid();
        var opens = new OpenDueReleaseNotes(window, Channel: null);

        Assert.IsType<WindowNotOpen>(Assert.Throws<Rejected>(() => app.Send(opens)).Rejection);
        app.Send(new OpenWindow(window, workspace, Saved: true, CopyingWindowId: null, ShowingSpaceId: SpaceId(spaces[0]!),
            ShowingTabs: [], RestoresTabs: true));
        Assert.Contains(app.Send(opens), change => change is TabsOpened);
        Assert.Empty(app.Send(opens).OfType<TabsOpened>());
        Assert.Empty(TakenNotes(app));

        // Turned off, an update opens none, and turning them on again waits for the next update.
        app.Send(new SetAppPreferenceSwitch(workspace, AppPreferenceSwitch.OpensReleaseNotesAfterUpdate, false));
        app.Send(new NoteLaunchRelease("0.10.102"));
        Assert.Empty(app.Send(opens).OfType<TabsOpened>());
        app.Send(new NoteLaunchRelease("0.10.103"));
        Assert.Empty(TakenNotes(app));
        app.Send(new SetAppPreferenceSwitch(workspace, AppPreferenceSwitch.OpensReleaseNotesAfterUpdate, true));
        Assert.Empty(app.Send(opens).OfType<TabsOpened>());
        Assert.Empty(TakenNotes(app));
        app.Send(new NoteLaunchRelease("0.10.104"));
        Assert.Contains(app.Send(opens), change => change is TabsOpened);
    }

}
