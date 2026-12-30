using CrestCore.Application;

namespace CrestCore.Contracts;

/// Brings back the managed account's Space from the folder this device keeps
/// it in, in its place among the others; see `ManagedSpaceStore`. Only an app
/// that runs under device management sends it, before it opens a window; the
/// core never looks for the Space otherwise. Changes nothing when there is
/// none or the session holds it. One whose wipe was interrupted comes back
/// empty and being deleted, for the platform to finish, and that is the only
/// one that does unless `AccountIsManaged`: without an account its management
/// vouches for, the Space stays unopened and as it is. Refused with
/// `ManagedSpaceUnreadable` while the folder can't be read, which changes
/// nothing: the session goes on without the Space until the platform asks
/// again.
public sealed record OpenManagedSpace(Guid WorkspaceId, bool AccountIsManaged) : SessionIntent(WorkspaceId) {
    #region Actions - Session

    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) =>
        ManagedSpacePart.Of(turn.Basis) is null && workspace.Storage?.ManagedSpace is { } kept
            // The Space never syncs, so no journal reads the edit.
            ? new(kept.JoinedTo(turn.Basis), Staging: null) : null;

    #endregion

    #region Actions - Routing

    internal override void Commit(CrestApp app, ChangeFeed changes) {
        var workspace = app.Device.Workspace(WorkspaceId);
        if (workspace.Storage is not { } storage || ManagedSpacePart.Of(workspace.Current) is not null
            || storage.OpenManagedSpace(AccountIsManaged, app.Device.Platform.WindowButtons, app.Clock.Now, app.Ids) is not var (part, records)) return;
        app.Device.Rejoin(part.Space.Id, records, changes);
        base.Commit(app, changes);
        storage.JoinManagedSpace();
    }

    #endregion
}
