using CrestCore.Application;

namespace CrestCore.Contracts;

/// Takes back the last change to this device's layout made while the app
/// runs, when the device still holds `ExpectedRevision`; nothing happens
/// where there is none. Refused as `ChangeDeviceLayout` is.
public sealed record UndoLayoutChange(long ExpectedRevision) : DeviceLayoutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) => device.UndoLayout(turn.Changes, ExpectedRevision);

    #endregion
}
