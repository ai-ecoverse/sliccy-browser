using CrestCore.Application;

namespace CrestCore.Contracts;

/// Replaces where every piece stands with `Preset`'s layout, its sidebar on
/// the side the person keeps it, when the device still holds
/// `ExpectedRevision`. Refused as `ChangeDeviceLayout` is.
public sealed record ApplyLayoutPreset(LayoutPreset Preset, long ExpectedRevision) : DeviceLayoutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) => device.ApplyLayoutPreset(turn.Changes, Preset, ExpectedRevision);

    #endregion
}
