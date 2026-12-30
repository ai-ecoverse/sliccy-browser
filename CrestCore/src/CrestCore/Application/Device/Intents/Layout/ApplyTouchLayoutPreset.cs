using CrestCore.Application;

namespace CrestCore.Contracts;

/// Replaces where every piece stands with `Preset`'s layout, its sidebar on the
/// side the person keeps it, and brings the look of the open tabs the preset
/// has, as one change Undo takes back, when the device still holds
/// `ExpectedRevision`. Refused as `ChangeDeviceLayout` is. Nothing happens
/// where people don't arrange by touch.
public sealed record ApplyTouchLayoutPreset(TouchLayoutPreset Preset, long ExpectedRevision) : DeviceLayoutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) => device.ApplyTouchLayoutPreset(turn.Changes, Preset, ExpectedRevision);

    #endregion
}
