using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Deletes a folder with every folder inside it, and each tab they hold,
/// split members included, into the archive as open tabs, where the person can
/// restore them. When the window that asked showed one of them, it shows the
/// tab it showed before that, or none; a window on another tab, or on none,
/// stays where it is. It is saved with the sync
/// journal, as a deletion, before the intent returns. Refused with
/// `UnknownFolder` for a folder that is not there.
public sealed record DeleteFolderAndContents(Guid WorkspaceId, Guid WindowId, Guid SpaceId, Guid FolderId) : SessionIntent(WorkspaceId) {
    #region Actions - Routing

    internal override void Commit(CrestApp app, ChangeFeed changes) => CommitDismissing(app, changes, WindowId);

    #endregion

    #region Actions - Session

    internal override TabDismissal Dismissal(NativeSessionAuthority workspace) => new(SpaceId,
        [.. BrowserTabCollection.Restore(workspace.Editable(workspace.Current, SpaceId)).TabsInFolder(FolderId)], Unloading: []);

    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) {
        var edit = workspace.Editing(turn.Basis, WindowId, SpaceId);
        var fallback = edit.FallbackWithout(edit.Edited.TabsInFolder(FolderId).ToHashSet());
        edit.FollowUp.ShowTab(SpaceId, edit.Edited.DeleteFolderAndContents(FolderId, edit.Shown, fallback, turn.Now));
        return edit.Result(turn.Basis, SyncStaging.BatchDeletion);
    }

    #endregion
}
