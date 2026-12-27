using CrestCore.Application;

namespace CrestCore.Contracts;

/// What the person confirms before the Sub-Space `SpaceId` leaves its group,
/// and the Spaces to unlock first. Refused for a Space that is no Sub-Space.
public sealed record SpaceSeparationQuestion(Guid WorkspaceId, Guid SpaceId) : Query<ConfirmSeparateSpace> {
    #region Actions - Answering

    internal override ConfirmSeparateSpace Answer(CrestApp app) {
        var session = app.Device.Workspace(WorkspaceId).Current;
        var space = session.KnownSpace(SpaceId);
        return session.GroupOf(space.Id)?.SeparationQuestion(WorkspaceId, space) ?? throw new Rejected(new PrimaryCannotSeparate(space.Id));
    }

    #endregion
}
