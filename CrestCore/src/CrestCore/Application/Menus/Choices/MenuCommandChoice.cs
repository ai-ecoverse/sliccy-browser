using CrestCore.Application;

namespace CrestCore.Contracts;

/// A row that runs the command `Command`, as `PerformCommand` runs it, in the
/// window and page the choice names.
public sealed record MenuCommandChoice(BrowserCommand Command) : MenuChoice {
    #region Actions - Choosing

    internal override void Perform(CommandTurn turn) => turn.Perform(new CommandCall(Command));

    #endregion
}
