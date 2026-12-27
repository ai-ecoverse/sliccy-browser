using CrestCore.Application;

namespace CrestCore.Contracts;

/// A split menu's row `Action` chosen for the split `GroupId` of a Space.
public sealed record SplitGroupMenuChoice(Guid WorkspaceId, Guid SpaceId, Guid GroupId, SplitGroupMenuAction Action) : MenuChoice {
    #region Actions - Choosing

    internal override void Perform(CommandTurn turn) {
        if (SplitGroupMenuSubject.Of(turn.App, WorkspaceId, turn.WindowId, SpaceId, GroupId, turn.Caller.Surface) is { } subject)
            Action.Run(subject, turn);
    }

    #endregion
}
