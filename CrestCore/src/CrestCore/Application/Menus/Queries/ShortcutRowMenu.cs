using CrestCore.Application;

namespace CrestCore.Contracts;

/// The menu of the row that holds `Command` in the shortcut settings, as the
/// Mac's `BrowserShortcutRowMenu` lays it out. A numbered command's row stands
/// for every number of its target, so the menu changes the keys of one of
/// them first. A command this device does not offer answers no rows.
public sealed record ShortcutRowMenu(BrowserCommand Command) : Query<MenuAnswer> {
    #region Actions - Answering

    internal override MenuAnswer Answer(CrestApp app) {
        if (ShortcutMenuSubject.Of(app, Command) is not { } subject) return new([]);
        var menu = new MenuBuilder();
        if (subject.Bindings.Count > 1) {
            menu.Submenu(MenuLabel.ChangeOneNumber, symbol: "number",
                numbers => numbers.Add(subject.Bindings.Select(RecordShortcutChoice.Row)));
        }
        menu.Add(ShortcutMenuAction.ClearShortcut.Row(subject))
            .Add(ShortcutMenuAction.ResetToDefault.Row(subject))
            .Separator();
        if (app.Device.Platform.HonorsShortcutRepeat) menu.Add(ShortcutRepeatChoice.Row(subject)).Separator();
        if (subject.Bindings.Any(binding => binding.ChoosesPreference)) {
            menu.Add(new MenuSectionHeaderRow(MenuLabel.WhenWebsiteUsesTheseKeys.Plain()))
                .Add(ShortcutPreferenceChoice.Rows(subject));
        }
        return menu.Build();
    }

    #endregion
}
