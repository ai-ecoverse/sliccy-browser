using CrestCore.Application;

namespace CrestCore.Contracts;

/// Makes the last layout change Undo took back again, when the device still
/// holds `ExpectedRevision`; nothing happens where there is none. Refused
/// as `ChangeDeviceLayout` is.
public sealed record RedoLayoutChange(long ExpectedRevision) : DeviceLayoutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) => device.RedoLayout(turn.Changes, ExpectedRevision);

    #endregion
}
