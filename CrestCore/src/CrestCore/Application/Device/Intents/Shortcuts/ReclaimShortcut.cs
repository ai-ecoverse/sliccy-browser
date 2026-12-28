using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Forgets the person's choices for `Command` and gives it back its default
/// keys, taking them from every other offered command that answers to them,
/// which is left without a chord.
public sealed record ReclaimShortcut(BrowserCommand Command) : ShortcutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) =>
        device.ReviseShortcuts(turn, (shortcuts, catalog) => shortcuts.Reclaiming(Command, catalog));

    #endregion
}
