using CrestCore.Application;

namespace CrestCore.Contracts;

/// Who answers the keys of the row that holds `Command` while a page uses
/// them too, chosen from the row's menu.
public sealed record ShortcutPreferenceChoice(BrowserCommand Command, ShortcutPreference Preference) : MenuChoice {
    #region Actions - Menus

    /// A row for each preference, the one all of `subject` has checked, or
    /// none where its numbers disagree.
    internal static IEnumerable<MenuRow> Rows(ShortcutMenuSubject subject) => ShortcutPreference.All.Select(preference =>
        new MenuToggleRow(new MenuShortcutPreferenceTitle(preference), new SymbolMenuIcon(preference.Symbol),
            new ShortcutPreferenceChoice(subject.Command, preference),
            subject.Bindings.All(binding => binding.Preference == preference)));

    #endregion

    #region Actions - Choosing

    internal override void Perform(CommandTurn turn) {
        if (ShortcutMenuSubject.Of(turn.App, Command) is not { } subject) return;
        foreach (var binding in subject.Bindings.Where(binding => binding.ChoosesPreference))
            turn.Commit(new ChooseShortcutPreference(binding.Command, Preference));
    }

    #endregion
}
