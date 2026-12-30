using CrestCore.Application;

namespace CrestCore.Contracts;

/// Changing the keys of `Recorded`, one number of a shortcut row, chosen from
/// the row's menu. The settings that showed the menu wait for the keys and
/// then assign them, so the choice itself changes nothing.
public sealed record RecordShortcutChoice(BrowserCommand Recorded) : MenuChoice {
    #region Actions - Menus

    /// The row that changes the keys of `binding`'s command, with those it has.
    internal static MenuRow Row(ShortcutBinding binding) => new MenuActionRow(new MenuCommandTitle(binding.Command),
        new SymbolMenuIcon(binding.Command.Symbol), new RecordShortcutChoice(binding.Command), Keys: binding.Keys);

    #endregion

    #region Actions - Choosing

    internal override void Perform(CommandTurn turn) { }

    #endregion
}
