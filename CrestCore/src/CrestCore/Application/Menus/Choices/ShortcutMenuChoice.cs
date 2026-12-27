using CrestCore.Application;

namespace CrestCore.Contracts;

/// A shortcut row's menu row `Action` chosen for the row that holds `Command`.
public sealed record ShortcutMenuChoice(BrowserCommand Command, ShortcutMenuAction Action) : MenuChoice {
    #region Actions - Choosing

    internal override void Perform(CommandTurn turn) {
        if (ShortcutMenuSubject.Of(turn.App, Command) is { } subject) Action.Run(subject, turn);
    }

    #endregion
}
