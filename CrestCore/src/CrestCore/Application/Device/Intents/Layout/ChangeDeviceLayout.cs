using CrestCore.Application;

namespace CrestCore.Contracts;

/// Makes `Edit` to this device's layout as windows show it, where `Facts`
/// say what the platform knows, and keeps the result as the person's layout,
/// customized from now on, as a change Undo takes back, when the device
/// still holds `ExpectedRevision`. Refused with `LayoutOutdated` when the
/// layout changed since the editor read it, `LayoutRefused` when the result
/// breaks a rule, and `LayoutReadOnly` when a later build wrote it.
public sealed record ChangeDeviceLayout(LayoutEdit Edit, LayoutEditFacts Facts, long ExpectedRevision) : DeviceLayoutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) => device.ChangeLayout(turn.Changes, Edit, Facts, ExpectedRevision);

    #endregion
}
