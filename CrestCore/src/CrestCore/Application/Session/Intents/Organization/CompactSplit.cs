using CrestCore.Application;

namespace CrestCore.Contracts;

/// Shows a split as one row that holds its tabs side by side, or opens it out,
/// its tabs listed under its header, whatever the device's Compact Splits says.
public sealed record CompactSplit(Guid WorkspaceId, Guid SpaceId, Guid GroupId, bool IsCompact) : SessionIntent(WorkspaceId) {
    #region Actions - Session

    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) =>
        workspace.Identifying(turn.Basis, SpaceId, GroupId, turn.Now, SplitChoice.Compact,
            group => group with { IsCompact = IsCompact });

    #endregion
}
