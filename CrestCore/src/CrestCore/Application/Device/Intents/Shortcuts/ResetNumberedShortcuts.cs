using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Forgets the person's choices for every number of `Target`. Refused while
/// another offered command answers to one of their default chords, unless
/// `TakesKeys`, once the person confirmed taking them.
public sealed record ResetNumberedShortcuts(NumberedSelectionTarget Target, bool TakesKeys) : ShortcutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) => device.ReviseShortcuts(turn, (shortcuts, catalog) =>
        shortcuts.ResettingNumbers(Target, TakesKeys, catalog));

    #endregion
}
