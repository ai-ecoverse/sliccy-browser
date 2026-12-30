using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.JournalContractFixtures;
using static CrestCore.Tests.PageFixtures;
using static CrestCore.Tests.SessionFixtures;
using static CrestCore.Tests.StorageFixtures;
using static CrestCore.Tests.SyncFixtures;

namespace CrestCore.Tests;

public sealed class BorrowedWindowTests {
    [Fact]
    public void GuidePracticeDoesNotCountAsAFullBrowsingWindowForQuit() {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Windows));
        var workspaceId = TestWorkspaces.Open(app, SavedSession().Document["session"]!);
        var browser = Guid.NewGuid();
        app.Send(new OpenWindow(browser, workspaceId, Saved: false, null, null, [], RestoresTabs: true));
        var practiceWorkspaceId = TestWorkspaces.Opened(app.Send(new OpenWorkspace(WorkspaceKind.Practice, Seed: null)));
        var practice = Guid.NewGuid();
        app.Send(new OpenWindow(practice, practiceWorkspaceId, Saved: false, null, null, [], RestoresTabs: true));

        Assert.True(app.Query(new WindowCloseQuits(browser)));
        Assert.False(app.Query(new WindowCloseQuits(practice)));

        var otherBrowser = Guid.NewGuid();
        app.Send(new OpenWindow(otherBrowser, workspaceId, Saved: false, null, null, [], RestoresTabs: true));
        Assert.False(app.Query(new WindowCloseQuits(browser)));
        Assert.False(app.Query(new WindowCloseQuits(otherBrowser)));
        app.Send(new CloseWindow(otherBrowser));
        Assert.True(app.Query(new WindowCloseQuits(browser)));
        app.Send(new CloseWindow(browser));
        Assert.False(app.Query(new WindowCloseQuits(practice)));
    }

    [Fact]
    public void BlankWindowReloadsItsWorkspaceAndCountsAlongsidePrivateBrowsing() {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Windows));
        var ownerId = TestWorkspaces.Open(app, SavedSession().Document["session"]!);
        var space = app.Workspace(ownerId).Current.Spaces[0];
        var frame = Guid.NewGuid();
        var open = new OpenBorrowedWindow(frame, ownerId, space.Id, space.ProfileId);
        var workspaceId = TestWorkspaces.Opened(app.Send(open));
        Assert.True(app.Query(new WindowCloseQuits(frame)));
        var tab = Guid.NewGuid();
        app.Send(new OpenTab(workspaceId, frame, space.Id, tab, new TabContent("https://example.org/", null, "Borrowed"),
            TabPlacement.Current, null, true, TabOpening.Beside));

        var reloaded = app.Send(open);
        var reopened = Assert.Single(reloaded.OfType<WorkspaceOpened>());
        Assert.Equal(workspaceId, reopened.WorkspaceId);
        Assert.Contains(reopened.Session.Spaces[0].Tabs, item => item.Id == tab);
        Assert.Equal(frame, Assert.Single(reloaded.OfType<WindowChanged>()).Window.Id);

        var privateFrame = Guid.NewGuid();
        var privateId = TestWorkspaces.Opened(app.Send(new OpenPrivateWindowWorkspace(privateFrame)));
        app.Send(new OpenWindow(privateFrame, privateId, Saved: false, null, null, [], RestoresTabs: true));
        Assert.False(app.Query(new WindowCloseQuits(frame)));
        Assert.False(app.Query(new WindowCloseQuits(privateFrame)));
        Assert.Empty(app.Send(new CloseBorrowedWindow(privateFrame)).OfType<WorkspaceClosed>());

        var closed = app.Send(new CloseBorrowedWindow(frame));
        Assert.Contains(new WindowClosed(frame), closed);
        Assert.Contains(new WorkspaceClosed(workspaceId), closed);
        Assert.True(app.Query(new WindowCloseQuits(privateFrame)));
        Assert.DoesNotContain(app.Workspace(ownerId).Current.Spaces[0].Tabs, item => item.Id == tab);
    }

    [Fact]
    public void TabWindowDropMovesItsLivePageWithTheTab() {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Windows));
        var binding = new RecordingEngine();
        var engine = app.RegisterEngine(new EngineRegistration(EngineKind.Chromium, EngineCapability.Required, IsDefault: true),
            binding.Run);
        var owner = TestWorkspaces.Open(app, SavedSession().Document["session"]!);
        var space = app.Workspace(owner).Current.Spaces[0];
        var source = Guid.NewGuid();
        var destination = Guid.NewGuid();
        var tab = Guid.NewGuid();
        app.Send(new OpenWindow(source, owner, Saved: false, null, space.Id, [], RestoresTabs: false));
        app.Send(new OpenTab(owner, source, space.Id, tab, new TabContent("https://example.org/", null, "Tab"),
            TabPlacement.Current, null, true, TabOpening.Beside));
        var page = HostedPage(app, owner, space.Id, tab, source);
        app.Report(engine, new PageCreated(page));
        var borrowed = TestWorkspaces.Opened(app.Send(new OpenBorrowedWindow(destination, owner, space.Id, space.ProfileId)));

        var drop = new DropTabInWindow(owner, source, space.Id, space.ProfileId, tab, destination, page);
        Assert.Throws<Rejected>(() => app.Send(drop with { PageId = null }));
        Assert.Contains(app.Workspace(owner).Current.Spaces[0].Tabs, item => item.Id == tab);
        Assert.Equal(source, app.Pages.Hosted(page)?.WindowId);

        var moved = app.Send(drop);
        Assert.DoesNotContain(app.Workspace(owner).Current.Spaces[0].Tabs, item => item.Id == tab);
        Assert.Contains(app.Workspace(borrowed).Current.Spaces[0].Tabs, item => item.Id == tab);
        Assert.Contains(moved.OfType<PageChanged>(), change => change.Page.Id == page && change.Page.WindowId == destination
            && change.Page.WorkspaceId == borrowed && change.Page.TabId == tab);
    }

    /// Only the dragged tab is kept: a tab the person opened in the window goes with it.
    [Theory]
    [InlineData("close")]
    [InlineData("workspace")]
    [InlineData("frame")]
    [InlineData("tab")]
    public void ATabDraggedOutGoesToItsSpacesArchiveWhenItsWindowCloses(string way) {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Windows));
        var owner = TestWorkspaces.Open(app, SavedSession().Document["session"]!);
        var space = app.Workspace(owner).Current.Spaces[0];
        var (source, destination, dragged, opened) = (Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        app.Send(new OpenWindow(source, owner, Saved: false, null, space.Id, [], RestoresTabs: false));
        app.Send(new OpenTab(owner, source, space.Id, dragged, new TabContent("https://example.org/", null, "Dragged"),
            TabPlacement.Current, null, true, TabOpening.Beside));
        var borrowed = TestWorkspaces.Opened(app.Send(new OpenBorrowedWindow(destination, owner, space.Id, space.ProfileId)));
        app.Send(new DropTabInWindow(owner, source, space.Id, space.ProfileId, dragged, destination, null));
        app.Send(new OpenTab(borrowed, destination, space.Id, opened, new TabContent("https://example.com/", null, "Opened"),
            TabPlacement.Current, null, true, TabOpening.Beside));

        SpaceState Owner() => app.Workspace(owner).Current.Spaces.Single(candidate => candidate.Id == space.Id);
        Assert.DoesNotContain(Owner().ArchivedTabs, archived => archived.Tab.Id == dragged);
        var ways = new Dictionary<string, Action> {
            ["close"] = () => app.Send(new CloseBorrowedWindow(destination)),
            ["workspace"] = () => app.Send(new CloseWorkspace(borrowed)),
            ["frame"] = () => app.TransientFrameRemoved(destination),
            ["tab"] = () => {
                app.Send(new CloseTab(borrowed, destination, space.Id, dragged, null));
                app.Send(new CloseBorrowedWindow(destination));
            }
        };
        ways[way]();

        var kept = Assert.Single(Owner().ArchivedTabs, archived => archived.Tab.Id == dragged);
        Assert.Equal((ArchiveReason.Closed, "https://example.org/", TabPlacement.Current), (kept.Reason, kept.Tab.Url, kept.Tab.Placement));
        Assert.DoesNotContain(Owner().ArchivedTabs, archived => archived.Tab.Id == opened);
        app.Send(new CloseBorrowedWindow(destination));
        Assert.Single(Owner().ArchivedTabs, archived => archived.Tab.Id == dragged);
    }

    /// Quitting closes no workspace on every platform, and the window doesn't reopen.
    [Fact]
    public void ATabDraggedOutIsInItsSpacesArchiveAfterCrestQuitsAndOpensAgain() {
        using var directory = new StorageDirectory();
        var (source, destination, dragged) = (Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        Guid spaceId;
        {
            var (app, owner, _) = DeviceApp(directory);
            using var disposal = app;
            var space = app.Workspace(owner).Current.Spaces[0];
            spaceId = space.Id;
            app.Send(new OpenWindow(source, owner, Saved: true, null, spaceId, [], RestoresTabs: false));
            app.Send(new OpenTab(owner, source, spaceId, dragged, new TabContent("https://example.org/", null, "Dragged"),
                TabPlacement.Current, null, true, TabOpening.Beside));
            app.Send(new OpenBorrowedWindow(destination, owner, spaceId, space.ProfileId));
            app.Send(new DropTabInWindow(owner, source, spaceId, space.ProfileId, dragged, destination, null));
            app.Send(new RememberWindowsForLaunch([destination, source]));
        }
        var (relaunched, workspace, _) = DeviceApp(directory);
        using var relaunchedDisposal = relaunched;
        var restored = relaunched.Workspace(workspace).Current.Spaces.Single(space => space.Id == spaceId);
        Assert.Single(restored.ArchivedTabs, archived => archived.Tab.Id == dragged);
    }

    /// Crest ended by force closes nothing, so the file must already hold the tab.
    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void ATabDraggedOutIsNotLostWhenCrestEndsWithoutQuitting(bool goesBack) {
        using var directory = new StorageDirectory();
        using var copy = new StorageDirectory();
        var (source, destination, dragged) = (Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        var (app, owner, _) = DeviceApp(directory);
        using var disposal = app;
        var space = app.Workspace(owner).Current.Spaces[0];
        app.Send(new OpenWindow(source, owner, Saved: true, null, space.Id, [], RestoresTabs: false));
        app.Send(new OpenTab(owner, source, space.Id, dragged, new TabContent("https://example.org/", null, "Dragged"),
            TabPlacement.Current, null, true, TabOpening.Beside));
        var borrowed = TestWorkspaces.Opened(app.Send(new OpenBorrowedWindow(destination, owner, space.Id, space.ProfileId)));
        app.Send(new DropTabInWindow(owner, source, space.Id, space.ProfileId, dragged, destination, null));
        // The Archive doesn't list a tab that is still open.
        Assert.DoesNotContain(app.Workspace(owner).Current.Spaces.SelectMany(kept => kept.ArchivedTabs), archived => archived.Tab.Id == dragged);
        if (goesBack) app.Send(new DropTabInWindow(borrowed, destination, space.Id, space.ProfileId, dragged, source, null));

        Copy(directory, copy);
        var (relaunched, workspace, _) = DeviceApp(copy);
        using var relaunchedDisposal = relaunched;
        var restored = relaunched.Workspace(workspace).Current.Spaces.Single(kept => kept.Id == space.Id);
        Assert.Equal(goesBack, restored.Tabs.Any(tab => tab.Id == dragged));
        Assert.Equal(!goesBack, restored.ArchivedTabs.Any(archived => archived.Tab.Id == dragged));
    }

    /// The cloud still holds a tab dragged out as open, which must not open it a second time.
    [Theory]
    [InlineData(false, false)]
    [InlineData(false, true)]
    [InlineData(true, false)]
    [InlineData(true, true)]
    public void ATabDraggedOutStaysOutWhenCloudRecordsArrive(bool saved, bool goesBack) {
        using var directory = new StorageDirectory();
        var (source, destination, dragged, arriving) = (Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        var (app, owner, _) = DeviceApp(directory);
        using var disposal = app;
        var space = app.Workspace(owner).Current.Spaces[0];
        app.Send(new OpenWindow(source, owner, Saved: true, null, space.Id, [], RestoresTabs: false));
        app.Send(new OpenTab(owner, source, space.Id, dragged, new TabContent("https://example.org/", null, "Dragged"),
            saved ? TabPlacement.Saved : TabPlacement.Current, null, true, TabOpening.Beside));
        app.StoredSync!.Flush();
        var borrowed = TestWorkspaces.Opened(app.Send(new OpenBorrowedWindow(destination, owner, space.Id, space.ProfileId)));
        app.Send(new DropTabInWindow(owner, source, space.Id, space.ProfileId, dragged, destination, null));

        app.Send(new MergeSyncRecords([Cloud(SavedRecord(SyncRecordKind.Tab, TabValue(TabOf(arriving), space.Id), clock: 5, Guid.NewGuid()))]));

        SpaceState Owner() => app.Workspace(owner).Current.Spaces.Single(kept => kept.Id == space.Id);
        Assert.Contains(Owner().Tabs, tab => tab.Id == arriving);
        Assert.DoesNotContain(Owner().Tabs, tab => tab.Id == dragged);
        Assert.Contains(app.Workspace(borrowed).Current.Spaces[0].Tabs, tab => tab.Id == dragged);

        if (goesBack) app.Send(new DropTabInWindow(borrowed, destination, space.Id, space.ProfileId, dragged, source, null));
        else app.Send(new CloseBorrowedWindow(destination));
        bool open = saved || goesBack;
        Assert.Equal(open ? 1 : 0, Owner().Tabs.Count(tab => tab.Id == dragged));
        Assert.Equal(open ? 0 : 1, Owner().ArchivedTabs.Count(archived => archived.Tab.Id == dragged));
        app.StoredSync!.Flush();
        Assert.Equal(open, Journaled(app.StoredSync, SyncRecordKind.Tab.Name, dragged)["tombstone"] is null);
    }

    /// A saved tab belongs to its folder and address, however it comes back.
    [Theory]
    [InlineData("window", true)]
    [InlineData("tab", true)]
    [InlineData("back", true)]
    [InlineData("ended", true)]
    [InlineData("window", false)]
    [InlineData("back", false)]
    public void ASavedTabDraggedOutReturnsToItsPlace(string way, bool keepsFolder) {
        using var directory = new StorageDirectory();
        using var copy = new StorageDirectory();
        var (source, destination, folder, last) = (Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        Guid[] saved = [Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid()];
        var (app, owner, _) = DeviceApp(directory);
        using var disposal = app;
        var space = app.Workspace(owner).Current.Spaces[0];
        app.Send(new OpenWindow(source, owner, Saved: true, null, space.Id, [], RestoresTabs: false));
        foreach (var id in saved.Append(last))
            app.Send(new OpenTab(owner, source, space.Id, id, new TabContent("https://example.org/", null, "Saved"),
                TabPlacement.Saved, null, true, TabOpening.Beside));
        app.Send(new CreateFolder(owner, space.Id, folder, TabPlacement.Saved, null, "Folder", null, null, saved, LeavesSplits: false));
        app.Send(new FileTabs(owner, source, space.Id, new([last], [], [last]), TabPlacement.Saved, null, null, null, LeavesSplits: false));
        SpaceState Owner() => app.Workspace(owner).Current.Spaces.Single(kept => kept.Id == space.Id);
        var before = Owner();
        var dragged = before.Tabs.Where(tab => tab.FolderId == folder).ElementAt(1);
        var borrowed = TestWorkspaces.Opened(app.Send(new OpenBorrowedWindow(destination, owner, space.Id, space.ProfileId)));
        app.Send(new DropTabInWindow(owner, source, space.Id, space.ProfileId, dragged.Id, destination, null));
        Assert.DoesNotContain(Owner().Tabs, tab => tab.Id == dragged.Id);
        if (!keepsFolder) app.Send(new DeleteFolder(owner, space.Id, folder));

        var ways = new Dictionary<string, Func<SpaceState>> {
            ["window"] = () => {
                app.Send(new CloseBorrowedWindow(destination));
                return Owner();
            },
            ["tab"] = () => {
                app.Send(new CloseTab(borrowed, destination, space.Id, dragged.Id, null));
                app.Send(new CloseBorrowedWindow(destination));
                return Owner();
            },
            ["back"] = () => {
                app.Send(new DropTabInWindow(borrowed, destination, space.Id, space.ProfileId, dragged.Id, source, null));
                return Owner();
            },
            ["ended"] = () => {
                Copy(directory, copy);
                var (relaunched, workspace, _) = DeviceApp(copy);
                using var relaunchedDisposal = relaunched;
                return relaunched.Workspace(workspace).Current.Spaces.Single(kept => kept.Id == space.Id);
            }
        };
        var after = ways[way]();

        var returned = after.Tabs.Single(tab => tab.Id == dragged.Id);
        Assert.Equal((TabPlacement.Saved, keepsFolder ? folder : null, dragged.SavedUrl),
            (returned.Placement, returned.FolderId, returned.SavedUrl));
        var order = before.Tabs.Where(tab => tab.Placement == TabPlacement.Saved).Select(tab => tab.Id);
        Assert.Equal(keepsFolder ? order : order.Where(id => id != dragged.Id).Append(dragged.Id),
            after.Tabs.Where(tab => tab.Placement == TabPlacement.Saved).Select(tab => tab.Id));
        Assert.DoesNotContain(after.ArchivedTabs, archived => archived.Tab.Id == dragged.Id);
    }

    [Theory]
    [InlineData(10, 0, false)]
    [InlineData(30, -25, false)]
    [InlineData(30, 0, true)]
    public void LinkPullOnlyCommitsBeyondItsOriginAndWhileNotReturning(double distance, double speed, bool opens) {
        using var app = new CrestApp();
        Assert.Equal(opens, app.Query(new ShouldOpenLinkPull(distance, 0, speed, 0)));
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void RemovedTransientFrameDropsItsPagesAndLeavesTheBrowserAsTheLastWindow(bool isPrivate) {
        using var app = new CrestApp(new AppConfiguration(null, DevicePlatform.Windows));
        var binding = new RecordingEngine();
        var engine = app.RegisterEngine(new EngineRegistration(EngineKind.Chromium, EngineCapability.Required, IsDefault: true),
            binding.Run);
        var ownerId = TestWorkspaces.Open(app, SavedSession().Document["session"]!);
        var space = app.Workspace(ownerId).Current.Spaces[0];
        var browser = Guid.NewGuid();
        app.Send(new OpenWindow(browser, ownerId, Saved: false, null, space.Id, [], RestoresTabs: false));
        var frame = Guid.NewGuid();
        var opened = isPrivate
            ? app.Send(new OpenPrivateWindowWorkspace(frame))
            : app.Send(new OpenBorrowedWindow(frame, ownerId, space.Id, space.ProfileId));
        var workspace = Assert.Single(opened.OfType<WorkspaceOpened>());
        var transientSpace = Assert.Single(workspace.Session.Spaces);
        if (isPrivate) app.Send(new OpenWindow(frame, workspace.WorkspaceId, Saved: false, null, null, [], RestoresTabs: false));
        var page = Guid.NewGuid();
        app.Send(new OpenPage(page, workspace.WorkspaceId, transientSpace.Id, null, frame));
        app.Report(engine, new PageCreated(page));
        Assert.False(app.Query(new WindowCloseQuits(browser)));

        var closed = app.TransientFrameRemoved(frame);
        Assert.Contains(new PageRemoved(page), closed);
        Assert.Contains(new WindowClosed(frame), closed);
        Assert.Contains(new WorkspaceClosed(workspace.WorkspaceId), closed);
        Assert.Null(app.Device.Attached(workspace.WorkspaceId));
        Assert.True(app.Query(new WindowCloseQuits(browser)));
        Assert.Empty(app.TransientFrameRemoved(frame).OfType<WorkspaceClosed>());
        Assert.NotNull(app.Device.Attached(ownerId));
    }

    /// What is on disk now, as a launch after Crest ended by force finds it.
    private static void Copy(StorageDirectory directory, StorageDirectory copy) {
        foreach (string file in Directory.GetFiles(directory.Path, "*", SearchOption.AllDirectories)) {
            string target = Path.Combine(copy.Path, Path.GetRelativePath(directory.Path, file));
            Directory.CreateDirectory(Path.GetDirectoryName(target)!);
            File.Copy(file, target, overwrite: true);
        }
    }
}
