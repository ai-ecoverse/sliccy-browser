using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Adds a tab to the split of `TargetTabId`, or makes the two a split, at
/// member `Index` or after the others. A saved or pinned tab stays where it is
/// and an open copy joins in its place, with an identity the core gives it,
/// showing what its source's page shows now; each copy is published as
/// `TabCopied`. The window that asked shows the joined tab in its Space,
/// unless it shows the Space manager.
public sealed record JoinSplit(Guid WorkspaceId, Guid WindowId, Guid SpaceId, Guid TabId, Guid TargetTabId, int? Index)
    : SessionIntent(WorkspaceId) {
    #region Variables

    /// Whether the split forms in a saved target's own section, the target
    /// keeping its place and the tab joining it there, saved, as a drop on
    /// the target's row in the sidebar asks. Only the core sets it.
    internal bool JoinsInPlace { get; init; }

    #endregion

    #region Actions - Session

    internal override SessionEdit? Edit(NativeSessionAuthority workspace, SessionTurn turn) {
        var space = workspace.Editable(turn.Basis, SpaceId);
        return workspace.Joining(turn.Basis, space, BrowserTabCollection.Restore(space), WindowId, TabId, TargetTabId,
            Index, turn.Pages, turn.Now, turn.Ids, JoinsInPlace);
    }

    #endregion
}
