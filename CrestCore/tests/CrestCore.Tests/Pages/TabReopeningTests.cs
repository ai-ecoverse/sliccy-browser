using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Domain;

using Xunit;

using static CrestCore.Tests.PageFixtures;
using static CrestCore.Tests.SessionFixtures;
using static CrestCore.Tests.StorageFixtures;

namespace CrestCore.Tests;

/// A launch loads again the tabs that were loaded when Crest ended, and only
/// those: never a private window's, one a locked Space holds before it is
/// unlocked, or any once the person turned it off or a launch ended while it
/// reopened them.
public sealed class TabReopeningTests : IDisposable {
    #region Variables

    private readonly StorageDirectory directory = new();
    private readonly TestClock clock = new(new DateTimeOffset(2026, 12, 28, 12, 0, 0, TimeSpan.Zero));
    private readonly Guid window = Guid.NewGuid();

    #endregion

    #region Actions - Fixtures

    public void Dispose() => directory.Dispose();

    /// One run of Crest over the directory's library, on an engine that keeps
    /// a tab's state. The first one turns reopening on.
    private (CrestApp App, Engine Engine, RecordingEngine Binding, Guid Workspace) Run(DevicePlatform platform, JsonNode? session = null) {
        var app = new CrestApp(new AppConfiguration(directory.Path, platform), clock, new TestIds());
        var binding = new RecordingEngine();
        var engine = app.RegisterEngine(new EngineRegistration(EngineKind.Chromium,
            [.. EngineCapability.Required, EngineCapability.PageResidency], IsDefault: true), binding.Run);
        if (app.StoredSync is null) {
            var (_, installed, _) = InstalledDefaults();
            app.Send(new AdoptLegacySession(installed with { Core = Bytes(session!) }, SeedSession()));
        }
        app.Send(new AdoptSetupCompletion(Completed: true));
        var workspace = TestWorkspaces.OpenStored(app).Workspace;
        if (session is not null) app.Send(new SetAppPreferences(workspace, AppPreferences.Default with { ReopensLoadedTabs = true }));
        return (app, engine, binding, workspace);
    }

    /// Starts the launch's window as an app does, on the Start Page of
    /// `startsEmpty` when that is given, and says it is ready.
    private IReadOnlyList<Change> Launch(CrestApp app, Guid workspace, Guid? launching = null, Guid? startsEmpty = null) {
        app.Send(new BeginReopeningPages());
        app.Send(new OpenWindow(launching ?? window, workspace, Saved: true, null, null, [], RestoresTabs: true));
        if (startsEmpty is { } space) app.Send(new ShowTab(launching ?? window, space, null));
        return app.Send(new ReopenTabs(launching ?? window));
    }

    private static StartupBehavior Startup(CrestApp app, Guid workspace, DevicePlatform platform) =>
        app.Query(new LaunchPlan(workspace, platform, LaunchEnvironment.Installed)).Startup;

    /// Waits for the library to hold what the run saved.
    private static void Settle(CrestApp app) => _ = DrainUntil(app, _ => app.Query(new PendingSave()).Revision is null);

    private static Guid[] LoadedTabs(CrestApp app) => [.. app.Pages.All.Select(page => page.TabId).OfType<Guid>()];

    private static Guid[] Asked(IReadOnlyList<Change> changes) =>
        [.. PlatformActionsIn(changes).OfType<LoadHostTab>().Select(asked => asked.TabId)];

    #endregion

