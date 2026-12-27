using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// What the person confirms before `SpaceId` is deleted, with its Sub-Spaces
/// when `IncludesSubSpaces`, and otherwise the Sub-Spaces that may take its
/// group over. A deletion already under way is asked about again, since one
/// that failed may be retried.
public sealed record SpaceDeletionQuestion(Guid WorkspaceId, Guid WindowId, Guid SpaceId, bool IncludesSubSpaces)
    : Query<ConfirmDeleteSpace> {
    #region Actions - Answering

    internal override ConfirmDeleteSpace Answer(CrestApp app) {
        var session = app.Device.Workspace(WorkspaceId).Current;
        var space = session.KnownSpace(SpaceId);
        var group = session.GroupOf(space.Id) ?? new SpaceGroup(space.PrimaryId is { } primary ? session.Space(primary) ?? space : space, []);
        return IncludesSubSpaces && group.GroupDeletionQuestion(WorkspaceId, WindowId) is { } whole
            ? new(space.Id, [], whole.Question, [])
            : group.DeletionQuestion(WorkspaceId, WindowId, space, app.Ids.Next());
    }

    #endregion
}
