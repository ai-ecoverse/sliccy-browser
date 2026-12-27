using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Forgets the person's choices for `Command`, which answers to its default
/// again. Refused while another offered command answers to those keys, so
/// nothing loses its chord and no two commands hold one, until the person
/// confirms with `ReclaimShortcut`.
public sealed record ResetShortcut(BrowserCommand Command) : ShortcutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) =>
        device.ReviseShortcuts(turn, (shortcuts, catalog) => shortcuts.Resetting(Command, catalog));

    #endregion
}
