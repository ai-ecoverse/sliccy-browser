using CrestCore.Application;

namespace CrestCore.Contracts;

/// A Space menu's row `Action` chosen for the Space `SpaceId`.
public sealed record SpaceMenuChoice(Guid WorkspaceId, Guid SpaceId, SpaceMenuAction Action) : MenuChoice {
    #region Actions - Choosing

    internal override void Perform(CommandTurn turn) {
        if (MenuSpace.Kept(turn.App, WorkspaceId, turn.WindowId, SpaceId, turn.Caller.Surface) is { } scope) Action.Run(scope, turn);
    }

    #endregion
}
