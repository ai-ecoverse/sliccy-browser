using CrestCore.Application;

namespace CrestCore.Contracts;

/// Chooses where the windows show a page's address.
public sealed record ChooseAddressBarPlacement(AddressBarPlacement Placement) : DeviceAppearanceIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) =>
        device.ReviseAppearance(turn.Changes, appearance => appearance with { AddressBarPlacement = Placement });

    #endregion
}
