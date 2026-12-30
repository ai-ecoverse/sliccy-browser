using CrestCore.Application;

namespace CrestCore.Contracts;

/// Collapses a split to its tabs' icons where a bar shows it, or shows its tabs
/// whole again.
public sealed record CollapseSplitToIcons(Guid WorkspaceId, Guid SpaceId, Guid GroupId, bool IsCollapsed)
    : SessionIntent(WorkspaceId) {
    #region Actions - Session

    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) =>
        workspace.Identifying(turn.Basis, SpaceId, GroupId, turn.Now, SplitChoice.CollapsedToIcons,
            group => group with { IsCollapsedToIcons = IsCollapsed });

    #endregion
}
