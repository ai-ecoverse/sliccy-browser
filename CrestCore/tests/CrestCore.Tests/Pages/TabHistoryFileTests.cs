using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Domain;

using Xunit;

using static CrestCore.Tests.SessionFixtures;
using static CrestCore.Tests.StorageFixtures;

namespace CrestCore.Tests;

/// The files that keep tabs' back and forward histories across a relaunch:
/// what comes back, what never reaches the disk, and what is removed from it.
public sealed class TabHistoryFileTests {
    #region Types

    /// One launch over `directory`, on a platform whose core opens and
    /// releases its tabs' pages.
    private sealed class Launch : IDisposable {
        public TestClock Clock { get; } = new(DateTimeOffset.UtcNow);
        public RecordingEngine Binding { get; } = new();
        public CrestApp App { get; }
        public Engine Engine { get; }
        public Guid Workspace { get; }
        public Guid Window { get; } = Guid.NewGuid();
        public Guid Space { get; }

        public Launch(StorageDirectory directory, DevicePlatform? platform = null) {
            App = new(new AppConfiguration(directory.Path, platform ?? DevicePlatform.Windows), Clock, new SystemIdSource());
            Engine = App.RegisterEngine(new EngineRegistration(EngineKind.Chromium, EngineCapability.All, IsDefault: true), Binding.Run);
            Binding.OnCommand = command => {
                if (command is CheckBeforeUnload check) App.Report(Engine, new BeforeUnloadAnswered(check.PageId, Proceeds: true));
            };
            if (App.StoredSync is null) {
                var (core, installed, _) = InstalledDefaults();
                App.Send(new AdoptLegacySession(installed with { Core = Bytes(core) }, SeedSession()));
            }
            Workspace = TestWorkspaces.OpenStored(App).Workspace;
            Space = App.Workspace(Workspace).Current.Spaces[0].Id;
            App.Send(new OpenWindow(Window, Workspace, Saved: false, null, Space, [], RestoresTabs: true));
        }

        public void Dispose() => App.Dispose();

        /// A tab in `space` whose page went through `path`, one address after the other.
        public (Guid Tab, Guid Page) Browse(Guid workspace, Guid space, params string[] path) =>
            Browse(workspace, space, TabPlacement.Current, path);

        public (Guid Tab, Guid Page) Browse(Guid workspace, Guid space, TabPlacement placement, params string[] path) {
            var tab = Guid.NewGuid();
            App.Send(new OpenTab(workspace, Window, space, tab, new TabContent(path[^1], View: null, Title: null),
                placement, AfterTabId: null, Shows: false, TabOpening.Beside));
            var page = Open(workspace, space, tab);
            Report(page, path);
            return (tab, page);
        }

        public Guid Open(Guid workspace, Guid space, Guid tab) {
            var page = Guid.NewGuid();
            App.Send(new RestoreTabPage(page, workspace, space, tab, Window));
            App.Report(Engine, new PageCreated(page));
            return page;
        }

        public void Report(Guid page, params string[] path) {
            App.Report(Engine, new PageHistoryReported(page, [.. path.Select(url => new PageHistoryEntry(Guid.NewGuid(), url, url))],
                path.Length - 1));
            App.Drain();
        }

        public IReadOnlyList<string> Back(Guid page) => [.. App.Query(new PageHistoryEntries(page)).Back.Select(entry => entry.Url)];

        public PageRestoreState? Restored(Guid page) =>
            Binding.Commands.OfType<CreatePage>().Single(command => command.PageId == page).RestoreState;
    }

    #endregion

    #region Static Variables

    private const string First = "https://first.example/";
    private const string Second = "https://second.example/";
    private const string Third = "https://third.example/";

    #endregion

    #region Actions - Files

    private static string Folder(StorageDirectory directory) => Path.Combine(directory.Path, TabHistoryFolder.DirectoryName);

    /// The tabs that have a file now.
    private static IReadOnlyList<Guid> Stored(StorageDirectory directory) => !Directory.Exists(Folder(directory)) ? []
        : [.. Directory.GetFiles(Folder(directory), "*.json", SearchOption.AllDirectories).Select(path => Guid.Parse(Path.GetFileNameWithoutExtension(path)))];

    /// Whether the tabs that have a file come to be what `expected` asks for
    /// while the core still writes and removes files. Windows refuses a look
    /// into a folder that is going, which says nothing about what it holds, so
    /// this looks again.
    private static bool Settles(StorageDirectory directory, Func<IReadOnlyList<Guid>, bool> expected) => SpinWait.SpinUntil(() => {
        try {
            return expected(Stored(directory));
        } catch (Exception error) when (error is IOException or UnauthorizedAccessException) {
            return false;
        }
    }, TimeSpan.FromSeconds(10));

