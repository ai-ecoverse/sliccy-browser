using CrestCore.Application;

namespace CrestCore.Contracts;

/// Has the title bar of this device's windows hide until something brings it
/// out, or stay, as Settings offers it where a person picks the layout
/// there. It is the layout's top edge that hides, with the window's buttons.
/// Refused with `LayoutReadOnly` when a later build wrote the layout.
public sealed record SetTitleBarHides(bool Hides) : DeviceLayoutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) => device.HideTitleBar(turn.Changes, Hides);

    #endregion
}
