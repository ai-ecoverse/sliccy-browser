using CrestCore.Contracts;

namespace CrestCore.Application;

/// What the menu of a row in the shortcut settings acts on: the binding of
/// the row's command, or of each number of its target, in order.
internal sealed class ShortcutMenuSubject {
    #region Variables

    /// The row's command, any of them for a row of numbers.
    internal BrowserCommand Command { get; }

    internal IReadOnlyList<ShortcutBinding> Bindings { get; }

    /// Whether any command of the row has keys to clear.
    internal bool HasKeys => Bindings.Any(binding => binding.Keys is not null);

    /// Whether anything about the row is the person's choice.
    internal bool IsCustomized => Bindings.Any(binding => binding.IsCustomized);

    /// Leaves the whole row without keys.
    internal ShortcutIntent Clearing =>
        Command.Selects is { } target ? new UnassignNumberedShortcuts(target) : new UnassignShortcut(Command);

    /// Puts the whole row back on its defaults, refused while another command
    /// has those keys.
    internal ShortcutIntent Resetting =>
        Command.Selects is { } target ? new ResetNumberedShortcuts(target, TakesKeys: false) : new ResetShortcut(Command);

    #endregion

    #region Constructors

    private ShortcutMenuSubject(BrowserCommand command, IReadOnlyList<ShortcutBinding> bindings) {
        Command = command;
        Bindings = bindings;
    }

    #endregion

    #region Actions - Reading

    /// The row that holds `command` now, or null where the device does not
    /// offer it.
    internal static ShortcutMenuSubject? Of(CrestApp app, BrowserCommand command) {
        var offered = Engines.OfferedCommands(app.RegisteredEngines(), app.Device.Platform);
        IReadOnlyList<ShortcutBinding> bindings;
        lock (app.Device.Gate) bindings = app.Device.Shortcuts(offered).Bindings;
        List<ShortcutBinding> row = [
            .. bindings.Where(binding => binding.Command == command || (command.Selects is { } target && binding.Command.Selects == target))
                .OrderBy(binding => binding.Command.Number)
        ];
        return row.Count > 0 ? new(command, row) : null;
    }

    #endregion
}
