using CrestCore.Application;

namespace CrestCore.Contracts;

/// Archives the open tabs a person selected in a window, and every tab in the
/// folders they selected, which go with their tabs. The window then shows the
/// tab it showed before, when the one it showed was archived, or none.
/// Refused with `CurrentTabsOnly` for a saved or pinned tab selected outside a
/// selected folder, which closes only on its own, and by the rules every
/// selection answers to: see `SelectionChanged` and `IncompleteSplit`. The
/// workspace remembers a close that names a `ClearId`, which
/// `RestoreClearedTabs` takes back as it does a clear.
public sealed record CloseTabs(Guid WorkspaceId, Guid WindowId, Guid SpaceId, TabSelection Selection, Guid? ClearId = null)
    : SessionIntent(WorkspaceId) {
    #region Actions - Routing

    internal override void Commit(CrestApp app, ChangeFeed changes) => CommitDismissing(app, changes, WindowId);

    #endregion

    #region Actions - Session

    internal override TabDismissal Dismissal(NativeSessionAuthority workspace) =>
        new(SpaceId, workspace.Selecting(workspace.Current, WindowId, SpaceId, Selection).Selected.MemberIds, Unloading: []);

    /// Archives the selected tabs. One that takes folders is saved as a
    /// deletion, since only that deletes a saved folder on other devices. A
    /// close that names a `ClearId` is remembered with the tab the window
    /// showed only when that tab goes too, so taking it back never moves a
    /// person off a tab that stayed.
    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) {
        var batch = workspace.Selecting(turn.Basis, WindowId, SpaceId, Selection);
        batch.FollowUp.ShowTab(batch.Space.Id, batch.Edited.CloseSelected(batch.Selected, batch.Shown, batch.Fallback(), turn.Now));
        var edit = batch.Result(turn.Basis, batch.Selected.HoldsFolders ? SyncStaging.BatchDeletion : SyncStaging.Batch);
        if (ClearId is not { } clearId) return edit;
        var closed = batch.Selected.MemberIds.ToHashSet();
        return edit with {
            Clears = new(clearId, batch.Space, closed, batch.Selected.Folders,
                batch.Shown is { } shown && closed.Contains(shown) ? shown : null)
        };
    }

    #endregion

    #region Actions - Undo

    /// This close as the clear `clearId`, which the window offers to take back
    /// once it commits, with a notice that says `message`. `again` is the choice
    /// that archives the same tabs again.
    internal CloseTabs OfferingUndo(Guid clearId, MenuTitle message, MenuChoice again) => this with {
        ClearId = clearId,
        AfterDismissal = [.. AfterDismissal, new OfferClearUndo(SpaceId, clearId, message, again, KeepsShownTab: false)]
    };

    #endregion
}
