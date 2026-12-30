using CrestCore.Application;

namespace CrestCore.Contracts;

/// Starts erasing the managed account's Space while the session doesn't hold
/// it, as when its folder can't be read: the folder goes at once, unread, and
/// the Space comes back empty and being deleted, for the platform to erase
/// what it keeps of it elsewhere and finish. Changes nothing when there is
/// none, or when the session holds it, which `BeginDeletingSpace` deletes.
/// Refused with `ManagedSpaceUnreadable` when not even its record can be read.
public sealed record EraseManagedSpace(Guid WorkspaceId) : SessionIntent(WorkspaceId) {
    #region Actions - Session

    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) =>
        new OpenManagedSpace(WorkspaceId, AccountIsManaged: false).Edit(workspace, turn);

    #endregion

    #region Actions - Routing

    internal override void Commit(CrestApp app, ChangeFeed changes) {
        var workspace = app.Device.Workspace(WorkspaceId);
        if (workspace.Storage is not { } storage || ManagedSpacePart.Of(workspace.Current) is not null
            || storage.EraseManagedSpace(app.Clock.Now, app.Ids) is null) return;
        base.Commit(app, changes);
        storage.JoinManagedSpace();
    }

    #endregion
}
