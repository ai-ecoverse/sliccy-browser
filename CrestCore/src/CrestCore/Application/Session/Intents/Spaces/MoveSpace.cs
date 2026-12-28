using CrestCore.Application;

namespace CrestCore.Contracts;

/// Moves a Space one place in the workspace's order: a primary moves its whole
/// group past the next one, and a Sub-Space moves among its group's other
/// Sub-Spaces. Refused when it cannot move that way.
public sealed record MoveSpace(Guid WorkspaceId, Guid SpaceId, AdjacentDirection Direction) : SessionIntent(WorkspaceId) {
    #region Actions - Session

    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) =>
        turn.Basis.MovedSpaceOrder(SpaceId, Direction) is { } order
            ? new ReorderSpaces(WorkspaceId, order).Edit(workspace, turn)
            : throw new Rejected(new InvalidSpaceOrder());

    #endregion
}
