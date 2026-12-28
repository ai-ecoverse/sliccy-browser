using CrestCore.Application;

namespace CrestCore.Contracts;

/// The same scoped deletion as Clear, for one record in the row's menu.
public sealed record RemoveLibraryRecord(Guid WorkspaceId, Guid SpaceId, UtilitySurface Surface, LibrarySelection Selection) : MenuChoice {
    #region Actions - Choosing

    internal override void Perform(CommandTurn turn) {
        if (MenuSpace.Unlocked(turn.App, WorkspaceId, turn.WindowId, SpaceId) is not null)
            turn.TryCommit(new ClearLibrary(WorkspaceId, SpaceId, Surface, Selection), announces: false);
    }

    #endregion
}
