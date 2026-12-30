using CrestCore.Application;

namespace CrestCore.Contracts;

/// Chooses how open tabs show, on every Space and window.
public sealed record ChooseOpenTabsLook(OpenTabsLook Look) : DeviceAppearanceIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) =>
        device.ReviseAppearance(turn.Changes, appearance => appearance with { OpenTabsLook = Look });

    #endregion
}