    #endregion

    #region Relaunch

    [Fact]
    public void ATabGoesBackAndForwardAfterARelaunch() {
        using var directory = new StorageDirectory();
        Guid unloaded, live, closed;
        var state = new PageRestoreState(Third, [1, 2, 3]);
        using (var launch = new Launch(directory)) {
            // One page unloaded with its engine's state, one still open, and one whose tab closed into the Archive.
            (unloaded, var unloadedPage) = launch.Browse(launch.Workspace, launch.Space, First, Second, Third);
            launch.App.Send(new ReleasePage(unloadedPage, KeepsState: true));
            launch.App.Report(launch.Engine, new PageClosed(unloadedPage, state));
            (live, _) = launch.Browse(launch.Workspace, launch.Space, First, Second);
            (closed, _) = launch.Browse(launch.Workspace, launch.Space, Second, Third);
            launch.App.Send(new CloseTab(launch.Workspace, launch.Window, launch.Space, closed));
        }

        Assert.Equal(new[] { unloaded, live, closed }.Order(), Stored(directory).Order());
        using (var launch = new Launch(directory)) {
            var page = launch.Open(launch.Workspace, launch.Space, unloaded);
            Assert.Equal(state.Url, launch.Restored(page)!.Url);
            Assert.Equal(state.State, launch.Restored(page)!.State);
            launch.Report(page, First, Second, Third);
            Assert.Equal([Second, First], launch.Back(page));

            // Without an engine's state the page loads its address, once, and keeps what lay behind it.
            page = launch.Open(launch.Workspace, launch.Space, live);
            Assert.Null(launch.Restored(page));
            Assert.Equal(Second, Assert.Single(launch.Binding.Commands.OfType<LoadPage>(), load => load.PageId == page).Url);
            launch.Report(page, Second);
            Assert.Equal([First], launch.Back(page));
            launch.App.Send(new StepHistory(page, -1));
            Assert.Equal(First, launch.Binding.Commands.OfType<LoadPage>().Last(load => load.PageId == page).Url);

            launch.App.Send(new RestoreArchivedTab(launch.Workspace, launch.Window, launch.Space, closed));
            page = launch.App.Pages.All.FirstOrDefault(open => open.TabId == closed)?.Id ?? launch.Open(launch.Workspace, launch.Space, closed);
            launch.Report(page, Third);
            Assert.Equal([Second], launch.Back(page));
        }
    }

    /// A host that can read a live page's state hands it over before it may be ended.
    [Fact]
    public void ALivePagesStateComesBackUntilItsHistoryChanges() {
        using var directory = new StorageDirectory();
        Guid kept, moved;
        using (var launch = new Launch(directory)) {
            (kept, var keptPage) = launch.Browse(launch.Workspace, launch.Space, First, Second);
            (moved, var movedPage) = launch.Browse(launch.Workspace, launch.Space, First, Second);
            foreach (var page in new[] { keptPage, movedPage }) launch.App.Send(new KeepPageState(page, [7]));
            launch.Report(movedPage, Third, Second);
        }
        using (var launch = new Launch(directory)) {
            Assert.Equal([7], launch.Restored(launch.Open(launch.Workspace, launch.Space, kept))!.State);
            Assert.Null(launch.Restored(launch.Open(launch.Workspace, launch.Space, moved)));
        }
    }

    /// Changes reach the disk without the app closing, and nothing keeps being written after that.
    [Fact]
    public void AHistoryIsWrittenSoonAfterItChanges() {
        using var directory = new StorageDirectory();
        using var launch = new Launch(directory);
        var (tab, _) = launch.Browse(launch.Workspace, launch.Space, First, Second);
        launch.Clock.Advance(TabHistories.GatheringTime);
        Assert.True(Settles(directory, stored => stored.SequenceEqual([tab])));
    }