    [Fact]
    public void ALaunchLoadsTheTabsThatWereLoadedAFewAtATimeAndReturnsToTheFocusedOne() {
        var fixture = SavedSession();
        var tabs = new List<Guid>();
        Guid focused, unloaded, privateTab;
        {
            var (app, engine, _, workspace) = Run(DevicePlatform.Windows, fixture.Document["session"]!);
            using var disposal = app;
            Launch(app, workspace);
            for (int index = 0; index < 5; index++)
                tabs.Add(ShowNewTab(app, engine, clock, workspace, window, fixture.Space, $"https://tab{index}.example/").Tab);
            (unloaded, var put) = ShowNewTab(app, engine, clock, workspace, window, fixture.Space, "https://unloaded.example/");
            focused = tabs[1];
            app.Send(new ShowTab(window, fixture.Space, focused));
            app.Send(new ReleasePage(put, KeepsState: true));
            app.Send(new ReleasePage(app.Pages.All.Single(page => page.TabId == fixture.Tab).Id, KeepsState: true));
            var privateWorkspace = TestWorkspaces.Open(app, SavedSession().Document["session"]!, WorkspaceKind.Private);
            var privateWindow = Guid.NewGuid();
            app.Send(new OpenWindow(privateWindow, privateWorkspace, Saved: false, null, null, [], RestoresTabs: true));
            privateTab = LiveTab(app, engine, privateWorkspace, privateWindow, app.Workspace(privateWorkspace).Current.Spaces[0].Id).Tab;
            Assert.DoesNotContain(app.Device.LoadedTabs, tab => tab.TabId == privateTab);
            // The last window lets go of its pages as it closes, which is not the person unloading them.
            app.Send(new RememberWindowsForLaunch([window]));
            foreach (var page in app.Pages.All.ToArray()) app.Send(new ReleasePage(page.Id, KeepsState: true));
            Settle(app);
        }
        var (relaunched, again, binding, reopened) = Run(DevicePlatform.Windows);
        using var secondDisposal = relaunched;
        Assert.Equal(StartupBehavior.LastActiveTab, Startup(relaunched, reopened, DevicePlatform.Windows));
        Launch(relaunched, reopened);
        Assert.Equal(focused, relaunched.Device.OpenWindow(window)!.Tab(fixture.Space));
        // The focused tab loads first, then the ones used last, no more than three at once.
        Assert.Equal([focused, tabs[4], tabs[3]], LoadedTabs(relaunched));

        // One that finished makes room for the next, and one that never does stops being waited for.
        var first = relaunched.Pages.All.First(page => page.TabId == focused).Id;
        relaunched.Report(again, new PageCreated(first));
        relaunched.Report(again, new PageStateChanged(first, Showing("https://tab1.example/", isLoading: true)));
        relaunched.Report(again, new PageStateChanged(first, Showing("https://tab1.example/")));
        Assert.Equal([focused, tabs[4], tabs[3], tabs[2]], LoadedTabs(relaunched));
        clock.Advance(TimeSpan.FromSeconds(11));
        Assert.Equal([focused, tabs[4], tabs[3], tabs[2], tabs[0]], LoadedTabs(relaunched));
        Assert.DoesNotContain(unloaded, LoadedTabs(relaunched));
        Assert.DoesNotContain(privateTab, LoadedTabs(relaunched));
        Assert.Equal(5, binding.Commands.OfType<CreatePage>().Count());
    }

