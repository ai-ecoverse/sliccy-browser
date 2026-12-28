using CrestCore.Application;

namespace CrestCore.Contracts;

/// Leaves every number of `Target` without keys.
public sealed record UnassignNumberedShortcuts(NumberedSelectionTarget Target) : ShortcutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) =>
        device.ReviseShortcuts(turn, (shortcuts, catalog) => shortcuts.UnassigningNumbers(Target, catalog));

    #endregion
}
