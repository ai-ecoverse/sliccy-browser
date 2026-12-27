using CrestCore.Application;

namespace CrestCore.Contracts;

/// Chooses how many pins a row of the pinned grid holds.
public sealed record ChoosePinLayout(PinLayout Layout) : DeviceAppearanceIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) =>
        device.ReviseAppearance(turn.Changes, appearance => appearance with { PinLayout = Layout });

    #endregion
}
