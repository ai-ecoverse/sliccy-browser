using CrestCore.Contracts;

namespace CrestCore.Application;

/// Keeps each tab's back and forward history on disk, so the tab still goes
/// back and forward after a relaunch, in a file of its own (see
/// `TabHistoryFolder`). A history is written soon after it changes, when its
/// page goes, and when the core closes.
///
/// Only tabs of the persistent workspace keep one, open or in the Archive.
/// Private browsing and borrowed workspaces keep none, and neither does a
/// Space that asks for authentication: a file it had goes as soon as the Space
/// asks, whether or not it is unlocked.
internal sealed class TabHistories(TabHistoryFolder folder, Device device) {
    #region Types

    /// The history a page's tab last had written: which tab's, in which Space,
    /// and how far the page's history had come.
    private readonly record struct Written(Guid SpaceId, Guid TabId, int Revision);

    #endregion

    #region Static Variables

    /// How long changes gather before they are written, as long as the library's.
    public static readonly TimeSpan GatheringTime = TimeSpan.FromMilliseconds(500);

    #endregion

    #region Variables

    /// What each open page's tab has on disk.
    private readonly Dictionary<Guid, Written> written = [];

    private bool isGathering;

    /// The session the files were last held against.
    private SessionState? pruned;

    #endregion

    #region Actions - Following

    /// Has the files follow the pages: removes those whose tabs may keep none
    /// any more, and writes what changed once changes gathered for
    /// `GatheringTime`.
    internal void Follow(CoreTurn turn) {
        Prune();
        if (isGathering || !turn.Pages.All.Any(IsUnwritten)) return;
        isGathering = true;
        turn.App.After(GatheringTime, later => {
            isGathering = false;
            Save(later.Pages.All);
        });
    }

    /// Writes the history of every page of `pages` that changed since its tab's
    /// file was written.
    internal void Save(IEnumerable<Page> pages) {
        foreach (var page in pages.Where(IsUnwritten)) Write(page);
    }

    /// Writes the history of `page`, which is going, unless its file has it.
    internal void Leave(Page page) {
        if (IsUnwritten(page)) Write(page);
        written.Remove(page.Id);
    }

    /// Writes what `closed` left its tab, with what its engine handed back. A
    /// page that closed before it showed anything leaves the file as it is.
    internal void Keep(KeptTabPages.ClosedPage closed) {
        if (closed.History.Shown is not null && Keeps(closed.WorkspaceId, closed.SpaceId, closed.TabId))
            Write(closed.SpaceId, closed.TabId, new(closed.History, closed.State));
    }

    /// Writes the history of the open `page` with `state`, what its engine
    /// needs to bring that history back.
    internal void Keep(Page page, byte[] state) {
        if (page.TabId is not { } tabId || page.History.Shown is not { } shown || !Keeps(page.WorkspaceId, page.SpaceId, tabId)) return;
        Write(page.SpaceId, tabId, new(page.History, new(page.Engine.Kind, new PageRestoreState(shown.Url, state))));
        Opened(page);
    }

    /// `page` opened with the history its tab's file or last page kept, so the
    /// file already has it.
    internal void Opened(Page page) {
        if (page.TabId is { } tabId) written[page.Id] = new(page.SpaceId, tabId, page.History.Revision);
    }

    private bool IsUnwritten(Page page) => page.TabId is { } tabId
        && (!written.TryGetValue(page.Id, out var last) || last != new Written(page.SpaceId, tabId, page.History.Revision))
        && Keeps(page.WorkspaceId, page.SpaceId, tabId) && page.History.Shown is not null;

    private void Write(Page page) {
        Write(page.SpaceId, page.TabId!.Value, new(page.History, State: null));
        Opened(page);
    }

    private void Write(Guid spaceId, Guid tabId, StoredTabHistory history) {
        if (history.Encode() is { } contents) folder.Write(spaceId, tabId, contents);
        else folder.Remove(tabId);
    }

    #endregion

    #region Actions - Reading

    /// What the file of `tabId`, a tab of `spaceId`, keeps, or null when it
    /// keeps nothing this build can read.
    internal StoredTabHistory? Read(Guid workspaceId, Guid spaceId, Guid tabId) =>
        Keeps(workspaceId, spaceId, tabId) ? StoredTabHistory.Decode(folder.Read(spaceId, tabId)) : null;

    #endregion

    #region Actions - Forgetting

    /// Removes the file of a tab that starts over.
    internal void Forget(Guid tabId) => folder.Remove(tabId);

    /// Removes the files of tabs that may keep none any more, once the
    /// persistent session changed. Until that session is open every file stays.
    internal void Prune() {
        if (Persistent() is not { } session || ReferenceEquals(session, pruned)) return;
        pruned = session;
        foreach (var space in folder.Tabs.GroupBy(tab => tab.SpaceId, tab => tab.TabId).ToArray()) {
            var keeping = Keeping(session, space.Key);
            foreach (var tabId in space.Where(tabId => !keeping.Contains(tabId))) folder.Remove(tabId);
        }
    }

    #endregion

    #region Actions - Rules

    private SessionState? Persistent() =>
        device.PersistentWorkspace is { } workspaceId ? device.Attached(workspaceId)?.Current : null;

    private bool Keeps(Guid workspaceId, Guid spaceId, Guid tabId) =>
        workspaceId == device.PersistentWorkspace && Persistent() is { } session && Keeping(session, spaceId).Contains(tabId);

    /// The tabs of `spaceId` that may keep a file: those it shows or archived,
    /// unless the Space is being deleted, or it, or a Space that browses with
    /// its profile, asks for authentication.
    private static HashSet<Guid> Keeping(SessionState session, Guid spaceId) {
        if (session.PendingDeletion(spaceId) is not null || session.ViewedSpace(spaceId) is not { } space
            || session.Spaces.Any(other => other.ProfileId == space.ProfileId && other.Settings.RequiresAuthentication)) return [];
        return [.. space.Tabs.Select(tab => tab.Id), .. space.ArchivedTabs.Select(entry => entry.Tab.Id)];
    }

    #endregion
}