    /// Crest can be ended after a tab's address reached the disk and before its
    /// history did, or the other way around, and an older version moves a tab
    /// without its file. The tab stays where it was and keeps what lay behind it.
    [Fact]
    public void ATabWhoseFileIsBehindOrAheadKeepsItsHistory() {
        foreach (var (stored, shows, back, forward) in new (string[] Stored, string Shows, string[] Back, string[] Forward)[] {
            ([First, Second], Third, [Second, First], []),
            ([First, Third, Second], Third, [First], [Second]),
            ([First, Second, Third], First, [], [Second, Third]),
        }) {
            using var directory = new StorageDirectory();
            Guid tab;
            byte[] file;
            using (var launch = new Launch(directory)) (tab, _) = launch.Browse(launch.Workspace, launch.Space, stored);
            string path = Assert.Single(Directory.GetFiles(Folder(directory), "*", SearchOption.AllDirectories));
            file = File.ReadAllBytes(path);
            using (var launch = new Launch(directory)) {
                // The tab's address moves on, and its file is put back as it was.
                PageFixtures.Browse(launch.App, launch.Engine, launch.Open(launch.Workspace, launch.Space, tab), shows, shows);
                Assert.Equal(shows, launch.App.Workspace(launch.Workspace).Current.Spaces[0].Tabs.Single(held => held.Id == tab).Url);
            }
            File.WriteAllBytes(path, file);
            // Ended again before the page showed anything, the file is as good as before.
            using (var launch = new Launch(directory)) {
                var page = launch.Open(launch.Workspace, launch.Space, tab);
                launch.App.Send(new ReleasePage(page, KeepsState: true));
                launch.App.Report(launch.Engine, new PageClosed(page, null));
                page = launch.Open(launch.Workspace, launch.Space, tab);
                Assert.Equal(shows, Assert.Single(launch.Binding.Commands.OfType<LoadPage>(), load => load.PageId == page).Url);
                launch.Report(page, shows);
                Assert.Equal(back, launch.Back(page));
                Assert.Equal(forward, launch.App.Query(new PageHistoryEntries(page)).Forward.Select(entry => entry.Url));
            }
        }
    }

    /// A file that is damaged or from a newer version costs the tab its history and nothing else.
    [Fact]
    public void AFileThatDoesNotFitItsTabIsIgnored() {
        foreach (var spoil in new Action<string>[] {
            path => File.WriteAllText(path, "{"),
            path => File.WriteAllText(path, File.ReadAllText(path).Replace("{\"version\":1,\"history\"", "{\"version\":2,\"history\"", StringComparison.Ordinal)),
            path => File.WriteAllBytes(path, new byte[TabHistoryFolder.MaximumBytes + 1]),
        }) {
            using var directory = new StorageDirectory();
            Guid tab;
            using (var launch = new Launch(directory)) (tab, _) = launch.Browse(launch.Workspace, launch.Space, First, Second);
            spoil(Assert.Single(Directory.GetFiles(Folder(directory), "*", SearchOption.AllDirectories)));
            using (var launch = new Launch(directory)) {
                var page = launch.Open(launch.Workspace, launch.Space, tab);
                Assert.Equal(Second, Assert.Single(launch.Binding.Commands.OfType<LoadPage>(), load => load.PageId == page).Url);
                launch.Report(page, Second);
                Assert.Empty(launch.Back(page));
            }
        }
    }

    #endregion

    #region Privacy

    [Fact]
    public void PrivateBrowsingAndSpacesThatAskForAuthenticationLeaveNoHistoryOnDisk() {
        using var directory = new StorageDirectory();
        Guid guarded = Guid.NewGuid(), open;
        using (var launch = new Launch(directory)) {
            var secret = TestWorkspaces.Open(launch.App, SavedSession().Document["session"]!, WorkspaceKind.Private);
            var hidden = launch.App.Workspace(secret).Current.Spaces[0].Id;
            var window = Guid.NewGuid();
            launch.App.Send(new OpenWindow(window, secret, Saved: false, null, hidden, [], RestoresTabs: true));
            var secretPage = Guid.NewGuid();
            launch.App.Send(new RestoreTabPage(secretPage, secret, hidden, launch.App.Workspace(secret).Current.Spaces[0].Tabs[0].Id, window));
            launch.App.Report(launch.Engine, new PageCreated(secretPage));
            launch.Report(secretPage, First, Second);
            launch.App.Send(new KeepPageState(secretPage, [1]));

            launch.App.Send(new CreateSpace(launch.Workspace, launch.Window, guarded));
            var (_, page) = launch.Browse(launch.Workspace, guarded, First, Second);
            var (_, closing) = launch.Browse(launch.Workspace, guarded, First, Third);
            (open, _) = launch.Browse(launch.Workspace, launch.Space, First, Second);
            launch.Clock.Advance(TabHistories.GatheringTime);
            Assert.True(Settles(directory, stored => stored.Count == 3));

            // Asking for authentication removes what was written while it did not, before it ever locks.
            launch.App.Send(new SetSpaceAccess(launch.Workspace, guarded, SpaceAccessPolicy.DeviceOwnerAuthentication));
            Assert.True(Settles(directory, stored => stored.SequenceEqual([open])));
            TestGrants.Unlock(launch.App.Send, launch.Workspace, guarded);
            launch.Report(page, First, Second, Third);
            launch.App.Send(new KeepPageState(page, [1]));
            launch.App.Send(new ReleasePage(closing, KeepsState: true));
            launch.App.Report(launch.Engine, new PageClosed(closing, new PageRestoreState(Third, [1])));
            launch.Clock.Advance(TabHistories.GatheringTime);
        }
        // Nor does it leave any after a relaunch, unlocked or locked again.
        using (var launch = new Launch(directory)) {
            TestGrants.Unlock(launch.App.Send, launch.Workspace, guarded);
            launch.Browse(launch.Workspace, guarded, First, Second);
            launch.App.Send(new LockSpace(guarded));
            launch.Clock.Advance(TabHistories.GatheringTime);
        }
        Assert.Equal([open], Stored(directory));
        Assert.Equal(open.ToString(), Path.GetFileNameWithoutExtension(Assert.Single(Directory.GetFiles(Folder(directory), "*", SearchOption.AllDirectories))));
        Assert.Single(Directory.GetDirectories(Folder(directory)));
    }

