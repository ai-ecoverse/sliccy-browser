using CrestCore.Application;

namespace CrestCore.Contracts;

/// Turns one on-or-off choice of this device's appearance on or off.
public sealed record SetAppearanceSwitch(AppearanceSwitch Choice, bool IsOn) : DeviceAppearanceIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) =>
        device.ReviseAppearance(turn.Changes, appearance => Choice.Setting(appearance, IsOn));

    #endregion
}
