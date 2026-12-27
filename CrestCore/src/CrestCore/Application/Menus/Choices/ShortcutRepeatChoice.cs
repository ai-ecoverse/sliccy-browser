using CrestCore.Application;

namespace CrestCore.Contracts;

/// Whether holding the keys of the row that holds `Command` keeps running it,
/// chosen from the row's menu.
public sealed record ShortcutRepeatChoice(BrowserCommand Command, bool RepeatsWhileHeld) : MenuChoice {
    #region Actions - Menus

    /// The row that turns repeating on or off for all of `subject`, checked
    /// while all of it repeats.
    internal static MenuRow Row(ShortcutMenuSubject subject) {
        bool repeats = subject.Bindings.All(binding => binding.RepeatsWhileHeld);
        return new MenuToggleRow(MenuLabel.RepeatWhileHeld.Plain(), new SymbolMenuIcon("repeat"),
            new ShortcutRepeatChoice(subject.Command, !repeats), repeats);
    }

    #endregion

    #region Actions - Choosing

    internal override void Perform(CommandTurn turn) {
        if (!turn.App.Device.Platform.HonorsShortcutRepeat || ShortcutMenuSubject.Of(turn.App, Command) is not { } subject) return;
        foreach (var binding in subject.Bindings) turn.Commit(new ChooseShortcutRepeat(binding.Command, RepeatsWhileHeld));
    }

    #endregion
}
