using CrestCore.Application;

namespace CrestCore.Contracts;

/// Turns this device's layout round, when the device still holds
/// `ExpectedRevision`: the sidebar moves to the window's other side, where
/// new layouts and presets then put it too, and the person's own layout
/// turns with it, each side crossing the window with its corners. Refused
/// as `ChangeDeviceLayout` is.
public sealed record MirrorDeviceLayout(long ExpectedRevision) : DeviceLayoutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) => device.MirrorLayout(turn.Changes, ExpectedRevision);

    #endregion
}
