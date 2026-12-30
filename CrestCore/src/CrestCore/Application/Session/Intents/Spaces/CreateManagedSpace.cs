using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Adds the Space of the account the device's management enrolled, after the
/// others, and saves it before it returns: Work, with one Start Page tab and a
/// profile of its own, which keeps its organization's data in a folder of its
/// own on this device, apart from every other Space; see
/// `SpaceState.IsManaged`. Only the workspace this device keeps in its file
/// holds one, and only one: refused with `ManagedSpaceExists` while the device
/// keeps one, whether the session holds it or not, and with
/// `ManagedSpaceUnreadable` while that can't be told.
public sealed record CreateManagedSpace(Guid WorkspaceId, Guid SpaceId) : SessionIntent(WorkspaceId) {
    #region Actions - Session

    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) {
        workspace.RequireOwnedSpaces();
        if (workspace.Storage is null) throw new Rejected(new ManagedSpaceKeepsApart(SpaceId));
        if (ManagedSpacePart.Of(turn.Basis) is { } managed) throw new Rejected(new ManagedSpaceExists(managed.Space.Id));
        if (turn.Basis.Space(SpaceId) is not null) throw new Rejected(new SpaceAlreadyExists(SpaceId));
        if (turn.Basis.Spaces.Count >= SessionState.MaximumSpaces) throw new Rejected(new SpaceLimitReached(SessionState.MaximumSpaces));
        var space = SpaceTemplate.Managed.Make(SpaceId, turn.Ids.Next(), turn.Ids.Next, turn.Basis.Spaces.Count + 1, turn.Now)
            with { IsManaged = true };
        // The Space never syncs; the staging has it saved before the intent returns.
        return new(turn.Basis with { Spaces = [.. turn.Basis.Spaces, space] }, SyncStaging.Transfer);
    }

    #endregion

    #region Actions - Routing

    internal override void Commit(CrestApp app, ChangeFeed changes) {
        if (app.Device.Workspace(WorkspaceId).Storage?.OpenManagedSpace(opens: true, app.Device.Platform.WindowButtons, app.Clock.Now, app.Ids)
            is var (kept, _))
            throw new Rejected(new ManagedSpaceExists(kept.Space.Id));
        base.Commit(app, changes);
    }

    #endregion
}
