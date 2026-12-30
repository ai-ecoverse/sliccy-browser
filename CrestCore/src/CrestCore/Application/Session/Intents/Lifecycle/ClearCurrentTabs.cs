using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Archives the open tabs of a Space and keeps its saved and pinned tabs. The
/// open tab `KeptTabId` names stays too, with the rest of its split; none
/// stays without it. The window that asked shows the tab it showed there when
/// that tab stays, or the one its Space falls back to. The workspace remembers
/// the clear as `ClearId`, which `RestoreClearedTabs` takes back. Refused with
/// `NoCurrentTabs` when the Space has no open tab to archive, and with
/// `UnknownTab` when it no longer holds the tab to keep.
public sealed record ClearCurrentTabs(Guid WorkspaceId, Guid WindowId, Guid SpaceId, Guid ClearId, Guid? KeptTabId = null)
    : SessionIntent(WorkspaceId) {
    #region Variables

    /// What the window offers once the clear commits: to take it back.
    internal OfferClearUndo UndoOffer => new(SpaceId, ClearId, MenuLabel.TabsCleared.Plain(), ArchivedBy: null,
        KeepsShownTab: KeptTabId is not null);

    #endregion

    #region Actions - Routing

    internal override void Commit(CrestApp app, ChangeFeed changes) => CommitDismissing(app, changes, WindowId, UndoOffer);

    #endregion

    #region Actions - Session

    internal override TabDismissal Dismissal(NativeSessionAuthority workspace) => new(SpaceId,
        Cleared(workspace.Editable(workspace.Current, SpaceId).Tabs, KeptTabId), Unloading: []);

    /// Archives the Space's open tabs, but for the kept one and its split.
    /// The issuing window shows the tab it showed there when that tab stays,
    /// or the one the Space falls back to. The Space as it stood is
    /// remembered with the clear.
    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) {
        var space = workspace.Editable(turn.Basis, SpaceId);
        var edited = workspace.Restoring(space);
        var followUp = new WindowFollowUp(workspace.IssuingWindow(WindowId));
        var shown = followUp.Window?.Tab(space.Id);
        var open = Cleared(edited.TabStates, KeptTabId);
        if (open.Length == 0) throw new Rejected(new NoCurrentTabs(space.Id));
        var selected = edited.DismissTabs(open, shown, null, turn.Now, ArchiveReason.Closed, ensureSelection: true);
        edited.PruneSplitMetadata();
        followUp.ShowTab(space.Id, selected);
        return new(turn.Basis.Replacing(edited.Capture(space)), SyncStaging.Creation, followUp,
            Clears: new(ClearId, space, open.ToHashSet(), FolderIds: new HashSet<Guid>(), shown));
    }

    /// The open tabs of `tabs` clearing archives, in order: every one, or all
    /// but `kept` and the rest of its split. The commit reads it here, and a
    /// window's `ShownCards.CanClearOthers` reads `Clearing` too, so neither
    /// can disagree. Refused with `UnknownTab` when `tabs` holds no `kept`, so
    /// a tab that went never clears the rest.
    internal static Guid[] Cleared(IReadOnlyList<TabState> tabs, Guid? kept) =>
        kept is not { } id || tabs.Any(tab => tab.Id == id) ? [.. Clearing(tabs, kept)] : throw new Rejected(new UnknownTab(id));

    /// Whether Clear Other Tabs, offered in `space` while a window shows
    /// `shown` there, has a tab to archive: the Space's open tabs list a tab
    /// to offer it beside, and clearing them keeping the shown tab takes one
    /// away. A Start Page counts among the tabs it takes, as it does when it
    /// clears, but lists no row of its own.
    internal static bool ClearsOthers(SpaceState space, Guid? shown) => ListsOpenTab(space) && Clearing(space.Tabs, shown).Any();

    /// Whether `space` lists an open tab for Clear All Tabs to take away,
    /// which a Start Page alone is not.
    internal static bool ClearsAll(SpaceState space) => ListsOpenTab(space);

    private static bool ListsOpenTab(SpaceState space) =>
        space.Sidebar.Lists.Any(list => list.FolderId is null && list.Section == TabPlacement.Current && list.TabCount > 0);

    /// The open tabs of `tabs` clearing archives, as `Cleared` lists them,
    /// read one at a time so a caller that asks whether there is one stops at
    /// the first.
    private static IEnumerable<Guid> Clearing(IReadOnlyList<TabState> tabs, Guid? kept) {
        var (first, last) = kept is { } id ? Kept(tabs, id) : (-1, -1);
        for (int at = 0; at < tabs.Count; at++)
            if (!tabs[at].Placement.IsDurable && (at < first || at > last)) yield return tabs[at].Id;
    }

    /// Where the tabs a clear keeps start and end in `tabs`: `kept` and the
    /// rest of its split, its split runs read as a restored Space repairs
    /// them; or none when they hold no such tab, as (-1, -1).
    private static (int First, int Last) Kept(IReadOnlyList<TabState> tabs, Guid kept) {
        int index = 0;
        while (index < tabs.Count && tabs[index].Id != kept) index++;
        if (index == tabs.Count) return (-1, -1);
        // Repair only ever takes a tab out of its split, so a tab in none keeps itself alone.
        if (tabs[index].SplitGroupId is null) return (index, index);
        var groups = SplitMember.Repair([.. tabs.Select(tab => new SplitMember(tab.SplitGroupId, tab.Placement, tab.FolderId))]);
        return BrowserTabCollection.SplitRun(groups, index, group => group);
    }

    #endregion
}
