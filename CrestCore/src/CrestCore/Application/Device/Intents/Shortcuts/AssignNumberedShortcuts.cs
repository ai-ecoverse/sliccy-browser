using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Binds every number of `Target` to its digit held with `Modifiers`. Refused
/// while another offered command answers to one of those chords, unless
/// `TakesKeys`, once the person confirmed taking them.
public sealed record AssignNumberedShortcuts(NumberedSelectionTarget Target, ShortcutModifiers Modifiers, bool TakesKeys)
    : ShortcutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) => device.ReviseShortcuts(turn, (shortcuts, catalog) =>
        shortcuts.AssigningNumbers(Target, Modifiers, TakesKeys, catalog));

    #endregion
}
