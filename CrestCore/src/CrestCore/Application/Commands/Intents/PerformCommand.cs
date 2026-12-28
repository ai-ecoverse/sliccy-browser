using CrestCore.Application;

namespace CrestCore.Contracts;

/// Runs `Command` in the window and page `Context` names, in one turn:
/// committing core state when the core owns the action, publishing
/// `PlatformActionRequested` when the host platform must act, and doing
/// nothing when the device does not offer the command or the window cannot
/// run it now.
public sealed record PerformCommand(BrowserCommand Command, CommandContext Context) : TurnIntent {
    #region Actions - Routing

    internal sealed override void Run(CoreTurn turn) {
        new CommandTurn(turn, Context).Perform(new CommandCall(Command));
        turn.App.Pages.RecoverShown(turn);
    }

    #endregion
}
