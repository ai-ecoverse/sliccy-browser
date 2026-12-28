using CrestCore.Application;

namespace CrestCore.Contracts;

/// A selection menu's row `Action` chosen for the picks `Selection` names in
/// a Space.
public sealed record SelectionMenuChoice(Guid WorkspaceId, Guid SpaceId, TabSelection Selection, SelectionMenuAction Action)
    : MenuChoice {
    #region Actions - Choosing

    internal override void Perform(CommandTurn turn) {
        if (SelectionMenuSubject.Of(turn.App, WorkspaceId, turn.WindowId, SpaceId, Selection.TabIds, Selection.FolderIds,
                turn.Caller.Surface) is { } subject) {
            Action.Run(subject, turn);
        }
    }

    #endregion
}
