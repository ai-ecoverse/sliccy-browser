using CrestCore.Application;

namespace CrestCore.Contracts;

/// Returns this device's layout to the one today's settings describe, when
/// the device still holds `ExpectedRevision`. Refused as `ChangeDeviceLayout`
/// is.
public sealed record ResetDeviceLayout(long ExpectedRevision) : DeviceLayoutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) => device.ResetLayout(turn.Changes, ExpectedRevision);

    #endregion
}
