using CrestCore.Application;

namespace CrestCore.Contracts;

/// A list `Surface` chosen from the menu of a Space's Library button, which
/// the platform opens on its own.
public sealed record LibraryListMenuChoice(Guid WorkspaceId, Guid SpaceId, UtilitySurface Surface) : MenuChoice {
    #region Actions - Choosing

    internal override void Perform(CommandTurn turn) {
        if (MenuSpace.Unlocked(turn.App, WorkspaceId, turn.WindowId, SpaceId) is not null) Surface.Present(turn);
    }

    #endregion
}
