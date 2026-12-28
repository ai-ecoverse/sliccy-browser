using CrestCore.Application;

namespace CrestCore.Contracts;

/// Sets one custom color of this device's appearance to `Value`, or with null
/// lets it follow each Space's accent again.
public sealed record SetAppearanceColor(AppearanceColor Color, BrandColor? Value) : DeviceAppearanceIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) =>
        device.ReviseAppearance(turn.Changes, appearance => Color.Setting(appearance, Value));

    #endregion
}
