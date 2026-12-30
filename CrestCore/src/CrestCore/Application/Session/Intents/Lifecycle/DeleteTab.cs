using CrestCore.Application;

namespace CrestCore.Contracts;

/// Deletes a tab from any section and keeps it in the archive as an open tab.
/// The window that asked returns to the tab it showed before, or to the tab
/// its Space falls back to.
public sealed record DeleteTab(Guid WorkspaceId, Guid WindowId, Guid SpaceId, Guid TabId) : SessionIntent(WorkspaceId) {
    #region Actions - Routing

    internal override void Commit(CrestApp app, ChangeFeed changes) => CommitDismissing(app, changes, WindowId);

    #endregion

    #region Actions - Session

    internal override TabDismissal Dismissal(NativeSessionAuthority workspace) => new(SpaceId, [TabId], Unloading: []);

    /// Deletes the tab into the archive as an open tab. The issuing window
    /// shows the tab it showed before, or the one its Space falls back to.
    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) {
        var edit = workspace.Editing(turn.Basis, WindowId, SpaceId);
        _ = edit.Edited.Tab(TabId);
        edit.FollowUp.ShowTab(SpaceId, edit.Edited.DismissTabs([TabId], edit.Shown, edit.FallbackWithout(new HashSet<Guid> { TabId }), turn.Now,
            ArchiveReason.Deleted, ensureSelection: true));
        return edit.Result(turn.Basis, SyncStaging.Deletion);
    }

    #endregion
}
