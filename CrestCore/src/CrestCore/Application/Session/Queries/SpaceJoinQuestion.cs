using CrestCore.Application;

namespace CrestCore.Contracts;

/// What the person confirms before `SpaceId` becomes a Sub-Space of the group
/// `GroupSpaceId` belongs to, and the Spaces to unlock first. Refused as
/// `JoinSpace` refuses a Space that may not join another group.
public sealed record SpaceJoinQuestion(Guid WorkspaceId, Guid SpaceId, Guid GroupSpaceId) : Query<ConfirmJoinSpaceGroup> {
    #region Actions - Answering

    internal override ConfirmJoinSpaceGroup Answer(CrestApp app) {
        var workspace = app.Device.Workspace(WorkspaceId);
        if (workspace.Kind.IsPrivate) throw new Rejected(new PrivateSpaceCannotShare(WorkspaceId));
        var session = workspace.Current;
        var space = session.KnownSpace(SpaceId);
        var target = session.GroupOf(session.KnownSpace(GroupSpaceId).Id);
        if (target is null || session.GroupOf(space.Id) is not { } own || own.Primary.Id == target.Primary.Id || !own.MayJoinAnother(space))
            throw new Rejected(new PrimaryCannotJoin(space.Id));
        return target.JoinQuestion(WorkspaceId, space);
    }

    #endregion
}
