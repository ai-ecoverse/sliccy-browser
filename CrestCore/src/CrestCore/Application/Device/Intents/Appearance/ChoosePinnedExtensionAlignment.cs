using CrestCore.Application;

namespace CrestCore.Contracts;

/// Chooses where pinned extensions stand in the room their piece keeps.
public sealed record ChoosePinnedExtensionAlignment(PinnedExtensionAlignment Alignment) : DeviceAppearanceIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) =>
        device.ReviseAppearance(turn.Changes, appearance => appearance with { PinnedExtensionAlignment = Alignment });

    #endregion
}
