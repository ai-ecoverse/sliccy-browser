using CrestCore.Application;

namespace CrestCore.Contracts;

/// Chooses how the Space switcher shows Spaces.
public sealed record ChooseSpaceIconDisplay(SpaceIconDisplay Display) : DeviceAppearanceIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) =>
        device.ReviseAppearance(turn.Changes, appearance => appearance with { SpaceIcons = Display });

    #endregion
}