    /// A Space being deleted, one that returns to its saved address, and files
    /// nothing owns leave nothing behind; past the limit the oldest goes.
    [Fact]
    public void FilesGoWithTheirTabs() {
        using var directory = new StorageDirectory();
        Guid kept;
        using (var launch = new Launch(directory)) {
            var deleted = Guid.NewGuid();
            launch.App.Send(new CreateSpace(launch.Workspace, launch.Window, deleted));
            launch.Browse(launch.Workspace, deleted, First, Second);
            var (returning, returningPage) = launch.Browse(launch.Workspace, launch.Space, TabPlacement.Saved, First, Second);
            launch.App.Send(new ReleasePage(returningPage, KeepsState: true));
            (kept, _) = launch.Browse(launch.Workspace, launch.Space, First, Third);
            launch.Clock.Advance(TabHistories.GatheringTime);
            Assert.True(Settles(directory, stored => stored.Count == 3));
            launch.App.Send(new BeginDeletingSpace(launch.Workspace, launch.Window, deleted, Guid.NewGuid()));
            launch.App.Send(new ChooseSavedTabClose(launch.Workspace, SavedTabClosePolicy.ReturnToSavedUrl));
            launch.App.Send(new CloseTab(launch.Workspace, launch.Window, launch.Space, returning));
        }
        Assert.Equal([kept], Stored(directory));

        var stray = Path.Combine(Folder(directory), Guid.NewGuid().ToString());
        Directory.CreateDirectory(stray);
        File.WriteAllText(Path.Combine(stray, Guid.NewGuid() + ".json"), "{}");
        File.WriteAllText(Path.Combine(stray, Guid.NewGuid() + ".json.pending"), "{}");
        using (new Launch(directory)) { }
        Assert.Equal([kept], Stored(directory));
        Assert.Single(Directory.GetFiles(Folder(directory), "*", SearchOption.AllDirectories));

        using (var folder = new TabHistoryFolder(directory.Path)) {
            var (space, first) = folder.Tabs.Single();
            for (int index = 0; index < TabHistoryFolder.MaximumTabsPerSpace; index++) folder.Write(space, Guid.NewGuid(), [1]);
            Assert.DoesNotContain((space, first), folder.Tabs);
            Assert.Equal(TabHistoryFolder.MaximumTabsPerSpace, folder.Tabs.Count);
        }
        Assert.Equal(TabHistoryFolder.MaximumTabsPerSpace, Stored(directory).Count);
    }

    /// The Apple apps keep these histories themselves until the core opens
    /// their pages, so only one of the two ever writes.
    [Fact]
    public void ACoreWhosePlatformOpensItsPagesWritesNone() {
        foreach (var platform in new[] { DevicePlatform.Desktop, DevicePlatform.Mobile }) {
            using var directory = new StorageDirectory();
            using (var launch = new Launch(directory, platform)) launch.Browse(launch.Workspace, launch.Space, First, Second);
            Assert.False(Directory.Exists(Folder(directory)));
        }
    }

    #endregion
}
