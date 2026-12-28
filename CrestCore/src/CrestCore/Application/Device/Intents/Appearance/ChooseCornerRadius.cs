using CrestCore.Application;

namespace CrestCore.Contracts;

/// Gives tabs, pins and the other sidebar rows a preset's corner radius.
public sealed record ChooseCornerRadius(CornerRadiusPreset Preset) : DeviceAppearanceIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) =>
        device.ReviseAppearance(turn.Changes, appearance => appearance with { CornerRadius = Preset.Radius });

    #endregion
}
