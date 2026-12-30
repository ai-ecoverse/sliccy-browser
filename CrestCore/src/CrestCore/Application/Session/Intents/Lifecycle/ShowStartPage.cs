using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Shows a Start Page in a Space: the window that asked shows the Space's first
/// open Start Page that no other window shows, or, when `OutsideSplits`, its
/// first such one in no split; when the Space has none, a new one, `TabId`,
/// opens after the tab the window shows there. A Start Page another window
/// shows stays that window's, so what is typed in one window never loads in
/// the other's page. A window returning to a Space asks for one outside splits, so it
/// never lands on half of a split. When `PlacesAsNewTab`, as for a new tab the
/// person asked for, the Start Page goes where the app's preferences put a new
/// tab, as `OpenTab` places one, whether it is new or one the Space already
/// has, which moves there first. While they open new tabs in their folder, a
/// tab the window shows inside a folder has the Start Page in that folder
/// instead: the one it holds, or a new one, saved with a saved folder. One in a
/// split stays in it. One in a folder new tabs don't open in stays there, and a
/// new one opens, unless it is the one the window shows.
public sealed record ShowStartPage(Guid WorkspaceId, Guid WindowId, Guid SpaceId, Guid TabId, bool OutsideSplits,
    bool PlacesAsNewTab = false) : SessionIntent(WorkspaceId) {
    #region Actions - Session

    /// Shows the Space's first open Start Page no other window shows, outside
    /// splits when asked, or opens one after the tab the window shows there;
    /// for a new tab from a tab in a folder, the Start Page of that folder.
    /// Showing the one it has records its use, as showing a tab does.
    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) {
        var space = workspace.Editable(turn.Basis, SpaceId);
        var followUp = new WindowFollowUp(workspace.IssuingWindow(WindowId));
        var edited = BrowserTabCollection.Restore(space);
        var shown = followUp.Window?.Tab(space.Id);
        var elsewhere = workspace.TabsShownElsewhere(WindowId, space.Id);
        var folder = PlacesAsNewTab && shown is { } shownId && workspace.NewTabsJoinFolder(turn.Basis)
            ? space.Tabs.FirstOrDefault(tab => tab.Id == shownId)?.FolderId : null;
        var position = PlacesAsNewTab ? workspace.PositionForNewTabs(turn.Basis) : null;
        bool Reusable(TabState tab) => tab.IsStartPage && !elsewhere.Contains(tab.Id)
            && (!OutsideSplits || edited.SplitMembers(tab.Id).Count < SplitGroupState.MinimumMembers);
        // A Start Page never leaves a folder for a new tab's place, since a
        // folder it left empty would go.
        var draft = folder is { } joined ? space.Tabs.FirstOrDefault(tab => Reusable(tab) && tab.FolderId == joined)
            : space.Tabs.FirstOrDefault(tab => Reusable(tab) && !tab.Placement.IsDurable
                && (position is null || tab.FolderId is null || tab.Id == shown));
        if (draft is null)
            return new OpenTab(WorkspaceId, WindowId, space.Id, TabId,
                new TabContent(Address: null, View: null, Title: null), TabPlacement.Current,
                AfterTabId: shown, Shows: true, PlacesAsNewTab ? TabOpening.NewTab : TabOpening.Beside).Edit(workspace, turn);
        bool stays = draft.SplitGroupId is not null
            || draft.Id == shown && (draft.FolderId is not null || position is { PlacesAfterCurrent: true });
        var placed = position is null || stays ? space
            : Moved(edited, space, draft.Id, position, shown, joinsFolder: folder is not null, turn.Now);
        followUp.ShowTab(space.Id, draft.Id).ShowSpace(space.Id);
        var tabs = placed.Tabs.Select(tab => tab.Id == draft.Id ? tab with { LastActivatedAt = turn.Now } : tab);
        return new(turn.Basis.Replacing(placed with { Tabs = [.. tabs] }),
            ReferenceEquals(placed, space) ? SyncStaging.TabUse : SyncStaging.Edit, followUp);
    }

    /// The Space once the Start Page `draft` sits where `position` puts a new
    /// tab opened from `current`, or `space` itself when it already does.
    private static SpaceState Moved(BrowserTabCollection edited, SpaceState space, Guid draft, NewTabPosition position,
        Guid? current, bool joinsFolder, DateTimeOffset now) {
        edited.MoveToPosition(draft, position, current, now);
        if (joinsFolder && current is { } source)
            edited.JoinFolderOf(source, draft, now, savesInSavedFolder: true, followsOrigin: position.PlacesAfterCurrent);
        return edited.TabStates.Select(tab => (tab.Id, tab.FolderId)).SequenceEqual(space.Tabs.Select(tab => (tab.Id, tab.FolderId)))
            ? space : edited.Capture(space);
    }

    #endregion
}
