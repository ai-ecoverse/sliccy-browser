using CrestCore.Contracts;

namespace CrestCore.Application;

/// The tabs a launch loads again: those that were loaded when Crest ended.
/// They load once the window that hosted them is ready, the ones on screen
/// first and then the ones used last, a few at a time, without being shown. A
/// tab of a locked Space waits until the Space is unlocked, and one that
/// closed or loaded by itself is done. Memory pressure leaves the rest
/// unloaded, and so does a person who turned reopening off.
///
/// It also keeps what the next launch loads again: the tabs of the persistent
/// session loaded now, with the ones still waiting. A private window's tabs
/// are never among them.
internal sealed class TabReopening {
    #region Types

    /// A tab on its way back: the timer that stops waiting for it, and how far
    /// its page has come.
    private sealed class Load(IDisposable limit) {
        public IDisposable Limit { get; } = limit;
        public bool HasPage { get; set; }
        public bool HasStarted { get; set; }
    }

    #endregion

    #region Static Variables

    /// How long a tab holds up the ones after it while its page loads.
    private static readonly TimeSpan LoadLimit = TimeSpan.FromSeconds(10);

    /// How long the pages a launch reopened take to settle. A launch that ends
    /// before then ended while it reopened them.
    private static readonly TimeSpan SettleTime = TimeSpan.FromMinutes(1);

    #endregion

    #region Variables

    private readonly Device device;

    /// The tabs still to load, and the ones loading.
    private readonly List<LoadedTab> waiting;
    private readonly Dictionary<LoadedTab, Load> loading = [];

    /// The tabs whose next page is the launch's doing: those it loads again
    /// and the ones its windows open on, until a page opens for them.
    private readonly HashSet<LoadedTab> returning;

    /// The windows this launch reopens, and those ready to load tabs.
    private readonly IReadOnlySet<Guid> expected;
    private readonly HashSet<Guid> ready = [];

    private bool begun;
    private bool settled;

    /// Whether this launch loads no tab but the one each window shows, because
    /// the previous one ended while it reopened its pages, on a platform that
    /// doesn't ask.
    internal bool HoldsBack => device.QuitWhileReopening && !device.Platform.Tabs.AsksToReopenPages;

    #endregion

    #region Constructors

    /// Starts from the tabs the previous run of Crest left loaded.
    public TabReopening(Device device) {
        ArgumentNullException.ThrowIfNull(device);
        this.device = device;
        waiting = [.. device.LoadedTabs];
        returning = [.. waiting];
        expected = device.SavedWindowsForLaunch().ToHashSet();
    }

    #endregion

    #region Actions - Launch

    /// The launch starts showing its windows' pages, and loads the other tabs
    /// again if `reopens`. Throws `StorageException` when the device store
    /// cannot say so.
    internal void Begin(bool reopens, CoreTurn turn) {
        if (!reopens) Stop();
        else if (HoldsBack) waiting.Clear();
        device.BeginReopeningPages();
        begun = true;
        settled = false;
        _ = turn.App.After(SettleTime, later => {
            settled = true;
            Continue(later);
        });
    }

    /// The window `windowId` shows what it opened with, so the tabs it hosted
    /// may load behind it. A window over another workspace, such as a private
    /// one, hosts none of them.
    internal void Ready(Guid windowId) {
        if (device.OpenWindow(windowId)?.WorkspaceId != device.PersistentWorkspace) return;
        if (HoldsBack || !(device.PersistentPreferences() ?? AppPreferences.Default).ReopensLoadedTabs) StopBehind(windowId);
        ready.Add(windowId);
    }

    /// Whether the window `windowId` waits for its launch to say what it opens
    /// with, so that no page opens for a tab the launch then leaves.
    internal bool AwaitsLaunch(Guid windowId) => begun && !settled && expected.Contains(windowId) && !ready.Contains(windowId);

    /// Only the tabs the windows show load, so any other the person opens
    /// later is their doing. A window still to come has its say then.
    private void StopBehind(Guid windowId) {
        waiting.Clear();
        returning.RemoveWhere(tab => (tab.WindowId == windowId || !expected.Contains(tab.WindowId)) && !loading.ContainsKey(tab)
            && !(device.PersistentWorkspace is { } workspaceId && device.Shows(workspaceId, tab.SpaceId, tab.TabId)));
    }

    /// The tabs still waiting stay unloaded.
    internal void Stop() {
        waiting.Clear();
        returning.IntersectWith(loading.Keys);
    }

    /// Whether a page opening for `tabId` in `windowId` brings back what the
    /// tab showed when Crest ended. True once for each tab the launch loads:
    /// a page it opens later is the person's doing.
    internal bool Returns(Guid workspaceId, Guid windowId, Guid tabId) => workspaceId == device.PersistentWorkspace
        && returning.RemoveWhere(tab => tab.TabId == tabId
            && (device.Platform.SharesPagesAcrossWindows || tab.WindowId == windowId)) > 0;

    #endregion

    #region Actions - Loading

