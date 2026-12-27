using CrestCore.Application;

namespace CrestCore.Contracts;

/// Collapses a split's tabs under its header in the sidebar, or expands them.
public sealed record CollapseSplit(Guid WorkspaceId, Guid SpaceId, Guid GroupId, bool IsCollapsed) : SessionIntent(WorkspaceId) {
    #region Actions - Session

    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) =>
        workspace.Identifying(turn.Basis, SpaceId, GroupId, turn.Now, SplitChoice.Collapsed,
            group => group with { IsCollapsed = IsCollapsed });

    #endregion
}
