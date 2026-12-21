using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Restores the remaining tabs one incoming merge closed in this Space.
/// The row and count must still describe the same group when the menu acts.
public sealed record RestoreSyncedTabs(Guid WorkspaceId, Guid WindowId, Guid SpaceId, SyncedTabRestore Restore) : SessionIntent(WorkspaceId) {
    #region Actions - Session

    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) {
        var space = workspace.Editable(turn.Basis, SpaceId);
        var window = workspace.IssuingWindow(WindowId);
        if (window?.ShownSpaceId != SpaceId) throw new Rejected(new SelectionChanged());
        var returning = space.ArchivedTabs.Where(entry => entry.Closure?.EventId == Restore.EventId && entry.Reason == ArchiveReason.Synced)
            .OrderBy(entry => entry.Closure!.Index).Select(entry => entry.Tab).ToArray();
        var ids = returning.Select(tab => tab.Id).ToHashSet();
        if (ids.Count < 2 || ids.Count != Restore.Count || !ids.Contains(Restore.TabId))
            throw new Rejected(new SelectionChanged());
        if (turn.Basis.Spaces.SelectMany(candidate => candidate.Tabs).FirstOrDefault(tab => ids.Contains(tab.Id)) is { } open)
            throw new Rejected(new TabAlreadyExists(open.Id));

        var remaining = space with { ArchivedTabs = [.. space.ArchivedTabs.Where(entry => !ids.Contains(entry.Tab.Id))] };
        var edited = BrowserTabCollection.Restore(remaining);
        // A restore inserts at the front of the open tabs.
        foreach (var tab in returning.Reverse()) edited.RestoreArchived(tab, turn.Now);
        var followUp = new WindowFollowUp(window).ShowTab(space.Id, Restore.TabId);
        return new(turn.Basis.Replacing(edited.Capture(remaining)), SyncStaging.Batch, followUp,
            SessionTabEvents.None.Opening(WindowId, space.Id, returning.Select(tab => tab.Id)));
    }

    #endregion
}
