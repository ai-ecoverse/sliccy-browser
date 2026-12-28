using CrestCore.Application;

namespace CrestCore.Contracts;

/// Makes holding `Command`'s keys run it again and again when
/// `RepeatsWhileHeld`, or once.
public sealed record ChooseShortcutRepeat(BrowserCommand Command, bool RepeatsWhileHeld) : ShortcutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) =>
        device.ReviseShortcuts(turn, (shortcuts, _) => shortcuts.Repeating(Command, RepeatsWhileHeld));

    #endregion
}
