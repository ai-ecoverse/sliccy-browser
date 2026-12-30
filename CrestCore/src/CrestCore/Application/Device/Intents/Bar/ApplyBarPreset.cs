using CrestCore.Application;

namespace CrestCore.Contracts;

/// Replaces where every piece of this device's bar stands with `Preset`'s,
/// on the edge the bar is on, when the device still holds
/// `ExpectedRevision`. Refused with `LayoutOutdated` and `LayoutReadOnly` as
/// `ChangeBarLayout` is.
public sealed record ApplyBarPreset(BarPreset Preset, long ExpectedRevision) : BarLayoutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) => device.ApplyBarPreset(turn.Changes, Preset, ExpectedRevision);

    #endregion
}
