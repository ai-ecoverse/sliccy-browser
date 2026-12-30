using CrestCore.Application;

namespace CrestCore.Contracts;

/// Restores every tab the incoming merge of an archived tab's row closed, and
/// shows that tab.
public sealed record RestoreSyncedRow(Guid WorkspaceId, Guid SpaceId, SyncedTabRestore Restore) : MenuChoice {
    #region Actions - Choosing

    internal override void Perform(CommandTurn turn) {
        if (turn.WindowId is not { } windowId || MenuSpace.Unlocked(turn.App, WorkspaceId, windowId, SpaceId) is null) return;
        if (turn.TryCommit(new RestoreSyncedTabs(WorkspaceId, windowId, SpaceId, Restore), announces: true))
            turn.Request(new ShowRestoredTab(SpaceId, Restore.TabId));
    }

    #endregion
}
