namespace CrestCore.Contracts;

/// Whether this process may not show a Space, and whether this device is
/// deleting it, now read as these. It comes before anything else the same edit
/// changed, so no reader shows a Space's new values before it hears the Space
/// locked. A Space that arrives whole says both itself.
public sealed record SpaceAvailabilityChanged(Guid WorkspaceId, Guid SpaceId, bool IsLocked, bool IsDeleting) : Change {
    #region Actions - Queueing

    /// A Space that may be shown takes back an undrained word that it was
    /// locked, so a group stays open while a Space that joins it waits for its
    /// grant. A lock takes nothing back: whatever was queued after it still
    /// arrives in a locked Space.
    internal override void Join(List<Change> pending) {
        if (!IsLocked)
            pending.RemoveAll(waiting => waiting is SpaceAvailabilityChanged older && older.WorkspaceId == WorkspaceId
                && older.SpaceId == SpaceId);
        base.Join(pending);
    }

    #endregion
}
