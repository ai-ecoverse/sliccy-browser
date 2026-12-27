using CrestCore.Application;

namespace CrestCore.Contracts;

/// Gives the open tabs, the pinned tabs and what plays the look `Look`, as a
/// change of the layout that Undo takes back, when the device still holds
/// `ExpectedRevision`. The look stays a setting of the device, the one Settings
/// changes too. Refused as `ChangeDeviceLayout` is. Nothing happens where
/// people don't arrange by touch.
public sealed record ChooseLayoutLook(LayoutLook Look, long ExpectedRevision) : DeviceLayoutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) => device.ChooseLayoutLook(turn.Changes, Look, ExpectedRevision);

    #endregion
}
