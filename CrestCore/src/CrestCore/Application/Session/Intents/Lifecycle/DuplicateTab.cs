using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Copies a tab into `Placement`'s section, or when null where the app's
/// preferences put a new tab: at the top or bottom of the open tabs, or after
/// its source. While they open new tabs in their folder, a copy joins the
/// folder of the open tabs its source sits in, at its end or after its source.
/// Its identity is one the core gives it, published as `TabCopied`. A copy of a
/// web page starts from where the source's page is now. When `Shows`, the
/// window that asked shows the copy and its Space, unless it shows the Space
/// manager.
public sealed record DuplicateTab(Guid WorkspaceId, Guid WindowId, Guid SpaceId, Guid TabId, TabPlacement? Placement, bool Shows)
    : SessionIntent(WorkspaceId) {
    #region Actions - Session

    /// Copies the tab, starting from where its page is now; see
    /// `StartFromSourcePage`. The issuing window shows the copy when the
    /// intent asks.
    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) {
        var space = workspace.Editable(turn.Basis, SpaceId);
        var edited = BrowserTabCollection.Restore(space);
        if (edited.Tab(TabId).Content.IsStartPage) throw new Rejected(new StartPageNotCopied(TabId));
        var position = Placement is null ? workspace.PositionForNewTabs(turn.Basis) : null;
        var copy = edited.DuplicateTab(TabId, turn.Ids, turn.Now, Placement ?? TabPlacement.Current,
            position?.InsertionIndex(edited, TabId));
        if (position is not null && workspace.NewTabsJoinFolder(turn.Basis))
            edited.JoinFolderOf(TabId, copy.Id, turn.Now, followsOrigin: position.PlacesAfterCurrent);
        workspace.StartFromSourcePage(copy, TabId, WindowId, turn.Pages);
        var followUp = new WindowFollowUp(workspace.IssuingWindow(WindowId));
        if (Shows && followUp.Follows) followUp.ShowTab(space.Id, copy.Id).ShowSpace(space.Id);
        return new(turn.Basis.Replacing(edited.Capture(space)), SyncStaging.Creation, followUp,
            new SessionTabEvents([new SessionTabCopy(TabId, copy.Id)], null).Opening(WindowId, space.Id, copy.Id));
    }

    #endregion
}
