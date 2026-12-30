using CrestCore.Application;

namespace CrestCore.Contracts;

/// Chooses whether windows draw light, dark, or as the system does.
public sealed record ChooseAppearanceMode(AppearanceMode Mode) : DeviceAppearanceIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) =>
        device.ReviseAppearance(turn.Changes, appearance => appearance with { Mode = Mode });

    #endregion
}
