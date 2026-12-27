using CrestCore.Application;

namespace CrestCore.Contracts;

/// A menu bar row `Action` of the application's own, chosen in the window
/// and page the choice names.
public sealed record AppMenuChoice(AppMenuAction Action) : MenuChoice {
    #region Actions - Choosing

    internal override void Perform(CommandTurn turn) => Action.Run(new CommandMenuSubject(turn.Place), turn);

    #endregion
}