    [Fact]
    public void AScenesTabsLoadOneAtATimeInThatSceneUntilTheSystemAsksForMemory() {
        var fixture = SavedSession();
        var other = Guid.NewGuid();
        Guid first, second, third, elsewhere;
        {
            var (app, engine, _, workspace) = Run(DevicePlatform.Mobile, fixture.Document["session"]!);
            using var disposal = app;
            Launch(app, workspace);
            Launch(app, workspace, other);
            first = ShowNewTab(app, engine, clock, workspace, window, fixture.Space, "https://first.example/").Tab;
            second = ShowNewTab(app, engine, clock, workspace, window, fixture.Space, "https://second.example/").Tab;
            third = ShowNewTab(app, engine, clock, workspace, window, fixture.Space, "https://third.example/").Tab;
            elsewhere = ShowNewTab(app, engine, clock, workspace, other, fixture.Space, "https://elsewhere.example/").Tab;
            // The system ends the app without a word.
            app.Send(new FinishReopeningPages());
            Settle(app);
        }
        {
            var (app, engine, _, workspace) = Run(DevicePlatform.Mobile);
            using var disposal = app;
            // The scene keeps its own pages, and the platform is asked for each.
            Assert.Equal([third], Asked(Launch(app, workspace)));
            Assert.Empty(app.Pages.All);
            var page = Guid.NewGuid();
            Assert.Empty(Asked(app.Send(new OpenPage(page, workspace, fixture.Space, third, window))));
            app.Report(engine, new PageCreated(page));
            app.Report(engine, new PageStateChanged(page, Showing("https://third.example/", isLoading: true)));
            app.Report(engine, new PageStateChanged(page, Showing("https://third.example/")));
            Assert.Equal([second], Asked(app.Drain()));
            app.Send(new ReportMemoryPressure(MemoryPressureLevel.Warning));
            clock.Advance(TimeSpan.FromSeconds(11));
            Assert.Empty(Asked(app.Drain()));
            Assert.Empty(Asked(app.Send(new ReopenTabs(window))));
            app.Send(new FinishReopeningPages());
            Settle(app);
        }
        // What stayed unloaded is not loaded again by a later launch.
        var (last, _, _, reopened) = Run(DevicePlatform.Mobile);
        using var lastDisposal = last;
        Assert.Equal([third], last.Device.LoadedTabs.Select(tab => tab.TabId));
        Assert.Equal([third], Asked(Launch(last, reopened)));
        Assert.NotEqual(first, elsewhere);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void ATabALaunchBringsBackIsNoVisitUntilThePersonGoesSomewhere(bool corePages) {
        const string shownUrl = "https://shown.example/", behindUrl = "https://behind.example/", readUrl = "https://read.example/";
        var platform = corePages ? DevicePlatform.Windows : DevicePlatform.Mobile;
        var fixture = SavedSession();
        Guid behind, shown;
        IReadOnlyList<HistoryEntryState> kept;
        static IReadOnlyList<HistoryEntryState> History(CrestApp app, Guid workspace, Guid space) =>
            app.Workspace(workspace).Current.Spaces.First(held => held.Id == space).History;
        {
            var (app, engine, _, workspace) = Run(platform, fixture.Document["session"]!);
            using var disposal = app;
            Launch(app, workspace);
            (behind, var behindPage) = ShowNewTab(app, engine, clock, workspace, window, fixture.Space, behindUrl);
            Browse(app, engine, behindPage, behindUrl, "Behind");
            (shown, var shownPage) = ShowNewTab(app, engine, clock, workspace, window, fixture.Space, shownUrl);
            Browse(app, engine, shownPage, shownUrl, "Shown");
            clock.Now += TimeSpan.FromMinutes(1);
            // Read last, in a page that is no tab.
            var read = Guid.NewGuid();
            app.Send(new OpenPage(read, workspace, fixture.Space, null, window, TransientPresentation.Peek));
            app.Report(engine, new PageCreated(read));
            Browse(app, engine, read, readUrl, "Read");
            app.Send(new ReleasePage(read, KeepsState: false));
            app.Send(new FinishReopeningPages());
            Settle(app);
            kept = History(app, workspace, fixture.Space);
            Assert.Equal([readUrl, shownUrl, behindUrl], kept.Take(3).Select(entry => entry.Url));
        }
        var (relaunched, again, _, reopened) = Run(platform);
        using var secondDisposal = relaunched;
        clock.Now += TimeSpan.FromDays(1);
        Launch(relaunched, reopened);
        Guid PageFor(Guid tab) {
            if (relaunched.Pages.All.FirstOrDefault(page => page.TabId == tab) is { } open) return open.Id;
            var page = Guid.NewGuid();
            relaunched.Send(new OpenPage(page, reopened, fixture.Space, tab, window));
            return page;
        }
        var (first, second) = (PageFor(shown), PageFor(behind));
        foreach (var page in new[] { first, second }) relaunched.Report(again, new PageCreated(page));
        Browse(relaunched, again, first, shownUrl, "Shown today");
        Browse(relaunched, again, second, behindUrl, "Behind");
        // Neither moves up or counts, and an entry still takes the page's new title.
        Assert.Equal(kept.Select(entry => entry.Url == shownUrl ? entry with { Title = "Shown today" } : entry),
            History(relaunched, reopened, fixture.Space));

        // Loading it again, or going elsewhere, is the person's doing.
        Browse(relaunched, again, first, shownUrl, "Shown today");
        Assert.Equal((shownUrl, 2), (History(relaunched, reopened, fixture.Space)[0].Url, History(relaunched, reopened, fixture.Space)[0].VisitCount));
        Browse(relaunched, again, second, readUrl, "Read");
        Assert.Equal((readUrl, 2), (History(relaunched, reopened, fixture.Space)[0].Url, History(relaunched, reopened, fixture.Space)[0].VisitCount));
    }

    [Fact]
    public void AReturnedTabThatLeadsElsewhereAndOneThePersonLoadsAreVisits() {
        const string signIn = "https://behind.example/sign-in", shownUrl = "https://shown.example/";
        var fixture = SavedSession();
        Guid behind, shown;
        {
            var (app, engine, _, workspace) = Run(DevicePlatform.Mobile, fixture.Document["session"]!);
            using var disposal = app;
            Launch(app, workspace);
            (behind, var behindPage) = ShowNewTab(app, engine, clock, workspace, window, fixture.Space, "https://behind.example/");
            Browse(app, engine, behindPage, "https://behind.example/", "Behind");
            (shown, var shownPage) = ShowNewTab(app, engine, clock, workspace, window, fixture.Space, shownUrl);
            Browse(app, engine, shownPage, shownUrl, "Shown");
            app.Send(new FinishReopeningPages());
            Settle(app);
        }
        var (relaunched, again, _, reopened) = Run(DevicePlatform.Mobile);
        using var secondDisposal = relaunched;
        HistoryEntryState Latest() => relaunched.Workspace(reopened).Current.Spaces.First(held => held.Id == fixture.Space).History[0];
        Assert.Equal([shown], Asked(Launch(relaunched, reopened)));
        var redirected = Guid.NewGuid();
        relaunched.Send(new OpenPage(redirected, reopened, fixture.Space, shown, window));
        relaunched.Report(again, new PageCreated(redirected));
        Browse(relaunched, again, redirected, signIn, "Sign in");
        Assert.Equal((signIn, 1), (Latest().Url, Latest().VisitCount));
        // The system asks for memory, so the launch leaves the other to the person.
        relaunched.Send(new ReportMemoryPressure(MemoryPressureLevel.Warning));
        var picked = Guid.NewGuid();
        relaunched.Send(new OpenPage(picked, reopened, fixture.Space, behind, window));
        relaunched.Report(again, new PageCreated(picked));
        Browse(relaunched, again, picked, "https://behind.example/", "Behind");
        Assert.Equal(("https://behind.example/", 2), (Latest().Url, Latest().VisitCount));
    }

    [Fact]
    public void AReturnedTabLoadedAgainAfterItFailedIsAVisit() {
        const string url = "https://offline.example/";
        var fixture = SavedSession();
        Guid tab;
        {
            var (app, engine, _, workspace) = Run(DevicePlatform.Windows, fixture.Document["session"]!);
            using var disposal = app;
            Launch(app, workspace);
            (tab, var page) = ShowNewTab(app, engine, clock, workspace, window, fixture.Space, url);
            Browse(app, engine, page, url, "Offline");
            app.Send(new FinishReopeningPages());
            Settle(app);
        }
        var (relaunched, again, _, reopened) = Run(DevicePlatform.Windows);
        using var secondDisposal = relaunched;
        HistoryEntryState Entry() => relaunched.Workspace(reopened).Current.Spaces.First(held => held.Id == fixture.Space)
            .History.First(entry => entry.Url == url);
        Launch(relaunched, reopened);
        var returned = Assert.Single(relaunched.Pages.All, page => page.TabId == tab).Id;
        relaunched.Report(again, new PageCreated(returned));
        relaunched.Report(again, new NavigationStarted(returned, url, SameDocument: false));
        relaunched.Report(again, new NavigationFailed(returned, new PageFailure(NavigationError.CannotFindServer, url, ReplacedDocument: true, "net", -105)));
        Assert.Equal(1, Entry().VisitCount);
        // The engine reloads it, which the core hears of only as a new navigation.
        Browse(relaunched, again, returned, url, "Offline");
        Assert.Equal(2, Entry().VisitCount);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void TheTabAWindowOpensOnIsNoVisitWhenNoOtherLoads(bool heldBack) {
        const string frontUrl = "https://front.example/", behindUrl = "https://behind.example/";
        var fixture = SavedSession();
        Guid front, behind;
        {
            var (app, engine, _, workspace) = Run(DevicePlatform.Windows, fixture.Document["session"]!);
            using var disposal = app;
            Launch(app, workspace);
            if (!heldBack) app.Send(new SetAppPreferences(workspace, AppPreferences.Default with { ReopensLoadedTabs = false }));
            (behind, var behindPage) = ShowNewTab(app, engine, clock, workspace, window, fixture.Space, behindUrl);
            Browse(app, engine, behindPage, behindUrl, "Behind");
            (front, var frontPage) = ShowNewTab(app, engine, clock, workspace, window, fixture.Space, frontUrl);
            Browse(app, engine, frontPage, frontUrl, "Front");
            // Held back, Crest ends before the launch settles.
            if (!heldBack) app.Send(new FinishReopeningPages());
            Settle(app);
        }
        var (relaunched, again, _, reopened) = Run(DevicePlatform.Windows);
        using var secondDisposal = relaunched;
        int Visits(string url) => relaunched.Workspace(reopened).Current.Spaces.First(held => held.Id == fixture.Space)
            .History.First(entry => entry.Url == url).VisitCount;
        void Open(Guid tab, string url) {
            var page = Assert.Single(relaunched.Pages.All, held => held.TabId == tab).Id;
            relaunched.Report(again, new PageCreated(page));
            Browse(relaunched, again, page, url, "Page");
        }
        Launch(relaunched, reopened);
        Assert.Equal([front], LoadedTabs(relaunched));
        Assert.Equal(front, relaunched.Device.OpenWindow(window)!.Tab(fixture.Space));
        Open(front, frontUrl);
        Assert.Equal(1, Visits(frontUrl));
        relaunched.Send(new ShowTab(window, fixture.Space, behind));
        Open(behind, behindUrl);
        Assert.Equal(2, Visits(behindUrl));
    }

    [Fact]
    public void ALockedSpacesTabsWaitUntilItIsUnlocked() {
        var session = GuardedSession(withOpenSecondSpace: true);
        var (locked, open) = (SpaceId(session["spaces"]![0]!), SpaceId(session["spaces"]![1]!));
        Guid guarded, plain;
        {
            var (app, engine, _, workspace) = Run(DevicePlatform.Windows, session);
            using var disposal = app;
            Unlock(app.Send, workspace, locked);
            Launch(app, workspace);
            guarded = ShowNewTab(app, engine, clock, workspace, window, locked, "https://guarded.example/").Tab;
            app.Send(new ShowSpace(window, open));
            plain = ShowNewTab(app, engine, clock, workspace, window, open, "https://plain.example/").Tab;
            app.Send(new FinishReopeningPages());
            Settle(app);
        }
        var (relaunched, _, binding, reopened) = Run(DevicePlatform.Windows);
        using var secondDisposal = relaunched;
        Launch(relaunched, reopened);
        Assert.Equal([plain], LoadedTabs(relaunched));
        Assert.Single(binding.Commands.OfType<CreatePage>());
        // It is still one to load should Crest end now.
        Assert.Contains(relaunched.Device.LoadedTabs, tab => tab.TabId == guarded);
        Unlock(relaunched.Send, reopened, locked);
        Assert.Contains(guarded, LoadedTabs(relaunched));
    }

    [Fact]
    public void NoTabLoadsBehindTheOneShownOnceTurnedOffOrAfterALaunchThatEndedWhileReopening() {
        var fixture = SavedSession();
        Guid crashing;
        {
            var (app, engine, _, workspace) = Run(DevicePlatform.Windows, fixture.Document["session"]!);
            using var disposal = app;
            Launch(app, workspace);
            crashing = ShowNewTab(app, engine, clock, workspace, window, fixture.Space, "https://crashing.example/").Tab;
            // Crest ends before the launch settles.
            Settle(app);
        }
        {
            var (app, _, _, workspace) = Run(DevicePlatform.Windows);
            using var disposal = app;
            // Its window still returns to the tab it showed.
            Assert.Equal(StartupBehavior.LastActiveTab, Startup(app, workspace, DevicePlatform.Windows));
            Launch(app, workspace);
            Assert.Equal([crashing], LoadedTabs(app));
            // The launch settles by itself, so the next one loads tabs again.
            clock.Advance(TimeSpan.FromMinutes(1));
            Settle(app);
        }
        var (last, engineAgain, _, reopened) = Run(DevicePlatform.Windows);
        using var lastDisposal = last;
        Assert.Equal(StartupBehavior.LastActiveTab, Startup(last, reopened, DevicePlatform.Windows));
        last.Send(new SetAppPreferences(reopened, AppPreferences.Default with { ReopensLoadedTabs = false }));
        Assert.Equal(StartupBehavior.ShowStartPage, Startup(last, reopened, DevicePlatform.Windows));
        Assert.False(last.Workspace(reopened).Current.AppPreferences!.ReopensLoadedTabs);
        last.Send(new OpenWindow(window, reopened, Saved: true, null, null, [], RestoresTabs: true));
        ShowNewTab(last, engineAgain, clock, reopened, window, fixture.Space, "https://loaded.example/");
        Settle(last);
        last.Dispose();
        var (off, _, _, offWorkspace) = Run(DevicePlatform.Windows);
        using var offDisposal = off;
        Assert.NotEmpty(off.Device.LoadedTabs);
        Launch(off, offWorkspace, startsEmpty: fixture.Space);
        Assert.Empty(off.Pages.All);
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void EveryWindowOpensOnTheStartPageOnceTwoLaunchesInARowEndedEarly(bool quits) {
        var fixture = SavedSession();
        var platform = DevicePlatform.Windows;
        LaunchDecision Plan(CrestApp app, Guid workspace) => app.Query(new LaunchPlan(workspace, platform, LaunchEnvironment.Installed));
        Guid shown;
        {
            var (app, engine, _, workspace) = Run(platform, fixture.Document["session"]!);
            using var disposal = app;
            Launch(app, workspace);
            shown = ShowNewTab(app, engine, clock, workspace, window, fixture.Space, "https://crashing.example/").Tab;
            // Crest ends before the launch settles.
            Settle(app);
        }
        {
            var (app, _, _, workspace) = Run(platform);
            using var disposal = app;
            var plan = Plan(app, workspace);
            Assert.Equal((StartupBehavior.LastActiveTab, false), (plan.Startup, plan.HoldsBackEveryPage));
            // Asking twice, as each scene of an iPad does, still counts one launch.
            Launch(app, workspace);
            Launch(app, workspace);
            Settle(app);
        }
        for (int launch = 3; launch <= 4; launch++) {
            var (app, _, _, workspace) = Run(platform);
            using var disposal = app;
            app.Send(new BeginReopeningPages());
            var plan = Plan(app, workspace);
            Assert.Equal((StartupBehavior.ShowStartPage, true), (plan.Startup, plan.HoldsBackEveryPage));
            Assert.False(app.Query(new LaunchPlan(workspace, platform, LaunchEnvironment.Installed with { RequestsIsolatedSession = true }))
                .HoldsBackEveryPage);
            app.Send(new OpenWindow(window, workspace, Saved: true, null, null, [], RestoresTabs: true));
            // The app shows the Start Page the plan asks for before it says the window is ready.
            app.Send(new ShowTab(window, fixture.Space, null));
            app.Send(new ReopenTabs(window));
            Assert.Empty(app.Pages.All);
            Assert.Contains(app.Workspace(workspace).Current.Spaces.SelectMany(space => space.Tabs), tab => tab.Id == shown);
            if (launch == 4) {
                // A quit the person agreed to, or a launch that lasts, starts the count again.
                if (quits) app.Send(new RememberWindowsForLaunch([window]));
                else clock.Advance(TimeSpan.FromMinutes(1));
                Assert.Equal(quits, Plan(app, workspace).HoldsBackEveryPage);
            }
            Settle(app);
        }
        var (last, _, _, reopened) = Run(platform);
        using var lastDisposal = last;
        Assert.False(last.Query(new LaunchWindows(LaunchEnvironment.Installed)).QuitWhileReopening);
        Assert.Equal(StartupBehavior.LastActiveTab, Plan(last, reopened).Startup);
    }
}