    /// Loads the next tabs once earlier ones finished, and keeps what the next
    /// launch loads again: never a tab of the managed account's Space, whose
    /// pages wait until its account passes the checks of its window. Does
    /// nothing before the persistent session opens, or once Crest is ending.
    internal void Continue(CoreTurn turn) {
        if (device.KeepsLoadedTabs || device.PersistentWorkspace is not { } workspaceId
            || device.Attached(workspaceId) is not { } workspace) return;
        var pages = turn.App.Pages;
        foreach (var tab in loading.Keys.Where(tab => IsDone(tab, PageOf(tab, workspaceId, pages))).ToArray()) Finish(tab);
        waiting.RemoveAll(tab => IsGone(tab, workspace) || PageOf(tab, workspaceId, pages) is not null);
        while (loading.Count < device.Platform.Tabs.TabsReopenedAtOnce && Next(workspace, workspaceId) is var (tab, windowId))
            Reopen(tab, windowId, workspaceId, turn);
        if (begun && settled && loading.Count == 0) {
            begun = false;
            device.FinishReopeningPages();
        }
        device.KeepLoadedTabs([.. pages.All
            .Where(page => page.WorkspaceId == workspaceId && page.Phase.HoldsEnginePage && page.TabId is not null
                && workspace.Current.Space(page.SpaceId) is not { IsManaged: true })
            .Select(page => new LoadedTab(page.WindowId, page.SpaceId, page.TabId!.Value))
            .Concat(waiting).Concat(loading.Keys).DistinctBy(tab => (tab.WindowId, tab.TabId))
            .OrderBy(tab => tab.TabId).ThenBy(tab => tab.WindowId)]);
    }

    /// The waiting tab to load next and the window to host it, or null while
    /// none can load.
    private (LoadedTab Tab, Guid WindowId)? Next(NativeSessionAuthority workspace, Guid workspaceId) {
        var session = workspace.Current;
        return waiting
            .Select(tab => (Tab: tab, WindowId: Host(tab), Space: session.ViewedSpace(tab.SpaceId)))
            .Where(next => next.WindowId is not null && next.Space is not null && !workspace.IsLocked(next.Space))
            .OrderByDescending(next => device.Shows(workspaceId, next.Tab.SpaceId, next.Tab.TabId))
            .ThenByDescending(next => next.Space!.Tabs.First(tab => tab.Id == next.Tab.TabId).LastActivatedAt)
            .Select(next => ((LoadedTab, Guid)?)(next.Tab, next.WindowId!.Value)).FirstOrDefault();
    }

    /// The window that hosts `tab`: its own once that is ready, or another
    /// ready one where the windows share their pages and its own is not one
    /// this launch still opens. Null while it waits for its window.
    private Guid? Host(LoadedTab tab) {
        if (ready.Contains(tab.WindowId) && device.OpenWindow(tab.WindowId) is not null) return tab.WindowId;
        if (!device.Platform.SharesPagesAcrossWindows || expected.Contains(tab.WindowId) && !ready.Contains(tab.WindowId)) return null;
        return ready.Where(id => device.OpenWindow(id) is not null).Select(id => (Guid?)id).FirstOrDefault();
    }

    /// Loads `tab` in `windowId` without showing it: the core opens its page,
    /// or asks the platform where that hosts its pages itself.
    private void Reopen(LoadedTab tab, Guid windowId, Guid workspaceId, CoreTurn turn) {
        waiting.Remove(tab);
        if (device.Platform.Tabs.ManagesTabPageResidency) {
            try {
                new RestoreTabPage(turn.Ids.Next(), workspaceId, tab.SpaceId, tab.TabId, windowId).Apply(turn.App.Pages, turn);
            } catch (Rejected) {
                // No engine opens it now, so the tab stays unloaded.
                return;
            }
        } else {
            turn.Changes.Publish(new PlatformActionRequested(windowId, new LoadHostTab(tab.SpaceId, tab.TabId)));
        }
        loading[tab] = new(turn.App.After(LoadLimit, later => {
            Finish(tab);
            Continue(later);
        }));
    }

    private void Finish(LoadedTab tab) {
        if (loading.Remove(tab, out var load)) load.Limit.Dispose();
    }

    /// Whether the page of `tab` finished loading or is gone.
    private bool IsDone(LoadedTab tab, Page? page) {
        var load = loading[tab];
        if (page is null) return load.HasPage;
        load.HasPage = true;
        bool loads = page.Live.IsLoading || page.Live.PendingUrl is not null;
        load.HasStarted |= loads;
        return !page.Phase.HoldsEnginePage || load.HasStarted && !loads;
    }

    /// Whether the session no longer holds `tab` as one a page can show.
    private static bool IsGone(LoadedTab tab, NativeSessionAuthority workspace) =>
        workspace.IsDeleting(tab.SpaceId) || workspace.Current.ViewedSpace(tab.SpaceId) is not { } space
        || space.Tabs.FirstOrDefault(held => held.Id == tab.TabId) is not { NativeContent: null };

    /// The page that shows `tab`, in its own window where each keeps its own
    /// pages.
    private Page? PageOf(LoadedTab tab, Guid workspaceId, Pages pages) =>
        pages.All.FirstOrDefault(page => page.WorkspaceId == workspaceId && page.TabId == tab.TabId
            && (device.Platform.SharesPagesAcrossWindows || page.WindowId == tab.WindowId));

    #endregion
}
