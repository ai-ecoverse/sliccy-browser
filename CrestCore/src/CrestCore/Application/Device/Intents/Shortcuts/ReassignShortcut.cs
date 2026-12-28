using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Binds `Keys` to `Command`, taking them from every other offered command
/// that answers to them, which is left without a chord.
public sealed record ReassignShortcut(BrowserCommand Command, KeyCombination Keys) : ShortcutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) =>
        device.ReviseShortcuts(turn, (shortcuts, catalog) => shortcuts.Reassigning(Command, device.Chord(Keys), catalog));

    #endregion
}
