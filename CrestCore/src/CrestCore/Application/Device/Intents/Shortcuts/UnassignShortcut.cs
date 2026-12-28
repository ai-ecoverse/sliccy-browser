using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Leaves `Command` without a chord.
public sealed record UnassignShortcut(BrowserCommand Command) : ShortcutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) =>
        device.ReviseShortcuts(turn, (shortcuts, catalog) => shortcuts.Unassigning(Command, catalog));

    #endregion
}
